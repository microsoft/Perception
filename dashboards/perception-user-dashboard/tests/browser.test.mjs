import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { once } from 'node:events';
import { mkdtemp, rm, writeFile } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { chromium } from 'playwright';

test('browser drill-down, reporting controls, export, themes, and local API guards', { timeout: 60000 }, async () => {
  const port = 47839;
  const origin = `http://127.0.0.1:${port}`;
  const dataDirectory = await mkdtemp(path.join(os.tmpdir(), 'perception-browser-'));
  const child = spawn(process.execPath, ['server.mjs'], {
    cwd: new URL('..', import.meta.url),
    env: { ...process.env, PORT: String(port), PERCEPTION_DATA_DIRECTORY: dataDirectory }, stdio: ['ignore', 'pipe', 'pipe'],
  });
  let browser;
  try {
    await Promise.race([
      once(child.stdout, 'data'),
      once(child, 'exit').then(([code]) => { throw new Error(`Test server exited ${code}`); }),
    ]);
    assert.equal((await fetch(origin)).status, 200);
    browser = await chromium.launch();
    const page = await browser.newPage({ viewport: { width: 1440, height: 1000 } });
    const errors = [];
    page.on('pageerror', e => errors.push(e.message));
    await page.goto(origin);
    await page.waitForFunction(() => document.getElementById('banner').textContent.includes('No live data'));
    await page.waitForFunction(() => document.getElementById('historyState').textContent.includes('Before your first'));
    assert.equal(await page.isDisabled('#pull'), true);
    const initialState = await (await fetch(`${origin}/api/state`)).json();
    const headers = { Origin: origin, 'X-Dashboard-Token': initialState.token, 'Content-Type': 'application/json' };
    const unconfigured = await fetch(`${origin}/api/collect`, { method: 'POST', headers, body: '{}' });
    assert.equal(unconfigured.status, 409);
    await page.selectOption('#historyMode', 'custom');
    await page.fill('#historyStart', '9999-12-31');
    await page.click('#saveHistory');
    await page.waitForFunction(() => !document.getElementById('error').hidden);
    assert.match(await page.textContent('#error'), /Invalid history start date/);
    await page.selectOption('#historyMode', '30days');
    await page.click('#saveHistory');
    await page.waitForFunction(() => document.getElementById('historyState').textContent.includes('Import settings saved'));
    assert.equal(await page.isDisabled('#pull'), false);
    await page.reload();
    await page.waitForFunction(() => document.getElementById('historyMode').value === '30days');
    const requests = [];
    await page.route('**/api/collect', async route => {
      requests.push(route.request().postDataJSON());
      await route.fulfill({ status: 202, contentType: 'application/json', body: '{"started":true}' });
    });
    await page.click('#pull');
    await page.waitForFunction(() => !document.getElementById('pull').disabled);
    await page.click('#fullRefresh');
    await page.waitForFunction(() => !document.getElementById('fullRefresh').disabled);
    assert.deepEqual(requests, [{ fullRefresh: false }, { fullRefresh: true }]);
    await page.selectOption('#source', 'demo');
    await page.waitForFunction(() => document.querySelector('#kpis strong')?.textContent === '96');
    assert.match(await page.textContent('#banner'), /DEMO DATA/);
    assert.equal(await page.isDisabled('#pull'), true);
    await page.locator('#playbooks button').first().click();
    await page.waitForFunction(() => document.querySelector('#kpis strong')?.textContent === '32');
    await page.locator('#sessions summary').first().click();
    assert.match(await page.textContent('#sessions'), /Session initiator:/);
    await page.selectOption('#period', 'week');
    await page.waitForFunction(() => document.getElementById('periodLabel').textContent.includes('week'));
    await page.selectOption('#period', 'month');
    await page.waitForFunction(() => document.getElementById('periodLabel').textContent.includes('month'));
    await page.click('#reset');
    await page.waitForFunction(() => document.querySelector('#kpis strong')?.textContent === '96');
    await page.selectOption('#principal', 'user:analyst-0');
    await page.waitForFunction(() => document.querySelector('#kpis strong')?.textContent === '24');
    const downloadPromise = page.waitForEvent('download');
    await page.click('#export');
    assert.equal((await downloadPromise).suggestedFilename(), 'perception-demo-sessions.json');
    const previous = await page.getAttribute('html', 'data-theme');
    await page.click('#theme');
    assert.notEqual(await page.getAttribute('html', 'data-theme'), previous);
    await page.setViewportSize({ width: 390, height: 844 });
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth), true);
    assert.equal((await fetch(`${origin}/api/collect`, { method: 'POST' })).status, 403);
    const state = await (await fetch(`${origin}/api/state`)).json();
    const bad = await fetch(`${origin}/api/schedule`, { method: 'POST',
      headers: { Origin: origin, 'X-Dashboard-Token': state.token, 'Content-Type': 'application/json' },
      body: JSON.stringify({ frequency: 'invalid' }) });
    assert.equal(bad.status, 400);
    await writeFile(path.join(dataDirectory, 'store.json'), JSON.stringify({
      sessions: [], lastSuccess: new Date().toISOString(), collectedCount: 5,
      sync: {
        historyStartDateTime: null, lastFullReconciliationDateTime: new Date().toISOString(),
        lastScan: { fullReconciliation: false, listedSessions: 5, newSessions: 1, refreshedSessions: 2, reusedSessions: 3, outsideWindow: 0 },
      },
    }));
    await page.selectOption('#source', 'live');
    await page.waitForFunction(() => document.getElementById('syncSummary').textContent.includes('3 reused'));
    assert.match(await page.textContent('#syncSummary'), /Last incremental pull: 5 listed/);
    const lastComplete = '2026-12-01T10:00:00Z';
    const skipped = [
      { sessionId: 'gone-fixture', displayName: '<b>Gone fixture</b>', resource: 'playbookDefinition',
        statusCode: 404, sessionUnavailable: true, retainedCachedData: true, lastCheckedDateTime: '2026-12-02T10:00:00Z' },
      { sessionId: 'new-incomplete', displayName: 'Incomplete fixture', resource: 'agentRuns',
        statusCode: 404, sessionUnavailable: false, retainedCachedData: false, lastCheckedDateTime: '2026-12-02T10:00:00Z' },
    ];
    const partial = {
      sessions: [
        { id: 'gone-fixture', status: 'succeeded', collectionIssue: skipped[0], agentRuns: [],
          lastObservedDateTime: lastComplete, detailsObservedDateTime: lastComplete },
        { id: 'new-incomplete', status: 'succeeded', collectionIssue: skipped[1], agentRuns: [],
          lastObservedDateTime: skipped[1].lastCheckedDateTime, detailsObservedDateTime: null },
      ],
      lastSuccess: lastComplete, lastSaved: '2026-12-02T10:00:00Z', collectedCount: 0,
      sync: {
        historyStartDateTime: null, lastFullReconciliationDateTime: lastComplete,
        fullReconciliationPending: true,
        lastScan: { fullReconciliation: true, listedSessions: 2, newSessions: 1, refreshedSessions: 0,
          reusedSessions: 0, outsideWindow: 0, skippedSessions: 2, skippedItems: skipped, outcome: 'completedWithWarnings' },
      },
    };
    async function savePull(data) {
      await writeFile(path.join(dataDirectory, 'store.json'), JSON.stringify(data));
      await writeFile(path.join(dataDirectory, 'state.json'), JSON.stringify({
        running: false, error: null, skippedItems: data.sync.lastScan.skippedItems,
        outcome: data.sync.lastScan.outcome,
      }));
    }
    await savePull(partial);
    await page.reload();
    await page.waitForFunction(() => document.getElementById('banner').textContent.includes('Completed with warnings'));
    assert.match(await page.textContent('#syncSummary'), /full reconciliation \(incomplete\).*2 skipped/);
    assert.match(await page.textContent('#skippedSummary'), /2 session\(s\) skipped/);
    await page.locator('#skippedReport > summary').click();
    assert.match(await page.textContent('#skippedItems'), /gone-fixture.*playbookDefinition.*Retained; stale/s);
    assert.match(await page.textContent('#skippedItems'), /new-incomplete.*agentRuns.*No cached data/s);
    assert.equal(await page.locator('#skippedItems b').count(), 0);
    assert.match(await page.textContent('#skippedItems'), /<b>Gone fixture<\/b>/);
    assert.equal(await page.locator('#sessions .badge.waiting').count(), 2);
    await page.locator('#sessions > details').nth(1).locator('summary').click();
    assert.match(await page.textContent('#sessions'), /Details last fetched:\s*Not fetched/);
    assert.equal(await page.isHidden('#error'), true);
    const warningReport = await (await fetch(`${origin}/api/report`)).json();
    assert.equal(warningReport.lastSuccess, lastComplete);
    assert.equal(warningReport.lastSaved, partial.lastSaved);
    partial.lastSaved = '2026-12-02T10:01:00Z';
    partial.sync.lastScan.skippedItems = [skipped[0]];
    partial.sync.lastScan.skippedSessions = 1;
    await savePull(partial);
    await page.waitForFunction(() => document.getElementById('syncSummary').textContent.includes('1 skipped'));
    assert.match(await page.textContent('#skippedSummary'), /1 session\(s\) skipped/);
    partial.lastSaved = '2026-12-02T10:02:00Z';
    partial.lastSuccess = partial.lastSaved;
    partial.sync.lastScan.skippedItems = [];
    partial.sync.lastScan.skippedSessions = 0;
    partial.sync.lastScan.outcome = 'completed';
    partial.sync.lastFullReconciliationDateTime = partial.lastSaved;
    partial.sync.fullReconciliationPending = false;
    partial.sessions = [{ id: 'recovered-fixture', status: 'succeeded', agentRuns: [] }];
    await savePull(partial);
    await page.waitForFunction(() => !document.getElementById('banner').textContent.includes('Completed with warnings'));
    assert.equal(await page.isHidden('#skippedReport'), true);
    assert.equal(await page.locator('#sessions .badge.waiting').count(), 0);
    assert.deepEqual(errors, []);
  } finally {
    if (browser) await browser.close();
    if (child.exitCode === null) { child.kill(); await once(child, 'exit'); }
    await rm(dataDirectory, { recursive: true, force: true });
  }
});

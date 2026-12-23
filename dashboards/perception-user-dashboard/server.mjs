import http from 'node:http';
import { readFile, mkdir, writeFile, rename, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { report, demoData } from './analytics.mjs';
import { validateCollectionConfig } from './collection-config.mjs';

const root = path.dirname(fileURLToPath(import.meta.url));
const dataRoot = path.resolve(process.env.PERCEPTION_DATA_DIRECTORY || path.join(root, 'data'));
const token = randomBytes(32).toString('hex');
const port = Number(process.env.PORT || 47831);
const host = '127.0.0.1';
let collecting = false, scheduleBusy = false, processError = null;
const origin = `http://${host}:${port}`;
async function jsonFile(name, absent) {
  try { return JSON.parse((await readFile(path.join(dataRoot, name), 'utf8')).replace(/^\uFEFF/, '')); }
  catch (error) { if (error.code === 'ENOENT') return absent; throw error; }
}
async function collectionConfig() {
  const saved = await jsonFile('collection-config.json', null);
  if (saved) return validateCollectionConfig(saved);
  const store = await jsonFile('store.json', null);
  return store ? validateCollectionConfig({
    historyMode: store.sync?.historyMode || 'all', startDate: store.sync?.startDate || '', reconciliationDays: 7,
  }) : null;
}
async function saveJson(name, value) {
  await mkdir(dataRoot, { recursive: true });
  const temporary = path.join(dataRoot, `${name}.${randomBytes(8).toString('hex')}.tmp`);
  try {
    await writeFile(temporary, JSON.stringify(value, null, 2), 'utf8');
    await rename(temporary, path.join(dataRoot, name));
  } finally { await rm(temporary, { force: true }); }
}
function powershell(script, args = []) {
  return new Promise((resolve, reject) => {
    const child = spawn('pwsh', ['-NoLogo', '-NoProfile', '-NonInteractive', '-File', path.join(root, script), ...args],
      { cwd: root, windowsHide: true });
    let stdout = '', stderr = '';
    child.stdout.on('data', chunk => { stdout = (stdout + chunk).slice(-200000); });
    child.stderr.on('data', chunk => { stderr = (stderr + chunk).slice(-200000); });
    child.on('error', reject);
    child.on('close', code => code === 0 ? resolve(stdout.trim()) : reject(new Error(stderr.trim() || stdout.trim() || `PowerShell exited ${code}`)));
  });
}
async function body(req) {
  let text = '';
  for await (const chunk of req) {
    text += chunk;
    if (text.length > 4096) throw new Error('Request is too large.');
  }
  return JSON.parse(text || '{}');
}
const server = http.createServer(async (req, res) => {
  const send = (code, value, type = 'application/json') => {
    res.writeHead(code, { 'Content-Type': `${type}; charset=utf-8`, 'Cache-Control': 'no-store',
      'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'DENY',
      'Content-Security-Policy': "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; object-src 'none'; base-uri 'none'; frame-ancestors 'none'" });
    res.end(type === 'application/json' ? JSON.stringify(value) : value);
  };
  try {
    if (req.headers.host !== `${host}:${port}`) return send(403, { error: 'Use the local dashboard URL.' });
    const url = new URL(req.url, origin);
    if (req.method === 'GET' && url.pathname === '/') return send(200, await readFile(path.join(root, 'index.html'), 'utf8'), 'text/html');
    if (req.method === 'GET' && url.pathname === '/api/state') {
      return send(200, { token, collecting, processError,
        collection: await jsonFile('state.json', null), collectionConfig: await collectionConfig(),
        schedule: await jsonFile('schedule.json', { frequency: 'off', time: '09:00', day: 'Monday' }) });
    }
    if (req.method === 'GET' && url.pathname === '/api/report') {
      const demo = url.searchParams.get('demo') === 'true';
      const data = demo ? demoData() : await jsonFile('store.json', { source: 'live', sessions: [] });
      return send(200, { ...report(data, Object.fromEntries(url.searchParams)), source: demo ? 'demo' : 'live',
        lastSuccess: data.lastSuccess || null, lastSaved: data.lastSaved || data.lastSuccess || null,
        collectedCount: data.collectedCount ?? null, sync: data.sync || null });
    }
    if (req.method === 'GET' && url.pathname === '/api/schedule-status') {
      return send(200, JSON.parse(await powershell('Set-CollectionSchedule.ps1', ['-Frequency', 'status'])));
    }
    if (req.method === 'POST') {
      if (req.headers.origin !== origin || req.headers['x-dashboard-token'] !== token) return send(403, { error: 'Reload the dashboard before making changes.' });
      if (url.pathname === '/api/collect') {
        if (collecting) return send(409, { error: 'A data pull is already running.' });
        const request = await body(req);
        if (request.fullRefresh !== undefined && typeof request.fullRefresh !== 'boolean') return send(400, { error: 'Invalid full refresh option.' });
        if (!await collectionConfig()) return send(409, { error: 'Choose and save the initial history range before the first pull.' });
        if (collecting) return send(409, { error: 'A data pull is already running.' });
        collecting = true;
        processError = null;
        powershell('Collect-PerceptionData.ps1', ['-DataDirectory', dataRoot, ...(request.fullRefresh ? ['-FullRefresh'] : [])]).catch(error => {
          processError = error.message;
          console.error(error.message);
        }).finally(() => { collecting = false; });
        return send(202, { started: true });
      }
      if (url.pathname === '/api/collection-config') {
        const config = validateCollectionConfig(await body(req));
        if (collecting) return send(409, { error: 'Wait for the current data pull to finish before changing import settings.' });
        await saveJson('collection-config.json', config);
        return send(200, config);
      }
      if (url.pathname === '/api/schedule') {
        if (scheduleBusy) return send(409, { error: 'A schedule update is already running.' });
        const config = await body(req);
        if (!['off', 'hourly', 'daily', 'weekly'].includes(config.frequency) ||
            !/^([01]\d|2[0-3]):[0-5]\d$/.test(config.time) ||
            !['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'].includes(config.day)) {
          return send(400, { error: 'Invalid collection schedule.' });
        }
        if (config.frequency !== 'off' && !await collectionConfig()) {
          return send(409, { error: 'Choose and save the initial history range before scheduling pulls.' });
        }
        scheduleBusy = true;
        try {
          return send(200, JSON.parse(await powershell('Set-CollectionSchedule.ps1',
            ['-Frequency', config.frequency, '-Time', config.time, '-Day', config.day])));
        } finally { scheduleBusy = false; }
      }
    }
    return send(404, { error: 'Not found.' });
  } catch (error) {
    console.error(error.message);
    send(error instanceof SyntaxError || /Invalid |Start date/.test(error.message) ? 400 : 500, { error: error.message });
  }
});
server.listen(port, host, () => console.log(`Perception dashboard: ${origin}`));
server.on('error', error => { console.error(error.message); process.exitCode = 1; });

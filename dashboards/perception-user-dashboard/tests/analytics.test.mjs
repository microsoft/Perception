import { test } from 'node:test';
import assert from 'node:assert/strict';
import { bucket, lifecycle, report, demoData, actor } from '../analytics.mjs';

test('preserves session and run lifecycle distinctions', () => {
  assert.equal(lifecycle({ status: 'failed', statusDetail: 'stopped' }), 'canceled');
  assert.equal(lifecycle({ status: 'failed', statusDetail: 'canceled' }), 'canceled');
  assert.equal(lifecycle({ status: 'running', statusDetail: 'pendingInput' }), 'waiting');
  assert.equal(lifecycle({ status: 'running', statusDetail: 'waitingForInput' }), 'waiting');
  assert.equal(lifecycle({ status: 'unknownFutureValue', statusDetail: 'completed' }), 'unknown');
  assert.equal(lifecycle({ status: 'notStarted', statusDetail: 'completed' }), 'notStarted');
});
test('UTC day, Monday week, and calendar month boundaries', () => {
  assert.equal(bucket('2026-12-06T23:59:59Z', 'week'), '2026-11-30');
  assert.equal(bucket('2026-12-07T00:00:00Z', 'week'), '2026-12-07');
  assert.equal(bucket('2027-01-01T01:00:00+02:00', 'month'), '2026-12');
  assert.equal(bucket('2026-12-07T01:00:00+02:00', 'day'), '2026-12-06');
  assert.equal(bucket(undefined, 'day'), null);
});
test('date filters include entire end date and exclude unknown dates', () => {
  const data = { sessions: [
    { id: 'a', createdDateTime: '2026-12-01T00:00:00Z', status: 'succeeded' },
    { id: 'b', createdDateTime: '2026-12-01T23:59:59Z', status: 'running' },
    { id: 'c', createdDateTime: '2026-12-02T00:00:00Z', status: 'failed' },
    { id: 'd', status: 'succeeded' },
  ] };
  assert.equal(report(data, { from: '2026-12-01', to: '2026-12-01' }).summary.total, 2);
  assert.equal(report(data).undated, 1);
  assert.deepEqual(report(data).coverage, { earliest: '2026-12-01T00:00:00.000Z',
    latest: '2026-12-02T00:00:00.000Z', undated: 1, retainedSessions: 4 });
  assert.throws(() => report(data, { from: '2026-02-30' }), /Invalid/);
  assert.throws(() => report(data, { from: '2026-12-04', to: '2026-12-01' }), /Start date/);
});
test('playbook and principal drill-down keeps run provenance distinct', () => {
  const data = { sessions: [{
    id: 's', status: 'succeeded', initiatedBy: { user: { id: 'u' }, application: { id: 'app' } },
    playbookDefinition: { id: 'p', displayName: 'Playbook' },
    agentRuns: [{ id: 'r', status: 'failed', agent: { definitionName: 'A' }, initiatedBy: { agent: { id: 'bot' } } }],
  }] };
  const r = report(data, { playbook: 'p', principal: 'user:u' });
  assert.equal(r.summary.succeeded, 1);
  assert.equal(r.agents[0].failed, 1);
  assert.equal(r.agents[0].runs[0].recordedInitiator, 'bot (agent)');
  assert.equal(r.agents[0].runs[0].parentInitiator, 'u (user) + app (application)');
  assert.equal(report(data, { playbook: 'wrong' }).summary.total, 0);
  assert.equal(actor({}), 'Not recorded');
});
test('demo contains internally consistent totals and never labels itself live', () => {
  const data = demoData(new Date('2026-12-04T12:00:00Z'));
  const r = report(data);
  assert.equal(data.source, 'demo');
  assert.equal(r.summary.total, 96);
  assert.equal(r.playbooks.reduce((n, p) => n + p.total, 0), 96);
  assert.equal(r.trend.reduce((n, p) => n + p.total, 0), 96);
  assert.equal(r.agents.reduce((n, a) => n + a.total, 0), 144);
});

export function lifecycle(item) {
  if (item.status === 'failed' && ['stopped', 'canceled'].includes(item.statusDetail)) return 'canceled';
  if (item.status === 'running' && ['waitingForInput', 'pendingInput'].includes(item.statusDetail)) return 'waiting';
  return ['notStarted', 'running', 'succeeded', 'failed'].includes(item.status) ? item.status : 'unknown';
}
export function principals(identity) {
  return Object.entries(identity ?? {}).filter(([kind, value]) =>
    ['user', 'application', 'agent', 'device'].includes(kind) && value && typeof value === 'object')
    .map(([kind, value]) => ({
      key: `${kind}:${value.id || value.displayName || 'unknown'}`,
      label: value.displayName || value.id || 'Not recorded', kind,
    }));
}
export function actor(identity) {
  return principals(identity).map(p => `${p.label} (${p.kind})`).join(' + ') || 'Not recorded';
}
export function bucket(date, period) {
  const d = new Date(date ?? '');
  if (!Number.isFinite(d.getTime())) return null;
  if (period === 'month') return d.toISOString().slice(0, 7);
  d.setUTCHours(0, 0, 0, 0);
  if (period === 'week') d.setUTCDate(d.getUTCDate() - (d.getUTCDay() + 6) % 7);
  return d.toISOString().slice(0, 10);
}
function summarize(items) {
  const counts = { notStarted: 0, running: 0, waiting: 0, succeeded: 0, failed: 0, canceled: 0, unknown: 0 };
  for (const item of items) counts[lifecycle(item)]++;
  return { total: items.length, ...counts };
}
export function report(data, filters = {}) {
  const period = filters.period || 'day';
  if (!['day', 'week', 'month'].includes(period)) throw new Error('Invalid reporting period.');
  for (const key of ['from', 'to']) {
    if (filters[key] && (!/^\d{4}-\d{2}-\d{2}$/.test(filters[key]) ||
      !Number.isFinite(Date.parse(filters[key])) ||
      new Date(filters[key]).toISOString().slice(0, 10) !== filters[key])) throw new Error(`Invalid ${key} date.`);
  }
  if (filters.from && filters.to && filters.from > filters.to) throw new Error('Start date must be on or before end date.');
  const from = filters.from ? Date.parse(`${filters.from}T00:00:00Z`) : -Infinity;
  const to = filters.to ? Date.parse(`${filters.to}T00:00:00Z`) + 86400000 : Infinity;
  const all = data.sessions || [];
  const knownDates = all.map(s => Date.parse(s.createdDateTime)).filter(Number.isFinite).sort((a, b) => a - b);
  const sessions = all.filter(s => {
    const time = Date.parse(s.createdDateTime);
    if ((filters.from || filters.to) && (!Number.isFinite(time) || time < from || time >= to)) return false;
    if (filters.playbook && s.playbookDefinition?.id !== filters.playbook) return false;
    if (filters.principal && !principals(s.initiatedBy).some(p => p.key === filters.principal)) return false;
    if (filters.status && lifecycle(s) !== filters.status) return false;
    const search = (filters.search || '').trim().toLowerCase();
    return !search || [s.id, s.displayName, s.playbookDefinition?.displayName, actor(s.initiatedBy),
      ...(s.agentRuns || []).map(r => r.agent?.displayName)].join(' ').toLowerCase().includes(search);
  });
  const playbooks = new Map(), people = new Map(), trend = new Map(), agents = new Map();
  for (const s of sessions) {
    const definition = s.playbookDefinition || { id: 'unrecorded', displayName: 'Not recorded' };
    if (!playbooks.has(definition.id)) playbooks.set(definition.id, { ...definition, items: [] });
    playbooks.get(definition.id).items.push(s);
    const date = bucket(s.createdDateTime, period);
    if (date) {
      if (!trend.has(date)) trend.set(date, []);
      trend.get(date).push(s);
    }
    const ps = principals(s.initiatedBy);
    for (const p of ps.length ? ps : [{ key: 'unrecorded', label: 'Not recorded', kind: 'unknown' }]) {
      if (!people.has(p.key)) people.set(p.key, { ...p, items: [] });
      people.get(p.key).items.push(s);
    }
    for (const run of s.agentRuns || []) {
      const a = run.agent || {};
      const id = a.definitionName || a.key || a.applicationId || 'unrecorded';
      if (!agents.has(id)) agents.set(id, { id, displayName: a.displayName || a.definitionName || a.key || 'Not recorded', items: [] });
      agents.get(id).items.push({ ...run, sessionId: s.id, playbook: definition.displayName,
        recordedInitiator: actor(run.initiatedBy), parentInitiator: actor(s.initiatedBy) });
    }
  }
  const groups = map => [...map.values()].map(({ items, ...rest }) => ({
    ...rest, ...summarize(items),
  })).sort((a, b) => b.total - a.total);
  return {
    coverage: { earliest: knownDates.length ? new Date(knownDates[0]).toISOString() : null,
      latest: knownDates.length ? new Date(knownDates.at(-1)).toISOString() : null,
      undated: all.length - knownDates.length, retainedSessions: all.length },
    summary: summarize(sessions), playbooks: groups(playbooks), people: groups(people),
    agents: [...agents.values()].map(({ items, ...rest }) => ({ ...rest, ...summarize(items), runs: items })),
    trend: [...trend].sort(([a], [b]) => a.localeCompare(b)).map(([date, items]) => ({ date, ...summarize(items) })),
    sessions: sessions.map(s => ({ ...s, lifecycle: lifecycle(s), recordedInitiator: actor(s.initiatedBy) }))
      .sort((a, b) => (b.createdDateTime || '').localeCompare(a.createdDateTime || '')),
    undated: sessions.filter(s => !bucket(s.createdDateTime, period)).length,
    options: {
      playbooks: [...new Map(all.filter(s => s.playbookDefinition?.id).map(s =>
        [s.playbookDefinition.id, { id: s.playbookDefinition.id, label: s.playbookDefinition.displayName || s.playbookDefinition.id }])).values()],
      people: [...new Map(all.flatMap(s => principals(s.initiatedBy)).map(p => [p.key, p])).values()],
    },
  };
}
export function demoData(now = new Date()) {
  const definitions = [
    { id: 'demo-investigate', displayName: 'Investigate attack' },
    { id: 'demo-hunt', displayName: 'Threat hunting (illustrative)' },
    { id: 'demo-triage', displayName: 'Alert triage (illustrative)' },
  ];
  return { source: 'demo', lastSuccess: now.toISOString(), sessions: Array.from({ length: 96 }, (_, i) => {
    const date = new Date(now.getTime() - (i * 19 + 1) * 3600000).toISOString();
    const status = ['succeeded', 'succeeded', 'failed', 'running', 'succeeded', 'notStarted', 'running'][i % 7];
    const detail = i % 13 === 0 && status === 'running' ? 'waitingForInput' : i % 14 === 2 ? 'stopped' : '';
    return { id: `demo-session-${i}`, displayName: `Sample investigation ${1000 + i}`,
      createdDateTime: date, status, statusDetail: detail,
      initiatedBy: { user: { id: `analyst-${i % 4}`, displayName: `Demo analyst ${i % 4 + 1}` } },
      playbookDefinition: definitions[i % 3],
      agentRuns: Array.from({ length: i % 2 + 1 }, (_, j) => ({
        id: `demo-run-${i}-${j}`, agent: { definitionName: `Demo.Agent${j}`, displayName: ['Investigation agent', 'Evidence agent'][j] },
        status, statusDetail: detail === 'waitingForInput' ? 'pendingInput' : detail === 'stopped' ? 'canceled' : '',
        createdDateTime: date, durationInMilliseconds: status === 'succeeded' ? 35000 + i * 1000 : null,
        initiatedBy: j ? {} : { agent: { id: 'demo-orchestrator', displayName: 'Sample orchestrator' } },
      })),
    };
  }) };
}

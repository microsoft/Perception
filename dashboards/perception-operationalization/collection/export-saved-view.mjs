import fs from 'node:fs';
import path from 'node:path';

const cache = process.argv[2];
const data = path.dirname(cache);
const read = file => JSON.parse(fs.readFileSync(file, 'utf8').replace(/^\uFEFF/, ''));
const files = fs.readdirSync(cache);
const pages = files.filter(f => /^page-\d+\.json$/.test(f));
const sessions = new Map();
for (let i = 1; i <= pages.length; i++) {
  for (const s of read(path.join(cache, `page-${i}.json`)).value) sessions.set(s.id, s);
}
const links = new Map();
function savedLink(id, incident) {
  if (!links.has(id)) links.set(id, new Set());
  links.get(id).add(String(incident));
}
const workspace = read(path.join(data, 'Threat-Workspace.json'));
for (const incident of workspace.incidents) {
  for (const session of incident.sessions ?? []) savedLink(session.id, incident.id);
}
for (const f of files.filter(f => /^(saved-check|checked)-\d+\.json$/.test(f))) {
  for (const link of read(path.join(cache, f)).links) savedLink(link.id, link.incidentId);
}
const escape = v => String(v ?? '').replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
const rows = [...sessions.values()].sort((a,b) => String(b.lastModifiedDateTime ?? '').localeCompare(String(a.lastModifiedDateTime ?? '')));
const table = rows.map(s => `<tr>${[s.displayName,s.id,s.status,s.lastModifiedDateTime,[...(links.get(s.id) ?? [])].join(', ') || 'No saved link'].map(v => `<td>${escape(v)}</td>`).join('')}</tr>`).join('\n');
const html = `<!doctype html><html lang="en"><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none';style-src 'unsafe-inline'"><title>Saved Perception sessions</title><style>body{font:15px system-ui;color:#152c25;margin:2rem}table{border-collapse:collapse;width:100%}th,td{text-align:left;padding:.5rem;border-bottom:1px solid #ddd}th{position:sticky;top:0;background:#194435;color:white}tr:nth-child(even){background:#f5f8f7}</style><h1>Saved Perception sessions</h1><p>${rows.length.toLocaleString('en-US')} distinct sessions from ${pages.length.toLocaleString('en-US')} local pages. Existing incident links only. Use Ctrl+F to find a session or incident.</p><table><thead><tr><th>Session</th><th>Session ID</th><th>Status</th><th>Last modified</th><th>Saved incident ID(s)</th></tr></thead><tbody>${table}</tbody></table></html>`;
const out = path.join(data, 'Saved-Perception-Sessions.html');
fs.writeFileSync(out, html);
if ((fs.readFileSync(out,'utf8').match(/<tr>/g) ?? []).length !== rows.length + 1) throw Error('Row count mismatch');
console.log(`Verified ${rows.length} session rows in the offline view.`);

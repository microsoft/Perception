import test from 'node:test';
import assert from 'node:assert/strict';
import {discoverThreats,mappedReports,measure,reportSignals,threatSessions,validateProtection} from '../readiness.js';

test('shielding and permanent remediation require independent evidence, not a plan or legacy timestamp',()=>{
  const review={published:'2026-12-01T01:00',shieldPlan:'Approved','Time to protection-b':'2026-12-01T02:00'};
  validateProtection(review);
  review['Time to permanent remediation-b']='2026-12-02T03:00';
  assert.throws(()=>validateProtection(review),/evidence/);
  review['Time to permanent remediation-ref']='ticket';
  validateProtection(review);
  review['Time to temporary protection-b']='2026-12-01T02:00';
  assert.throws(()=>validateProtection(review),/evidence/);
  review['Time to temporary protection-ref']='verification';
  validateProtection(review);
  review.published='2026-12-01T03:00';
  assert.throws(()=>validateProtection(review),/publication/);
});

test('discovers local targets, ranks distinct sessions with reports and isolates CVEs',()=>{
  const p={intake:'threat-led',session:'a',threatTarget:'North',title:'Tool Profile: North',evidence:{reportCount:1}};
  const paths=[p,p,{...p,session:'b',title:'Protect against a threat - https://example.org/north?x=1',threatTarget:null},
    {session:'c',title:'CVE-2026-1234 and CVE-2026-12345'},{session:'d',title:'cve-2026-12345'}];
  const list=discoverThreats(paths);
  assert.deepEqual(list[0],{term:'North',count:2,reports:2});
  assert.equal(list.find(t=>t.term==='CVE-2026-1234').count,1);
  assert.equal(list.find(t=>t.term==='CVE-2026-12345').count,2);
  assert.ok(list.some(t=>t.term==='https://example.org/north'));
  assert.deepEqual(discoverThreats([]),[]);
});

test('phase reports require exact file and hash; all files includes unclassified and withheld',()=>{
  const file={outputId:'file',hash:'A'};
  const finding={...file,source:'report',agent:'Recon'};
  const row={session:'s',evidence:{files:[file,{outputId:'other',hash:'A'},{outputId:'old',hash:'B'}]},
    deliverables:[finding,{...finding,outputId:'old'},{...finding,outputId:'other',status:'withheld'}]};
  assert.deepEqual(mappedReports([row],'Recon').map(f=>f.outputId),['file']);
  assert.deepEqual(mappedReports([row]).map(f=>f.items.length),[1,1,0]);
});

test('deduplicates session links and separates withheld, failed and summary-only evidence',()=>{
  const row={session:'one',title:'Tool profile: ARTEX',evidence:{state:'succeeded'},
    deliverables:[{source:'report',agent:'Recon'}]};
  const rows=threatSessions([row,row,{...row,title:'other',session:'two'},
    {...row,session:'three',deliverables:[{source:'report',agent:'Recon',status:'withheld'}]},
    {...row,session:'four',evidence:{state:'failed'}},
    {...row,session:'five',deliverables:[{source:'summary',agent:'Recon'}]}],' artex ');
  assert.equal(rows.length,4);
  assert.deepEqual(reportSignals(rows,'Recon'),[row]);
  assert.deepEqual(threatSessions(rows,' '),[]);
});

test('calculates UTC intervals and distinguishes zero from missing coverage',()=>{
  assert.equal(measure('time','2026-12-01T23:30','2026-12-02T01:10'),'1 h 40 min');
  assert.throws(()=>measure('time','2026-12-01T23:30','2026-12-01T01:10'));
  assert.equal(measure('ratio','0','6'),'0% (0/6)');
  assert.equal(measure('ratio','1','6'),'16.7% (1/6)');
  assert.equal(measure('ratio','','6'),'Unknown');
  assert.throws(()=>measure('ratio','2','1'));
  assert.throws(()=>measure('ratio','0','0'));
});

import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import {renderToStaticMarkup} from 'react-dom/server';
import {readFile} from 'node:fs/promises';
import {transformWithEsbuild} from 'vite';
import {attackBands,attackCell,attackFlowColumns,buildAttackEvidence,buildAttackTime,defenderCategory} from '../attackEvidence.js';
import {applyCapacityDefaults,estimateWorkflowCapacity} from '../operationalValue.js';

const catalog={version:'fixture',source:'https://example.test/catalog',tactics:[{id:'TA0002',key:'execution',name:'Execution'}],techniques:{
  'T1059.006':{name:'Python',tactics:['execution']},
  T1000:{name:'Parent fixture',tactics:['execution']},
  T9000:{name:'Revoked fixture',tactics:['execution'],revoked:true},
  T9001:{name:'Deprecated fixture',tactics:['execution'],deprecated:true}
}};
const claim=extra=>({kind:'detection',status:'proposed',title:'Review a proposal',detail:'A proposal, not deployment.',
  excerpt:'T1059.006 is referenced here.',sourceLine:3,...extra});
const report=(sessionId,items,extra={})=>({sessionId,outputId:'report.md',hash:'source-hash',items,...extra});
const workspace=extra=>({incidents:[],comparisons:[],runs:[],savedSessions:[],...extra});

test('cited IDs are exact, catalog-valid and deduplicated by session rather than mention or report',()=>{
  const first=report('s',[claim({excerpt:'T1059.006 T1059.006'}),claim({status:'reported-implemented'})],{truncated:true});
  const data=workspace({outcomeAnalysis:{reports:[first,first,report('s',[claim()],{outputId:'other.md'}),report('s2',[claim()])]}});
  const result=buildAttackEvidence(data,catalog);
  assert.equal(result.rows.length,1);
  const cell=attackCell(result.rows[0],'detection');
  assert.equal(cell.count,2);
  assert.equal(cell.records.length,4);
  assert.equal(cell.records[0].outputId,'report.md');
  assert.equal(cell.records[0].sourceLine,3);
  assert.equal(cell.records[0].hash,'source-hash');
  assert.equal(cell.records[0].truncated,true);
  assert.equal(cell.records[1].status,'reported-implemented');
  assert.deepEqual(result.rows[0].tactics,['execution']);
});

test('withheld and failed-session claims do not create evidence or imply absent activity',()=>{
  const data=workspace({savedSessions:[{id:'failed',status:'failed'}],
    outcomeAnalysis:{sessionCoverage:[{sessionId:'failed-coverage',state:'failed'}],reports:[
      report('s',[claim({status:'withheld'})]),report('failed',[claim()]),report('failed-coverage',[claim()])
    ]}});
  const result=buildAttackEvidence(data,catalog);
  assert.equal(result.rows.length,0);
  assert.equal(result.reportRecords,0);
});

test('AI-only, unknown, revoked and deprecated references stay inspectable without parent substitution',()=>{
  const result=buildAttackEvidence(workspace({outcomeAnalysis:{reports:[report('s',[
    claim({title:'T1059.006 proposal',excerpt:'No technique identifier in this supporting passage.'}),
    claim({excerpt:'T1000.001 T9999 T9000 T9001'}),
    claim({excerpt:'Malformed T1059.0067 and T10000 are not valid ID references.'})
  ])]}}),catalog);
  assert.equal(result.rows.length,0);
  assert.equal(result.diagnostics.length,5);
  assert.match(result.diagnostics.find(row=>row.id==='T1059.006').reason,/Only in AI-extracted text/);
  assert.match(result.diagnostics.find(row=>row.id==='T9000').reason,/Revoked/);
  assert.match(result.diagnostics.find(row=>row.id==='T9001').reason,/Deprecated/);
  assert.ok(result.diagnostics.some(row=>row.id==='T1000.001'));
  assert.ok(!result.diagnostics.some(row=>row.id==='T1000'));
});

test('Defender technique metadata stays separate, linked-only and deduplicated; categories never infer techniques',()=>{
  const alert={id:'a',title:'Alert',category:'Execution',mitreTechniques:['T1059.006','T1059.006']};
  const result=buildAttackEvidence(workspace({incidents:[
    {id:'1',sessions:[{id:'s'}],alerts:[alert,alert,{id:'missing',category:'Execution'},{id:'empty',mitreTechniques:[]},
      {id:'bad',mitreTechniques:'T1059.006'}]},
    {id:'2',sessions:[],alerts:[{id:'unlinked',mitreTechniques:['T1000']}]}
  ],outcomeAnalysis:{reports:[report('s',[claim({kind:'intelligence',status:'reported'})])]}}),catalog);
  assert.equal(result.rows.length,1);
  assert.equal(result.linkedAlerts,4);
  assert.equal(result.metadataAlerts,2);
  assert.equal(result.malformedAlerts,1);
  assert.equal(attackCell(result.rows[0],'defender').count,1);
  assert.equal(attackCell(result.rows[0],'intelligence').count,1);
  assert.equal(attackCell(result.rows[0],'detection').count,0);
  assert.equal(attackCell(result.rows[0],'defender').records[0].incidentId,'1');
});

async function jsxModule(name,replacements={}){
  const source=await readFile(new URL(`../${name}`,import.meta.url),'utf8');
  const transformed=await transformWithEsbuild(source,name,{jsx:'transform'});
  const imports={react:import.meta.resolve('react'),...replacements};
  const code=transformed.code.replace(/from (['"])([^'"]+)\1/g,(match,quote,specifier)=>imports[specifier]?`from ${JSON.stringify(imports[specifier])}`:match);
  return `data:text/javascript;base64,${Buffer.from(code).toString('base64')}`;
}

test('Sankey conserves deduplicated evidence links and groups multiple tactics without multiplying paths',()=>{
  const rows=[{id:'T1059.006',tactics:['execution','defense-evasion'],evidence:[
    {column:'detection',sessionId:'s'},{column:'detection',sessionId:'s'},
    {column:'intelligence',sessionId:'s'},{column:'defender',alertId:'a'}
  ]},{id:'T1000',tactics:['execution'],evidence:[{column:'intelligence',sessionId:'s'}]}];
  const bands=attackBands(rows);
  assert.equal(bands.links,4);
  assert.equal(bands.columns.length,4);
  assert.equal(bands.edges.length,3);
  for(const column of bands.columns)assert.equal([...column.values()].reduce((sum,value)=>sum+value,0),4);
  for(const edges of bands.edges)assert.equal([...edges.values()].reduce((sum,value)=>sum+value,0),4);
  assert.equal(bands.columns[0].get(JSON.stringify(['execution','defense-evasion'])),3);
  assert.equal(bands.columns[1].get('T1059.006'),3);
  assert.equal(bands.edges[1].get(JSON.stringify(['T1059.006','detection'])),1);
  assert.equal(bands.edges[2].get(JSON.stringify(['detection','detection'])),1);
  assert.equal(bands.edges[2].get(JSON.stringify(['intelligence','intelligence'])),2);
  assert.equal(bands.columns[2].get('defender'),1);
  assert.equal(bands.columns[3].get('defender'),1);
});

test('evidence matrix renders source-specific counts and honest empty states with the offline catalog',async()=>{
  const citation=await jsxModule('ReportCitation.jsx');
  const baseline=await jsxModule('CapacityBaseline.jsx',{'./operationalValue.js':new URL('../operationalValue.js',import.meta.url).href});
  const module=await jsxModule('AttackEvidence.jsx',{
    './ReportCitation.jsx':citation,'./CapacityBaseline.jsx':baseline,
    './operationalValue.js':new URL('../operationalValue.js',import.meta.url).href,
    './attackEvidence.js':new URL('../attackEvidence.js',import.meta.url).href
  });
  const {default:AttackEvidence,AttackSankey}=await import(module);
  const html=renderToStaticMarkup(React.createElement(AttackEvidence,{data:workspace({outcomeAnalysis:{reports:[
    report('s',[claim(),claim({title:'AI-only T9999',excerpt:'No ID in source.'})])
  ]}})}));
  assert.match(html,/ATT&amp;CK evidence and outputs/);
  assert.match(html,/Enterprise ATT&amp;CK v20\.1/);
  assert.match(html,/T1059\.006: Detection outputs, 1 sessions\. Inspect evidence/);
  assert.match(html,/techniques\/T1059\/006\//);
  assert.match(html,/Inspect excluded or unvalidated references/);
  assert.match(html,/Only in AI-extracted text/);
  assert.match(html,/Report columns count distinct sessions/);
  assert.match(html,/not matched outcomes/);
  assert.match(html,/Estimated analyst time saved across ATT&amp;CK techniques/);
  const context=html.match(/<details class="value-panel" aria-labelledby="attack-context-heading"><summary id="attack-context-heading">Estimate basis and loaded evidence<\/summary>([\s\S]*?)<\/details>/)?.[1];
  assert.ok(context,'ATT&CK explanatory context starts collapsed');
  assert.match(context,/Estimated analyst time saved across ATT&amp;CK techniques/);
  assert.match(context,/Loaded evidence \(before filters\)/);
  assert.match(context,/Defender category names are automatically word-spaced/);
  assert.ok(html.indexOf('</details>')<html.indexOf('aria-label="Search ATT&amp;CK techniques"'),'Filters remain outside the collapsed context');
  assert.match(html,/Time-saved estimates are unavailable/);
  assert.doesNotMatch(html,/aria-label="ATT&amp;CK evidence Sankey"/);
  const chart=renderToStaticMarkup(React.createElement(AttackSankey,{rows:[{
    id:'T1059.006',name:'Python',tactics:['execution'],hoursByColumn:{detection:.7}
  }],catalog,onInspect:()=>{}}));
  assert.match(chart,/aria-label="ATT&amp;CK evidence Sankey"/);
  assert.match(chart,/Inspect T1059\.006 Python to Report: Detection outputs: 0.7 h estimated saved/);
  assert.doesNotMatch(chart,/Agent name|DetectionAuthoringAgent|agent roles/);
  assert.match(chart,/Security value \(intended\)/);
  assert.match(chart,/Detection readiness/);
  assert.match(chart,/not a measured improvement or verified risk reduction/);
  assert.match(chart,/Allocation happens before filtering;/);
  const allPaths=renderToStaticMarkup(React.createElement(AttackSankey,{rows:Array.from({length:25},(_,index)=>({
    id:`path-${String(index).padStart(2,'0')}`,name:`Technique ${index}`,tactics:['execution'],hoursByColumn:{detection:.5}
  })),catalog,onInspect:()=>{}}));
  assert.match(allPaths,/All 25 Sankey techniques \/ category paths/);
  assert.match(allPaths,/12.5 h estimated saved/);
  assert.equal((allPaths.match(/role="button"/g)||[]).length,25);
  assert.match(allPaths,/Inspect path-24 Technique 24/);
  assert.doesNotMatch(allPaths,/Previous techniques|Next techniques|class="pager"|this page only/);
  assert.doesNotMatch(chart,/evidence links|NaN|Infinity/);
  assert.match(html,/<details><summary>Inspect technique-by-output matrix/);
  assert.match(html,/Zero means no matching saved reference, not zero defensive coverage/);
  assert.match(html,/Intelligence references without detection-output references in this saved evidence/);
  assert.doesNotMatch(html,/NaN|Infinity|coverage score/);
  const empty=renderToStaticMarkup(React.createElement(AttackEvidence,{data:workspace()}));
  assert.match(empty,/No active catalog technique references match/);
  assert.doesNotMatch(empty,/Scrollable ATT&amp;CK evidence matrix/);
  const defender=renderToStaticMarkup(React.createElement(AttackEvidence,{data:workspace({incidents:[
    {id:'i',sessions:[{id:'s'}],alerts:[{id:'a',mitreTechniques:['T1059.006']}]}
  ]})}));
  assert.match(defender,/T1059\.006: Defender alerts, 1 alerts/);
  assert.match(defender,/No positive estimated savings can be plotted/);
  assert.doesNotMatch(defender,/aria-label="ATT&amp;CK evidence Sankey"/);
});

test('time allocation splits eligible workflow packages across distinct techniques and conserves all hours',()=>{
  const rows=[
    {id:'T1059.006',tactics:['execution'],evidence:[
      {source:'report',column:'detection',sessionId:'s'},{source:'report',column:'detection',sessionId:'s'},
      {source:'report',column:'intelligence',sessionId:'s'},{source:'report',column:'detection',sessionId:'ineligible'},
      {source:'defender',column:'defender',alertId:'a'}]},
    {id:'T1000',tactics:['execution','other'],evidence:[{source:'report',column:'detection',sessionId:'s'}]}
  ];
  const estimate=estimateWorkflowCapacity([
    {id:'detection',sessions:[{sessionId:'s'},{sessionId:'s'},{sessionId:'uncited'}]},
    {id:'intelligence',sessions:[{sessionId:'s'}]},
    {id:'investigation',sessions:[{sessionId:'investigate'}]},
    {id:'posture',sessions:[{sessionId:'negative'}]},
    {id:'reconnaissance',sessions:[{sessionId:'zero'}]},
    {id:'threat-assessment',sessions:[{sessionId:'s'}]}
  ],applyCapacityDefaults({schemaVersion:2,workflows:{
    posture:{manualMinutes:0,reviewMinutes:30,source:'Test extra effort',date:'2026-12-03'},
    reconnaissance:{manualMinutes:10,reviewMinutes:10,source:'Test zero saving',date:'2026-12-03'}
  }}));
  const result=buildAttackTime(rows,estimate);
  const near=(a,b)=>assert.ok(Math.abs(a-b)<1e-10,`${a} != ${b}`);
  near(result.rows[0].hoursByColumn.detection,.35);
  near(result.rows[1].hoursByColumn.detection,.35);
  near(result.rows[0].hoursByColumn.intelligence,.23);
  assert.equal(result.rows[0].hoursByColumn.defender,undefined);
  near(result.allocatedHours,.93);
  near(result.unallocatedHours,.7+.555);
  near(result.additionalHours,-.5);
  near(result.allocatedHours+result.unallocatedHours+result.additionalHours,result.totalHours);
  const bands=attackBands(result.rows,true);
  for(const column of bands.columns)near([...column.values()].reduce((a,b)=>a+b,0),result.allocatedHours);
  for(const edges of bands.edges)near([...edges.values()].reduce((a,b)=>a+b,0),result.allocatedHours);
  near(attackBands([result.rows[0]],true).links,.58);
  const changed=buildAttackTime(rows,estimateWorkflowCapacity([{id:'detection',sessions:[{sessionId:'s'}]}],
    applyCapacityDefaults({schemaVersion:2,workflows:{detection:{manualMinutes:60,reviewMinutes:30,source:'Customer override',date:'2026-12-03'}}})));
  near(changed.rows[0].hoursByColumn.detection,.25);
  near(changed.rows[1].hoursByColumn.detection,.25);
  assert.equal(buildAttackTime(rows,null),null);
});

test('Defender categories share the existing technique column without inferring IDs or duplicating package hours',()=>{
  const estimate=estimateWorkflowCapacity([
    {id:'investigation',sessions:[{sessionId:'s'},{sessionId:'s'}]},
    {id:'detection',sessions:[{sessionId:'s'}]},
    {id:'triage',sessions:[{sessionId:'unlinked'}]}
  ],applyCapacityDefaults(null));
  const incident=(id,categories)=>({id,sessions:[{id:'s'},{id:'s'}],alerts:categories.map(category=>({category}))});
  const rows=[{id:'T1059',tactics:['execution'],evidence:[{source:'report',column:'detection',sessionId:'s'}]}];
  const time=buildAttackTime(rows,estimate,{incidents:[
    incident('1',['CredentialAccess','Exfiltration','CredentialAccess']),incident('2',['CredentialAccess']),incident('empty',[])
  ],comparisons:[{incidentId:'1',sessionId:'s',perceptionClassification:'falsePositive'}]});
  const near=(a,b)=>assert.ok(Math.abs(a-b)<1e-10,`${a} != ${b}`);
  near(time.allocatedHours,.7);
  near(time.categoryHours,.555);
  near(time.unallocatedHours,8.2/60);
  near(time.allocatedHours+time.categoryHours+time.unallocatedHours+time.additionalHours,time.totalHours);
  assert.equal(time.categoryRows.length,2);
  const credential=time.categoryRows.find(row=>row.tactics[0]==='credential-access');
  near(credential.hoursByColumn.investigation,.37);
  assert.equal(credential.evidence.length,2);
  assert.equal(credential.evidence[0].comparisons.length,1);
  for(const row of time.categoryRows){
    assert.equal(row.name,'Technique not recorded');
    assert.equal(row.hoursByColumn.detection,undefined);
  }
  const bands=attackBands([...time.rows,...time.categoryRows],true,attackFlowColumns);
  for(const column of bands.columns)near([...column.values()].reduce((a,b)=>a+b,0),1.255);
  for(const edges of bands.edges)near([...edges.values()].reduce((a,b)=>a+b,0),1.255);
});

test('category word spacing merges exact catalog names, preserves unknowns and deduplicates label variants',()=>{
  assert.deepEqual(defenderCategory('CredentialAccess'),{label:'Credential Access',tactic:'credential-access'});
  assert.deepEqual(defenderCategory(' privilege_escalation '),{label:'Privilege Escalation',tactic:'privilege-escalation'});
  assert.deepEqual(defenderCategory('SuspiciousActivity'),{label:'Suspicious Activity',tactic:'Defender category: Suspicious Activity'});
  assert.deepEqual(defenderCategory('DefenseEvasion'),{label:'Defense Evasion',tactic:'Defender category: Defense Evasion'});
  assert.equal(defenderCategory('APIKeyAbuse').label,'API Key Abuse');
  const future={tactics:[{key:'future-tactic',name:'Future Behavior'}]};
  assert.equal(defenderCategory('FutureBehavior',future).tactic,'future-tactic');
  const estimate=estimateWorkflowCapacity([{id:'investigation',sessions:[{sessionId:'s'}]}],applyCapacityDefaults(null));
  const time=buildAttackTime([],estimate,{incidents:[{id:'i',sessions:[{id:'s'}],alerts:[
    {category:'CredentialAccess'},{category:'Credential Access'},{category:'credential_access'},{category:'SuspiciousActivity'}
  ]}]});
  assert.equal(time.categoryRows.length,2);
  const credential=time.categoryRows.find(row=>row.tactics[0]==='credential-access');
  assert.ok(Math.abs(credential.hoursByColumn.investigation-.555/2)<1e-10);
  assert.match(credential.evidence[0].category,/CredentialAccess/);
  assert.match(credential.evidence[0].category,/Credential Access/);
  const bands=attackBands([...time.categoryRows,{id:'T1000',tactics:['credential-access'],hoursByColumn:{detection:.7}}],true,attackFlowColumns);
  assert.equal(bands.columns[0].size,2);
  assert.ok(Math.abs(bands.columns[0].get('["credential-access"]')-(.7+.555/2))<1e-10);
  assert.ok(Math.abs(bands.links-(.7+.555))<1e-10);
});

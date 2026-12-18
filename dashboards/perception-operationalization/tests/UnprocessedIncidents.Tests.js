import test from 'node:test';
import assert from 'node:assert/strict';
import {buildWeeklyDemand,unprocessedIncidents,investigationOpportunity,opportunityBySeverity,opportunityBands,validateWeeklyDemand,weeklyDemandDefaults,weeklyDemandKey,weeklyOpportunityBands} from '../unprocessedIncidents.js';
import {applyCapacityDefaults,researchCapacityBaseline} from '../operationalValue.js';
import React from 'react';
import {renderToStaticMarkup} from 'react-dom/server';
import {readFile} from 'node:fs/promises';
import {transformWithEsbuild} from 'vite';

test('only incidents with no saved session links qualify, deduplicated and ordered by severity',()=>{
  const rows=unprocessedIncidents([
    {id:1,severity:'low',sessions:[]},{id:'1',severity:'low',sessions:[]},
    {id:'linked',sessions:[{id:'running',state:'running'}]},
    {id:'failed',sessions:[{id:'failed',state:'failed'}]},
    {id:'conflict',sessions:[]},{id:'conflict',sessions:[{id:'s'}]},
    {id:'high',severity:'high',status:'resolved'},{id:'unknown'},{sessions:[]}
  ]);
  assert.deepEqual(rows.map(row=>String(row.id)),['high','1','unknown']);
  assert.equal(rows[0].status,'resolved');
});

test('incident and alert triage exclude whole incidents from inventory hours without inline sessions',()=>{
  const rows=unprocessedIncidents([
    {id:'1',sessions:[]},{id:2,alerts:[{id:'other'},{id:'A'}]},{id:'2'},
    {id:3},{id:4,alerts:[{id:'a'}]},{id:5,alerts:[{id:'shared'}]},{id:6,alerts:[{id:'shared'}]}
  ],{comparisons:[{incidentId:1},{triageAlertIds:['A','shared'],triageOutcome:'Not set'}],
    savedSessions:[{incidentIds:['3']}]});
  assert.deepEqual(rows.map(row=>row.id),[4,5,6]);
  assert.equal(opportunityBands(rows,{manualMinutes:60,reviewMinutes:30}).totalHours,-1.5);
});

test('severity chart totals reconcile over the full filtered cohort, including missing severities',()=>{
  const rows=[...Array.from({length:30},(_,id)=>({id,severity:'high'})),{id:'low',severity:'low'},{id:'missing'}];
  const baseline={manualMinutes:60,reviewMinutes:30};
  const groups=opportunityBySeverity(rows,baseline);
  assert.deepEqual(groups.map(group=>[group.severity,group.count,group.totalHours]),[
    ['high',30,-15],['low',1,-.5],['Not recorded',1,-.5]
  ]);
  assert.equal(groups.reduce((sum,group)=>sum+group.totalHours,0),investigationOpportunity(rows,baseline).totalHours);
  assert.equal(opportunityBySeverity(rows.filter(row=>row.severity==='low'),baseline)[0].totalHours,-.5);
  assert.equal(opportunityBySeverity(rows,null)[0].totalHours,undefined);
  assert.equal(opportunityBySeverity(rows,{manualMinutes:10,reviewMinutes:20})[0].totalHours,null);
});

test('opportunity Sankey remains while severity bars are removed, suppressing unavailable estimates',async()=>{
  const source=await readFile(new URL('../UnprocessedIncidents.jsx',import.meta.url),'utf8');
  const transformed=await transformWithEsbuild(source,'UnprocessedIncidents.jsx',{jsx:'transform'});
  const imports={react:import.meta.resolve('react'),
    './operationalValue.js':new URL('../operationalValue.js',import.meta.url).href,
    './unprocessedIncidents.js':new URL('../unprocessedIncidents.js',import.meta.url).href};
  const code=transformed.code.replace(/from (['"])([^'"]+)\1/g,(match,quote,specifier)=>imports[specifier]?`from ${JSON.stringify(imports[specifier])}`:match);
  const {default:UnprocessedIncidents,OpportunitySankey,WeeklyDemandChart}=await import(`data:text/javascript;base64,${Buffer.from(code).toString('base64')}`);
  const incidents=[{id:'a',severity:'high'},{id:'b',severity:'high'},{id:'c',severity:'low'}];
  const baseline={manualMinutes:60,reviewMinutes:30};
  const html=renderToStaticMarkup(React.createElement(UnprocessedIncidents,{data:{incidents}}));
  assert.match(html,/<h2 id="unprocessed-heading">Untapped value<\/h2>/);
  assert.match(html,/no linked Perception session/);
  const context=html.match(/<details class="value-panel" aria-labelledby="untapped-context-heading"><summary id="untapped-context-heading">Scope and investigation assumptions<\/summary>([\s\S]*?)<\/details>/)?.[1];
  assert.ok(context,'Untapped value context starts collapsed');
  assert.match(context,/All unique incidents/);
  assert.match(context,/Untapped investigation value/);
  assert.doesNotMatch(context,/opportunity-sankey-heading|Search unprocessed incidents/);
  assert.doesNotMatch(html,/opportunity-chart-heading|Estimated missed savings by incident severity|Inspect missed-savings severity breakdown/);
  assert.match(html,/opportunity-sankey-heading/);
  assert.match(html,/Weekly demand vs actual completed workflows/);
  assert.ok(html.indexOf('id="opportunity-sankey-heading"')<html.indexOf('id="weekly-demand-heading"'),'Sankey precedes weekly demand controls');
  assert.ok(html.indexOf('id="opportunity-sankey-heading"')<html.indexOf('id="untapped-context-heading"'),'Sankey precedes supporting context');
  assert.match(html,/<details class="value-panel" aria-labelledby="weekly-demand-heading"><summary id="weekly-demand-heading">Weekly demand vs actual completed workflows<\/summary>/);
  assert.match(html,/<details class="value-panel" aria-labelledby="untapped-incidents-heading"><summary id="untapped-incidents-heading">Incident filters and details<\/summary>/);
  assert.match(html,/<details><summary>Scope, totals and chart interpretation<\/summary>/);
  assert.match(html,/<details><summary>Weekly demand assumptions and source<\/summary>/);
  assert.match(html,/not a measured industry average/);
  const weekly=renderToStaticMarkup(React.createElement(WeeklyDemandChart,{report:buildWeeklyDemand({},weeklyDemandDefaults,'2026-12-08T00:00:00Z')}));
  assert.match(weekly,/viewBox="0 0 1000 240"/);
  assert.match(weekly,/25 expected \/ week/);
  assert.match(weekly,/5 expected \/ week/);
  assert.match(weekly,/0 observed/);
  assert.match(weekly,/Gap to scenario: 25/);
  assert.doesNotMatch(weekly,/NaN|Infinity|width="-/);
  assert.match(html,/Incident #/);
  const sankey=renderToStaticMarkup(React.createElement(OpportunitySankey,{incidents:[
    {id:'a',severity:'high',classification:'falsePositive',alerts:[{category:'CredentialAccess'}]},
    {id:'b',severity:'low',classification:'unknown'},{id:'c',severity:'low'}
  ],baseline}));
  assert.match(sankey,/falsePositive/);
  assert.match(sankey,/CredentialAccess/);
  assert.match(sankey,/Defender category/);
  assert.match(sankey,/unknown/);
  assert.match(sankey,/Not recorded/);
  assert.match(sankey,/-1.5 h/);
  assert.match(sankey,/absolute magnitude/);
  assert.doesNotMatch(sankey,/NaN|Infinity|height="-/);
  const weeklyForecast=weeklyOpportunityBands(forecastGap(),applyCapacityDefaults(null));
  const combined=renderToStaticMarkup(React.createElement(OpportunitySankey,{incidents,baseline,weekly:weeklyForecast,filterSummary:'severity: high'}));
  assert.match(combined,/aria-label="Unlinked Defender incident inventory"/);
  assert.match(combined,/aria-label="Weekly forecast gap - separate, non-additive opportunity"/);
  assert.match(combined,/-6.48 h/);
  assert.match(combined,/-1.5 h/);
  assert.doesNotMatch(combined,/-7.98 h/);
  assert.match(combined,/Separate subtotals, not an additive total/);
  assert.match(combined,/Lanes are independently scaled for readability/);
  assert.match(combined,/Partial or uncovered Perception evidence/);
  assert.match(combined,/Active incident filters: severity: high/);
  assert.equal((combined.match(/<svg /g)||[]).length,1);
  assert.doesNotMatch(combined,/NaN|Infinity|height="-/);
  const forecastOnly=renderToStaticMarkup(React.createElement(OpportunitySankey,{incidents:[],baseline:null,weekly:weeklyForecast}));
  assert.match(forecastOnly,/<svg /);
  assert.match(forecastOnly,/-6.48 h/);
  assert.doesNotMatch(forecastOnly,/aria-label="Unlinked Defender incident inventory"/);
  for(const props of [{incidents,baseline:null},{incidents:[],baseline},{incidents,baseline:{manualMinutes:10,reviewMinutes:20}}]){
    const empty=renderToStaticMarkup(React.createElement(OpportunitySankey,props));
    assert.doesNotMatch(empty,/<svg/);
    assert.match(empty,/No incidents match|valid investigation baseline/);
  }
});

function forecastGap(){
  return {since:'2026-11-23T19:11:30Z',until:'2026-11-30T19:11:30Z',partial:true,withinSourceWindow:true,
    rows:[{id:'intelligence',label:'Standalone TI assessments',gap:12},{id:'threat-assessment',label:'Whole-threat investigations',gap:2}]};
}

test('weekly opportunity converts only gaps using non-overlapping components and conserves hours through every stage',()=>{
  const bands=weeklyOpportunityBands(forecastGap(),applyCapacityDefaults(null));
  assert.ok(Math.abs(bands.totalHours+6.48)<1e-10);
  assert.deepEqual(bands.groups.map(group=>[group.workflowId,group.count]),
    [['intelligence',12],['reconnaissance',2],['detection',2],['posture',2]]);
  assert.ok(Math.abs(bands.groups[0].hours+2.76)<1e-10);
  assert.ok(Math.abs(bands.groups.slice(1).reduce((sum,group)=>sum+group.hours,0)+3.72)<1e-10);
  for(const column of [...bands.columns,...bands.edges]){
    assert.ok(Math.abs([...column.values()].reduce((sum,hours)=>sum+hours,0)-6.48)<1e-10);
  }
  assert.equal(bands.columns[3].size,1);
  assert.equal(bands.partial,true);
  assert.equal(bands.since,forecastGap().since);
  assert.deepEqual(bands.problems,[]);
  assert.equal(weeklyOpportunityBands(null,applyCapacityDefaults(null)),null);
  assert.equal(weeklyOpportunityBands(forecastGap(),null),null);
});

test('weekly forecast honors component overrides, ignores inactive bundle rates and does not invent savings for zero gaps',()=>{
  const plan=applyCapacityDefaults(null);
  for(const id of ['intelligence','reconnaissance','detection','posture']){
    plan.workflows[id]={...plan.workflows[id],manualMinutes:60,reviewMinutes:30,scenario:'custom'};
  }
  plan.workflows['threat-assessment']={...plan.workflows['threat-assessment'],manualMinutes:1440,reviewMinutes:0};
  plan.workflows.investigation={...plan.workflows.investigation,manualMinutes:1440,reviewMinutes:0};
  assert.equal(weeklyOpportunityBands(forecastGap(),plan).totalHours,-9);
  assert.ok(weeklyOpportunityBands(forecastGap(),plan).groups.every(group=>group.basis==='Customer / illustrative model'));
  const noGap={...forecastGap(),rows:forecastGap().rows.map(row=>({...row,gap:0}))};
  const empty=weeklyOpportunityBands(noGap,plan);
  assert.equal(empty.totalHours,0);
  assert.equal(empty.groups.length,0);
  assert.ok(empty.columns.every(column=>column.size===0));
  plan.workflows.intelligence={...plan.workflows.intelligence,manualMinutes:0,reviewMinutes:0};
  assert.equal(weeklyOpportunityBands(forecastGap(),plan).totalHours,-3);
});

test('missing or negative-effort components visibly disable their forecast cohort instead of overstating positive hours',()=>{
  const plan=applyCapacityDefaults(null);
  plan.workflows.detection={...plan.workflows.detection,manualMinutes:10,reviewMinutes:20};
  const bands=weeklyOpportunityBands(forecastGap(),plan);
  assert.deepEqual(bands.groups.map(group=>group.workflowId),['intelligence']);
  assert.ok(Math.abs(bands.totalHours+2.76)<1e-10);
  assert.match(bands.problems[0],/additional human effort/);
  plan.workflows.intelligence={...plan.workflows.intelligence,manualMinutes:10,reviewMinutes:20};
  const unavailable=weeklyOpportunityBands(forecastGap(),plan);
  assert.equal(unavailable.totalHours,null);
  assert.equal(unavailable.problems.length,2);
  const missing=weeklyOpportunityBands(forecastGap(),{schemaVersion:2,workflows:{intelligence:researchCapacityBaseline('intelligence')}});
  assert.equal(missing.problems.length,1);
  assert.match(missing.problems[0],/missing time assumptions/);
  assert.throws(()=>weeklyOpportunityBands(forecastGap(),{schemaVersion:99}),/Invalid saved/);
});

test('weekly demand validates customer rates and retains tenant identity across refresh windows',()=>{
  assert.deepEqual(validateWeeklyDemand({schemaVersion:1,incomingReports:'250',relevantPercent:'10',followUpPercent:'20'}),weeklyDemandDefaults);
  for(const [key,value] of [['incomingReports',''],['incomingReports',Infinity],['incomingReports',true],
    ['incomingReports',1000001],['relevantPercent',101],['followUpPercent',-1]]){
    assert.throws(()=>validateWeeklyDemand({...weeklyDemandDefaults,[key]:value}));
  }
  assert.throws(()=>validateWeeklyDemand({...weeklyDemandDefaults,schemaVersion:2}));
  assert.equal(weeklyDemandKey({}),null);
  assert.equal(weeklyDemandKey({tenantId:' '}),null);
  assert.notEqual(weeklyDemandKey({tenantId:'a'}),weeklyDemandKey({tenantId:'b'}));
  assert.equal(weeklyDemandKey({tenantId:'a',sessionWindow:{until:'old'}}),weeklyDemandKey({tenantId:'a',sessionWindow:{until:'new'}}));
  const zero=buildWeeklyDemand({}, {...weeklyDemandDefaults,incomingReports:0},'2026-12-08T00:00:00Z');
  assert.deepEqual(zero.rows.map(row=>[row.target,row.gap]),[[0,0],[0,0]]);
  const fractional=buildWeeklyDemand({}, {...weeklyDemandDefaults,incomingReports:2.5},'2026-12-08T00:00:00Z');
  assert.equal(fractional.rows[0].target,.25);
  assert.equal(fractional.rows[1].target,.05);
});

test('weekly actuals count completed workflow sessions once, partition bundles and respect exact UTC boundaries',()=>{
  const run=(sessionId,completedAt,extra={})=>({sessionId,runId:`${sessionId}:${completedAt}`,agentKey:'Global.MainAgent',
    state:'succeeded',workflow:'Extract threat intelligence',completedAt,...extra});
  const rows=[
    run('start','2026-12-01T00:00:00Z'),run('start','2026-12-01T00:00:00Z'),run('start','2026-12-09T00:00:00Z'),
    run('inside','2026-12-08T00:59:59+01:00',{workflow:' ANALYZE-ARTICLE '}),
    run('end','2026-12-08T00:00:00Z'),
    run('before','2026-11-30T23:59:59Z'),run('before','2026-12-02T00:00:00Z'),
    run('undated',null),run('bad-date','2026-02-30T00:00:00Z'),
    run('backwards','2026-12-02T00:00:00Z',{createdAt:'2026-12-03T00:00:00Z'}),
    run('bundle','2026-12-02T00:00:00Z'),run('bundle','2026-12-03T00:00:00Z',{workflow:'Protect against a threat'}),
    run('bundle','2026-12-03T00:00:00Z',{agentKey:'ThreatIntelligenceAgent'}),
    run('no-specialist','2026-12-04T00:00:00Z',{workflow:'Detect emerging threats'}),
    run('running','2026-12-02T00:00:00Z'),run('failed-session','2026-12-02T00:00:00Z'),
    run('failed-run','2026-12-02T00:00:00Z',{state:'failed'}),
    run('specialist-only','2026-12-02T00:00:00Z',{agentKey:'ThreatIntelligenceAgent'}),
    run('unsupported','2026-12-02T00:00:00Z',{workflow:'Unknown workflow'}),
    run('pretender','2026-12-02T00:00:00Z',{agentKey:'NotMainAgent'}),
    run('unknown-session','2026-12-02T00:00:00Z')
  ];
  const data={agentReview:{rows},savedSessions:[...new Set(rows.map(row=>row.sessionId))].filter(id=>id!=='unknown-session')
    .map(id=>({id,status:id==='running'?'running':id==='failed-session'?'failed':'succeeded'}))};
  const report=buildWeeklyDemand(data,weeklyDemandDefaults,'2026-12-08T00:00:00Z');
  assert.equal(report.since,'2026-12-01T00:00:00.000Z');
  assert.deepEqual(report.rows.map(row=>[row.target,row.observed,row.gap,row.undated,row.outsideWindow]),
    [[25,2,23,3,2],[5,2,3,0,0]]);
  assert.deepEqual(report.rows[0].sessions.map(row=>row.sessionId),['start','inside']);
  assert.deepEqual(report.rows[1].sessions.map(row=>row.sessionId),['bundle','no-specialist']);
  const exceeded=buildWeeklyDemand(data,{...weeklyDemandDefaults,incomingReports:1},report.until);
  assert.deepEqual(exceeded.rows.map(row=>row.gap),[0,0]);
});

test('weekly comparison never substitutes Defender freshness for Perception collection coverage',()=>{
  const data={collectionComplete:true,asOf:'2026-12-10T00:00:00Z',
    sessionWindow:{since:'2026-12-01T00:00:00Z',until:'2026-12-08T00:00:00Z'},
    collectionCoverage:{perception:{complete:false},defender:{complete:true,asOf:'2026-12-10T00:00:00Z'}}};
  let report=buildWeeklyDemand(data,weeklyDemandDefaults,'2026-12-08T00:00:00Z');
  assert.equal(report.partial,true);
  assert.equal(report.withinSourceWindow,true);
  report=buildWeeklyDemand(data,weeklyDemandDefaults,'2026-12-10T00:00:00Z');
  assert.equal(report.withinSourceWindow,false);
  report=buildWeeklyDemand({...data,collectionCoverage:{perception:{complete:true}},perceptionCoverage:{partial:true}},weeklyDemandDefaults,'2026-12-08T00:00:00Z');
  assert.equal(report.partial,true);
  assert.equal(buildWeeklyDemand({},weeklyDemandDefaults,report.until).withinSourceWindow,false);
  assert.equal(buildWeeklyDemand({},weeklyDemandDefaults,report.until).partial,true);
  assert.throws(()=>buildWeeklyDemand(data,weeklyDemandDefaults,'not-a-date'),/UTC timestamp/);
  assert.throws(()=>buildWeeklyDemand(data,weeklyDemandDefaults,'2026-02-30T00:00:00Z'),/UTC timestamp/);
});

test('classification Sankey conserves incident counts and negative opportunity through every stage',()=>{
  const incidents=[
    {id:'a',severity:'high',classification:'falsePositive'},
    {id:'b',severity:'high',classification:'unknown'},
    {id:'c',severity:'low',classification:'falsePositive'},
    {id:'d',severity:'low'},{id:'e',classification:'truePositive'}
  ];
  const baseline={manualMinutes:60,reviewMinutes:30};
  const bands=opportunityBands(incidents,baseline);
  assert.equal(bands.count,5);
  assert.equal(bands.totalHours,-2.5);
  assert.equal(bands.groups.reduce((sum,group)=>sum+group.count,0),5);
  assert.equal(bands.groups.reduce((sum,group)=>sum+group.hours,0),-2.5);
  for(const column of bands.columns)assert.equal([...column.values()].reduce((a,b)=>a+b,0),2.5);
  for(const edges of bands.edges)assert.equal([...edges.values()].reduce((a,b)=>a+b,0),2.5);
  assert.equal(bands.columns.length,4);
  assert.equal(bands.edges.length,3);
  assert.equal(bands.columns[1].get('Not recorded'),2.5);
  assert.equal(bands.columns[2].get('falsePositive'),1);
  assert.equal(bands.columns[2].get('unknown'),.5);
  assert.equal(bands.columns[2].get('Not recorded'),.5);
  assert.equal(opportunityBands(incidents.filter(incident=>incident.severity==='high'),baseline).totalHours,-1);
  assert.equal(opportunityBands([],baseline).totalHours,0);
  assert.equal(opportunityBands(incidents,null),null);
  assert.equal(opportunityBands(incidents,{manualMinutes:10,reviewMinutes:20}),null);
});

test('distinct saved alert categories split one incident allocation without multiplying savings',()=>{
  const baseline=researchCapacityBaseline('investigation');
  const incidents=[
    {id:'a',severity:'high',classification:'unknown',alerts:[
      {category:'CredentialAccess'},{category:'CredentialAccess'},{category:'Execution'},{}
    ]},
    {id:'b',severity:'low',classification:'falsePositive',alerts:[{}]},
    {id:'c',severity:'unknown',classification:'unknown',alerts:[
      {category:'unknown'},{category:'FutureCategory'},{category:'Execution'}
    ]}
  ];
  const bands=opportunityBands(incidents,baseline);
  const magnitude=-investigationOpportunity(incidents,baseline).totalHours;
  for(const column of [...bands.columns,...bands.edges]){
    assert.ok(Math.abs([...column.values()].reduce((a,b)=>a+b,0)-magnitude)<1e-10);
  }
  assert.ok(Math.abs(bands.groups.reduce((sum,group)=>sum+group.count,0)-3)<1e-10);
  assert.ok(Math.abs(bands.columns[1].get('CredentialAccess')-.2775)<1e-10);
  assert.ok(Math.abs(bands.columns[1].get('Not recorded')-.555)<1e-10);
  assert.equal(bands.groups.find(group=>group.category==='CredentialAccess').count,.5);
  assert.equal(bands.groups.find(group=>group.category==='FutureCategory').count,1/3);
  assert.equal(bands.columns[2].get('unknown'),-2*bands.perIncidentHours);
});

test('negative opportunity uses one investigation saving per incident, not alerts or elapsed time',()=>{
  const rows=[{id:'1',alerts:[{},{},{}]},{id:'2'}];
  const baseline=researchCapacityBaseline('investigation');
  const estimate=investigationOpportunity(rows,baseline);
  assert.equal(estimate.count,2);
  assert.ok(Math.abs(estimate.perIncidentHours+.555)<1e-10);
  assert.ok(Math.abs(estimate.totalHours+1.11)<1e-10);
  assert.equal(investigationOpportunity(rows,{manualMinutes:60,reviewMinutes:30}).totalHours,-1);
  assert.equal(investigationOpportunity([],baseline).totalHours,0);
  assert.equal(investigationOpportunity(rows,null),null);
  assert.equal(investigationOpportunity(rows,{manualMinutes:10,reviewMinutes:20}).totalHours,null);
  assert.equal(investigationOpportunity(rows,{manualMinutes:10,reviewMinutes:10}).perIncidentHours,null);
});

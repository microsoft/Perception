import test from 'node:test';
import assert from 'node:assert/strict';
import {applyCapacityDefaults,buildCapacityHistory,buildOperationalValue,capacityBaselineKey,capacityWorkflows,estimateWorkflowCapacity,researchCapacityBaseline,validateCapacityBaseline,validateCapacityPlan,workflowCapacityScenario} from '../operationalValue.js';
import React from 'react';
import {renderToStaticMarkup} from 'react-dom/server';
import {readFile} from 'node:fs/promises';
import {transformWithEsbuild} from 'vite';

const workspace=extra=>({incidents:[],comparisons:[],runs:[],savedSessions:[],...extra});
const claim={kind:'remediation',status:'recommended',title:'Restrict public access',detail:'A recommendation, not an implemented change.',
  priority:'High',excerpt:'Restrict public access.',sourceLine:4};
const source={sessionId:'s',outputId:'posture.md',hash:'source-hash',items:[claim]};
const run=(id,durationMs,state='succeeded')=>({sessionId:'s',runId:id,id,agent:'Agent',state,durationMs});

test('shared incident links and duplicate records do not multiply outputs or imply verified changes',()=>{
  const data=workspace({collectionComplete:true,savedSessions:[{id:'s',status:'succeeded'},{id:'failed',status:'failed'},{id:'catalog-only'}],
    incidents:[{id:1,sessions:[{id:'s'}]},{id:2,sessions:[{id:'s'}]}],
    outcomeAnalysis:{availableReports:2,sessionCoverage:[{sessionId:'s',reportCount:2},{sessionId:'failed',state:'failed',reportCount:0}],
      reports:[source,{...source},{sessionId:'failed',outputId:'invalid.md',items:[claim]},
        {sessionId:'s',outputId:'detection.md',truncated:true,items:[{...claim,kind:'detection',status:'withheld'},{...claim,status:'reported-implemented'}]}]}});
  const report=buildOperationalValue(data);
  assert.equal(report.scope.inventorySessions,3);
  assert.equal(report.scope.evidenceSessions,2);
  assert.equal(report.scope.classifiedReports,2);
  assert.equal(report.scope.truncatedReports,1);
  assert.equal(report.scope.partial,true);
  assert.equal(report.outcomes.recorded,2);
  assert.equal(report.outcomes.withheld,1);
  assert.equal(report.outcomes.implementationClaims,1);
  assert.equal(report.byIntake.reduce((sum,row)=>sum+row.outputs,0),2);
  assert.equal(report.outputs.length,3);
  assert.equal(report.outputs[0].sourceLine,4);
  assert.equal(report.outputs[0].hash,'source-hash');
  assert.equal(report.outputs[0].sessionId,'s');
});

test('successful elapsed durations exclude failures and missing/invalid values without becoming time savings',()=>{
  const report=buildOperationalValue(workspace({agentReview:{rows:[
    run('zero',0),run('one',1000),run('two',2000),run('three',3000),run('three',3000),
    run('failed',999999,'failed'),run('missing',null),run('string','1000'),run('negative',-1),run('infinite',Infinity)
  ]}}));
  assert.equal(report.duration.medianMs,1500);
  assert.equal(report.duration.timedRuns,4);
  assert.equal(report.duration.successfulRuns,8);
  assert.equal(report.outcomes.recorded,null);
  assert.equal(report.outcomes.implementationClaims,null);
  assert.equal(report.byIntake[0].medianMs,1500);
  assert.equal(report.duration.capacityReleased,undefined);
});

test('unknown or incomplete Defender labels are not disagreements and no comparable pairs means unknown agreement',()=>{
  const pair=(incidentId,defenderClassification,perceptionClassification,extra={})=>({
    incidentId,sessionId:'s',defenderClassification,perceptionClassification,defenderEvidenceComplete:true,perceptionEvidenceComplete:true,...extra
  });
  const data=workspace({comparisons:[
    pair(1,'unknown','falsePositive'),pair(2,'Unknown','unknown'),pair(3,'falsePositive','truePositive',{defenderEvidenceComplete:false}),
    pair(4,'falsePositive','truePositive',{perceptionEvidenceComplete:undefined}),pair(5,'Not stated','falsePositive')
  ]});
  let report=buildOperationalValue(data);
  assert.equal(report.baseline.comparable,0);
  assert.equal(report.baseline.different,0);
  assert.equal(report.baseline.agreementPercent,null);
  data.comparisons.push(pair(6,'FALSE_POSITIVE','falsePositive'),pair(6,'FALSE_POSITIVE','falsePositive'),pair(7,'truePositive','falsePositive'));
  report=buildOperationalValue(data);
  assert.equal(report.baseline.rows.length,7);
  assert.equal(report.baseline.comparable,2);
  assert.equal(report.baseline.matching,1);
  assert.equal(report.baseline.different,1);
  assert.equal(report.baseline.agreementPercent,50);
});

test('alignment counts sessions once and workspace token usage is not combined into agent consumption',()=>{
  const data=workspace({agentReview:{eligibleSessions:3,usage:{totalTokens:200,requests:1},rows:[
    {...run('a',1000),alignment:{status:'potential-deviation'}},
    {...run('b',2000),alignment:{status:'potential-deviation'}},
    {...run('c',3000),sessionId:'other',alignment:{status:'no-deviation-observed'}},
    {...run('d',4000),sessionId:'unreviewed',alignment:{status:'insufficient-evidence'}}
  ]},outcomeAnalysis:{usage:{totalTokens:0,requests:0},reports:[]},behaviorAnalysis:{historical:true,usage:{totalTokens:500,requests:2}}});
  const report=buildOperationalValue(data);
  assert.deepEqual(report.alignment,{reviewed:2,eligible:3,potentialDeviations:1});
  assert.deepEqual(report.analysisUsage.map(row=>row.tokens),[0,200,500]);
  assert.match(report.analysisUsage[2].label,/Historical/);
  assert.equal(report.agentSpend,undefined);
  assert.equal(report.scope.partial,true);
});

test('unpublished and stale results remain unknown; a classified report with no items records zero listed claims',()=>{
  let report=buildOperationalValue(workspace({outcomeAnalysis:{availableReports:1,staleReports:1,reports:[]},
    outcomeMapRuns:[{id:'old',sessionId:'s',agentKey:'DetectionAuthoringAgent',keyAspects:['Authored detection rules'],analysisHistorical:true}]}));
  assert.equal(report.outcomes.recorded,null);
  assert.equal(report.scope.staleReports,1);
  assert.equal(report.scope.evidenceSessions,0);
  report=buildOperationalValue(workspace({outcomeAnalysis:{reports:[{...source,items:[]}]}}));
  assert.equal(report.outcomes.recorded,0);
  assert.equal(report.outcomes.implementationClaims,0);
});

test('capacity cohort counts successful TriageAgent sessions once and requires completed session evidence',()=>{
  const data=workspace({savedSessions:[{id:'s',status:'succeeded'},{id:'running',status:'running'},{id:'failed',status:'failed'}],
    outcomeAnalysis:{sessionCoverage:[{sessionId:'covered',state:'succeeded'}]},agentReview:{rows:[
      {...run('triage',1000),agentKey:'Global.Microsoft.Defender.TriageAgent'},
      {...run('triage-retry',1000),agentKey:'Global.Microsoft.Defender.TriageAgent'},
      {...run('main',1000),agentKey:'Global.Microsoft.Defender.MainAgent',workflow:'Triage alert'},
      {...run('running',1000),sessionId:'running',agentKey:'TriageAgent'},
      {...run('failed',1000),sessionId:'failed',agentKey:'TriageAgent'},
      {...run('unknown',1000),sessionId:'unknown',agentKey:'TriageAgent'},
      {...run('covered',1000),sessionId:'covered',agentKey:'TriageAgent'},
      {...run('failed-run',1000,'failed'),sessionId:'covered',agentKey:'TriageAgent'},
      {...run('pretender',1000),agentKey:'NotTriageAgent'}
    ]}});
  const workflows=buildOperationalValue(data).capacityWorkflows;
  assert.deepEqual(workflows.find(row=>row.id==='triage').sessions.map(row=>row.sessionId).sort(),['covered','s']);
});

test('customer baseline distinguishes missing inputs from explicit zero and preserves negative estimates',()=>{
  const baseline={manualMinutes:'30',reviewMinutes:'6',source:'Customer measured sample',date:'2026-12-02'};
  const cohort=[{id:'triage',sessions:Array.from({length:5},(_,index)=>({sessionId:String(index)}))}];
  assert.equal(estimateWorkflowCapacity(cohort,baseline).hours,2);
  assert.equal(estimateWorkflowCapacity(cohort,{...baseline,reviewMinutes:'36'}).hours,-0.5);
  assert.equal(estimateWorkflowCapacity(cohort,{...baseline,reviewMinutes:'0'}).hours,2.5);
  assert.equal(estimateWorkflowCapacity([{id:'triage',sessions:[]}],baseline).hours,0);
  assert.equal(estimateWorkflowCapacity(cohort,null),null);
  for(const manualMinutes of ['',null,-1,Infinity,'NaN','text',1441,{},true])assert.throws(()=>validateCapacityBaseline({...baseline,manualMinutes}),/Manual workflow minutes/);
  assert.throws(()=>validateCapacityBaseline({...baseline,reviewMinutes:''}),/Remaining human effort/);
  assert.throws(()=>validateCapacityBaseline({...baseline,source:' '}),/baseline source/);
  assert.throws(()=>validateCapacityBaseline({...baseline,date:'2026-02-30'}),/valid baseline date/);
  const scope={tenantId:'tenant-a',sessionWindow:{since:'start',until:'end'}};
  assert.notEqual(capacityBaselineKey(scope),capacityBaselineKey({...scope,tenantId:'tenant-b'}));
  assert.notEqual(capacityBaselineKey(scope),capacityBaselineKey({...scope,sessionWindow:{since:'other',until:'end'}}));
  assert.equal(capacityBaselineKey({tenantId:'tenant-a'}),null);
});

test('completed specialists receive packages even inside bundles or mixed-role sessions',()=>{
  const rows=[
    {...run('threat-intel',1000),sessionId:'bundle',agentKey:'ThreatIntelligenceAgent',workflow:'Protect against a threat'},
    {...run('threat-detection',1000),sessionId:'bundle',agentKey:'DetectionAuthoringAgent',workflow:'Protect against a threat'},
    {...run('threat-posture',1000),sessionId:'bundle',agentKey:'PosturePrioritizationAgent',workflow:'Protect against a threat'},
    {...run('investigation',1000),sessionId:'investigate',agentKey:'InvestigationAgent',workflow:'Investigate attack'},
    {...run('intel',1000),sessionId:'intel',agentKey:'ThreatIntelligenceAgent',workflow:'Extract threat intelligence'},
    {...run('detection',1000),sessionId:'detect',agentKey:'DetectionAuthoringAgent'},
    {...run('ambiguous-intel',1000),sessionId:'ambiguous',agentKey:'ThreatIntelligenceAgent'},
    {...run('ambiguous-detection',1000),sessionId:'ambiguous',agentKey:'DetectionAuthoringAgent'},
    {...run('main-only',1000),sessionId:'main-only',agentKey:'MainAgent',workflow:'Protect against a threat'}
  ];
  const report=buildOperationalValue(workspace({savedSessions:['bundle','investigate','intel','detect','ambiguous','main-only'].map(id=>({id,status:'succeeded'})),agentReview:{rows}}));
  const cohort=id=>report.capacityWorkflows.find(row=>row.id===id).sessions;
  assert.equal(cohort('threat-assessment').length,1);
  assert.equal(cohort('intelligence').length,3);
  assert.equal(cohort('detection').length,3);
  assert.equal(cohort('posture').length,1);
  assert.equal(cohort('investigation').length,1);
  assert.equal(report.unclassifiedCompletedSessions,1);
  const packages=report.capacityWorkflows.filter(row=>!row.summaryOnly).flatMap(row=>row.sessions.map(session=>`${row.id}:${session.sessionId}`));
  assert.equal(packages.length,new Set(packages).size);
  const estimate=estimateWorkflowCapacity(report.capacityWorkflows,applyCapacityDefaults(null));
  assert.equal(estimate.sessions,5);
  assert.equal(estimate.workPackages,8);
  assert.ok(Math.abs(estimate.rows.find(row=>row.id==='threat-assessment').hours-(13.8+42+30)/60)<1e-10);
});

test('workflow scenarios remain explicit hypothetical assumptions and legacy triage plans retain their values',()=>{
  const baseline={manualMinutes:30,reviewMinutes:6,source:'Measured triage sample',date:'2026-12-02'};
  const migrated=validateCapacityPlan(baseline);
  assert.equal(migrated.schemaVersion,2);
  assert.equal(migrated.workflows.triage.source,baseline.source);
  const scenario=workflowCapacityScenario('investigation','base','2026-12-02');
  assert.equal(scenario.manualMinutes,60);
  assert.equal(scenario.reviewMinutes,15);
  assert.match(scenario.source,/Illustrative base.*not a measured or externally sourced/);
  const plan={...migrated,workflows:{...migrated.workflows,investigation:scenario,posture:{...baseline,reviewMinutes:90}}};
  const cohort=[{id:'triage',sessions:[{sessionId:'t'}]},{id:'investigation',sessions:[{sessionId:'i1'},{sessionId:'i2'}]},
    {id:'posture',sessions:[{sessionId:'p'}]},{id:'intelligence',sessions:[{sessionId:'n1'},{sessionId:'n2'}]}];
  const estimate=estimateWorkflowCapacity(cohort,plan);
  assert.equal(estimate.hours,0.4+1.5-1);
  assert.equal(estimate.sessions,4);
  assert.equal(estimate.unconfiguredSessions,2);
  assert.equal(estimateWorkflowCapacity(cohort,{schemaVersion:2,workflows:{}}),null);
  assert.throws(()=>validateCapacityPlan({schemaVersion:3,workflows:{}}),/Invalid saved/);
  assert.throws(()=>validateCapacityPlan({schemaVersion:2,workflows:{unsupported:baseline}}),/Unsupported saved/);
  assert.throws(()=>workflowCapacityScenario('investigation','invented','2026-12-02'),/supported workflow/);
});

test('specialist activity exposes bundled, repeated and excluded runs without adding capacity twice',()=>{
  const detection=(id,sessionId,state='succeeded',workflow)=>({...run(id,1000,state),sessionId,agentKey:'DetectionAuthoringAgent',workflow});
  const bundle=detection('bundle-one','bundle','succeeded','Protect against a threat');
  const data=workspace({savedSessions:[{id:'bundle',status:'succeeded'},{id:'standalone',status:'succeeded'},{id:'ambiguous',status:'succeeded'},{id:'failed-session',status:'failed'}],
    agentReview:{rows:[bundle,bundle,detection('bundle-two','bundle','succeeded','Protect against a threat'),
      detection('standalone','standalone'),detection('failed-run','bundle','failed','Protect against a threat'),
      detection('ambiguous','ambiguous'),{...run('ambiguous-intel',1000),sessionId:'ambiguous',agentKey:'ThreatIntelligenceAgent'},
      detection('failed-session','failed-session'),detection('unknown-session','unknown-session')]}});
  const report=buildOperationalValue(data),detectionRow=report.capacityWorkflows.find(row=>row.id==='detection');
  assert.equal(detectionRow.sessions.length,3);
  assert.equal(detectionRow.activity.runs.length,7);
  assert.equal(detectionRow.activity.successfulRuns,6);
  assert.equal(detectionRow.activity.successfulSessions,5);
  assert.deepEqual(detectionRow.activity.allocations.map(a=>[a.workflowId,a.sessions]),[['detection',3],[undefined,2]]);
  assert.equal(detectionRow.activity.bundledSessions,1);
  const detail=id=>detectionRow.activity.runs.find(row=>row.runId===id);
  assert.equal(detail('bundle-two').capacityWorkflowId,'detection');
  assert.equal(detail('bundle-two').inThreatAssessment,true);
  assert.match(detail('failed-run').exclusion,/specialist run has not succeeded/);
  assert.equal(detail('ambiguous').capacityWorkflowId,'detection');
  assert.equal(detail('ambiguous').exclusion,null);
  assert.match(detail('failed-session').exclusion,/session is not recorded as succeeded/);
  assert.match(detail('unknown-session').exclusion,/session is not recorded as succeeded/);
  const estimate=estimateWorkflowCapacity(report.capacityWorkflows,applyCapacityDefaults(null));
  assert.equal(estimate.sessions,3);
  assert.equal(estimate.workPackages,4);
  assert.ok(Math.abs(estimate.hours-(3*(120-78)+60-46.2)/60)<1e-10);
  assert.equal(report.outcomes.recorded,null);
});

async function jsxModule(name,replacements={}){
  const source=await readFile(new URL(`../${name}`,import.meta.url),'utf8');
  const transformed=await transformWithEsbuild(source,name,{jsx:'transform'});
  const imports={react:import.meta.resolve('react'),...replacements};
  const code=transformed.code.replace(/from (['"])([^'"]+)\1/g,(match,quote,specifier)=>imports[specifier]?`from ${JSON.stringify(imports[specifier])}`:match);
  return `data:text/javascript;base64,${Buffer.from(code).toString('base64')}`;
}

test('capacity accumulation uses earliest dated specialist completion, UTC days and no bundle or retry duplication',()=>{
  const completed=(id,sessionId,agentKey,completedAt,extra={})=>({...run(id,1000),sessionId,agentKey,completedAt,...extra});
  const data=workspace({savedSessions:['bundle','intel','undated'].map(id=>({id,status:'succeeded'})),agentReview:{rows:[
    completed('d','bundle','DetectionAuthoringAgent','2026-11-25T23:30:00-02:00',{workflow:'Protect against a threat'}),
    completed('retry','bundle','DetectionAuthoringAgent','2026-11-29T10:00:00Z',{workflow:'Protect against a threat'}),
    completed('p','bundle','PosturePrioritizationAgent','2026-11-26T14:00:00Z',{workflow:'Protect against a threat'}),
    completed('i','intel','ThreatIntelligenceAgent','2026-11-28T12:00:00Z'),
    completed('t','undated','TriageAgent',null,{createdAt:'2026-11-25T01:00:00Z'}),
    completed('failed','intel','ThreatIntelligenceAgent','2026-11-24T12:00:00Z',{state:'failed'})
  ]}});
  const estimate=estimateWorkflowCapacity(buildOperationalValue(data).capacityWorkflows,applyCapacityDefaults(null));
  const history=buildCapacityHistory(estimate);
  assert.deepEqual(history.points.map(point=>[point.date,point.packages]),[['2026-11-26',2],['2026-11-28',1]]);
  assert.ok(Math.abs(history.points[0].cumulativeHours-1.2)<1e-10);
  assert.ok(Math.abs(history.datedHours-1.43)<1e-10);
  assert.equal(history.datedPackages,3);
  assert.equal(history.undatedPackages,1);
  assert.ok(Math.abs(history.datedHours+history.undatedHours-estimate.hours)<1e-10);
  assert.deepEqual(history.workflows.map(row=>[row.id,row.datedPackages,row.undatedPackages]),[
    ['triage',0,1],['intelligence',1,0],['detection',1,0],['posture',1,0]
  ]);
  assert.deepEqual(history.workflows.find(row=>row.id==='triage').points,[]);
  assert.equal(history.workflows.find(row=>row.id==='detection').points[0].date,'2026-11-26');
  assert.ok(Math.abs(history.workflows.reduce((sum,row)=>sum+row.datedHours,0)-history.datedHours)<1e-10);
  const changed={...applyCapacityDefaults(null)};
  changed.workflows.detection={...changed.workflows.detection,manualMinutes:180};
  const updated=buildCapacityHistory(estimateWorkflowCapacity(buildOperationalValue(data).capacityWorkflows,changed));
  assert.equal(updated.workflows.find(row=>row.id==='detection').datedHours,1.7);
  for(const row of history.workflows.filter(row=>row.id!=='detection')){
    assert.deepEqual(updated.workflows.find(workflow=>workflow.id===row.id),row);
  }
  assert.equal(buildCapacityHistory(null),null);
});

test('invalid completion dates remain undated and negative capacity reduces the cumulative curve',()=>{
  const data=workspace({savedSessions:[{id:'s',status:'succeeded'}],agentReview:{rows:[
    {...run('d',1000),agentKey:'DetectionAuthoringAgent',createdAt:'2026-11-27T00:00:00Z',completedAt:'2026-11-26T00:00:00Z'},
    {...run('p',1000),agentKey:'PosturePrioritizationAgent',completedAt:'2026-11-27T01:00:00Z'}
  ]}});
  const defaults=applyCapacityDefaults(null);
  const plan={...defaults,workflows:{...defaults.workflows,posture:{...defaults.workflows.posture,manualMinutes:10,reviewMinutes:20}}};
  const cohort=buildOperationalValue(data).capacityWorkflows;
  const history=buildCapacityHistory(estimateWorkflowCapacity(cohort,plan));
  assert.equal(history.undatedPackages,1);
  assert.equal(history.points[0].cumulativeHours,-10/60);
  assert.equal(history.workflows.find(row=>row.id==='posture').points[0].cumulativeHours,-10/60);
  assert.equal(history.workflows.find(row=>row.id==='detection').datedPackages,0);
  for(const completedAt of ['2026-02-30T01:00:00Z','2026-11-27T01:00:00','not-a-date']){
    const invalid=buildCapacityHistory(estimateWorkflowCapacity([{id:'detection',sessions:[{sessionId:'s',completedAt}]}],plan));
    assert.equal(invalid.points.length,0);
    assert.equal(invalid.undatedPackages,1);
  }
});

test('capacity chart renders dated values and reconciles missing dates without a misleading response-time claim',async()=>{
  const module=await jsxModule('CapacityHistory.jsx',{'./operationalValue.js':new URL('../operationalValue.js',import.meta.url).href});
  const {default:CapacityHistory}=await import(module);
  const estimate=estimateWorkflowCapacity([
    {id:'detection',sessions:[{sessionId:'dated',completedAt:'2026-11-26T00:00:00Z'},{sessionId:'undated'}]},
    {id:'posture',sessions:[{sessionId:'posture',completedAt:'2026-11-28T00:00:00Z'}]},
    {id:'triage',sessions:[{sessionId:'undated-triage'}]}
  ],applyCapacityDefaults(null));
  const html=renderToStaticMarkup(React.createElement(CapacityHistory,{estimate}));
  assert.match(html,/Accumulated estimated analyst time saved by workflow and completion date/);
  assert.match(html,/modeled manual effort minus remaining human effort/);
  assert.match(html,/does not measure elapsed response acceleration/);
  assert.match(html,/2026-11-26/);
  assert.match(html,/Undated:.*0.84 h/);
  assert.match(html,/Overall estimate:.*2.04 h/);
  assert.match(html,/Detection engineering package: <strong>0.7 h dated/);
  assert.match(html,/Posture remediation prioritization: <strong>0.5 h dated/);
  assert.match(html,/no dated packages to plot/);
  assert.equal((html.match(/data-workflow=/g)||[]).length,2);
  assert.doesNotMatch(html,/data-workflow="triage"|data-workflow="threat-assessment"/);
  assert.match(html,/Cumulative workflow hours/);
  assert.match(html,/editing a baseline recalculates the entire curve/);
  assert.doesNotMatch(html,/NaN|Infinity|readiness-flow|hours faster/);
  const empty=renderToStaticMarkup(React.createElement(CapacityHistory,{estimate:null}));
  assert.doesNotMatch(empty,/<svg/);
  assert.match(empty,/assumptions are unavailable/);
});

test('default capacity model populates every workflow with explicit provenance and a reproducible estimate',()=>{
  const defaults=applyCapacityDefaults(null);
  assert.deepEqual(Object.keys(defaults.workflows),capacityWorkflows.map(row=>row.id));
  for(const baseline of Object.values(defaults.workflows)){
    assert.equal(baseline.scenario,'research-default');
    assert.match(baseline.source,/not measured customer effort/);
    assert.match(baseline.source,/planning assumption|extrapolated/);
    assert.ok(baseline.reviewMinutes>0&&baseline.reviewMinutes<baseline.manualMinutes);
  }
  const counts={triage:1,investigation:2,'threat-assessment':3,intelligence:16,reconnaissance:4,detection:3,posture:3};
  const cohort=capacityWorkflows.map(row=>({...row,sessions:Array.from({length:counts[row.id]},(_,index)=>({
    sessionId:['threat-assessment','intelligence','reconnaissance','detection','posture'].includes(row.id)&&index<3?`bundle-${index}`:`${row.id}-${index}`
  }))}));
  const estimate=estimateWorkflowCapacity(cohort,defaults);
  assert.equal(estimate.sessions,20);
  assert.equal(estimate.workPackages,29);
  assert.equal(estimate.unconfiguredSessions,0);
  assert.ok(Math.abs(estimate.hours-11.166666666666667)<1e-10);
  assert.ok(Math.abs(estimate.rows.find(row=>row.id==='threat-assessment').hours-6.27)<1e-10);
  const changedBundle={...defaults,workflows:{...defaults.workflows,'threat-assessment':{...defaults.workflows['threat-assessment'],manualMinutes:1440,reviewMinutes:0}}};
  assert.equal(estimateWorkflowCapacity(cohort,changedBundle).hours,estimate.hours);
  assert.equal(validateCapacityPlan(changedBundle).workflows['threat-assessment'].manualMinutes,1440);
  assert.throws(()=>researchCapacityBaseline('toString'),/Unsupported research-default/);
  assert.throws(()=>applyCapacityDefaults({schemaVersion:3,workflows:{}}),/Invalid saved/);
});

test('research defaults fill gaps without overwriting legacy or saved zero overrides and resets are reproducible',()=>{
  const legacy={manualMinutes:0,reviewMinutes:0,source:'Customer measured zero effort',date:'2026-12-01'};
  const original=JSON.stringify(legacy),migrated=applyCapacityDefaults(legacy);
  assert.equal(JSON.stringify(legacy),original);
  assert.deepEqual(migrated.workflows.triage,validateCapacityBaseline(legacy));
  assert.equal(migrated.workflows.investigation.scenario,'research-default');
  const saved={schemaVersion:2,workflows:{triage:validateCapacityBaseline(legacy),intelligence:{...legacy,manualMinutes:5,reviewMinutes:10}}};
  const reloaded=applyCapacityDefaults(JSON.parse(JSON.stringify(saved)));
  assert.deepEqual(reloaded.workflows.triage,saved.workflows.triage);
  assert.equal(reloaded.workflows.intelligence.reviewMinutes,10);
  assert.equal(estimateWorkflowCapacity([{id:'intelligence',sessions:[{sessionId:'s'}]}],reloaded).hours,-5/60);
  delete saved.workflows.intelligence;
  assert.deepEqual(applyCapacityDefaults(saved).workflows.intelligence,researchCapacityBaseline('intelligence'));
  assert.deepEqual(applyCapacityDefaults({schemaVersion:2,workflows:{}}),applyCapacityDefaults(null));
  assert.throws(()=>applyCapacityDefaults({...saved,workflows:{triage:{...legacy,manualMinutes:''}}}),/Manual workflow minutes/);
});

test('component sums deduplicate packages, retain negative effort and expose missing baselines',()=>{
  const session={sessionId:'bundle'},cohort=[
    {id:'threat-assessment',summaryOnly:true,sessions:[session]},
    {id:'detection',sessions:[session,session]},
    {id:'posture',sessions:[session]}
  ];
  const baseline={manualMinutes:10,reviewMinutes:20,source:'Customer measured additional effort',date:'2026-12-02'};
  const partial=estimateWorkflowCapacity(cohort,{schemaVersion:2,workflows:{detection:baseline}});
  assert.equal(partial.sessions,1);
  assert.equal(partial.workPackages,1);
  assert.equal(partial.hours,-10/60);
  assert.equal(partial.unconfiguredSessions,1);
  assert.equal(partial.unconfiguredWorkPackages,1);
  const summary=partial.rows.find(row=>row.id==='threat-assessment');
  assert.equal(summary.hours,partial.hours);
  assert.equal(summary.includedInTotal,false);
  assert.equal(summary.unconfiguredWorkPackages,1);
  assert.equal(estimateWorkflowCapacity(cohort,{schemaVersion:2,workflows:{'threat-assessment':baseline}}),null);
  assert.throws(()=>estimateWorkflowCapacity([{id:'detection',sessions:[{}]}],applyCapacityDefaults(null)),/non-empty session identity/);
});

test('Operational Value retains capacity and comparisons without removed report sections or dead claim controls',async()=>{
  const behavior=await jsxModule('BehaviorAnalysis.jsx');
  const capacity=await jsxModule('CapacityBaseline.jsx',{'./operationalValue.js':new URL('../operationalValue.js',import.meta.url).href});
  const history=await jsxModule('CapacityHistory.jsx',{'./operationalValue.js':new URL('../operationalValue.js',import.meta.url).href});
  const component=await jsxModule('OperationalValue.jsx',{
    './operationalValue.js':new URL('../operationalValue.js',import.meta.url).href,
    './BehaviorAnalysis.jsx':behavior,
    './CapacityBaseline.jsx':capacity,'./CapacityHistory.jsx':history
  });
  const {default:OperationalValue}=await import(component);
  const html=renderToStaticMarkup(React.createElement(OperationalValue,{data:workspace({
    outcomeAnalysis:{availableReports:2,generatedAt:'2026-12-01',reports:[{...source,truncated:true,items:[{...claim,status:'reported-implemented'}]}]},
    savedSessions:[{id:'s',status:'succeeded'}],
    agentReview:{rows:[{...run('detection-bundle',1000),agentKey:'DetectionAuthoringAgent',workflow:'Protect against a threat'}]}
  })}));
  for(const label of ['Observed','Estimated','Verified','Unknown','Baseline comparison','Adoption and trust'])assert.ok(html.includes(label),label);
  assert.doesNotMatch(html,/value-verification|Outcome verification|Verified risk reduction|Reported change:|Inspect source-backed report claims|Claim status|Inspect session report claims/);
  assert.doesNotMatch(html,/value-efficiency|Efficiency, consumption and capacity|Economic and capacity measures|Workspace AI usage/);
  assert.match(html,/Estimated analyst time saved/);
  const overview=html.slice(0,html.indexOf('<details class="value-panel" aria-labelledby="capacity-baseline">'));
  assert.match(overview,/<h3>Response readiness<\/h3><strong>Unknown<\/strong>/);
  assert.match(overview,/requires agreed readiness criteria.*Comparable elapsed-time measurements are not yet available/);
  assert.doesNotMatch(overview,/Verified risk reduction|Time to action|Shorter time to action/);
  const readiness=html.match(/<section class="value-panel" aria-labelledby="value-readiness">([\s\S]*?)<\/section>/)?.[1];
  assert.ok(readiness);
  for(const stage of ['Time to decision-ready evidence','Decision delay','Execution time']){
    assert.ok(readiness.includes(`<th>${stage}</th><td><span class="value-evidence value-evidence-unknown">Unknown</span></td>`),stage);
  }
  assert.match(readiness,/generating a report alone does not establish it/);
  assert.match(readiness,/similar workflows, threat type and severity, and tag\/policy groups/);
  assert.match(readiness,/not just their current values/);
  assert.match(readiness,/no such comparison is calculated here yet/);
  assert.match(html,/Accumulated estimated analyst time saved/);
  assert.doesNotMatch(html,/readiness-flow|Response readiness pathway/);
  assert.match(html,/Workflow capacity scenarios/);
  assert.match(html,/<details class="value-panel" aria-labelledby="capacity-baseline"><summary id="capacity-baseline">Workflow capacity scenarios<\/summary>/);
  assert.match(html,/Research-informed default model - estimated, not measured savings/);
  assert.match(html,/several research task mappings are proxies/);
  assert.match(html,/Research-default derivation for specialist workflows/);
  const research=html.match(/<details aria-labelledby="capacity-research-heading"><summary id="capacity-research-heading">Estimate basis: foundational research and limits<\/summary>([\s\S]*?)<\/details>/)?.[1];
  assert.ok(research,'Foundational research is available in its own collapsed disclosure');
  const [calculationSources,contextSources]=research.split('<h4>Additional research - context only</h4>');
  assert.match(calculationSources,/Sources used in default calculations/);
  assert.match(calculationSources,/tei\.forrester\.com\/go\/Microsoft\/SecurityCopilot\//);
  assert.match(calculationSources,/Saved customer overrides use their own recorded assumptions instead/);
  assert.match(contextSources,/Supporting research by workflow; not used in calculations/);
  assert.match(contextSources,/arxiv\.org\/abs\/2411\.03116/);
  assert.match(contextSources,/arxiv\.org\/abs\/2504\.08805/);
  assert.match(contextSources,/Controlled task experiment/);
  assert.match(contextSources,/Observational live-operations telemetry/);
  assert.match(contextSources,/vendor-published summary/);
  assert.match(contextSources,/Rezilion-sponsored survey/);
  assert.match(contextSources,/Alert counts are not minutes/);
  assert.match(contextSources,/no vulnerability-count multiplier is applied/);
  assert.match(contextSources,/threat-intelligence assessment baseline has no published minutes-per-report benchmark in these sources/);
  assert.doesNotMatch(research,/<input|<select|<form/);
  assert.match(html,/Microsoft-commissioned/);
  assert.match(html,/Reset all baselines to defaults/);
  assert.match(html,/Observed specialist work/);
  assert.match(html,/1 successful run \/ 1 session/);
  assert.match(html,/1 session estimated in this row/);
  assert.match(html,/Component-based calculation/);
  assert.match(html,/Included component sum; not added to total/);
  assert.match(html,/whole-threat baseline is inactive/);
  assert.match(html,/detection-bundle/);
  assert.match(html,/Save workflow baseline/);
  assert.doesNotMatch(html,/0%|0 hours saved|\$0/);
  const empty=renderToStaticMarkup(React.createElement(OperationalValue,{data:workspace()}));
  assert.match(empty,/<h3>Response readiness<\/h3><strong>Unknown<\/strong>/);
  assert.match(empty,/No published outcome extraction yet/);
  assert.doesNotMatch(empty,/value-verification|Inspect source-backed report claims/);
});

import test from 'node:test';
import assert from 'node:assert/strict';
import {buildOutcomeMap,outcomeBands,outcomeCoverage,outcomeLabel} from '../outcomeMap.js';

test('prefix-limited report outcomes retain their scope and never look fully reviewed',()=>{
  const data={incidents:[],comparisons:[],runs:[],savedSessions:[{id:'long',status:'succeeded'}],
    outcomeAnalysis:{sessionCoverage:[{sessionId:'long',state:'succeeded',reportCount:1,extractedReports:1,truncatedReports:1}],
      reports:[{sessionId:'long',outputId:'long.md',truncated:true,submittedCharacters:60000,sourceCharacters:70000,
        items:[{kind:'detection',status:'proposed',title:'Rule',detail:'A proposal',priority:'Not stated',excerpt:'A proposal',sourceLine:1}]}]}};
  const [path]=buildOutcomeMap(data);
  assert.equal(path.deliverables[0].truncated,true);
  assert.equal(path.deliverables[0].submittedCharacters,60000);
  assert.equal(path.deliverables[0].sourceCharacters,70000);
  assert.equal(outcomeCoverage(path).key,'truncated');
  assert.match(outcomeLabel(path),/partial report extraction/);
  data.outcomeAnalysis.reports[0].items=[];
  const [empty]=buildOutcomeMap(data);
  assert.equal(empty.deliverables.length,0);
  assert.equal(outcomeCoverage(empty).key,'truncated');
  assert.match(outcomeLabel(empty),/truncated text/);
});

const workspace=extra=>({incidents:[],comparisons:[],runs:[],savedSessions:[],...extra});
test('map coverage is independent of selected content analysis and historical sources stay labeled',()=>{
  const data=workspace({outcomeMapRuns:[
    {id:'historical',sessionId:'old',title:'Protect against a threat - Tool Profile: Test',agentKey:'DetectionAuthoringAgent',
      keyAspects:['Authored detection rules'],analysisHistorical:true,analysisGeneratedAt:'2026-10-13'},
    {id:'current',sessionId:'new',agentKey:'TriageAgent'}
  ],savedSessions:[{id:'new',title:'Opaque title',status:'succeeded'}]});
  const before=buildOutcomeMap({...data,behaviorAnalysis:{scope:'runs'},runs:[{id:'unrelated',sessionId:'not-map-data'}]});
  const after=buildOutcomeMap({...data,behaviorAnalysis:{scope:'saved-content'},runs:[]});
  assert.deepEqual(after,before);
  assert.equal(after.find(p=>p.session==='new').intake,'alert-led');
  assert.match(outcomeLabel(after.find(p=>p.session==='old')),/historical AI summary/);
  assert.equal(after.find(p=>p.session==='old').analysisGeneratedAt,'2026-10-13');
});
test('threat-led categories and targets use explicit saved profiles, not incident tactics',()=>{
  for(const [kind,target] of [['Activity','Phishing activity'],['Actor','Sapphire Sleet'],['Tool','ARTEX'],['OSINT','Device Code Phishing'],['Vulnerability','CVE-2026-1234 - Memory corruption']]){
    const [path]=buildOutcomeMap(workspace({incidents:[{id:'10',severity:'high',category:'CredentialAccess',alerts:[],sessions:[{id:'s',title:`Protect against a threat - ${kind} Profile: ${target}`}]}]}));
    assert.equal(path.category,kind);
    assert.equal(path.threatTarget,target);
    assert.equal(path.incidentCategory,'CredentialAccess');
    assert.equal(outcomeBands([path]).columns[1].get(kind),1);
  }
});
test('unknown targets are not classified and alert-led categories are unchanged',()=>{
  const data=workspace({savedSessions:[
    {id:'external',title:'Protect against a threat - EXTERNAL'},
    {id:'url',title:'Detect emerging threats - https://example.test/phishing'},
    {id:'actor',title:'Protect against a threat: actor profile: Recorded actor'}
  ],incidents:[{id:'1',alerts:[{category:'Persistence'},{category:'InitialAccess'},{category:'Persistence'}],sessions:[{id:'alert',title:'Investigate incident'}]}]});
  const paths=buildOutcomeMap(data),byId=new Map(paths.map(p=>[p.session,p]));
  assert.equal(byId.get('external').category,'Threat category not recorded');
  assert.equal(byId.get('url').category,'Threat category not recorded');
  assert.equal(byId.get('actor').category,'Actor');
  assert.equal(byId.get('alert').category,'InitialAccess + Persistence');
});
test('blue and green agent deliverables preserve historical summaries and count the session path once',()=>{
  const data=workspace({behaviorAnalysis:{historical:true,generatedAt:'2026-10-13'},runs:[
    {id:'blue',sessionId:'s',title:'Detect emerging threats - OSINT Profile: Recorded target',agentKey:'Global.Microsoft.Defender.DetectionAuthoringAgent',state:'succeeded',evidenceComplete:false,keyAspects:['Authored eight detection rules','Validation failed for three candidates']},
    {id:'green',sessionId:'s',agentKey:'Global.Microsoft.Defender.PosturePrioritizationAgent',state:'succeeded',keyAspects:['Produced ranked remediation recommendations']}
  ]});
  const paths=buildOutcomeMap(data),[path]=paths;
  assert.equal(paths.length,1);
  assert.equal(path.category,'OSINT');
  assert.equal(path.deliverables.length,2);
  assert.equal(path.analysisOnly,true);
  assert.equal(path.analysisHistorical,true);
  assert.deepEqual(path.deliverables[0].summary,['Authored eight detection rules','Validation failed for three candidates']);
  assert.equal(path.deliverables[0].evidenceComplete,false);
  const bands=outcomeBands(paths);
  assert.equal([...bands.columns[3].values()].reduce((a,b)=>a+b,0),1);
  assert.match(outcomeLabel(path),/Detection rules proposed.*Remediation recommendations.*historical AI summary/);
});
test('agent presence, planned work and failures do not fabricate a deliverable',()=>{
  for(const [agent,text] of [
    ['DetectionAuthoringAgent','No detection rules were authored'],
    ['DetectionAuthoringAgent','Unable to produce detection rules'],
    ['DetectionAuthoringAgent','Will generate detection rules'],
    ['PosturePrioritizationAgent','Failed to produce remediation recommendations'],
    ['PosturePrioritizationAgent','Analyzed posture issues']
  ]){
    const [path]=buildOutcomeMap(workspace({runs:[{id:'r',sessionId:'s',title:'Protect against a threat - Tool Profile: ARTEX',agentKey:agent,keyAspects:[text]}]}));
    assert.equal(path.deliverables.length,0,text);
    assert.equal(outcomeLabel(path),'Original reports not saved');
  }
});
test('recorded comparison outcomes survive alongside deliverables without duplicated paths',()=>{
  const data=workspace({incidents:[{id:'1',status:'active',alerts:[],sessions:[{id:'s',title:'Investigate incident'}]}],
    savedSessions:[{id:'s',title:'Investigate incident'}],
    comparisons:[{incidentId:'1',sessionId:'s',perceptionClassification:'True Positive'}],
    runs:[{id:'r',sessionId:'s',agent:'Posture Prioritization Agent',keyAspects:['Produced remediation recommendations']}]});
  const paths=buildOutcomeMap(data);
  assert.equal(paths.length,1);
  assert.equal(paths[0].assessment,'True Positive');
  assert.match(outcomeLabel(paths[0]),/^Incident: active \/ Remediation recommendations/);
});
test('a proposal does not need to be deployed to be a recorded deliverable',()=>{
  const [path]=buildOutcomeMap(workspace({runs:[{id:'r',sessionId:'s',title:'Detect emerging threats',agentKey:'DetectionAuthoringAgent',keyAspects:['Authored detection rules, not deployed']}]}));
  assert.equal(path.deliverables.length,1);
  assert.equal(path.deliverables[0].summary[0],'Authored detection rules, not deployed');
});
test('original report outcomes replace same-kind historical summaries without inventing agent attribution or extra paths',()=>{
  const data=workspace({behaviorAnalysis:{historical:true},runs:[
    {id:'r',sessionId:'s',title:'Protect against a threat - Tool Profile: Test',agentKey:'DetectionAuthoringAgent',keyAspects:['Authored detection rules']}
  ],outcomeAnalysis:{reports:[{sessionId:'s',outputId:'report.md',hash:'hash',items:[
    {kind:'detection',title:'Rule A',status:'validated',detail:'Not deployed',excerpt:'Rule A validated. Not deployed.',sourceLine:2}
  ]},{sessionId:'report-only',title:'Plan for posture remediation',outputId:'posture.md',items:[
    {kind:'remediation',title:'Rotate secret',status:'recommended',priority:'High',excerpt:'Rotate secret'}
  ]}]}});
  const paths=buildOutcomeMap(data);
  assert.equal(paths.length,2);
  const path=paths.find(p=>p.session==='s');
  assert.equal(path.deliverables.length,1);
  assert.equal(path.deliverables[0].source,'report');
  assert.equal(path.deliverables[0].sourceLine,2);
  assert.match(outcomeLabel(path),/report extraction/);
  assert.doesNotMatch(outcomeLabel(path),/historical AI summary/);
  const reportOnly=paths.find(p=>p.session==='report-only');
  assert.deepEqual(reportOnly.agents,[]);
  assert.equal(outcomeBands([reportOnly]).columns[2].get('Engineer'),1);
});
test('withheld candidates and reported implementation stay separate from validated proposals',()=>{
  const data=workspace({outcomeAnalysis:{reports:[{sessionId:'s',title:'Detect emerging threats',outputId:'report',items:[
    {kind:'detection',title:'Withheld rule',status:'withheld'},
    {kind:'remediation',title:'Reported action',status:'reported-implemented'}
  ]}]}});
  const [path]=buildOutcomeMap(data);
  assert.match(outcomeLabel(path),/Detection candidates withheld/);
  assert.match(outcomeLabel(path),/Remediation implementation reported/);
  assert.doesNotMatch(outcomeLabel(path),/Detection rules proposed/);
});
test('failed session metadata suppresses saved report and historical outcomes without dropping successful mixed work',()=>{
  const data=workspace({savedSessions:[
    {id:'failed',status:'failed',title:'Protect against a threat'},
    {id:'mixed',status:'succeeded',title:'Protect against a threat'}
  ],runs:[
    {id:'old',sessionId:'failed',agentKey:'DetectionAuthoringAgent',keyAspects:['Authored detection rules']},
    {id:'good',sessionId:'mixed',state:'succeeded',agentKey:'DetectionAuthoringAgent',keyAspects:['Authored detection rules']},
    {id:'bad',sessionId:'mixed',state:'failed',agentKey:'PosturePrioritizationAgent',keyAspects:['Failed to produce remediation recommendations']}
  ],outcomeAnalysis:{reports:[{sessionId:'failed',outputId:'old-report',items:[{kind:'detection',status:'validated'}]}]}});
  const paths=buildOutcomeMap(data);
  assert.equal(paths.length,2);
  assert.deepEqual(paths.find(p=>p.session==='failed').deliverables,[]);
  assert.equal(outcomeLabel(paths.find(p=>p.session==='failed')),'Failed session · metadata only');
  assert.equal(paths.find(p=>p.session==='mixed').deliverables.length,1);
});
test('empty outcomes distinguish original-report gaps, unclassified content and snapshot lifecycle states',()=>{
  const states=[
    ['missing',null,'succeeded','original-missing'],
    ['reports',{reportCount:3,extractedReports:0},'succeeded','unclassified'],
    ['partial',{reportCount:3,extractedReports:1},'succeeded','partial'],
    ['classified',{reportCount:1,extractedReports:1},'succeeded','classified'],
    ['running',{reportCount:0,outputCount:0,outputsCollected:true},'running','running'],
    ['failed',null,'failed','failed'],
    ['empty',{reportCount:0,outputCount:0,outputsCollected:true},'succeeded','no-outputs'],
    ['binary',{reportCount:0,outputCount:1,outputsCollected:true},'succeeded','unreadable']
  ];
  const data=workspace({
    savedSessions:states.map(([id,,status])=>({id,status,title:'Protect against a threat'})),
    outcomeAnalysis:{sessionCoverage:states.filter(([,c])=>c).map(([sessionId,c,state])=>({sessionId,...c,state}))}
  });
  const paths=buildOutcomeMap(data);
  assert.equal(paths.length,states.length);
  for(const [id,, ,key] of states){
    const path=paths.find(p=>p.session===id);
    assert.equal(outcomeCoverage(path).key,key,id);
    assert.equal(path.deliverables.length,0);
    assert.doesNotMatch(outcomeLabel(path),/No outcome retained/);
  }
  assert.equal([...outcomeBands(paths).columns[3].values()].reduce((a,b)=>a+b,0),states.length);
});
test('recorded intelligence and recon summaries are useful outcomes but retain historical evidence limits',()=>{
  const paths=buildOutcomeMap(workspace({outcomeMapRuns:[
    {id:'ti',sessionId:'ti',title:'Protect against a threat',agentKey:'ThreatIntelligenceAgent',state:'succeeded',analysisHistorical:true,keyAspects:['Wrote detailed threat intelligence report covering actors, TTPs and IOCs'],evidenceComplete:false},
    {id:'recon',sessionId:'recon',title:'Protect against a threat',agentKey:'ReconAgent',state:'succeeded',analysisHistorical:true,keyAspects:['Found 20 candidates across key vaults, VMs and apps']}
  ]}));
  assert.match(outcomeLabel(paths.find(p=>p.session==='ti')),/Intelligence assessment.*historical AI summary/);
  assert.match(outcomeLabel(paths.find(p=>p.session==='recon')),/Reconnaissance findings.*historical AI summary/);
  assert.equal(paths.find(p=>p.session==='ti').deliverables[0].evidenceComplete,false);
  assert.equal(outcomeCoverage(paths[0]).key,'original-missing');
});
test('assessment roles, plans, retrieval activity and interrupted recon do not fabricate findings',()=>{
  for(const [agent,state,text] of [
    ['ThreatIntelligenceAgent','succeeded','Loaded the intelligence catalog'],
    ['ThreatIntelligenceAgent','succeeded','Will produce threat intelligence report'],
    ['ThreatIntelligenceAgent','succeeded','Failed to produce intelligence assessment'],
    ['ReconAgent','succeeded','Proposed discovery-only plan for candidate assets'],
    ['ReconAgent','running','Found 20 candidate assets']
  ]){
    const [path]=buildOutcomeMap(workspace({runs:[{id:'r',sessionId:'s',title:'Protect against a threat',agentKey:agent,state,keyAspects:[text]}]}));
    assert.equal(path.deliverables.length,0,text);
  }
});
test('cited intelligence and reconnaissance reports use their own workstreams, not Engineer',()=>{
  const paths=buildOutcomeMap(workspace({outcomeAnalysis:{reports:[
    {sessionId:'ti',title:'Protect against a threat',outputId:'ti.md',items:[{kind:'intelligence',status:'reported',title:'Threat assessment',excerpt:'Recorded threat techniques',sourceLine:2}]},
    {sessionId:'recon',title:'Protect against a threat',outputId:'recon.md',items:[{kind:'reconnaissance',status:'reported',title:'Exposed resource',excerpt:'Recorded exposed resource',sourceLine:5}]}
  ]}}));
  assert.equal(paths.length,2);
  const bands=outcomeBands(paths);
  assert.equal(bands.columns[2].get('Understand'),1);
  assert.equal(bands.columns[2].get('Discover'),1);
  assert.equal(bands.columns[2].has('Engineer'),false);
  assert.equal(paths.find(p=>p.session==='recon').deliverables[0].sourceLine,5);
  assert.match(outcomeLabel(paths.find(p=>p.session==='ti')),/Intelligence assessment.*report extraction/);
});

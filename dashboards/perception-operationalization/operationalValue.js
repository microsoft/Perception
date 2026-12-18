import {buildOutcomeMap} from './outcomeMap.js';

const unique=(rows,key)=>[...new Map(rows.map(row=>[key(row),row])).values()];
const count=value=>Number.isInteger(value)&&value>=0?value:null;
const failed=value=>typeof value==='string'&&value.toLowerCase()==='failed';
export const emptyCapacityBaseline={manualMinutes:'',reviewMinutes:'',source:'',date:''};
export const capacityWorkflows=[
  {id:'triage',label:'Alert triage',agents:['TriageAgent'],names:['Triage alert','triage-security-copilot'],scenarios:[[10,3],[20,5],[30,10]]},
  {id:'investigation',label:'Alert / attack investigation',agents:['InvestigationAgent'],names:['Investigate attack','Investigate incident'],scenarios:[[30,10],[60,15],[120,30]]},
  {id:'threat-assessment',label:'End-to-end threat assessment',summaryOnly:true,agents:[],names:['Protect against a threat','Detect emerging threats'],scenarios:[[120,30],[240,60],[480,120]]},
  {id:'intelligence',label:'Threat intelligence assessment',agents:['ThreatIntelligenceAgent'],names:['Extract threat intelligence','analyze-article'],scenarios:[[30,10],[60,15],[120,30]]},
  {id:'reconnaissance',label:'Reconnaissance / attack-path analysis',agents:['ReconAgent'],names:['Identify attack paths','run-reconnaissance'],scenarios:[[60,15],[120,30],[240,60]]},
  {id:'detection',label:'Detection engineering package',agents:['DetectionAuthoringAgent'],names:[],scenarios:[[60,15],[120,30],[240,60]]},
  {id:'posture',label:'Posture remediation prioritization',agents:['PosturePrioritizationAgent'],names:['Plan for posture remediation','prioritize-posture'],scenarios:[[60,15],[120,30],[240,60]]}
];
export const capacityResearchInputs={
  triage:{manualMinutes:20,reductionPercent:41,manualBasis:'20 min is a planning assumption, not a published baseline.',reductionBasis:'41% for summarizing alerts/incidents; proxy for triage.'},
  investigation:{manualMinutes:90,reductionPercent:37,manualBasis:'90 min is the midpoint of a reported 1-2 h manual identity-log correlation task from one interview; extrapolated to this workflow.',reductionBasis:'37% for incident prioritization, investigation and response.'},
  'threat-assessment':{manualMinutes:240,reductionPercent:33,manualBasis:'240 min is a planning assumption for the complete bundle, not a published baseline.',reductionBasis:'33% for threat hunting; proxy for a whole-threat assessment.'},
  intelligence:{manualMinutes:60,reductionPercent:23,manualBasis:'60 min is a planning assumption, not a published baseline.',reductionBasis:'23% for threat intelligence assessment.'},
  reconnaissance:{manualMinutes:120,reductionPercent:33,manualBasis:'120 min is a planning assumption, not a published baseline.',reductionBasis:'33% for threat hunting; proxy for reconnaissance.'},
  detection:{manualMinutes:120,reductionPercent:35,manualBasis:'120 min is a planning assumption per package, not a published per-rule baseline.',reductionBasis:'35% for KQL querying; proxy for a detection package.'},
  posture:{manualMinutes:120,reductionPercent:25,manualBasis:'120 min is a planning assumption, not a published baseline.',reductionBasis:'25% for vulnerability impact assessment; proxy for posture prioritization.'}
};
export const capacityResearchSources={
  reductions:'https://tei.forrester.com/go/Microsoft/SecurityCopilot/?lang=en-us',
  manualInvestigation:'https://tei.forrester.com/go/Microsoft/SecurityCopilotSpotlight/?lang=en-us'
};
export function researchCapacityBaseline(workflowId){
  if(!Object.hasOwn(capacityResearchInputs,workflowId))throw Error('Unsupported research-default capacity workflow.');
  const model=capacityResearchInputs[workflowId];
  return validateCapacityBaseline({manualMinutes:model.manualMinutes,
    reviewMinutes:Number((model.manualMinutes*(1-model.reductionPercent/100)).toFixed(2)),
    source:`Research-informed model, not measured customer effort. ${model.manualBasis} ${model.reductionBasis} Remaining human effort modeled as manual minutes * (1 - reduction).`,
    date:'2026-12-02',scenario:'research-default'});
}
export function applyCapacityDefaults(plan){
  const saved=plan==null?{schemaVersion:2,workflows:{}}:validateCapacityPlan(plan);
  return {schemaVersion:2,workflows:Object.fromEntries(capacityWorkflows.map(row=>[row.id,saved.workflows[row.id]??researchCapacityBaseline(row.id)]))};
}
export function workflowCapacityScenario(workflowId,scenario,date){
  const workflow=capacityWorkflows.find(row=>row.id===workflowId),index=['low','base','high'].indexOf(scenario);
  if(!workflow||index<0)throw Error('Choose a supported workflow and hypothetical scenario.');
  const [manualMinutes,reviewMinutes]=workflow.scenarios[index];
  return validateCapacityBaseline({manualMinutes,reviewMinutes,date,scenario,
    source:`Illustrative ${scenario} scenario for ${workflow.label}; not a measured or externally sourced labor baseline.`});
}
export function capacityBaselineKey(data){
  if(!data.tenantId||!data.sessionWindow?.since||!data.sessionWindow?.until)return null;
  return `perception-capacity-v1:${JSON.stringify([data.tenantId,data.sessionWindow.since,data.sessionWindow.until])}`;
}
export function validateCapacityBaseline(input){
  if(!input||typeof input!=='object'||Array.isArray(input))throw Error('Capacity baseline must contain manual and remaining human-effort minutes, a source and a date.');
  const result={};
  for(const [key,label] of [['manualMinutes','Manual workflow minutes'],['reviewMinutes','Remaining human effort minutes']]){
    const raw=input[key];
    if((typeof raw!=='string'&&typeof raw!=='number')||String(raw).trim()===''||
      !Number.isFinite(Number(raw))||Number(raw)<0||Number(raw)>1440)throw Error(`${label} must be a number from 0 to 1,440.`);
    result[key]=Number(raw);
  }
  if(typeof input.source!=='string'||!input.source.trim()||input.source.trim().length>500)throw Error('Enter a baseline source or assumption description (up to 500 characters).');
  if(typeof input.date!=='string'||!/^\d{4}-\d{2}-\d{2}$/.test(input.date)||
    Number.isNaN(Date.parse(`${input.date}T00:00:00Z`))||new Date(`${input.date}T00:00:00Z`).toISOString().slice(0,10)!==input.date)throw Error('Enter a valid baseline date.');
  result.source=input.source.trim();result.date=input.date;
  if(input.scenario!=null&&!['low','base','high','custom','research-default'].includes(input.scenario))throw Error('Unsupported capacity scenario.');
  result.scenario=input.scenario??'custom';
  return result;
}
export function validateCapacityPlan(input){
  if(!input||typeof input!=='object'||Array.isArray(input))throw Error('Invalid saved workflow capacity baselines.');
  if(input.schemaVersion==null)return {schemaVersion:2,workflows:{triage:validateCapacityBaseline(input)}};
  if(input.schemaVersion!==2||!input.workflows||typeof input.workflows!=='object'||Array.isArray(input.workflows))throw Error('Invalid saved workflow capacity baselines.');
  const workflows={};
  for(const [id,value] of Object.entries(input.workflows)){
    if(!capacityWorkflows.some(row=>row.id===id))throw Error(`Unsupported saved capacity workflow: ${id}`);
    workflows[id]=validateCapacityBaseline(value);
  }
  return {schemaVersion:2,workflows};
}
export function estimateWorkflowCapacity(workflows,plan){
  if(!plan)return null;
  const valid=validateCapacityPlan(plan);
  const normalized=workflows.map(row=>{
    if(!Array.isArray(row.sessions)||row.sessions.some(session=>typeof session.sessionId!=='string'||!session.sessionId.trim()))throw Error('Capacity packages require a non-empty session identity.');
    return {...row,sessions:unique(row.sessions,session=>session.sessionId)};
  });
  const specialists=normalized.filter(row=>row.id!=='threat-assessment');
  const rows=specialists.filter(row=>valid.workflows[row.id]).map(row=>{
    const baseline=valid.workflows[row.id];
    return {...row,baseline,hours:row.sessions.length*(baseline.manualMinutes-baseline.reviewMinutes)/60,includedInTotal:true};
  });
  if(!rows.length)return null;
  const missing=specialists.filter(row=>!valid.workflows[row.id]);
  const summaries=normalized.filter(row=>row.id==='threat-assessment').map(row=>{
    const ids=new Set(row.sessions.map(session=>session.sessionId));
    const known=rows.map(component=>({...component,sessions:component.sessions.filter(session=>ids.has(session.sessionId))}));
    const knownPackages=known.reduce((sum,component)=>sum+component.sessions.length,0);
    const unconfiguredWorkPackages=missing.reduce((sum,component)=>sum+component.sessions.filter(session=>ids.has(session.sessionId)).length,0);
    return {...row,includedInTotal:false,unconfiguredWorkPackages,
      hours:ids.size&&!knownPackages?null:known.reduce((sum,component)=>sum+component.sessions.length*(component.baseline.manualMinutes-component.baseline.reviewMinutes)/60,0)};
  });
  return {rows:[...rows,...summaries],hours:rows.reduce((sum,row)=>sum+row.hours,0),
    sessions:new Set(rows.flatMap(row=>row.sessions.map(session=>session.sessionId))).size,
    workPackages:rows.reduce((sum,row)=>sum+row.sessions.length,0),
    unconfiguredSessions:new Set(missing.flatMap(row=>row.sessions.map(session=>session.sessionId))).size,
    unconfiguredWorkPackages:missing.reduce((sum,row)=>sum+row.sessions.length,0)};
}
const median=values=>{
  if(!values.length)return null;
  const sorted=[...values].sort((a,b)=>a-b),middle=Math.floor(sorted.length/2);
  return sorted.length%2?sorted[middle]:(sorted[middle-1]+sorted[middle])/2;
};
export function recordedTime(value){
  if(typeof value!=='string'||!/^\d{4}-\d{2}-\d{2}T.*(?:Z|[+-]\d{2}:\d{2})$/i.test(value))return null;
  const time=Date.parse(value),day=Date.parse(`${value.slice(0,10)}T00:00:00Z`);
  return Number.isFinite(time)&&Number.isFinite(day)&&new Date(day).toISOString().slice(0,10)===value.slice(0,10)?time:null;
}
export function completionTime(run){
  const completed=recordedTime(run.completedAt),created=recordedTime(run.createdAt);
  return completed!=null&&(created==null||completed>=created)?completed:null;
}
export function buildCapacityHistory(estimate){
  if(!estimate)return null;
  const days=new Map();
  const accumulate=buckets=>{
    let cumulativeHours=0;
    return [...buckets.values()].sort((a,b)=>a.date.localeCompare(b.date)).map(day=>{
      cumulativeHours+=day.hours;
      return {...day,cumulativeHours};
    });
  };
  const workflows=estimate.rows.filter(row=>row.includedInTotal&&row.sessions.length).map(row=>{
    const workflowDays=new Map();
    let undatedHours=0,undatedPackages=0,datedPackages=0;
    const hours=(row.baseline.manualMinutes-row.baseline.reviewMinutes)/60;
    for(const session of row.sessions){
      const time=recordedTime(session.completedAt);
      if(time==null){undatedHours+=hours;undatedPackages++;continue}
      const date=new Date(time).toISOString().slice(0,10);
      for(const buckets of [days,workflowDays]){
        if(!buckets.has(date))buckets.set(date,{date,hours:0,packages:0});
        buckets.get(date).hours+=hours;buckets.get(date).packages++;
      }
      datedPackages++;
    }
    const points=accumulate(workflowDays);
    return {id:row.id,label:capacityWorkflows.find(workflow=>workflow.id===row.id).label,points,
      datedHours:points.at(-1)?.cumulativeHours??0,datedPackages,undatedHours,undatedPackages,totalHours:row.hours};
  });
  const points=accumulate(days);
  return {points,workflows,datedHours:points.at(-1)?.cumulativeHours??0,
    datedPackages:workflows.reduce((sum,row)=>sum+row.datedPackages,0),
    undatedHours:workflows.reduce((sum,row)=>sum+row.undatedHours,0),
    undatedPackages:workflows.reduce((sum,row)=>sum+row.undatedPackages,0),totalHours:estimate.hours};
}
function classification(value){
  if(typeof value!=='string')return null;
  const normalized=value.toLowerCase().replace(/[\s_/-]/g,'');
  return !normalized||['unknown','undetermined','notrecorded','notstated','notavailable','na','none','unspecified'].includes(normalized)?null:normalized;
}

export function buildOperationalValue(data){
  const coverage=unique((data.outcomeAnalysis?.sessionCoverage||[]).filter(row=>row.sessionId),row=>row.sessionId);
  const paths=buildOutcomeMap({...data,incidents:data.incidents||[],comparisons:data.comparisons||[],runs:data.runs||[]});
  const sessionPaths=new Map(paths.map(row=>[row.session,row]));
  const failedSessions=new Set(paths.filter(row=>failed(row.evidence.state)).map(row=>row.session));
  const reports=unique((data.outcomeAnalysis?.reports||[]).filter(row=>row.sessionId&&row.outputId&&!failedSessions.has(row.sessionId)),
    row=>JSON.stringify([row.sessionId,row.outputId]));
  const savedRuns=unique((data.agentReview?.rows||[]).filter(row=>row.sessionId&&(row.runId||row.id)),
    row=>JSON.stringify([row.sessionId,row.runId||row.id]));
  const runs=savedRuns.filter(row=>!failedSessions.has(row.sessionId));
  const sessionIds=new Set([...coverage.map(row=>row.sessionId),...runs.map(row=>row.sessionId),...reports.map(row=>row.sessionId)]);
  const outputs=reports.flatMap(report=>(report.items||[]).map((item,index)=>({...item,
    key:JSON.stringify([report.sessionId,report.outputId,index]),sessionId:report.sessionId,reportTitle:report.title,
    outputId:report.outputId,hash:report.hash,extractedAt:report.extractedAt,collectedAt:report.collectedAt,
    retained:!!report.retained,truncated:!!report.truncated})));
  const recorded=outputs.filter(item=>item.status!=='withheld');
  const successful=runs.filter(row=>row.state==='succeeded');
  const sessionStates=new Map(coverage.map(row=>[row.sessionId,row.state]));
  for(const row of data.savedSessions||[])sessionStates.set(row.id,row.status||row.state);
  const workflowCohorts=capacityWorkflows.map(({id,label,summaryOnly=false})=>({id,label,summaryOnly,sessions:[]}));
  const completedSessions=new Map();
  for(const run of successful){
    if(sessionStates.get(run.sessionId)!=='succeeded')continue;
    if(!completedSessions.has(run.sessionId))completedSessions.set(run.sessionId,[]);
    completedSessions.get(run.sessionId).push(run);
  }
  let unclassifiedCompletedSessions=0;
  for(const [sessionId,sessionRuns] of completedSessions){
    const names=new Set(sessionRuns.map(row=>row.workflow?.trim().toLowerCase()).filter(Boolean));
    const agents=new Set(sessionRuns.map(row=>row.agentKey?.split('.').pop()).filter(Boolean));
    const specialists=capacityWorkflows.filter(row=>row.agents.some(agent=>agents.has(agent)));
    if(!specialists.length){unclassifiedCompletedSessions++;continue}
    const session={sessionId,title:sessionRuns.find(row=>row.title)?.title};
    for(const specialist of specialists){
      const dates=sessionRuns.filter(run=>specialist.agents.includes(run.agentKey?.split('.').pop())).map(completionTime).filter(time=>time!=null);
      workflowCohorts.find(row=>row.id===specialist.id).sessions.push({...session,completedAt:dates.length?new Date(Math.min(...dates)).toISOString():null});
    }
    const bundle=capacityWorkflows.find(row=>row.summaryOnly&&row.names.some(name=>names.has(name.toLowerCase())));
    if(bundle)workflowCohorts.find(row=>row.id===bundle.id).sessions.push(session);
  }
  const bundledSessions=new Set(workflowCohorts.filter(row=>row.summaryOnly).flatMap(row=>row.sessions.map(session=>session.sessionId)));
  for(const row of workflowCohorts){
    const definition=capacityWorkflows.find(workflow=>workflow.id===row.id);
    if(!definition.agents.length){row.activity=null;continue}
    const eligible=new Set(row.sessions.map(session=>session.sessionId));
    const activity=savedRuns.filter(run=>definition.agents.includes(run.agentKey?.split('.').pop())).map(run=>{
      const owner=run.state==='succeeded'&&eligible.has(run.sessionId)?row:null;
      const sessionState=sessionStates.get(run.sessionId);
      return {sessionId:run.sessionId,runId:run.runId||run.id,title:run.title,workflow:run.workflow,state:run.state,
        sessionState,capacityWorkflowId:owner?.id,capacityWorkflowLabel:owner?.label,
        inThreatAssessment:!!owner&&bundledSessions.has(run.sessionId),
        exclusion:owner?null:run.state!=='succeeded'?'The specialist run has not succeeded.':
          sessionState!=='succeeded'?'The session is not recorded as succeeded.':'No supported specialist capacity package is established.'};
    });
    const successfulActivity=activity.filter(run=>run.state==='succeeded');
    const allocations=new Map();
    for(const run of successfulActivity){
      const id=run.capacityWorkflowId||'unallocated';
      if(!allocations.has(id))allocations.set(id,{workflowId:run.capacityWorkflowId,label:run.capacityWorkflowLabel,sessions:new Set()});
      allocations.get(id).sessions.add(run.sessionId);
    }
    row.activity={runs:activity,successfulRuns:successfulActivity.length,
      successfulSessions:new Set(successfulActivity.map(run=>run.sessionId)).size,
      bundledSessions:new Set(activity.filter(run=>run.inThreatAssessment).map(run=>run.sessionId)).size,
      allocations:[...allocations.values()].map(({sessions,...allocation})=>({...allocation,sessions:sessions.size}))};
  }
  const timed=successful.filter(row=>typeof row.durationMs==='number'&&Number.isFinite(row.durationMs)&&row.durationMs>=0);
  const byIntake=new Map();
  for(const sessionId of sessionIds){
    const intake=sessionPaths.get(sessionId)?.intake||'Unclassified';
    if(!byIntake.has(intake))byIntake.set(intake,{intake,sessions:0,reports:0,outputs:0,durations:[]});
    byIntake.get(intake).sessions++;
  }
  const group=sessionId=>byIntake.get(sessionPaths.get(sessionId)?.intake||'Unclassified');
  for(const report of reports)group(report.sessionId).reports++;
  for(const item of recorded)group(item.sessionId).outputs++;
  for(const run of timed)group(run.sessionId).durations.push(run.durationMs);
  const comparisons=unique((data.comparisons||[]).filter(row=>row.sessionId&&row.incidentId!=null),
    row=>JSON.stringify([String(row.incidentId),row.sessionId])).map(row=>{
      const defender=classification(row.defenderClassification),perception=classification(row.perceptionClassification);
      const complete=row.defenderEvidenceComplete===true&&row.perceptionEvidenceComplete===true;
      const result=!defender||!perception||!complete?'not-comparable':defender===perception?'matching':'different';
      return {...row,result,limitation:!defender||!perception?'A classification is missing or unknown.':!complete?'Complete evidence on both sides is not established.':'Recorded labels only; not independently established accuracy.'};
    });
  const comparable=comparisons.filter(row=>row.result!=='not-comparable');
  const matching=comparable.filter(row=>row.result==='matching').length;
  const alignment=new Map();
  for(const row of runs){
    const status=row.alignment?.status;
    if(!alignment.has(row.sessionId)||status==='potential-deviation'||
      (status==='no-deviation-observed'&&alignment.get(row.sessionId)!=='potential-deviation'))alignment.set(row.sessionId,status);
  }
  const reviewed=[...alignment.values()].filter(status=>['potential-deviation','no-deviation-observed'].includes(status));
  const partial=data.collectionComplete!==true||data.perceptionCoverage?.partial===true||
    data.outcomeAnalysis?.coverage?.partial===true||reports.some(row=>row.truncated)||(data.outcomeAnalysis?.staleReports||0)>0;
  return {
    scope:{asOf:data.asOf,since:data.sessionWindow?.since,until:data.sessionWindow?.until,partial,
      inventorySessions:new Set((data.savedSessions||[]).map(row=>row.id).filter(Boolean)).size,
      evidenceSessions:sessionIds.size,readableReports:coverage.length?coverage.reduce((sum,row)=>sum+(count(row.reportCount)??0),0):null,
      eligibleReports:count(data.outcomeAnalysis?.availableReports),classifiedReports:reports.length,
      generatedAt:data.outcomeAnalysis?.generatedAt,truncatedReports:reports.filter(row=>row.truncated).length,
      staleReports:count(data.outcomeAnalysis?.staleReports)??0},
    outcomes:{recorded:reports.length?recorded.length:null,withheld:reports.length?outputs.length-recorded.length:null,
      implementationClaims:reports.length?recorded.filter(item=>item.status==='reported-implemented').length:null,
      kinds:['intelligence','reconnaissance','detection','remediation'].map(kind=>({kind,count:reports.length?recorded.filter(item=>item.kind===kind).length:null}))},
    capacityWorkflows:workflowCohorts,
    unclassifiedCompletedSessions,
    statuses:['validated','reported-implemented','withheld','proposed','recommended','reported','not-stated']
      .map(status=>({status,count:outputs.filter(item=>item.status===status).length})),
    duration:{medianMs:median(timed.map(row=>row.durationMs)),timedRuns:timed.length,successfulRuns:successful.length,totalRuns:runs.length},
    byIntake:[...byIntake.values()].map(({durations,...row})=>({...row,medianMs:median(durations),timedRuns:durations.length}))
      .sort((a,b)=>b.sessions-a.sessions||a.intake.localeCompare(b.intake)),
    baseline:{rows:comparisons,comparable:comparable.length,matching,different:comparable.length-matching,
      agreementPercent:comparable.length?100*matching/comparable.length:null},
    alignment:{reviewed:reviewed.length,eligible:count(data.agentReview?.eligibleSessions),
      potentialDeviations:reviewed.filter(status=>status==='potential-deviation').length},
    analysisUsage:[
      {label:'Report outcome extraction',usage:data.outcomeAnalysis?.usage,generatedAt:data.outcomeAnalysis?.generatedAt},
      {label:'Report alignment review',usage:data.agentReview?.usage,generatedAt:data.agentReview?.generatedAt},
      {label:`${data.behaviorAnalysis?.historical?'Historical ':'Saved '}behavior / content analysis`,usage:data.behaviorAnalysis?.usage,generatedAt:data.behaviorAnalysis?.generatedAt}
    ].map(row=>({...row,tokens:count(row.usage?.totalTokens),requests:count(row.usage?.requests)})),
    outputs
  };
}

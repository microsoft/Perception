import {capacityWorkflows,completionTime,recordedTime,validateCapacityPlan} from './operationalValue.js';

export const weeklyDemandDefaults={schemaVersion:1,incomingReports:250,relevantPercent:10,followUpPercent:20};
export const weeklyDemandSource='https://t34ch.tech/articles/llm-threat-intel-triage/';
export function weeklyDemandKey(data){
  return typeof data.tenantId==='string'&&data.tenantId.trim()?`perception-weekly-demand-v1:${JSON.stringify(data.tenantId)}`:null;
}
export function validateWeeklyDemand(input){
  if(!input||input.schemaVersion!==1)throw Error('Unsupported weekly demand assumptions.');
  const result={schemaVersion:1};
  for(const [key,label,max] of [['incomingReports','Incoming reports per week',1000000],
    ['relevantPercent','Relevant reports percent',100],['followUpPercent','Follow-up investigations percent',100]]){
    const raw=input[key];
    if(!['number','string'].includes(typeof raw)||String(raw).trim()===''||
      !Number.isFinite(Number(raw))||Number(raw)<0||Number(raw)>max)throw Error(`${label} must be a number from 0 to ${max.toLocaleString('en-US')}.`);
    result[key]=Number(raw);
  }
  return result;
}
export function buildWeeklyDemand(data,input,until){
  const plan=validateWeeklyDemand(input),end=recordedTime(until);
  if(end==null)throw Error('Choose a valid seven-day comparison end with a UTC timestamp.');
  const start=end-7*24*60*60*1000;
  const assessments=plan.incomingReports*plan.relevantPercent/100;
  const rows=[
    {id:'intelligence',label:'Standalone TI assessments',target:assessments,sessions:[],undated:0,outsideWindow:0},
    {id:'threat-assessment',label:'Whole-threat investigations',target:assessments*plan.followUpPercent/100,sessions:[],undated:0,outsideWindow:0}
  ];
  const definitions=rows.map(row=>({...row,names:capacityWorkflows.find(workflow=>workflow.id===row.id).names.map(name=>name.toLowerCase())}));
  const states=new Map((data.outcomeAnalysis?.sessionCoverage||[]).map(row=>[row.sessionId,row.state]));
  for(const session of data.savedSessions||[])states.set(session.id,session.status||session.state);
  const sessions=new Map();
  for(const run of data.agentReview?.rows||[]){
    if(!run.sessionId||states.get(run.sessionId)!=='succeeded'||run.state!=='succeeded'||
      run.agentKey?.split('.').pop()!=='MainAgent')continue;
    const workflow=definitions.find(row=>row.names.includes(run.workflow?.trim().toLowerCase()));
    if(!workflow)continue;
    if(!sessions.has(run.sessionId))sessions.set(run.sessionId,[]);
    sessions.get(run.sessionId).push({workflowId:workflow.id,time:completionTime(run)});
  }
  for(const [sessionId,runs] of sessions){
    const id=runs.some(run=>run.workflowId==='threat-assessment')?'threat-assessment':'intelligence';
    const row=rows.find(value=>value.id===id);
    const times=runs.filter(run=>run.workflowId===id&&run.time!=null).map(run=>run.time);
    if(!times.length){row.undated++;continue}
    const time=Math.min(...times);
    if(time<start||time>=end){row.outsideWindow++;continue}
    row.sessions.push({sessionId,completedAt:new Date(time).toISOString()});
  }
  const sourceStart=recordedTime(data.sessionWindow?.since),sourceEnd=recordedTime(data.sessionWindow?.until);
  const complete=(data.collectionCoverage?.perception?.complete??data.collectionComplete)===true&&data.perceptionCoverage?.partial!==true;
  return {plan,since:new Date(start).toISOString(),until:new Date(end).toISOString(),
    partial:!complete,withinSourceWindow:sourceStart!=null&&sourceEnd!=null&&start>=sourceStart&&end<=sourceEnd,
    rows:rows.map(row=>({...row,observed:row.sessions.length,gap:Math.max(0,row.target-row.sessions.length)}))};
}

export function unprocessedIncidents(incidents,{comparisons=[],savedSessions=[]}={}){
  const linked=new Set(incidents.filter(incident=>incident.sessions?.length).map(incident=>String(incident.id)));
  for(const session of savedSessions){
    for(const id of session.incidentIds??[])if(id!=null)linked.add(String(id));
  }
  const triaged=new Set();
  for(const comparison of comparisons){
    if(comparison.incidentId!=null)linked.add(String(comparison.incidentId));
    for(const id of comparison.triageAlertIds??[])if(id)triaged.add(id);
  }
  // Match the local join: only an exact alert ID with a unique parent is evidence.
  if(triaged.size){
    const parents=new Map();
    for(const incident of incidents){
      if(incident.id==null)continue;
      for(const alert of incident.alerts??[]){
        if(!triaged.has(alert.id))continue;
        const id=String(incident.id);
        parents.set(alert.id,parents.has(alert.id)&&parents.get(alert.id)!==id?null:id);
      }
    }
    for(const id of parents.values())if(id!=null)linked.add(id);
  }
  const unique=new Map();
  for(const incident of incidents){
    if(incident.id==null||linked.has(String(incident.id)))continue;
    unique.set(String(incident.id),incident);
  }
  const order=['critical','high','medium','low','informational'];
  const rank=value=>{const index=order.indexOf(value?.toLowerCase());return index<0?order.length:index};
  return [...unique.values()].sort((a,b)=>rank(a.severity)-rank(b.severity)||String(a.id).localeCompare(String(b.id)));
}

export function investigationOpportunity(incidents,baseline){
  if(!baseline)return null;
  const perIncident=(baseline.manualMinutes-baseline.reviewMinutes)/60;
  return {count:incidents.length,perIncidentHours:perIncident>0?-perIncident:null,
    totalHours:perIncident>0?(incidents.length?-incidents.length*perIncident:0):null};
}

function flowBands(groups,labels){
  const columns=Array.from({length:4},()=>new Map()),edges=Array.from({length:3},()=>new Map());
  for(const group of groups){
    if(!group.hours)continue;
    const path=labels(group);
    path.forEach((label,index)=>{
      columns[index].set(label,(columns[index].get(label)||0)-group.hours);
      if(index){
        const key=JSON.stringify([path[index-1],label]);
        edges[index-1].set(key,(edges[index-1].get(key)||0)-group.hours);
      }
    });
  }
  return {columns,edges};
}

export function weeklyOpportunityBands(report,plan){
  if(!report||!plan)return null;
  const valid=validateCapacityPlan(plan),groups=[],problems=[];
  for(const row of report.rows){
    if(!row.gap)continue;
    const components=row.id==='intelligence'?['intelligence']:['reconnaissance','detection','posture'];
    const missing=components.filter(id=>!valid.workflows[id]);
    if(missing.length){problems.push(`${row.label} forecast is unavailable: missing time assumptions for ${missing.join(', ')}.`);continue}
    const negative=components.filter(id=>valid.workflows[id].manualMinutes<valid.workflows[id].reviewMinutes);
    if(negative.length){problems.push(`${row.label} forecast is unavailable: ${negative.join(', ')} models additional human effort. Positive bands alone would overstate this scenario.`);continue}
    for(const id of components){
      const baseline=valid.workflows[id],perPackageHours=-(baseline.manualMinutes-baseline.reviewMinutes)/60;
      if(!perPackageHours)continue;
      groups.push({source:row.label,workflow:capacityWorkflows.find(workflow=>workflow.id===id).label,
        workflowId:id,count:row.gap,baseline,perPackageHours,hours:row.gap*perPackageHours,
        basis:baseline.scenario==='research-default'?'Research-informed model':'Customer / illustrative model'});
    }
  }
  return {...flowBands(groups,group=>[group.source,group.workflow,group.basis,'Weekly forecast opportunity']),
    groups,problems,totalHours:groups.length?groups.reduce((sum,group)=>sum+group.hours,0):problems.length?null:0,
    since:report.since,until:report.until,partial:report.partial,withinSourceWindow:report.withinSourceWindow};
}

export function opportunityBySeverity(incidents,baseline){
  const groups=new Map();
  for(const incident of incidents){
    const severity=incident.severity||'Not recorded';
    if(!groups.has(severity))groups.set(severity,[]);
    groups.get(severity).push(incident);
  }

  const order=['critical','high','medium','low','informational'];
  const rank=value=>{const index=order.indexOf(value.toLowerCase());return index<0?order.length:index};
  return [...groups].map(([severity,rows])=>({severity,...investigationOpportunity(rows,baseline),count:rows.length}))
    .sort((a,b)=>rank(a.severity)-rank(b.severity)||a.severity.localeCompare(b.severity));
}

export function opportunityBands(incidents,baseline){
  const opportunity=investigationOpportunity(incidents,baseline);
  if(opportunity?.perIncidentHours==null)return null;
  const groups=new Map();
  for(const incident of incidents){
    const severity=incident.severity||'Not recorded',classification=incident.classification||'Not recorded';
    const categories=[...new Set((incident.alerts||[]).map(alert=>alert.category).filter(Boolean))];
    if(!categories.length)categories.push('Not recorded');
    for(const category of categories){
      const key=JSON.stringify([severity,category,classification]);
      if(!groups.has(key))groups.set(key,{severity,category,classification,count:0,hours:0});
      groups.get(key).count+=1/categories.length;
    }
  }
  const rows=[...groups.values()];
  for(const group of rows)group.hours=group.count*opportunity.perIncidentHours;
  return {...flowBands(rows,group=>[group.severity,group.category,group.classification,'Hypothetical missed savings']),
    groups:rows,...opportunity};
}

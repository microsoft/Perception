const workflows=new Map([
  ['triage-security-copilot',['alert-led','Triage']],
  ['investigate-incident',['alert-led','Attack Investigation']],
  ['investigate-attack',['alert-led','Attack Investigation']],
  ['analyze-article',['threat-led','Threat Intelligence']],
  ['prioritize-posture',['exposure-led','Posture Prioritization']],
  ['run-reconnaissance',['alert-led','Recon']],
  ['assess-identity-risk',['exposure-led',null]]
]);
for(const [flow,labels] of [
  ['threat-led',['Protect against a threat','Detect emerging threats']],
  ['exposure-led',['Investigate and Remediate Agent Posture Risk','Investigate & Remediate AI posture risk','Plan for posture remediation','Reduce exposures risk','Assess Exposure and Reduce Risk','Assess agent access to sensitive data','Assess identity risks','Identify attack paths','Threat-Informed Posture Hardening']]
])for(const label of labels)workflows.set(label.toLowerCase().replace(/\s+/g,'-'),[flow,null]);
workflows.set('extract-threat-intelligence',['threat-led','Threat Intelligence']);
workflows.set('triage-alert',['alert-led','Triage']);
const agentFlows=new Map([
  ['Triage','alert-led'],['Recon','alert-led'],['Attack Investigation','alert-led'],
  ['Threat Intelligence','threat-led'],['Posture Prioritization','exposure-led']
]);
function workflowFor(label){
  if(typeof label!=='string')return;
  const prefix=label.trim().split(/\s+[-–:]\s+|:\s/,1)[0];
  return workflows.get(prefix.toLowerCase().replace(/\s+/g,'-'));
}
const agents=new Map([
  ['TriageAgent','Triage'],['ReconAgent','Recon'],['InvestigationAgent','Attack Investigation'],
  ['ThreatIntelligenceAgent','Threat Intelligence'],['DetectionAuthoringAgent','Detection Authoring'],
  ['PosturePrioritizationAgent','Posture Prioritization']
]);
const reportKinds={
  detection:{label:'Detection rules proposed',agent:'Detection Authoring',workstream:'Engineer'},
  remediation:{label:'Remediation recommendations',agent:'Posture Prioritization',workstream:'Engineer'},
  intelligence:{label:'Intelligence assessment',agent:'Threat Intelligence',workstream:'Understand'},
  reconnaissance:{label:'Reconnaissance findings',agent:'Recon',workstream:'Discover'}
};
for(const name of [...agents.values()])agents.set(`${name} Agent`,name);
const profileKinds=new Map(['Activity','Actor','OSINT','Tool','Vulnerability'].map(name=>[name.toLowerCase(),name]));
function threatProfile(title){
  if(typeof title!=='string')return;
  const prefix=title.trim().split(/\s+[-–:]\s+|:\s/,1)[0];
  const text=workflowFor(prefix)?title.trim().slice(prefix.length).replace(/^\s*[-–:]\s*/,''):title.trim();
  const match=text.match(/^([a-z][a-z -]*?)\s+profile\s*:\s*(\S[\s\S]*)$/i);
  if(match)return {category:profileKinds.get(match[1].trim().toLowerCase())||match[1].trim(),target:match[2].trim()};
}
function agentDeliverable(run,name){
  const type=Object.values(reportKinds).find(item=>item.agent===name);
  if(!type)return;
  const summary=(run.keyAspects||[]).filter(text=>typeof text==='string' && text.trim());
  if(name==='Threat Intelligence'||name==='Recon'){
    if(run.state&&run.state!=='succeeded')return;
    const recorded=summary.some(text=>{
      if(/^(?:will|plan(?:ned)? to|proposed|requested|intended|scheduled)\b/i.test(text)||
        /\b(?:failed|unable|without|did not|not)\b.{0,50}\b(?:produce|extract|write|generate|deliver|complete)/i.test(text))return false;
      return name==='Threat Intelligence'
        ? /\b(?:produced|provided|authored|drafted|generated|delivered|created|returned|wrote|synthesized|extracted)\b/i.test(text)&&
          /(?:threat[_ -]?intelligence|assessment|intel[_ -]?report|\b(?:indicators?|IOCs?|TTPs?)\b)/i.test(text)
        : /\b(?:found|identified|enumerated|mapped|documented|produced|delivered)\b/i.test(text)&&
          /\b(?:candidates?|assets?|resources?|exposures?|attack paths?|reconnaissance findings|recon report)\b/i.test(text);
    });
    if(recorded)return {kind:type.label,agent:name,runId:run.id,summary,evidenceComplete:run.evidenceComplete,runState:run.state};
    return;
  }
  const subject=name==='Detection Authoring'?/\b(?:detections?|rules?|detection_report|kql|queries)\b/i:/\b(?:remediation|recommendations?|priorit\w*|rank\w*|hardening|posture|secrets?|vaults?)\b/i;
  const recorded=summary.some(text=>/\b(?:produced|provided|authored|proposed|recommended|prioritized|ranked|generated|shipped|delivered|created|published|built|returned|outlined|wrote|suggested)\b/i.test(text)
    && subject.test(text) && !/\b(?:no|not|never|unable|failed|withheld|missing|blocked|without)\b.*\b(?:detections?|rules?|recommendations?|remediation|authored|produced|generated|proposed|delivered|shipped)\b/i.test(text));
  if(recorded)return {kind:type.label,agent:name,runId:run.id,summary,evidenceComplete:run.evidenceComplete,runState:run.state};
}
export const roles={
  Triage:['Discover','Alert classification'],Recon:['Discover','Reconnaissance findings'],
  'Attack Investigation':['Understand','Investigation assessment'],'Threat Intelligence':['Understand','Threat assessment'],
  'Detection Authoring':['Engineer','Detection proposal'],'Posture Prioritization':['Engineer','Remediation advice']
};
export const flows=['alert-led','threat-led','exposure-led','hunt-led','validation-led'];
const ranks=['critical','high','medium','low','informational'];
const rank=s=>ranks.includes(s)?ranks.indexOf(s):ranks.length;
export function buildOutcomeMap(data){
  const saved=new Map((data.savedSessions||[]).map(s=>[s.id,s]));
  const coverage=new Map((data.outcomeAnalysis?.sessionCoverage||[]).map(s=>[s.sessionId,s]));
  const failedSessions=new Set([...saved.values()].filter(s=>(s.status||s.state)?.toLowerCase()==='failed').map(s=>s.id));
  for(const incident of data.incidents)for(const session of incident.sessions){
    if(!saved.has(session.id)&&session.state?.toLowerCase()==='failed')failedSessions.add(session.id);
  }
  const reportSessions=new Map(),reportOutcomes=new Map();
  for(const report of data.outcomeAnalysis?.reports||[]){
    if(failedSessions.has(report.sessionId))continue;
    reportSessions.set(report.sessionId,{id:report.sessionId,title:report.title});
    if(!reportOutcomes.has(report.sessionId))reportOutcomes.set(report.sessionId,[]);
    for(const [index,item] of report.items.entries()){
      const type=reportKinds[item.kind];
      if(!type)throw Error(`Unsupported saved outcome kind: ${item.kind}`);
      const kind=item.status==='withheld'?(item.kind==='detection'?'Detection candidates withheld':item.kind==='remediation'?'Remediation withheld':`${type.label} withheld`):
        item.status==='reported-implemented'?(item.kind==='detection'?'Detection implementation reported':'Remediation implementation reported'):type.label;
      reportOutcomes.get(report.sessionId).push({...item,kind,agent:type.agent,workstream:type.workstream,
        source:'report',runId:JSON.stringify([report.outputId,index]),outputId:report.outputId,hash:report.hash,
        truncated:!!report.truncated,submittedCharacters:report.submittedCharacters,sourceCharacters:report.sourceCharacters,
        collectedAt:report.collectedAt,extractedAt:report.extractedAt,retained:report.retained});
    }
  }
  const runAgents=new Map(),runSessions=new Map(),deliverables=new Map(), comparisons=new Map(), result=[],seen=new Set(),linked=new Set();
  const mainRuns=new Set(),otherRuns=new Set();
  for(const r of data.outcomeMapRuns||data.runs){
    if(r.sessionId && (!runSessions.has(r.sessionId)||!runSessions.get(r.sessionId).title))runSessions.set(r.sessionId,{id:r.sessionId,title:r.title});
    const key=String(r.agentKey||r.agent).split('.').pop();
    (key==='MainAgent'?mainRuns:otherRuns).add(r.sessionId);
    const name=agents.get(key);
    if(name){
      if(!runAgents.has(r.sessionId))runAgents.set(r.sessionId,new Set());runAgents.get(r.sessionId).add(name);
      const outcome=failedSessions.has(r.sessionId)?null:agentDeliverable(r,name);
      if(outcome){
        if(!deliverables.has(r.sessionId))deliverables.set(r.sessionId,new Map());
        deliverables.get(r.sessionId).set(JSON.stringify([r.id,name]),{...outcome,
          analysisHistorical:r.analysisHistorical??!!data.behaviorAnalysis?.historical,
          analysisGeneratedAt:r.analysisGeneratedAt??data.behaviorAnalysis?.generatedAt});
      }
    }
  }
  for(const c of data.comparisons)comparisons.set(JSON.stringify([String(c.incidentId),c.sessionId]),c);
  function add(s,i){
    const key=JSON.stringify([i?String(i.id):null,s.id]);
    if(seen.has(key))return;seen.add(key);
    const meta=saved.get(s.id),runMeta=runSessions.get(s.id)||reportSessions.get(s.id), workflow=[s.workflow,meta?.workflow,s.title,meta?.title,runMeta?.title]
      .map(workflowFor).find(Boolean);
    const names=new Set(runAgents.get(s.id));if(workflow?.[1])names.add(workflow[1]);
    const explicit=[s.flow,meta?.flow].find(flow=>flows.includes(flow));
    const inferred=new Set([...names].map(name=>agentFlows.get(name)).filter(Boolean));
    const intake=explicit||workflow?.[0]||(inferred.size===1?[...inferred][0]:'Unclassified');
    const comparison=failedSessions.has(s.id)?null:comparisons.get(key);
    const assessment=[comparison?.perceptionClassification,comparison?.perceptionDetermination].filter(Boolean).join(' / ');
    const categories=[...new Set((i?.alerts||[]).map(a=>a.category?.trim()).filter(Boolean))].sort();
    const incidentCategory=i?(i.category?.trim()||categories.join(' + ')||'Category not recorded'):'No saved incident link';
    const profile=intake==='threat-led'?[s.title,meta?.title,runMeta?.title].map(threatProfile).find(Boolean):null;
    const category=profile?.category||(intake==='threat-led'?'Threat category not recorded':incidentCategory);
    const originals=reportOutcomes.get(s.id)||[];
    const sourcedKinds=new Set(originals.map(item=>item.agent));
    const summaries=[...(deliverables.get(s.id)?.values()||[])].filter(item=>!sourcedKinds.has(item.agent));
    const orchestrationOnly=mainRuns.has(s.id)&&!otherRuns.has(s.id)&&!workflow?.[1]&&!originals.length;
    result.push({key,intake,orchestrationOnly,agents:[...names],id:i?.id,category,incidentCategory,threatTarget:profile?.target,session:s.id,title:s.title||meta?.title||runMeta?.title,
      severity:i?.severity?.toLowerCase()||'not recorded',incidentStatus:i?.status,alerts:i?.alerts||[],assessment,
      deliverables:[...originals,...summaries],analysisHistorical:summaries.length?summaries.every(item=>item.analysisHistorical):false,
      evidence:{...coverage.get(s.id),sourceAvailable:coverage.has(s.id),state:coverage.get(s.id)?.state||meta?.status||meta?.state||s.state},
      analysisGeneratedAt:summaries[0]?.analysisGeneratedAt,
      analysisOnly:!meta&&!i,reportOnly:!meta&&!i&&!runSessions.has(s.id)});
  }

  for(const i of data.incidents)for(const s of i.sessions){linked.add(s.id);add(s,i)}
  for(const s of saved.values())if(!linked.has(s.id))add(s,null);
  for(const s of runSessions.values())if(!linked.has(s.id)&&!saved.has(s.id))add(s,null);
  for(const s of reportSessions.values())if(!linked.has(s.id)&&!saved.has(s.id))add(s,null);
  return result.sort((a,b)=>rank(a.severity)-rank(b.severity)||a.key.localeCompare(b.key));
}

export function outcomeCoverage(path){
  const e=path.evidence||{},state=e.state?.toLowerCase();
  if(state==='failed')return {key:'failed',label:'Failed session · metadata only'};
  if(e.reportCount>0){
    if(e.extractedReports>=e.reportCount&&e.truncatedReports>0)return {key:'truncated',label:'Reports classified · truncated text'};
    if(e.extractedReports>=e.reportCount)return {key:'classified',label:path.deliverables?.length||path.assessment?'Reports classified':'Reports classified · no listed outcome'};
    if(e.extractedReports>0)return {key:'partial',label:'Reports partly classified'};
    return {key:'unclassified',label:'Reports saved · not classified'};
  }
  if(state==='running'||state==='inprogress')return {key:'running',label:'Running · no saved output'};
  if(!e.sourceAvailable)return {key:'original-missing',label:'Original reports not saved'};
  if(e.outputsCollected&&!e.outputCount)return {key:'no-outputs',label:'No outputs recorded at collection'};
  return {key:'unreadable',label:'No readable report saved'};
}

export function outcomeLabel(path){
  const labels=[];
  if(path.intake==='alert-led')labels.push(`Incident: ${path.incidentStatus||'not recorded'}`);
  else if(path.assessment)labels.push(path.assessment);
  const kinds=[...new Set((path.deliverables||[]).filter(item=>item.source!=='report').map(item=>item.kind))].sort();
  if(kinds.length)labels.push(`${kinds.join(' + ')} (${path.analysisHistorical?'historical AI summary':'saved AI summary'})`);
  const reports=[...new Set((path.deliverables||[]).filter(item=>item.source==='report').map(item=>item.kind))].sort();
  if(reports.length)labels.push(`${reports.join(' + ')} (${path.evidence?.truncatedReports>0?'partial report extraction':'report extraction'})`);
  return labels.join(' / ')||outcomeCoverage(path).label;
}

export function outcomeBands(paths){
    const columns=Array.from({length:4},()=>new Map()), edges=Array.from({length:3},()=>new Map());
    for(const p of paths){
      const work=[...new Set([...p.agents.map(a=>roles[a][0]),...p.deliverables.filter(item=>item.source==='report').map(item=>item.workstream)])].sort().join(' + ')||'Workstream not recorded';
      const outcome=outcomeLabel(p);
      const labels=[p.intake,p.category,work,outcome];
      labels.forEach((label,k)=>{
        columns[k].set(label,(columns[k].get(label)||0)+1);
        if(k){const key=JSON.stringify([labels[k-1],label]);edges[k-1].set(key,(edges[k-1].get(key)||0)+1)}
      });
    }
    return {columns,edges};
}

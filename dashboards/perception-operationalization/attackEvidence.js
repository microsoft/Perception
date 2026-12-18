import {attackCatalog} from './attackCatalog.js';
import {buildOperationalValue,capacityWorkflows} from './operationalValue.js';

export const attackColumns=[
  {id:'defender',label:'Defender alerts',unit:'alerts',agent:'Not agent-produced (Defender)',value:'Investigation readiness',benefit:'Provide alert context for analyst investigation.'},
  {id:'intelligence',label:'Intelligence reports',unit:'sessions',workflow:'intelligence',value:'Threat understanding',benefit:'Help analysts understand relevant threat behavior and decide what to assess next.'},
  {id:'reconnaissance',label:'Recon reports',unit:'sessions',workflow:'reconnaissance',value:'Exposure understanding',benefit:'Support review of potential exposure and attack paths in the assessed environment.'},
  {id:'detection',label:'Detection outputs',unit:'sessions',workflow:'detection',value:'Detection readiness',benefit:'Support analyst review and testing of proposed detections before any deployment.'},
  {id:'remediation',label:'Remediation outputs',unit:'sessions',workflow:'posture',value:'Remediation prioritization',benefit:'Help analysts prioritize candidate remediation actions for validation and approval.'}
].map(column=>({...column,agent:column.agent||capacityWorkflows.find(workflow=>workflow.id===column.workflow).agents[0]}));
const techniqueIds=text=>[...new Set((typeof text==='string'?text:'').match(/\bT\d{4}(?:\.\d{3})?(?!\w|\.\d)/gi)?.map(id=>id.toUpperCase())||[])];
export const incidentColumns=capacityWorkflows.filter(workflow=>!workflow.summaryOnly).map(workflow=>({
  id:attackColumns.find(column=>column.workflow===workflow.id)?.id||workflow.id,agent:workflow.agents[0],label:workflow.label,value:'Estimated analyst time saved'
}));
export const attackFlowColumns=[...attackColumns,...incidentColumns.filter(column=>!attackColumns.some(item=>item.id===column.id))];

export function defenderCategory(category,catalog=attackCatalog){
  const label=category.replace(/([A-Z]+)([A-Z][a-z])/g,'$1 $2').replace(/([a-z0-9])([A-Z])/g,'$1 $2')
    .replace(/[_-]+/g,' ').replace(/\s+/g,' ').trim();
  const tactic=catalog.tactics.find(tactic=>tactic.name.toLowerCase()===label.toLowerCase());
  return {label:tactic?.name||label,tactic:tactic?.key||`Defender category: ${label}`};
}

export function attackCell(row,column){
  const records=row.evidence.filter(record=>record.column===column);
  return {records,count:new Set(records.map(record=>column==='defender'?record.alertId:record.sessionId)).size};
}

export function buildAttackTime(rows,estimate,data={},catalog=attackCatalog){
  if(!estimate)return null;
  const weighted=rows.map(row=>({...row,hoursByColumn:{}}));
  const packages=new Map();
  for(const row of weighted)for(const record of row.evidence){
    if(record.source!=='report')continue;
    const column=attackColumns.find(column=>column.id===record.column);
    if(!column?.workflow)continue;
    const key=JSON.stringify([column.workflow,record.sessionId]);
    if(!packages.has(key))packages.set(key,new Set());
    packages.get(key).add(row.id);
  }
  const byId=new Map(weighted.map(row=>[row.id,row]));
  const linked=new Map(),categoryRows=new Map();
  for(const incident of data.incidents||[]){
    const categories=[...new Set((incident.alerts||[]).map(alert=>alert.category?.trim()).filter(Boolean))].sort();
    if(incident.id==null||!categories.length)continue;
    for(const session of incident.sessions||[]){
      if(!session.id)continue;
      if(!linked.has(session.id))linked.set(session.id,new Map());
      for(const category of categories){
        const normalized=defenderCategory(category,catalog);
        const key=JSON.stringify([String(incident.id),normalized.tactic.toLowerCase()]);
        const existing=linked.get(session.id).get(key);
        if(existing){existing.categories.add(category);continue}
        linked.get(session.id).set(key,{incident,...normalized,categories:new Set([category])});
      }
    }
  }
  let allocatedHours=0,categoryHours=0,unallocatedHours=0,additionalHours=0;
  for(const workflow of estimate.rows.filter(row=>row.includedInTotal)){
    const column=attackColumns.find(column=>column.workflow===workflow.id);
    const hours=(workflow.baseline.manualMinutes-workflow.baseline.reviewMinutes)/60;
    for(const sessionId of new Set(workflow.sessions.map(session=>session.sessionId))){
      if(hours<0){additionalHours+=hours;continue}
      const techniques=packages.get(JSON.stringify([workflow.id,sessionId]));
      if(!column||!techniques?.size){
        const targets=linked.get(sessionId);
        if(!targets?.size){unallocatedHours+=hours;continue}
        categoryHours+=hours;
        for(const {incident,label,tactic,categories} of targets.values()){
          const id=JSON.stringify(['defender-category',tactic.toLowerCase()]);
          const columnId=column?.id||workflow.id;
          if(!categoryRows.has(id))categoryRows.set(id,{id,name:'Technique not recorded',category:true,categoryLabel:label,tactics:[tactic],hoursByColumn:{},evidence:[]});
          const row=categoryRows.get(id);
          row.hoursByColumn[columnId]=(row.hoursByColumn[columnId]||0)+hours/targets.size;
          row.evidence.push({incidentId:String(incident.id),incidentTitle:incident.title,category:[...categories].join(', '),sessionId,workflow:columnId,
            hours:hours/targets.size,status:incident.status,classification:incident.classification,
            comparisons:(data.comparisons||[]).filter(item=>String(item.incidentId)===String(incident.id)&&item.sessionId===sessionId)});
        }
        continue;
      }
      allocatedHours+=hours;
      for(const id of techniques){
        const row=byId.get(id);
        row.hoursByColumn[column.id]=(row.hoursByColumn[column.id]||0)+hours/techniques.size;
      }
    }
  }
  return {rows:weighted,categoryRows:[...categoryRows.values()],allocatedHours,categoryHours,unallocatedHours,additionalHours,totalHours:estimate.hours};
}

export function attackBands(rows,timeWeighted=false,definitions=attackColumns){
  const columns=Array.from({length:4},()=>new Map()),edges=Array.from({length:3},()=>new Map());
  let links=0;
  for(const row of rows)for(const column of definitions){
    const count=timeWeighted?(row.hoursByColumn?.[column.id]||0):attackCell(row,column.id).count;
    if(!count)continue;
    const path=[JSON.stringify(row.tactics),row.id,column.id,column.id];
    links+=count;
    for(let index=0;index<path.length;index++){
      const key=path[index];
      columns[index].set(key,(columns[index].get(key)||0)+count);
      if(index<edges.length){
        const edge=JSON.stringify(path.slice(index,index+2));
        edges[index].set(edge,(edges[index].get(edge)||0)+count);
      }
    }
  }
  return {columns,edges,links};
}

export function buildAttackEvidence(data,catalog=attackCatalog){
  const rows=new Map(),diagnostics=new Map();
  const linkedAlerts=new Set(),metadataAlerts=new Set(),malformedAlerts=new Set(),reportRecords=new Set();
  function exclude(id,reason,record){
    const key=JSON.stringify([id,reason]);
    if(!diagnostics.has(key))diagnostics.set(key,{id,reason,records:new Map()});
    diagnostics.get(key).records.set(record.recordKey,record);
  }
  function add(id,record){
    const technique=Object.hasOwn(catalog.techniques,id)?catalog.techniques[id]:null;
    if(!technique){exclude(id,`Not found in Enterprise ATT&CK v${catalog.version}`,record);return}
    if(technique.revoked||technique.deprecated){
      exclude(id,`${technique.revoked?'Revoked':'Deprecated'} in Enterprise ATT&CK v${catalog.version}`,record);return;
    }
    if(!rows.has(id))rows.set(id,{id,name:technique.name,tactics:technique.tactics,evidence:new Map()});
    rows.get(id).evidence.set(record.recordKey,record);
    if(record.source==='report')reportRecords.add(record.recordKey);
  }
  for(const item of buildOperationalValue(data).outputs){
    if(item.status==='withheld')continue;
    const record={...item,source:'report',column:item.kind,recordKey:`report:${item.key}`};
    const cited=techniqueIds(item.excerpt);
    for(const id of cited)add(id,record);
    for(const id of techniqueIds(`${item.title}\n${item.detail}`)){
      if(!cited.includes(id))exclude(id,'Only in AI-extracted text, not its supporting excerpt; not charted',record);
    }
  }
  for(const incident of data.incidents||[]){
    if(!incident.sessions?.length)continue;
    for(const alert of incident.alerts||[]){
      if(!alert.id){malformedAlerts.add(JSON.stringify([incident.id,alert.title]));continue}
      const alertId=String(alert.id);
      linkedAlerts.add(alertId);
      if(alert.mitreTechniques==null)continue;
      if(!Array.isArray(alert.mitreTechniques)){malformedAlerts.add(alertId);continue}
      metadataAlerts.add(alertId);
      const record={source:'defender',column:'defender',recordKey:`defender:${alertId}`,alertId,
        incidentId:String(incident.id),title:alert.title,category:alert.category,status:alert.status};
      for(const value of new Set(alert.mitreTechniques)){
        if(typeof value!=='string'||!/^[Tt]\d{4}(?:\.\d{3})?$/.test(value)){
          exclude(String(value),'Invalid Defender technique-ID format; not charted',record);continue;
        }
        add(value.toUpperCase(),record);
      }
    }
  }
  return {catalog,rows:[...rows.values()].map(row=>({...row,evidence:[...row.evidence.values()]})).sort((a,b)=>a.id.localeCompare(b.id)),
    diagnostics:[...diagnostics.values()].map(row=>({...row,records:[...row.records.values()]})),
    linkedAlerts:linkedAlerts.size,metadataAlerts:metadataAlerts.size,malformedAlerts:malformedAlerts.size,
    reportRecords:reportRecords.size};
}

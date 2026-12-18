import React,{useMemo,useRef,useState} from 'react';
import {attackBands,attackCell,attackColumns,attackFlowColumns,buildAttackEvidence,buildAttackTime} from './attackEvidence.js';
import {buildOperationalValue,estimateWorkflowCapacity} from './operationalValue.js';
import CapacityBaseline from './CapacityBaseline.jsx';
import ReportCitation from './ReportCitation.jsx';

const hours=value=>value.toLocaleString(undefined,{maximumFractionDigits:2});
const timeLabel=value=>`${hours(value)} h estimated saved`;

export function AttackSankey({rows,catalog,onInspect}){
  const definitions=attackFlowColumns;
  const noun='techniques / category paths';
  const ranked=useMemo(()=>[...rows].sort((a,b)=>{
    const weight=row=>definitions.reduce((sum,column)=>sum+(row.hoursByColumn[column.id]||0),0);
    return weight(b)-weight(a)||a.id.localeCompare(b.id);
  }),[rows,definitions]);
  const bands=attackBands(ranked,true,definitions);
  const labels=[
    key=>JSON.parse(key).map(tactic=>catalog.tactics.find(item=>item.key===tactic)?.name||tactic).join(' + ')||'No catalog tactic',
    key=>rows.find(row=>row.id===key).category?'Technique not recorded':`${key} ${rows.find(row=>row.id===key).name}`,
    key=>`${['triage','investigation'].includes(key)?'Completed workflow':key==='defender'?'Defender':'Report'}: ${definitions.find(column=>column.id===key).label}`,
    key=>definitions.find(column=>column.id===key).value
  ];
  const gap=14,top=40,ink=Math.max(100,Math.min(160,bands.links*10)),scale=ink/bands.links;
  const maxNodes=Math.max(...bands.columns.map(column=>column.size));
  const colors=['#916039','#33647a','#65558a','#355c54','#58743a'];
  const nodes=bands.columns.map((column,index)=>{
    let y=top+(maxNodes-column.size)*gap/2;
    return new Map([...column].sort((a,b)=>b[1]-a[1]||a[0].localeCompare(b[0])).map(([key,count])=>{
      const node={key,label:labels[index](key),x:10+index*320,y,height:count*scale,count,inlet:0,outlet:0};
      y+=node.height+gap;return [key,node];
    }));
  });
  return <figure className="outcome-figure">
    <p>All {ranked.length} Sankey {noun} in the current filters, ordered by estimated analyst time saved. Band widths represent the full filtered allocation.</p>
    <div className="attack-sankey" role="region" aria-label="ATT&CK evidence Sankey">
      <svg role="group" aria-label={`ATT&CK tactics and Defender categories to techniques to outputs to intended security value: ${timeLabel(bands.links)}`} viewBox={`0 0 1300 ${top+ink+maxNodes*gap+16}`}>
        {['ATT&CK tactic / Defender category','Technique / subtechnique','Evidence / output type','Security value (intended)'].map((label,index)=><text key={label} x={10+index*320} y="18" fontSize="14" fontWeight="bold">{label}</text>)}
        {bands.edges.map((edges,index)=>[...edges].map(([key,count])=>{
          const [left,right]=JSON.parse(key),a=nodes[index].get(left),b=nodes[index+1].get(right);
          const height=count*scale,x=a.x+10,end=b.x,mid=(x+end)/2,y=a.y+a.outlet,z=b.y+b.inlet;
          a.outlet+=height;b.inlet+=height;
          const title=`${a.label} to ${b.label}: ${timeLabel(count)}`;
          const inspect=index===1?()=>onInspect(left,right):undefined;
          return <path key={`${index}:${key}`} fill={colors[index]} opacity=".32"
            d={`M${x},${y} C${mid},${y} ${mid},${z} ${end},${z} v${height} C${mid},${z+height} ${mid},${y+height} ${x},${y+height} Z`}
            role={inspect?'button':undefined} tabIndex={inspect?0:undefined} aria-label={inspect?`Inspect ${title}`:undefined}
            onClick={inspect} onKeyDown={inspect?event=>{if(event.key==='Enter'||event.key===' '){event.preventDefault();inspect()}}:undefined}>
            <title>{title}</title>
          </path>;
        }))}
        {nodes.map((column,index)=>[...column.values()].map(node=><g key={`${index}:${node.key}`}>
          <title>{`${node.label}: ${timeLabel(node.count)}`}</title>
          <rect x={node.x} y={node.y} width="10" height={Math.max(.6,node.height)} fill={colors[index]}/>
          <text x={node.x+14} y={node.y+node.height/2+4} fontSize="11.5" stroke="white" strokeWidth="3" paintOrder="stroke">{node.label.length>30?`${node.label.slice(0,29)}...`:node.label} · {hours(node.count)} h</text>
        </g>))}
      </svg>
    </div>
    <figcaption>Width represents {timeLabel(bands.links)}. Eligible completed packages are allocated to source-cited techniques first; otherwise to distinct linked incident/category pairs, never both. Defender category paths use “Technique not recorded”; no category-to-technique mapping is inferred. Separate category paths retain their provenance through that column. Allocation happens before filtering; hidden paths do not transfer their hours to visible ones. These are visualization allocations, not measured technique/category-level savings or proof of applicability. Security value is an intended benefit, not a measured improvement or verified risk reduction. Select a technique-to-output band to inspect its sources.</figcaption>
  </figure>;
}

function EvidenceRecord({record}){
  return <article className="value-claim">
    <h4>{record.title||'Untitled saved evidence'}</h4>
    {record.source==='defender'?<>
      <p>Defender-recorded technique metadata. This is an alert mapping, not a Perception finding or tested detection.</p>
      <p>Alert: <code>{record.alertId}</code> · Status: {record.status||'Not recorded'} · Category: {record.category||'Not recorded'}</p>
      <a href={`#outcomes?incident=${encodeURIComponent(record.incidentId)}`}>Inspect linked incident {record.incidentId}</a>
    </>:<>
      <p>{record.reportTitle||'Saved report'} · {record.kind} · Extraction status: {record.status}</p>
      {record.status==='reported-implemented'&&<p className="notice">Implementation reported, not independently verified. This is not proof of deployment or effective coverage.</p>}
      <p>{record.detail}</p>
      <p className="muted">The matrix requires a technique ID in the exact supporting excerpt. A mention may describe context, a proposal, a limitation or a negative finding; it does not establish a successful action or applicability. Extraction status, including validated, is not independent outcome verification. Attribution is to the session report, not an individual specialist run.</p>
      {record.truncated&&<p className="notice">Partial report extraction: only the first 60,000 characters were reviewed. Later references may be absent.</p>}
      <ReportCitation item={record} session={record.sessionId}/>
    </>}
  </article>;
}

export default function AttackEvidence({data}){
  const model=useMemo(()=>buildAttackEvidence(data),[data]);
  const operational=useMemo(()=>buildOperationalValue(data),[data]);
  const [baseline,setBaseline]=useState(null);
  const [selectedSession,setSelectedSession]=useState(null);
  const estimate=useMemo(()=>estimateWorkflowCapacity(operational.capacityWorkflows,baseline),[operational,baseline]);
  const time=useMemo(()=>buildAttackTime(model.rows,estimate,data,model.catalog),[model,estimate,data]);
  const [selectedCategory,setSelectedCategory]=useState(null);
  const categoryInspector=useRef(null);
  const categoryPicked=time?.categoryRows.find(row=>row.id===selectedCategory?.id);
  const [query,setQuery]=useState(''),[tactic,setTactic]=useState(''),[source,setSource]=useState(''),[opportunities,setOpportunities]=useState(false);
  const [selected,setSelected]=useState(null),[page,setPage]=useState(0);
  const inspector=useRef(null);
  const sessionInspector=useRef(null);
  const rows=useMemo(()=>{
    const search=query.trim().toLowerCase();
    return (time?.rows||model.rows).map(row=>({...row,evidence:row.evidence.filter(record=>!source||record.source===source),
      hoursByColumn:source==='defender'?{}:row.hoursByColumn||{}}))
      .filter(row=>row.evidence.length&&(!tactic||row.tactics.includes(tactic))&&
        (!search||`${row.id} ${row.name}`.toLowerCase().includes(search))&&
        (!opportunities||(attackCell(row,'intelligence').count>0&&!attackCell(row,'detection').count)));
  },[model,time,query,tactic,source,opportunities]);
  const categoryRows=(time?.categoryRows||[]).filter(row=>
    source!=='report'&&!opportunities&&(!tactic||row.tactics.includes(tactic))&&
    (!query.trim()||`${row.name} ${row.categoryLabel} ${row.tactics.join(' ')}`.toLowerCase().includes(query.trim().toLowerCase())));
  const timedRows=[...rows,...categoryRows].filter(row=>Object.values(row.hoursByColumn).some(value=>value>0));
  const shownHours=timedRows.reduce((sum,row)=>sum+Object.values(row.hoursByColumn).reduce((a,b)=>a+b,0),0);
  const picked=rows.find(row=>row.id===selected?.id);
  const column=attackColumns.find(column=>column.id===selected?.column);
  const records=picked&&column?attackCell(picked,column.id).records:[];
  const pages=Math.max(1,Math.ceil(records.length/8)),current=Math.min(page,pages-1);
  function reset(){setSelected(null);setSelectedCategory(null);setSelectedSession(null);setPage(0)}
  function inspect(id,column){
    if(time?.categoryRows.some(row=>row.id===id)){
      setSelectedCategory({id,column});requestAnimationFrame(()=>categoryInspector.current?.focus());return;
    }
    setSelected({id,column});setPage(0);
    requestAnimationFrame(()=>inspector.current?.focus());
  }
  return <section className="attack-evidence" aria-labelledby="attack-evidence-heading">
    <h2 id="attack-evidence-heading">ATT&CK evidence and outputs</h2>
    <details className="value-panel" aria-labelledby="attack-context-heading">
    <summary id="attack-context-heading">Estimate basis and loaded evidence</summary>
    <h3>Estimated analyst time saved across ATT&CK techniques</h3>
    <p>Less modeled human effort for investigation and response workflows, using the same research-informed assumptions and saved customer overrides as Operational Value. These estimates indicate potential to free analyst time, not measured elapsed incident-response acceleration.</p>
    {time?<div className="notice" aria-label="ATT&CK time-saved reconciliation"><div>
      <p><strong>{hours(time.totalHours)} h estimated net analyst time saved overall</strong></p>
      <p>Allocated across techniques: <strong>{hours(time.allocatedHours)} h</strong>. Allocated to incident categories: <strong>{hours(time.categoryHours)} h</strong>. Unallocated positive savings: <strong>{hours(time.unallocatedHours)} h</strong> (no supported technique or linked category mapping). Additional human effort: <strong>{hours(Math.abs(time.additionalHours))} h</strong>, subtracted from the overall estimate and not drawn as positive savings.</p>
      <p>Current filters include {hours(shownHours)} h of the combined allocation. Filtering and pagination never redistribute hours. Zero-saving packages are not drawn. Each package is allocated to techniques first, otherwise incident categories, never both.</p>
    </div></div>:<p role="status">Time-saved estimates are unavailable. Check tenant/window identity or baseline-loading errors in Workflow capacity scenarios below.</p>}
    <p>Technique references in saved evidence, not detection coverage. Report columns count distinct sessions; the Defender column counts distinct alerts from incidents linked to Perception sessions. These are different source cohorts, not matched outcomes. Counts cannot be added across techniques or columns.</p>
    <p className="muted">Validated against the bundled <a href={model.catalog.source} target="_blank" rel="noreferrer">Enterprise ATT&CK v{model.catalog.version} catalog</a>. Tactic labels come from that catalog, not alert categories, and are not a historical reconstruction of the catalog at event time. No AI, collection or external catalog request is made when opening this view.</p>
    <div className="notice"><div><strong>Loaded evidence (before filters)</strong>
      <p>{model.rows.length} active catalog technique IDs have saved references. {model.reportRecords} report claims have active, source-cited IDs. {model.metadataAlerts} of {model.linkedAlerts} linked Defender alerts have a recorded technique-metadata array. Missing metadata is unknown, not evidence that no techniques occurred.</p>
      {model.malformedAlerts>0&&<p role="alert">{model.malformedAlerts} alert records have missing identities or malformed technique metadata and could not be fully evaluated.</p>}
      <p>Proposals, report mentions and reported implementation are not deployed, tested or independently verified detections. No coverage percentage or remediation-success score is calculated.</p>
    </div></div>
    <p>Defender category names are automatically word-spaced. Exact case-insensitive name matches share a catalog tactic node; unmatched categories stay separate. Original labels and sources remain in the drilldown. Incident paths retain “Technique not recorded”; matching a tactic name does not establish a technique or verified defensive coverage.</p>
    </details>
    {categoryPicked&&<section className="value-panel" ref={categoryInspector} tabIndex="-1" aria-label="Selected incident category evidence">
      <h3>{categoryPicked.categoryLabel} · Technique not recorded</h3>
      <p>{attackFlowColumns.find(column=>column.id===selectedCategory.column)?.agent} · {timeLabel(categoryPicked.hoursByColumn[selectedCategory.column]||0)}. Allocation is not measured category-specific effort or an independently verified finding.</p>
      {categoryPicked.evidence.filter(record=>record.workflow===selectedCategory.column).map(record=><article className="value-claim" key={JSON.stringify([record.incidentId,record.sessionId])}>
        <h4>{record.incidentTitle||record.incidentId}</h4>
        <p>Saved alert category: {record.category} · Incident status: {record.status||'Not recorded'} · Defender classification: {record.classification||'Not recorded'}</p>
        <p>Linked completed session: <code>{record.sessionId}</code> · Allocated estimate: {hours(record.hours)} h</p>
        {record.comparisons.length?record.comparisons.map((comparison,index)=><div key={index}><p>Reported Perception classification: {comparison.perceptionClassification||'Not recorded'} · Determination: {comparison.perceptionDetermination||'Not recorded'}</p><p>{comparison.rationale||'No rationale retained.'}</p><p className="muted">Saved comparison verdict: {comparison.verdict||'Not recorded'}. Not independent validation. Perception source as of: {comparison.perceptionContentAsOf||'Not recorded'}.</p></div>):<p>No saved comparison for this incident-session pair.</p>}
        <a href={`#outcomes?incident=${encodeURIComponent(record.incidentId)}`}>Inspect saved incident comparisons</a>
      </article>)}
    </section>}
    <div className="tools">
      <label className="search">Technique<input aria-label="Search ATT&CK techniques" placeholder="Technique ID or name" value={query} onChange={event=>{setQuery(event.target.value);reset()}}/></label>
      <label className="select">Tactic / category<select value={tactic} onChange={event=>{setTactic(event.target.value);reset()}}><option value="">All tactics and categories</option>{model.catalog.tactics.map(item=><option key={item.id} value={item.key}>{item.name}</option>)}{(time?.categoryRows||[]).filter(row=>!model.catalog.tactics.some(item=>item.key===row.tactics[0])).map(row=><option key={row.id} value={row.tactics[0]}>{row.tactics[0]}</option>)}</select></label>
      <label className="select">Evidence source<select value={source} onChange={event=>{setSource(event.target.value);setOpportunities(false);reset()}}><option value="">Both sources, kept separate</option><option value="report">Cited report references</option><option value="defender">Defender-recorded metadata</option></select></label>
    </div>
    <label className="attack-opportunities"><input type="checkbox" checked={opportunities} disabled={source==='defender'} onChange={event=>{setOpportunities(event.target.checked);reset()}}/> Intelligence references without detection-output references in this saved evidence</label>
    {opportunities&&<p className="muted">A possible review starting point, not a confirmed coverage gap. No linked detection-output reference here does not mean no detection exists or that one should be created.</p>}
    <p>{rows.length} techniques shown. Follow tactic / category → technique → output → intended security value. Intended benefits are explanatory mappings, not additional observed evidence. Select a technique-to-output band or a nonzero matrix cell to inspect evidence. Zero means no matching saved reference, not zero defensive coverage.</p>
    {timedRows.length>0?<AttackSankey rows={timedRows} catalog={model.catalog} onInspect={inspect}/>:<p>No positive estimated savings can be plotted for this scope. Available source evidence remains inspectable below.</p>}
    {rows.length?<>
    <details><summary>Inspect technique-by-output matrix ({rows.length})</summary><div className="table-wrap attack-matrix" role="region" aria-label="Scrollable ATT&CK evidence matrix" tabIndex={0}><table>
      <caption>Saved ATT&CK references: Defender alerts and distinct report sessions, not coverage</caption>
      <thead><tr><th>Technique</th><th>Tactics (catalog)</th>{attackColumns.map(column=><th key={column.id}>{column.label}<br/><small>{column.unit}</small></th>)}</tr></thead>
      <tbody>{rows.map(row=><tr key={row.id}><th><a href={`https://attack.mitre.org/techniques/${row.id.replace('.','/')}/`} target="_blank" rel="noreferrer">{row.id}</a><br/>{row.name}</th>
        <td>{row.tactics.map(key=>model.catalog.tactics.find(item=>item.key===key)?.name||key).join(', ')||'No tactic recorded in catalog'}</td>
        {attackColumns.map(column=>{const cell=attackCell(row,column.id);return <td key={column.id}>{cell.count?<button className="attack-cell" aria-label={`${row.id}: ${column.label}, ${cell.count} ${column.unit}. Inspect evidence`} onClick={()=>inspect(row.id,column.id)}>{cell.count}</button>:<span className="muted">0</span>}</td>})}
      </tr>)}</tbody>
    </table></div></details></>:<p className="empty">No active catalog technique references match this scope. Missing or excluded evidence is not proof that no ATT&CK-related activity occurred.</p>}
    {picked&&records.length>0&&<section className="value-panel" ref={inspector} tabIndex="-1" aria-label="Selected ATT&CK evidence">
      <h3>{picked.id} · {picked.name} · {column.label}</h3>
      <p><strong>{column.id==='defender'?'Source':'Associated agent role'}:</strong> {column.agent}</p>
      <p><strong>Allocated estimated analyst time saved:</strong> {time?`${hours(picked.hoursByColumn[column.id]||0)} h`:'Unavailable'}. Equal-share visualization allocation, not measured technique-level savings.</p>
      <p><strong>Intended security value: {column.value}.</strong> {column.benefit} This benefit has not been measured or independently verified here.</p>
      <p>{attackCell(picked,column.id).count} distinct {column.unit}, {records.length} supporting records. Repeated mentions do not multiply a session count.</p>
      {records.slice(current*8,current*8+8).map(record=><EvidenceRecord key={record.recordKey} record={record}/>)}
      {pages>1&&<div className="pager"><button disabled={!current} onClick={()=>setPage(current-1)}>Previous evidence</button><span>{current+1} / {pages}</span><button disabled={current+1>=pages} onClick={()=>setPage(current+1)}>Next evidence</button></div>}
    </section>}
    <CapacityBaseline key={JSON.stringify([data.tenantId,data.sessionWindow?.since,data.sessionWindow?.until])} data={data} workflows={operational.capacityWorkflows} unclassified={operational.unclassifiedCompletedSessions} onBaseline={setBaseline} onInspectSession={sessionId=>{
      setSelected(null);setQuery('');setTactic('');setSource('');setOpportunities(false);setPage(0);
      setSelectedSession(sessionId);
      requestAnimationFrame(()=>sessionInspector.current?.focus());
    }}/>
    {selectedSession&&<section className="value-panel" ref={sessionInspector} tabIndex="-1" aria-label="Selected capacity session evidence">
      <h3>Session <code>{selectedSession}</code></h3>
      <p>Saved session claims are not proven individual-agent authorship or measured savings.</p>
      {operational.outputs.some(record=>record.sessionId===selectedSession&&record.status!=='withheld')?
        operational.outputs.filter(record=>record.sessionId===selectedSession&&record.status!=='withheld').map(record=><EvidenceRecord key={record.key} record={{...record,source:'report'}}/>):
        <p>No non-withheld report claims are saved for this session.</p>}
    </section>}
    {model.diagnostics.length>0&&<details><summary>Inspect excluded or unvalidated references ({model.diagnostics.length})</summary>
      <p>Unknown, revoked or deprecated IDs and AI-only mentions are excluded from the matrix. Exclusion does not invalidate historical source evidence; it means the reference is not charted as an active, source-cited ID in this catalog version. Parent techniques are never substituted automatically.</p>
      {model.diagnostics.map(item=><section className="value-panel" key={`${item.id}:${item.reason}`}><h3>{item.id}</h3><p>{item.reason}. {item.records.length} supporting records.</p>
        <details><summary>Inspect excluded source records</summary>{item.records.map(record=><EvidenceRecord key={record.recordKey} record={record}/>)}</details>
      </section>)}
    </details>}
    <details><summary>Catalog provenance and license</summary><p>{model.catalog.copyright}</p><p>{model.catalog.license}</p><p>{model.catalog.disclaimer}</p><p><a href={model.catalog.terms} target="_blank" rel="noreferrer">MITRE ATT&CK terms of use</a></p><p>Source STIX SHA-256: <code>{model.catalog.sha256}</code>. Only catalog IDs, names, tactics and lifecycle flags are bundled; no report content is sent to MITRE.</p></details>
  </section>;
}

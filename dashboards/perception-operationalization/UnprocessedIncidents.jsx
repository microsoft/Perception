import React,{useEffect,useLayoutEffect,useMemo,useRef,useState} from 'react';
import {applyCapacityDefaults,capacityBaselineKey,recordedTime,validateCapacityPlan} from './operationalValue.js';
import {buildWeeklyDemand,investigationOpportunity,opportunityBands,unprocessedIncidents,validateWeeklyDemand,weeklyDemandDefaults,weeklyDemandKey,weeklyDemandSource,weeklyOpportunityBands} from './unprocessedIncidents.js';

const hours=value=>value==null?'Unavailable':`${value<0?'-':''}${Math.abs(value).toLocaleString(undefined,{maximumFractionDigits:2})} h`;
const present=value=>value||'Not recorded';
const quantity=value=>value.toLocaleString(undefined,{maximumFractionDigits:2});

export function WeeklyDemandChart({report}){
  const maximum=Math.max(1,...report.rows.flatMap(row=>[row.target,row.observed]));
  return <div className="opportunity-sankey" role="region" aria-label="Weekly demand compared with observed completed workflows">
    <svg viewBox="0 0 1000 240" role="img" aria-labelledby="weekly-demand-title" aria-describedby="weekly-demand-description">
      <title id="weekly-demand-title">Weekly demand scenario versus observed completed workflow sessions</title>
      <desc id="weekly-demand-description">Two non-overlapping workflow cohorts. Brown bars show hypothetical weekly demand; green bars show saved, dated completed sessions. The gap is not proven unmet work.</desc>
      <rect x="16" y="12" width="14" height="14" fill="#a4593c"/><text x="38" y="24">Weekly demand scenario</text>
      <rect x="300" y="12" width="14" height="14" fill="#31594e"/><text x="322" y="24">Observed completed sessions</text>
      {report.rows.map((row,index)=>{
        const y=65+index*92;
        return <g key={row.id}>
          <text x="16" y={y} fontWeight="bold">{row.label}</text>
          <text x="16" y={y+23}>Gap to scenario: {quantity(row.gap)}</text>
          <rect x="300" y={y-10} width={480*row.target/maximum} height="16" fill="#a4593c"/>
          <text x="800" y={y+3}>{quantity(row.target)} expected / week</text>
          <rect x="300" y={y+16} width={480*row.observed/maximum} height="16" fill="#31594e"/>
          <text x="800" y={y+29}>{quantity(row.observed)} observed</text>
        </g>;
      })}
    </svg>
  </div>;
}

export function WeeklyDemand({data,onReport}){
  const storageKey=weeklyDemandKey(data);
  const [plan,setPlan]=useState(null),[draft,setDraft]=useState({...weeklyDemandDefaults});
  const [until,setUntil]=useState(''),[problem,setProblem]=useState(''),[message,setMessage]=useState('');
  useEffect(()=>{
    const time=recordedTime(data.sessionWindow?.until);
    setUntil(time==null?'':new Date(time).toISOString().slice(0,-1));
  },[data.sessionWindow?.until]);
  useEffect(()=>{
    setPlan(null);setDraft({...weeklyDemandDefaults});setProblem('');setMessage('');
    if(!storageKey){setProblem('Tenant identity is required to load and save weekly demand assumptions.');return}
    try {
      const raw=localStorage.getItem(storageKey);
      const saved=validateWeeklyDemand(raw==null?weeklyDemandDefaults:JSON.parse(raw));
      setPlan(saved);setDraft(saved);
    } catch(error){setProblem(`Could not load weekly demand assumptions: ${error.message} Save valid assumptions or restore the starting scenario to enable the comparison.`)}
  },[storageKey]);
  const calculation=useMemo(()=>{
    if(!plan)return {report:null,problem:''};
    try {return {report:buildWeeklyDemand(data,plan,`${until}Z`),problem:''}}
    catch(error){return {report:null,problem:error.message}}
  },[data,plan,until]);
  useEffect(()=>{onReport?.(calculation.report??null)},[onReport,calculation.report]);
  function save(event){
    event.preventDefault();setProblem('');setMessage('');
    try {
      if(!storageKey)throw Error('Tenant identity is required to save weekly demand assumptions.');
      const valid=validateWeeklyDemand(draft);
      localStorage.setItem(storageKey,JSON.stringify(valid));
      setPlan(valid);setDraft(valid);setMessage('Weekly demand assumptions saved in this browser for this tenant.');
    } catch(error){setProblem(`Could not save weekly demand assumptions: ${error.message}`)}
  }
  function reset(){
    setProblem('');setMessage('');
    try {
      if(!storageKey)throw Error('Tenant identity is required to reset weekly demand assumptions.');
      localStorage.removeItem(storageKey);
      setPlan({...weeklyDemandDefaults});setDraft({...weeklyDemandDefaults});setMessage('Published-workload starting scenario restored.');
    } catch(error){setProblem(`Could not reset weekly demand assumptions: ${error.message}`)}
  }
  const {report}=calculation;
  return <>
    {(problem||calculation.problem)&&<p role="alert">{problem||calculation.problem}</p>}
    {message&&<p role="status">{message}</p>}
    <details className="value-panel" aria-labelledby="weekly-demand-heading">
    <summary id="weekly-demand-heading">Weekly demand vs actual completed workflows</summary>
    <p>Compare a customer-editable workload scenario with saved completed workflow sessions. Counts are activity proxies, not unique articles, verified unmet work or earned savings.</p>
    <div className="capacity-inputs">
      <label>Seven days ending (UTC, exclusive)<input type="datetime-local" step="any" value={until} onChange={event=>setUntil(event.target.value)}/></label>
    </div>
    {report&&<>
      <p>Selected period: {report.since} to {report.until}, start inclusive and end exclusive. Perception source window: {present(data.sessionWindow?.since)} to {present(data.sessionWindow?.until)}. The default end follows Perception evidence, not the fresher Defender pull or today's date.</p>
      <p className="notice" role="note">{report.partial?'Partial or unknown Perception collection coverage. ':'Perception collection is marked complete for its source window. '}
        {!report.withinSourceWindow?'The selected period is not fully covered by the recorded Perception window. ':''}
        Saved workflow evidence may be incomplete. Observed counts are a lower bound; a gap does not prove that the work was not performed, manually or elsewhere.</p>
      <div className="value-grid">{report.rows.map(row=><div className="value-metric" key={row.id}>
        <h4>{row.label}</h4><strong>{quantity(row.observed)} / {quantity(row.target)}</strong>
        <p>Observed completed sessions / weekly demand scenario. Gap: {quantity(row.gap)}. {row.undated} otherwise qualifying sessions have no valid completion timestamp; {row.outsideWindow} fall outside this period.</p>
      </div>)}</div>
      <details><summary>Inspect weekly demand versus observed counts</summary><WeeklyDemandChart report={report}/></details>
      <details><summary>Inspect counted workflow sessions</summary>
        {report.rows.map(row=><section key={row.id}><h4>{row.label}</h4>{row.sessions.length?<ul>{row.sessions.map(session=><li key={session.sessionId}><code>{session.sessionId}</code> · {session.completedAt}</li>)}</ul>:<p>No dated completed workflow sessions observed in this period.</p>}</section>)}
      </details>
    </>}
    <details><summary>Weekly demand assumptions and source</summary>
      <p><a href={weeklyDemandSource} target="_blank" rel="noreferrer">Published practitioner scenario: Using Language Models for Threat Intelligence Triage at Scale</a> (accessed December 4, 2026) illustrates 250-3,750 incoming reports per working week for a hypothetical mid-sized team. This is not a measured industry average, a peer-reviewed benchmark or evidence every report requires assessment.</p>
      <p>Starting scenario: 250 incoming reports/week x 10% relevant = 25 standalone TI assessments/week; 25 x 20% requiring follow-up = 5 whole-threat investigations/week. The 10% relevance and 20% follow-up rates are illustrative planning assumptions, not research findings. Change them to match the customer's sources, sector, exposure and operating model.</p>
      {report&&<p>Applied scenario: {quantity(plan.incomingReports)} incoming reports/week x {quantity(plan.relevantPercent)}% = {quantity(report.rows[0].target)} TI assessments; x {quantity(plan.followUpPercent)}% = {quantity(report.rows[1].target)} follow-up investigations. Edited incoming volumes are customer assumptions, not values reported by the source.</p>}
      <form className="capacity-inputs" onSubmit={save}>
        {[['incomingReports','Incoming reports per week',1000000],['relevantPercent','Relevant reports (%)',100],['followUpPercent','Relevant reports requiring follow-up (%)',100]].map(([key,label,max])=><label key={key}>{label}<input type="number" min="0" max={max} step="any" required value={draft[key]} onChange={event=>{setDraft(current=>({...current,[key]:event.target.value}));setMessage('')}}/></label>)}
        <div className="data-actions"><button type="submit" className="action" disabled={!storageKey}>Save weekly assumptions</button><button type="button" className="action secondary" disabled={!storageKey} onClick={reset}>Restore starting scenario</button></div>
      </form>
      <p>Only saved/applied values drive the chart. Assumptions persist locally per tenant across refreshes; opening this view does not save defaults or start collection, agents or AI.</p>
      <p>Actuals require a saved succeeded session and a succeeded MainAgent run with a recognized TI-assessment or whole-threat workflow name and a valid recorded completion time. Each session counts once, using its earliest successful matching completion; retries, specialist steps and outputs do not multiply counts. A session with both workflow types counts only as a whole-threat investigation. Embedded TI steps are not additional standalone assessments. Failed/running sessions, unsupported workflows and specialist-only evidence do not qualify. Follow-up classification describes the workflow type, not a proven causal link to a particular article.</p>
      <p>The Sankey above converts only the gap to hypothetical hours using the same editable component time assumptions as Operational Value. One TI package is assumed per missing standalone assessment. Each missing whole-threat follow-up assumes one reconnaissance, detection-engineering and posture-prioritization package; TI effort is excluded from that follow-up rate. This package mix is a planning assumption, not observed required work. The inactive whole-threat bundle baseline is not used. Zero-saving components contribute no hours; a component modeling additional effort disables that forecast cohort rather than silently ignoring the cost.</p>
      <p>Weekly forecast hours and unlinked-incident inventory hours have separate subtotals and are not additive: their overlap and time scopes are not established. Neither is earned savings, and neither changes Operational Value. No monetary conversion is made.</p>
    </details>
    </details>
  </>;
}

export function OpportunitySankey({incidents,baseline,weekly=null,filterSummary=''}){
  const bands=useMemo(()=>opportunityBands(incidents,baseline),[incidents,baseline]);
  const frame=useRef(null);
  const [frameHeight,setFrameHeight]=useState(920);
  const lanes=[
    {id:'inventory',label:'Unlinked Defender incident inventory',bands,colors:['#a4593c','#896735','#76528a','#537b70']},
    {id:'weekly',label:'Weekly forecast gap - separate, non-additive opportunity',bands:weekly,colors:['#3e677d','#537b70','#76528a','#537b70']}
  ].filter(lane=>lane.bands?.totalHours<0);
  const gap=14,ink=lanes.length>1?90:140;
  let height=32;
  const plotted=lanes.map(lane=>{
    const scale=ink/-lane.bands.totalHours;
    const maximum=Math.max(...lane.bands.columns.map(column=>column.size)),top=height+30,labelY=height+16;
    const nodes=lane.bands.columns.map((column,index)=>{
      let y=top+(maximum-column.size)*gap/2;
      return new Map([...column].sort((a,b)=>b[1]-a[1]||a[0].localeCompare(b[0])).map(([key,weight])=>{
        const node={key,weight,x:10+index*275,y,height:weight*scale,inlet:0,outlet:0};
        y+=node.height+gap;return [key,node];
      }));
    });
    height+=-lane.bands.totalHours*scale+maximum*gap+44;
    return {...lane,nodes,labelY,scale};
  });
  height+=12;
  useLayoutEffect(()=>{
    const element=frame.current;
    if(!element)return;
    const fit=()=>{
      const top=element.getBoundingClientRect().top+window.scrollY;
      setFrameHeight(2*Math.max(100,Math.min(500,window.innerHeight-top-16)));
    };
    fit();
    const observer=new ResizeObserver(fit);
    observer.observe(element.closest('main')??element);
    window.addEventListener('resize',fit);
    return ()=>{observer.disconnect();window.removeEventListener('resize',fit)};
  },[plotted.length]);
  return <section className="value-panel" aria-labelledby="opportunity-sankey-heading">
    <h3 id="opportunity-sankey-heading">Untapped analyst-time opportunity</h3>
    <p>Hypothetical opportunity, not earned savings. {weekly&&<><strong>Separate subtotals, not an additive total.</strong> {weekly.partial||!weekly.withinSourceWindow?'Partial or uncovered Perception evidence; gaps are not proven unmet work. ':''}{weekly.totalHours===0?'Weekly forecast opportunity: 0 h. ':''}</>}{plotted.length>1&&<>Lanes are independently scaled for readability.</>}{filterSummary&&<> Active incident filters: {filterSummary}.</>}</p>
    {weekly?.problems.map(problem=><p role="alert" key={problem}>{problem}</p>)}
    {plotted.length>0?<div ref={frame} className="opportunity-sankey" role="region" aria-label="Untapped opportunity Sankey">
      <svg viewBox={`0 0 1100 ${height}`} style={{maxHeight:frameHeight}} preserveAspectRatio="xMinYMin meet" role="img" aria-labelledby="opportunity-sankey-title" aria-describedby="opportunity-sankey-description">
        <title id="opportunity-sankey-title">Incident inventory and weekly forecast time-saving opportunity</title>
        <desc id="opportunity-sankey-description">Band widths use the absolute magnitude of negative opportunity hours. Lanes are independently scaled for readability; widths cannot be compared between lanes. Labels retain negative signs. Inventory and forecast are separate, potentially overlapping scenarios, not an additive total or earned savings. Inventory uses one investigation package per incident, split across distinct saved categories. Forecast uses non-overlapping TI and follow-up component assumptions. Unknown and missing classifications remain separate.</desc>
        {['Severity / demand source','Defender category / work','Classification / model basis','Hypothetical missed savings'].map((label,index)=><text key={label} x={10+index*275} y="18" fontWeight="bold">{label}</text>)}
        {plotted.map(lane=><g key={lane.id} aria-label={lane.label}>
        <text x="10" y={lane.labelY} fontWeight="bold">{lane.label}{plotted.length>1?' (independent scale)':''}</text>
        <text x="1090" y={lane.labelY} textAnchor="end" fontWeight="bold">{hours(lane.bands.totalHours)}</text>
        {lane.bands.edges.map((edges,index)=>[...edges].map(([key,weight])=>{
          const [left,right]=JSON.parse(key),a=lane.nodes[index].get(left),b=lane.nodes[index+1].get(right);
          const bandHeight=weight*lane.scale,x=a.x+10,end=b.x,mid=(x+end)/2,y=a.y+a.outlet,z=b.y+b.inlet;
          a.outlet+=bandHeight;b.inlet+=bandHeight;
          return <path key={`${index}:${key}`} fill={lane.colors[index]} opacity=".32"
            d={`M${x},${y} C${mid},${y} ${mid},${z} ${end},${z} v${bandHeight} C${mid},${z+bandHeight} ${mid},${y+bandHeight} ${x},${y+bandHeight} Z`}>
            <title>{`${left} to ${right}: ${lane.id==='inventory'?`${quantity(weight/Math.abs(bands.perIncidentHours))} incident equivalents; `:''}${hours(-weight)} hypothetical ${lane.id==='weekly'?'weekly forecast opportunity':'missed savings'}`}</title>
          </path>;
        }))}
        {lane.nodes.map((column,index)=>[...column.values()].map(node=><g key={`${index}:${node.key}`}>
          <title>{`${node.key}: ${lane.id==='inventory'?`${quantity(node.weight/Math.abs(bands.perIncidentHours))} incident equivalents; `:''}${hours(-node.weight)}`}</title>
          <rect x={node.x} y={node.y} width="10" height={node.height} fill={lane.colors[index]}/>
          <text x={node.x+14} y={node.y+node.height/2+4} stroke="var(--panel, white)" strokeWidth="3" paintOrder="stroke">{index===3?'Missed savings':node.key.length>21?`${node.key.slice(0,20)}...`:node.key}</text>
          <text x={node.x+255} y={node.y+node.height/2+4} textAnchor="end" stroke="var(--panel, white)" strokeWidth="3" paintOrder="stroke">{hours(-node.weight)}</text>
        </g>))}
        </g>)}
      </svg>
    </div>:<p>{weekly?'No positive modeled opportunity is available to plot. Review the gap counts and time assumptions.':!incidents.length?'No incidents match this scope.':'A valid investigation baseline with positive modeled savings is required to plot negative opportunity.'}</p>}
    {bands&&incidents.length>0&&<details><summary>Inspect severity, category and classification flows</summary><div className="table-wrap"><table>
      <caption>Saved severity/category/classification paths and hypothetical opportunity across all filtered incidents</caption>
      <thead><tr><th>Severity</th><th>Defender category</th><th>Defender classification</th><th>Allocated incident equivalents</th><th>Estimated missed savings</th></tr></thead>
      <tbody>{bands.groups.map(group=><tr key={JSON.stringify([group.severity,group.category,group.classification])}><th>{group.severity}</th><td>{group.category}</td><td>{group.classification}</td><td>{group.count.toLocaleString(undefined,{maximumFractionDigits:2})}</td><td>{hours(group.hours)}</td></tr>)}</tbody>
      <tfoot><tr><th colSpan="3">Total</th><td>{bands.count.toLocaleString()}</td><td>{hours(bands.totalHours)}</td></tr></tfoot>
    </table></div></details>}
    {weekly&&<details><summary>Inspect weekly forecast hours and component assumptions</summary><div className="table-wrap"><table>
      <caption>Weekly forecast only; not added to incident inventory or earned savings</caption>
      <thead><tr><th>Demand gap</th><th>Assumed component</th><th>Packages</th><th>Manual / remaining human minutes</th><th>Forecast opportunity</th><th>Basis</th></tr></thead>
      <tbody>{weekly.groups.map(group=><tr key={group.workflowId}><th>{group.source}</th><td>{group.workflow}</td><td>{quantity(group.count)}</td><td>{group.baseline.manualMinutes} / {group.baseline.reviewMinutes}</td><td>{hours(group.hours)}</td><td>{group.baseline.source} Date: {group.baseline.date}</td></tr>)}</tbody>
      <tfoot><tr><th colSpan="4">Weekly forecast subtotal{weekly.problems.length?' (available modeled portion)':''}</th><td>{hours(weekly.totalHours)}</td><td>Potential overlap with inventory is unknown.</td></tr></tfoot>
    </table></div></details>}
    <details><summary>Scope, totals and chart interpretation</summary>
    <p><strong>{hours(bands?.totalHours)}</strong> inventory opportunity across {incidents.length.toLocaleString()} filtered incidents with no linked Perception session.</p>
    {weekly&&<p><strong>{hours(weekly.totalHours)}</strong> weekly forecast opportunity{weekly.problems.length?' (available modeled portion only)':''}, {weekly.since} to {weekly.until}. The forecast may overlap the incident inventory; compare labeled hours, not widths between independently scaled lanes.</p>}
    <p className="muted">Inventory uses saved Defender alert categories and incident classifications, not inferred techniques, Perception verdicts or independently verified truth. Repeated categories count once per incident; multiple distinct categories split its weight equally. Missing categories remain Not recorded. Allocated incident equivalents are fractional shares, not additional incidents. Unknown and not recorded classifications remain distinct. All classifications use the same per-incident assumption; false positives are not automatically proven avoidable work. Width uses magnitude because bands cannot be negative; the same opportunity passes through all stages without being added again. Search and severity filters apply only to the full incident cohort, independent of pagination; they do not change the separate weekly forecast. Each lane has its own hours scale and remains non-additive.</p>
    </details>
  </section>;
}

export default function UnprocessedIncidents({data,onConfigure}){
  const incidents=useMemo(()=>unprocessedIncidents(data.incidents||[],data),[data]);
  const [query,setQuery]=useState(''),[severity,setSeverity]=useState(''),[page,setPage]=useState(0),[selected,setSelected]=useState(null);
  const [capacityPlan,setCapacityPlan]=useState(null),[problem,setProblem]=useState(''),[weeklyReport,setWeeklyReport]=useState(null);
  const baseline=capacityPlan?.workflows.investigation??null;
  const weekly=useMemo(()=>weeklyOpportunityBands(weeklyReport,capacityPlan),[weeklyReport,capacityPlan]);
  const storageKey=capacityBaselineKey(data);
  useEffect(()=>{
    setCapacityPlan(null);setProblem('');
    if(!storageKey){setProblem('Tenant and collection-window identity are required to load the investigation baseline.');return}
    try {
      const raw=localStorage.getItem(storageKey);
      setCapacityPlan(applyCapacityDefaults(raw==null?null:validateCapacityPlan(JSON.parse(raw))));
    } catch(error){setProblem(`Could not load the investigation baseline: ${error.message}. Opportunity estimates are disabled. Review Workflow capacity scenarios in Operational Value.`)}
  },[storageKey]);
  const filtered=useMemo(()=>{
    const search=query.trim().toLowerCase();
    return incidents.filter(incident=>(!severity||(incident.severity||'Not recorded')===severity)&&
      (!search||[incident.id,incident.title].some(value=>String(value||'').toLowerCase().includes(search))));
  },[incidents,query,severity]);
  const total=investigationOpportunity(incidents,baseline),scope=investigationOpportunity(filtered,baseline);
  const pages=Math.max(1,Math.ceil(filtered.length/25)),current=Math.min(page,pages-1),visible=filtered.slice(current*25,current*25+25);
  const picked=visible.find(incident=>String(incident.id)===selected);
  return <section className="attack-evidence" aria-labelledby="unprocessed-heading">
    <h2 id="unprocessed-heading">Untapped value</h2>
    {problem&&<p role="alert">{problem}</p>}
    {baseline&&total.perIncidentHours==null&&<p role="alert">The investigation baseline has no positive modeled time saving. Negative missed-savings estimates are unavailable; additional human effort is not represented as a missed benefit.</p>}
    <OpportunitySankey incidents={filtered} baseline={baseline} weekly={weekly} filterSummary={[query.trim()&&`search: ${query.trim()}`,severity&&`severity: ${severity}`].filter(Boolean).join('; ')}/>
    <WeeklyDemand key={data.tenantId} data={data} onReport={setWeeklyReport}/>
    <details className="value-panel" aria-labelledby="untapped-context-heading">
    <summary id="untapped-context-heading">Scope and investigation assumptions</summary>
    <p>All unique incidents in this saved snapshot with no linked Perception session, including resolved incidents. A direct incident link or agent triage of even one linked alert excludes the entire incident, regardless of classification. Missing links do not prove that no work occurred. Snapshot: {present(data.asOf)}. No collection or agent execution is started here.</p>
    <div className="notice" aria-label="Untapped investigation value"><div>
      <strong>{incidents.length.toLocaleString()} incidents with no linked session</strong>
      <p><strong>{hours(total?.totalHours)} estimated missed investigation savings</strong> across this inventory. Filtered scope: <strong>{hours(scope?.totalHours)}</strong> across {filtered.length.toLocaleString()} incidents.</p>
      <p>Negative values represent hypothetical opportunity, not observed time lost, earned savings, a response delay or a deduction from Operational Value. Assumes one investigation package per incident, independent of alert count. This is a scenario, not a recommendation to investigate every incident or evidence they are all eligible for agents.</p>
    </div></div>
    {baseline&&<p>Per-incident scenario: -({baseline.manualMinutes} manual minutes − {baseline.reviewMinutes} remaining human minutes) / 60 = <strong>{hours(total.perIncidentHours)}</strong>. Baseline source: {baseline.source} Date: {baseline.date}. Existing investigation defaults/customer overrides are unchanged.</p>}
    </details>
    <details className="value-panel" aria-labelledby="untapped-incidents-heading">
    <summary id="untapped-incidents-heading">Incident filters and details{query.trim()||severity?' (filters active)':''}</summary>
    <button className="action secondary" onClick={onConfigure}>Review investigation assumptions in Operational Value</button>
    <div className="tools">
      <label className="search">Incident<input aria-label="Search unprocessed incidents" value={query} placeholder="Incident ID or title" onChange={event=>{setQuery(event.target.value);setPage(0);setSelected(null)}}/></label>
      <label className="select">Severity<select value={severity} onChange={event=>{setSeverity(event.target.value);setPage(0);setSelected(null)}}><option value="">All severities</option>{[...new Set(incidents.map(incident=>incident.severity||'Not recorded'))].sort().map(value=><option key={value}>{value}</option>)}</select></label>
    </div>
    <p>{filtered.length?`Showing ${current*25+1}–${Math.min((current+1)*25,filtered.length)} of ${filtered.length.toLocaleString()} incidents.`:'No incidents match this scope.'}</p>
    {visible.length>0&&<div className="table-wrap"><table><caption>Unlinked incidents and hypothetical missed savings; one investigation package per incident</caption><thead><tr><th>Incident</th><th>Severity</th><th>Saved status</th><th>Classification</th><th>Estimated missed savings</th></tr></thead><tbody>
      {visible.map(incident=><tr key={incident.id}><th><button className="attack-cell" onClick={()=>setSelected(String(incident.id))}>Incident #{incident.id}</button><br/>{present(incident.title)}</th><td>{present(incident.severity)}</td><td>{present(incident.status)}</td><td>{present(incident.classification)}</td><td>{hours(total?.perIncidentHours)}</td></tr>)}
    </tbody></table></div>}
    {pages>1&&<div className="pager"><button disabled={!current} onClick={()=>{setPage(current-1);setSelected(null)}}>Previous incidents</button><span>{current+1} / {pages}</span><button disabled={current+1>=pages} onClick={()=>{setPage(current+1);setSelected(null)}}>Next incidents</button></div>}
    {picked&&<section className="value-panel" aria-label="Selected unprocessed incident">
      <h3>Incident #{picked.id} · {present(picked.title)}</h3>
      <p>Created: {present(picked.createdDateTime)} · Status: {present(picked.status)} · Severity: {present(picked.severity)}</p>
      <p>Defender alert categories: {[...new Set((picked.alerts||[]).map(alert=>alert.category).filter(Boolean))].join(', ')||'Not recorded'}</p>
      <p>No linked Perception session is recorded. No agent assessment or outcome is inferred.</p>
      <p>Hypothetical investigation opportunity: {hours(total?.perIncidentHours)}. This incident's actual required effort and suitability for an agent are unknown.</p>
    </section>}
    </details>
  </section>;
}

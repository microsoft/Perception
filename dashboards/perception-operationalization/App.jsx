import React, {useEffect, useMemo, useRef, useState} from 'react';
import {createRoot} from 'react-dom/client';
import {Activity, ArrowRight, ChevronLeft, ChevronRight, GitCompareArrows, Search, Settings, ShieldCheck} from 'lucide-react';
import {gsap} from 'gsap';
import './index.css';
import FoundrySettings from './FoundrySettings.jsx';
import BehaviorAnalysis,{AnalysisContext,useAnalysisStatus} from './BehaviorAnalysis.jsx';
import DataControl from './DataControl.jsx';
import OutcomeMap from './OutcomeMap.jsx';
import Readiness from './Readiness.jsx';
import OperationalValue from './OperationalValue.jsx';
import {triageCounts} from './triageCounts.js';
import AgentReview from './AgentReview.jsx';
import {renderSankey} from './behavior/sankey.js';
import perceptionLogo from './assets/perception-logo.png';

const AttackEvidence=React.lazy(()=>import('./AttackEvidence.jsx').catch(error=>({
  default:()=> <p role="alert" className="empty">Could not load ATT&CK evidence: {error.message}. Reload the page to retry.</p>
})));
const UnprocessedIncidents=React.lazy(()=>import('./UnprocessedIncidents.jsx').catch(error=>({
  default:()=> <p role="alert" className="empty">Could not load unprocessed incidents: {error.message}. Reload the page to retry.</p>
})));

const views = {
  outcomes: {name:'Work & Outcomes', icon:GitCompareArrows, source:'Investigation comparison', intro:'Compare the Defender record with what Perception reported for the same investigation.'},
  behavior: {name:'Agent Behavior Analysis', icon:Activity, source:'Perception', intro:'Review execution anomalies and report alignment with the requested task. Saved reports are not conversation or tool traces.'},
  readiness: {name:'Emerging Threat Readiness',icon:ShieldCheck,source:'Threat response',intro:'Review preparedness, follow the first 72 hours and separate agent findings from verified protection.'},
  settings: {name:'Data & Settings',icon:Settings,source:'Workspace setup',intro:'Manage collection, review source coverage and configure optional Foundry analysis.'}
};
const present = x => x == null || x === '' ? 'Not recorded' : String(x);
const num = x => x.toLocaleString();
function readRoute() {
  const [key,qs] = location.hash.slice(1).split('?');
  return {key:Object.hasOwn(views,key) ? key : 'outcomes', scope:key==='outcomes' ? new URLSearchParams(qs).get('incident') || '' : ''};
}
function path(key,scope) {return `#${key}${scope ? '?incident='+encodeURIComponent(scope) : ''}`}
function Field({label,value}) {return <div className="field"><dt>{label}</dt><dd>{present(value)}</dd></div>}
function Empty({children}) {return <p className="empty">{children}</p>}
function Masthead({view,data,reviewMode}) {
  const content=data?.behaviorAnalysis?.scope==='saved-content';
  return <header className="mast">
    <div className="eyebrow">Workspace &nbsp;/&nbsp; {view.source}</div>
    <h1>{view.name}</h1><p>{view.intro}</p>
    {view===views.behavior
      ? <div className="stamp">{data ? reviewMode?`${num(data.agentReview?.rows.length||0)} saved agent runs. Local checks and optional report reviews are separate. No automatic AI calls.`:`Saved ${content?'content':'behavior'} report: ${num(data.runs.length)} ${content?'content records':'runs'} across ${num(new Set(data.runs.map(r=>r.sessionId).filter(Boolean)).size)} sessions. Collection does not automatically rerun AI analysis.` : 'Loading saved behavior report…'}</div>
      : null}
    {view===views.behavior && !reviewMode && data && <p className="muted">{data.behaviorAnalysis?.generatedAt
      ? `${data.behaviorAnalysis.historical?'Historical report — not a current collection. ':''}Analysis generated ${data.behaviorAnalysis.generatedAt}${data.behaviorAnalysis.deepAnalysisAt?`. Deeper analysis of that saved cohort generated ${data.behaviorAnalysis.deepAnalysisAt}`:''}${data.behaviorAnalysis.evidence ? ` from ${data.behaviorAnalysis.evidence.source}${content?', using available saved content, not a dated run cohort':data.behaviorAnalysis.evidence.since && data.behaviorAnalysis.evidence.until?`, covering ${data.behaviorAnalysis.evidence.since} to ${data.behaviorAnalysis.evidence.until}`:''}${data.behaviorAnalysis.evidence.partial?' (partial source coverage)':''}` : ''}.`
      : 'The saved analysis has no recorded generation date. Run fresh AI analysis to establish its source and coverage.'}</p>}
    {view===views.behavior && !reviewMode && data?.behaviorAnalysis?.savedContent && <p className="muted">The separate {num(data.behaviorAnalysis.savedContent.recordCount)}-record content analysis is preserved; it is not a behavioral baseline.</p>}
  </header>
}
function alertOutcome(row) {
  if(!row.triageAlertIds?.length || !row.triageOutcome)return null;
  return /^(true positive|false positive|benign positive)$/i.test(row.triageOutcome)
    ? `Alert classified as ${row.triageOutcome}` : `Alert triage: ${row.triageOutcome}`;
}
function Comparison({row}) {
  const outcome=alertOutcome(row);
  return <>
    {outcome&&<><p className="eyebrow">Perception outcome</p><h3 className="verdict">{outcome}</h3></>}
    <p className="eyebrow">{outcome?'Incident comparison verdict':'Recorded verdict'}</p><h3 className="verdict">{present(row.verdict)}</h3>
    <p>{present(row.rationale)}</p>
    <div className="table-wrap"><table><caption>Investigation comparison</caption><thead><tr><th>Field</th><th>Defender</th><th>Perception</th></tr></thead><tbody>
      {['Status','Severity','Classification','Determination'].map(k=><tr key={k}><th>{k}</th><td>{present(row['defender'+k])}</td><td>{present(row['perception'+k])}</td></tr>)}
    </tbody></table></div>
    <dl className="fields"><Field label="Session" value={row.sessionId}/><Field label="Run lifecycle / session state" value={row.state}/></dl>
    <div className="notice"><ShieldCheck size={18}/><p>A matching disposition or completed session is not independent verification of remediation. Verify closure against the authoritative case record.</p></div>
  </>
}
function Work({row}) {
  return <>
    <dl className="fields"><Field label="Perception session" value={row.sessionId}/><Field label="Session state" value={row.state}/><Field label="Defender incident status" value={row.status}/></dl>
    <h3>Outcome evidence</h3><p>{row.count ? `${row.count} saved investigation comparison${row.count===1?'':'s'} for this session and incident.` : 'No investigation comparison was retained for this session and incident.'}</p>
    <p className="muted">Session state records execution, not whether remediation worked. Independent outcome verification is not supplied by these records.</p>
    {row.count>0 && <a className="action" href={path('outcomes',row.incidentId)}>Compare investigations for this incident <ArrowRight size={16}/></a>}
  </>
}
function Behavior({row,content}) {
  return <>
    {content ? <dl className="fields"><Field label="Analysis scope" value="Saved content only; baseline not assessed"/><Field label="Source coverage" value={row.metadataOnly?'Titles / linked-incident metadata only':'Saved session detail'}/><Field label="Content truncated for model" value={row.contentTruncated?'Yes':'No'}/></dl>
      : <dl className="fields"><Field label="Baseline assessment" value={row.driftStatus}/><Field label="Deviation score" value={row.driftScore}/><Field label="Run state" value={row.state}/><Field label="Evidence completeness" value={row.evidenceComplete===true?'Complete':row.evidenceComplete===false?'Incomplete':null}/></dl>}
    <h3>{content?'Content topic':'Observed theme'}</h3><p>{present(row.theme)}</p>
    <ul>{row.keyAspects?.map((aspect,i)=><li key={i}>{aspect}</li>)}</ul>
    {!content && <><dl className="fields"><Field label="Run date" value={row.createdAt}/><Field label="Earlier agent runs" value={row.baselineRunCount}/><Field label="Messages" value={row.messageCount}/><Field label="Duration (ms)" value={row.durationMs}/><Field label="Tool authors" value={row.toolAuthors?.join(', ')}/></dl>
      <h3>Deviation signals</h3><ul>{row.driftSignals?.map((signal,i)=><li key={i}>{signal}</li>)}</ul>
      {row.flagTags?.length>0 && <p className="muted">Review reasons: {row.flagTags.join(', ')}</p>}
      {row.metrics && <dl className="fields"><Field label="Theme novelty" value={row.metrics.themeNovelty ?? row.metrics.topicNovelty}/><Field label="Tool novelty" value={row.metrics.toolNovelty}/><Field label="Volume anomaly" value={row.metrics.volumeAnomaly}/></dl>}</>}
    <h3>Assessment scope / rationale</h3><p>{present(row.explanation)}</p>
    <dl className="fields"><Field label="Session ID" value={row.sessionId}/><Field label={content?'Content record ID':'Run ID'} value={row.id}/></dl>
    <p className="muted">{content?'Content topics do not establish agent actions, conversation details, outcomes or behavioral drift.':'Deviation describes behavior relative to the saved baseline. It is not a threat verdict.'}</p>
  </>
}
function AgentProfiles({profiles,rows,onPick}) {
  const cards=profiles.map(profile=>({profile,runs:rows.filter(r=>r.agentKey===profile.agent)})).filter(card=>card.runs.length);
  if(!cards.length)return null;
  return <section className="agent-profiles" aria-label="Agent behavior profiles"><h2>Agent behavior profiles <small>{cards.length}</small></h2><p className="muted">Overview and statistics describe the full saved cohort. Contributing runs below follow the current search and agent filter.</p>
    <div className="profile-grid">{cards.map(({profile:p,runs})=><article className="agent-profile" key={p.agent}>
      <h3>{p.agent}</h3><p>{p.thematicProfile?.overview || 'No thematic overview retained.'}</p>
      <dl className="fields"><Field label="Runs" value={p.runCount}/><Field label="Scored" value={p.scoredRunCount}/><Field label="Review / high deviation" value={p.flaggedRunCount}/><Field label="High deviation" value={p.highDeviationRunCount}/></dl>
      <p className="muted">Average deviation: {p.averageDriftScore==null?'Not scored':`${p.averageDriftScore} / 100`}</p>
      {p.averageDriftScore!=null && <meter aria-label={`${p.agent} average deviation`} min="0" max="100" value={p.averageDriftScore}/>}
      <ul className="profile-themes">{p.thematicProfile?.themes?.map(theme=><li key={theme.name}><strong>{theme.name} <small>{theme.runCount} runs</small></strong><p>{theme.description}</p></li>)}</ul>
      <details><summary>Contributing runs ({runs.length})</summary><ul className="profile-runs">{runs.map(run=><li key={run.id}><button onClick={()=>onPick(run)}><strong>{run.title || run.theme}</strong><span>{run.driftStatus} · {run.createdAt}</span>{run.flagTags?.length>0 && <span>{run.flagTags.join(', ')}</span>}</button></li>)}</ul></details>
    </article>)}</div>
  </section>
}
function BehaviorFlow({rows,onPick,content}) {
  const svg=useRef(null);
  useEffect(()=>{
    if (!rows.length) return;
    const runs=rows.map(r=>({row:r,agent:r.agentKey||r.agent||'Unknown agent',analysis:{themeTags:r.themeTags,topicTheme:r.theme,driftStatus:r.driftStatus}}));
    const agents=[...new Set(runs.map(r=>r.agent))].sort().map(agent=>({agent}));
    renderSankey(svg.current,{agents,runs,analysisScope:content?'saved-content':'runs'},run=>onPick(run.row));
  },[rows,onPick,content]);
  if (!rows.length) return null;
  return <section className="behavior-flow"><h3>{content?'Topics in saved content':'Behavior of analyzed runs'}</h3><p>{content?'Path width counts saved session content records, not agent executions. Baseline deviation is not assessed. Select a path to inspect its content topic and limitations.':'Path width counts matching runs, not all sessions. “Baseline-building” means there is not yet enough history for a baseline judgment; it is not an outlier finding. Select a path to inspect a contributing run.'}</p>
    <div className="chart-scroll"><svg ref={svg} role="group" aria-label={content?'Saved source to content topic to analysis scope':'Agent to conversation theme to baseline assessment'}/></div></section>
}
function Desk({data,tab,scope,work=false}) {
  const content=data.behaviorAnalysis?.scope==='saved-content';
  const [query,setQuery]=useState(''), [filter,setFilter]=useState(''), [page,setPage]=useState(0), [picked,setPicked]=useState(null);
  const workRows=useMemo(()=>{
    if(!work)return [];
    const counts=new Map();
    for(const c of data.comparisons){const k=JSON.stringify([String(c.incidentId),c.sessionId]);counts.set(k,(counts.get(k)||0)+1)}
    return data.incidents.flatMap(i=>i.sessions.map(s=>{
      const count=counts.get(JSON.stringify([String(i.id),s.id]))||0;
      return {title:s.title||i.title,incidentId:i.id,sessionId:s.id,status:i.status,state:s.state,count,coverage:count?'Comparison retained':'No comparison retained'};
    }));
  },[data,work]);
  const config=work?{rows:workRows,group:'coverage',label:'Comparison coverage',noun:'linked sessions',key:r=>r.title,sub:r=>`Incident ${r.incidentId}`,detail:Work}:{
    outcomes:{rows:data.comparisons,group:'verdict',label:'Verdict',noun:'comparisons',key:r=>r.title,sub:r=>`Incident ${r.incidentId}`,detail:Comparison},
    behavior:{rows:data.runs,group:'agent',label:content?'Source':'Agent',noun:content?'content records':'runs',key:r=>r.agent,sub:r=>r.theme,detail:Behavior}
  }[tab];
  const {group,noun,detail:Detail}=config;
  const cohort=useMemo(()=>scope && tab==='outcomes' ? config.rows.filter(r=>String(r.incidentId)===scope) : config.rows,[scope,tab,config.rows]);
  const choices=useMemo(()=>[...new Set(cohort.map(r=>present(r[group])))].sort(),[cohort,group]);
  const rows=useMemo(()=>{
    const q=query.trim().toLowerCase();
    return cohort.filter(r=>(!filter || present(r[group])===filter) && (!q || [r.id,r.incidentId,r.sessionId,r.title,r.agent,r.theme,r.status,r.verdict,r.driftStatus,...(r.alerts||[]).flatMap(a=>[a.id,a.title]),...(r.sessions||[]).flatMap(s=>[s.id,s.title])].some(v=>v!=null && String(v).toLowerCase().includes(q))));
  },[cohort,filter,query,group]);
  const visible=rows.slice(page*12,page*12+12), row=visible.includes(picked)?picked:visible[0];
  const triage=useMemo(()=>tab==='outcomes'&&!work?triageCounts(rows):null,[tab,work,rows]);
  const inspectFlow=React.useCallback(r=>{
    setPage(Math.floor(rows.indexOf(r)/12));setPicked(r);
    requestAnimationFrame(()=>document.querySelector('.inspector')?.focus());
  },[rows]);
  function reset(fn,value){fn(value); setPage(0);setPicked(null)}
  return <>
    <div className="desk-heading"><div><span className="eyebrow">Evidence index</span><h2>{work?'Linked investigation work':tab==='outcomes'?'Investigation comparisons':content?'Saved content':'Agent runs'}</h2></div>
    <span className="count">{num(cohort.length)} {noun}</span></div>
    {scope && tab==='outcomes' && <p className="scope">Incident {scope} <a href="#outcomes">Show all comparisons</a></p>}
    <div className="tools"><label className="search"><Search size={17}/><input aria-label={`Search ${noun}`} placeholder={`Search ${noun} by name or ID`} value={query} onChange={e=>reset(setQuery,e.target.value)}/></label>
      <label className="select">{config.label}<select value={filter} onChange={e=>reset(setFilter,e.target.value)}><option value="">All</option>{choices.map(v=><option key={v}>{v}</option>)}</select></label></div>
    {triage&&<section className="value-panel" aria-label="Triage alert outcomes"><h3>Triage alert outcomes</h3>
      <dl className="fields"><Field label="Linked alerts" value={num(triage.total)}/><Field label="False positive" value={num(triage.falsePositive)}/><Field label="True positive" value={num(triage.truePositive)}/><Field label="No conclusion" value={num(triage.noConclusion)}/>{triage.benignPositive>0&&<Field label="Benign positive" value={num(triage.benignPositive)}/>}</dl>
      <p className="muted">Each linked alert counts once across the matching comparisons. No conclusion means no definitive saved classification or conflicting classifications.</p>
    </section>}
    {tab==='behavior' && <><BehaviorFlow rows={rows} onPick={inspectFlow} content={content}/>{!content && <AgentProfiles profiles={data.behaviorAnalysis?.profiles || []} rows={rows} onPick={inspectFlow}/>}</>}
    <div className="desk"><section className="queue" aria-label="Matching records">
      <div className="section-label">Results <span>{num(rows.length)}</span></div>
      {visible.map((r,i)=><button className={'item '+(row===r?'selected':'')} key={`${page}-${i}`} onClick={()=>setPicked(r)} aria-pressed={row===r}><span className="item-meta">{tab==='behavior'?present(r.driftStatus):config.sub(r)}</span><strong>{present(config.key(r))}</strong><span className="item-foot">{(triage&&alertOutcome(r))??present(tab==='behavior'?r.theme:r[group])}</span></button>)}
      {!rows.length && <Empty>{cohort.length?'No records match these filters.':`No ${noun} retained in this scope.`}</Empty>}
      {rows.length>12 && <div className="pager"><button aria-label="Previous page" disabled={!page} onClick={()=>setPage(page-1)}><ChevronLeft/></button><span>{page+1} / {Math.ceil(rows.length/12)}</span><button aria-label="Next page" disabled={(page+1)*12>=rows.length} onClick={()=>setPage(page+1)}><ChevronRight/></button></div>}
    </section>
    <section className="inspector" tabIndex="-1" aria-label="Selected record">{row ? <>
      <div className="eyebrow">{tab==='behavior'?(content?'Saved-content analysis':'Run analysis'):`Defender incident ${row.incidentId??row.id}`}</div><h2>{present(config.key(row))}</h2><Detail row={row} content={content}/>
      </>:<Empty>No record selected.</Empty>}</section></div>
  </>
}
function App(){
  const [route,setRoute]=useState(readRoute),[data,setData]=useState(null),[error,setError]=useState('');
  const [work,setWork]=useState('map');
  const [behaviorView,setBehaviorView]=useState('review');
  const [publication,setPublication]=useState('');
  const analysis=useAnalysisStatus(setPublication);
  const isSettings=route.key==='settings';
  useEffect(()=>{
    if(data?.requiresSetup&&!location.hash)location.replace('#settings');
  },[data?.requiresSetup]);
  const main=useRef(null);
  useEffect(()=>{const cb=()=>{setRoute(readRoute());setWork('map')};addEventListener('hashchange',cb);return ()=>removeEventListener('hashchange',cb)},[]);
  useEffect(()=>{const c=new AbortController(); fetch('/api/workspace',{signal:c.signal}).then(r=>{if(!r.ok)throw Error(`HTTP ${r.status}`);return r.json()}).then(d=>{setData(d);setError('')}).catch(e=>{if(e.name!=='AbortError')setError(e.message)});return ()=>c.abort()},[publication]);
  useEffect(()=>{if(matchMedia('(prefers-reduced-motion: reduce)').matches)return;const ctx=gsap.context(()=>gsap.from('.mast h1',{y:8,opacity:0,duration:.32,ease:'power3.out',clearProps:'all'}),main);return ()=>ctx.revert()},[route.key]);
  const view=views[route.key];
  return <div className="shell"><a className="skip" href="#main" onClick={e=>{e.preventDefault();main.current.focus()}}>Skip to workspace</a>
    <div className="top"><div className="brand"><img src={perceptionLogo} alt="" width="32" height="32"/> Perception <span>Operationalization Dashboard</span></div><span className="edition">LOCAL &nbsp;/&nbsp; v01</span></div>
    <aside className="rail"><div className="rail-title">Workspace</div>
      <nav aria-label="Workspace views">{Object.entries(views).map(([k,v])=><a key={k} href={path(k)} aria-current={route.key===k?'page':undefined}><v.icon aria-hidden="true" size={17}/>{v.name}</a>)}</nav>
    </aside>
    <main ref={main} tabIndex="-1" id="main"><Masthead view={view} data={data} reviewMode={route.key==='behavior'&&behaviorView==='review'}/>
      <AnalysisContext.Provider value={analysis}>
      <DataControl onPublished={setPublication} showSettings={isSettings} data={data} analysis={analysis}/>
      {isSettings&&<FoundrySettings><BehaviorAnalysis signInOnly/></FoundrySettings>}
      {route.key==='behavior' && <BehaviorAnalysis onPublished={setPublication} hasProfiles={data ? !!data.behaviorAnalysis?.profiles?.length : undefined}/>}
      {error?<div role="alert" className="empty">Could not load the workspace: {error}. Restart the local app and reload.</div>:!data?<p role="status">Loading saved evidence...</p>:<>
        {route.key==='outcomes' && !route.scope && <div className="modes" aria-label="Work and outcomes sections">
          <button aria-pressed={work==='map'} onClick={()=>setWork('map')}>Intake to outcome map</button>
          <button aria-pressed={work==='attack'} onClick={()=>setWork('attack')}>ATT&CK evidence</button>
          <button aria-pressed={!work} onClick={()=>setWork(false)}>Defender comparison</button>
          <button aria-pressed={work==='value'} onClick={()=>setWork('value')}>Operational Value</button>
          <button aria-pressed={work==='unprocessed'} onClick={()=>setWork('unprocessed')}>Untapped value</button>
        </div>}
        {route.key==='behavior'&&<div className="modes" aria-label="Agent analysis views"><button aria-pressed={behaviorView==='review'} onClick={()=>setBehaviorView('review')}>Off-track review</button><button aria-pressed={behaviorView==='previous'} onClick={()=>setBehaviorView('previous')}>Previous topic / profile analyses</button></div>}
        {isSettings?null:route.key==='readiness'?<Readiness data={data} key={data.tenantId}/>:
        route.key==='behavior'&&behaviorView==='review'?<AgentReview review={data.agentReview}/>:route.key==='outcomes' && !route.scope && work==='unprocessed'?<React.Suspense fallback={<p role="status">Loading unprocessed incidents...</p>}><UnprocessedIncidents data={data} onConfigure={()=>setWork('value')}/></React.Suspense>:route.key==='outcomes' && !route.scope && work==='map'?<OutcomeMap data={data} onPublished={setPublication}/>:route.key==='outcomes' && !route.scope && work==='attack'?<React.Suspense fallback={<p role="status">Loading bundled ATT&CK evidence view...</p>}><AttackEvidence data={data}/></React.Suspense>:route.key==='outcomes' && !route.scope && work==='value'?<OperationalValue data={data} onPublished={setPublication}/>:<Desk key={route.key+':'+route.scope+':'+work} tab={route.key} scope={route.scope} data={data} work={route.key==='outcomes' && work===true}/>}
        <details><summary>Scope and evidence coverage</summary><ul>{data.notes.map((s,i)=><li key={i}>{s}</li>)}</ul></details>
      </>}
      </AnalysisContext.Provider>
    </main><footer>Perception Operationalization Dashboard <span>Saved evidence &nbsp;/&nbsp; Read-only</span></footer></div>
}
createRoot(document.getElementById('root')).render(<App/>);

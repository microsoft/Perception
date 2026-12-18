import React,{useLayoutEffect,useMemo,useRef,useState} from 'react';
import {buildOutcomeMap,outcomeBands,outcomeCoverage,outcomeLabel,roles,flows} from './outcomeMap.js';
import BehaviorAnalysis from './BehaviorAnalysis.jsx';
import ReportCitation from './ReportCitation.jsx';

function OutcomeSankey({paths}){
  const {columns,edges}=useMemo(()=>outcomeBands(paths),[paths]);
  const frame=useRef(null);
  const [frameHeight,setFrameHeight]=useState(320);
  useLayoutEffect(()=>{
    if(!frame.current)return;
    const fit=()=>{
      const top=frame.current.getBoundingClientRect().top+window.scrollY;
      setFrameHeight(Math.max(100,Math.min(560,window.innerHeight-top-16)));
    };
    fit();
    const observer=new ResizeObserver(fit);
    observer.observe(document.querySelector('main'));
    window.addEventListener('resize',fit);
    return ()=>{observer.disconnect();window.removeEventListener('resize',fit)};
  },[paths.length]);
  if(!paths.length)return null;
  const gap=24,top=40,ink=245,scale=ink/paths.length;
  const maxNodes=Math.max(...columns.map(c=>c.size)),height=top+ink+maxNodes*gap+24;
  const colors=['#355c54','#916039','#33647a','#68576c'];
  const nodes=columns.map((c,k)=>{
    let y=top+(maxNodes-c.size)*gap/2;
    return new Map([...c].sort((a,b)=>b[1]-a[1]||a[0].localeCompare(b[0])).map(([label,n])=>{
      const node={x:10+k*285,y,h:n*scale,n,label,inlet:0,outlet:0};y+=node.h+gap;return [label,node];
    }));
  });
  return <figure className="outcome-figure">
    <div ref={frame} className="outcome-chart" style={{height:frameHeight}}><svg role="img" aria-label={`Intake to outcome Sankey for ${paths.length} saved paths`} viewBox={`0 0 1140 ${height}`} preserveAspectRatio="xMinYMin meet">
      {['Intake objective','Threat category','Workstream','Outcome / evidence coverage'].map((s,k)=><text key={s} x={10+k*285} y={18} fontSize="15" fontWeight="bold">{s}</text>)}
      {edges.map((e,k)=>[...e].map(([key,n])=>{
        const [left,right]=JSON.parse(key),a=nodes[k].get(left),b=nodes[k+1].get(right);
        const h=n*scale,x=a.x+8,end=b.x,mid=(x+end)/2,y=a.y+a.outlet,z=b.y+b.inlet;
        a.outlet+=h;b.inlet+=h;
        return <path key={k+key} fill={colors[k]} opacity=".32" d={`M${x},${y} C${mid},${y} ${mid},${z} ${end},${z} v${h} C${mid},${z+h} ${mid},${y+h} ${x},${y+h} Z`}><title>{left} → {right}: {n} paths</title></path>
      }))}
      {nodes.map((col,k)=>[...col.values()].map(v=><g key={k+v.label}><title>{v.label}: {v.n} paths</title>
        <rect x={v.x} y={v.y} width="8" height={Math.max(.6,v.h)} fill={colors[k]}/>
        <text x={v.x+12} y={v.y+v.h/2+4} fontSize="12" stroke="white" strokeWidth="3" paintOrder="stroke">{v.label.length>28?v.label.slice(0,27)+'…':v.label} · {v.n}</text>
      </g>))}
    </svg></div><figcaption>Band width counts saved paths. Multiple categories on one incident are grouped together so the path counts only once.</figcaption></figure>
}

export default function OutcomeMap({data,onPublished}){
  const {paths,unmapped,orchestration}=useMemo(()=>{
    const paths=[];let unmapped=0,orchestration=0;
    for(const p of buildOutcomeMap(data)){
      if(p.orchestrationOnly)orchestration++;
      else if(flows.includes(p.intake))paths.push(p);
      else unmapped++;
    }
    return {paths,unmapped,orchestration};
  },[data]);
  const [flow,setFlow]=useState(''),[outcome,setOutcome]=useState(''),[coverage,setCoverage]=useState(''),[page,setPage]=useState(0);
  const counts=useMemo(()=>{const m=new Map();for(const p of paths)m.set(p.intake,(m.get(p.intake)||0)+1);return m},[paths]);
  const coverageCounts=useMemo(()=>{
    const groups=new Map();
    for(const p of paths){const c=outcomeCoverage(p);const prior=groups.get(c.key);groups.set(c.key,{...c,count:(prior?.count||0)+1})}
    return [...groups.values()];
  },[paths]);
  const filtered=useMemo(()=>paths.filter(p=>(!flow||p.intake===flow)&&(!outcome||p.deliverables.some(item=>item.agent===outcome))&&(!coverage||outcomeCoverage(p).key===coverage)),[paths,flow,outcome,coverage]);
  const pages=Math.max(1,Math.ceil(filtered.length/8)),current=Math.min(page,pages-1);
  return <section className="outcome-map" aria-label="Intake to outcome map"><h2>Intake to outcome map</h2>
    <div className="tools"><label className="select">Intake <select value={flow} onChange={e=>{setFlow(e.target.value);setPage(0)}}>
      <option value="">All mapped paths ({paths.length})</option>{flows.map(type=><option key={type} value={type}>{type} ({counts.get(type)||0})</option>)}</select></label>
      <label className="select">Recorded outcome <select value={outcome} onChange={e=>{setOutcome(e.target.value);setPage(0)}}><option value="">All outcomes</option><option value="Detection Authoring">Detection proposals</option><option value="Posture Prioritization">Remediation recommendations</option><option value="Threat Intelligence">Intelligence assessments</option><option value="Recon">Reconnaissance findings</option></select></label>
      <label className="select">Evidence coverage <select value={coverage} onChange={e=>{setCoverage(e.target.value);setPage(0)}}><option value="">All evidence coverage</option>{coverageCounts.map(c=><option key={c.key} value={c.key}>{c.label} ({c.count})</option>)}</select></label></div>
    {!filtered.length && <p>No saved session paths in this scope.</p>}
    <OutcomeSankey paths={filtered}/>
    <p className="muted">Coverage: {paths.length.toLocaleString()} mapped paths. Outside the chart: {unmapped.toLocaleString()} without a supported intake and {orchestration.toLocaleString()} orchestration-only paths.</p>
    {coverageCounts.length>0&&<p className="muted">Evidence coverage is separate from results: {coverageCounts.map(c=>`${c.label}: ${c.count}`).join('; ')}. These are saved-snapshot states, not live session status. Missing reports or unclassified reports do not mean no work was done.</p>}
    <p className="muted">Threat-led categories come from the explicitly named profile in the saved session title; the target is retained below. These are profile types, not inferred Defender tactics. Linked paths are ordered by Defender incident severity; unlinked sessions follow.</p>
    {filtered.length>0 && <details><summary>Inspect contributing paths by incident severity</summary>
    {filtered.slice(current*8,current*8+8).map(p=><article className="outcome-path" key={p.key}>
      <div><small>Intake objective</small><strong>{p.intake}</strong><span>{p.title||'Unnamed session'}</span><code>{p.session}</code>{p.analysisOnly && <span className="muted">{p.reportOnly?'Saved session-report source':`${p.analysisHistorical?'Historical':'Saved'} run-analysis source`}</span>}</div>
      <span aria-hidden="true">→</span>
      <div><small>Threat category</small><strong>{p.category}</strong>{p.threatTarget && <><span>{p.threatTarget}</span><span className="muted">Source: saved session title</span></>}{p.id && <><a href={'#outcomes?incident='+encodeURIComponent(p.id)}>Incident #{p.id}</a><span>Incident severity: {p.severity}</span>{p.intake==='threat-led' && <span>Defender category: {p.incidentCategory}</span>}</>}</div>
      <span aria-hidden="true">→</span>
      <div><small>Workstream · agent</small>{p.agents.length?p.agents.map(name=><span key={name}><strong>{roles[name][0]} · {name}</strong>{roles[name][1]}</span>):<span>{p.deliverables.some(item=>item.source==='report')?`${[...new Set(p.deliverables.filter(item=>item.source==='report').map(item=>item.workstream))].join(' + ')} report outputs; individual agent not recorded`:'Workstream not recorded'}</span>}</div>
      <span aria-hidden="true">→</span>
      <div><small>Recorded outcome</small>{p.intake==='alert-led' && <><strong>Incident: {p.incidentStatus||'Not recorded'}</strong><span>Alert status: {p.alerts.length?Object.entries(p.alerts.reduce((m,a)=>{const k=a.status||'Unknown';m[k]=(m[k]||0)+1;return m},Object.create(null))).map(([s,n])=>`${s} (${n})`).join(', '):'No saved alerts'}</span></>}
        {p.assessment && <span>Session assessment: {p.assessment}</span>}
        {p.deliverables.map(item=>item.source==='report'?<section key={JSON.stringify([item.runId,item.agent])}>
          <strong>{item.title}</strong><span>{item.kind} · {item.status==='reported-implemented'?'Implementation reported (not independently verified)':item.status} · Priority: {item.priority}</span>
          {item.truncated&&<p className="notice">Partial extraction: this report was limited to its first 60,000 characters. Later content was not reviewed.</p>}
          <p>{item.detail}</p><ReportCitation item={item} session={p.session}/><span className="muted">Session-owned report; not attributed to an individual agent. Report claims are not independent verification.</span>
        </section>:<section key={JSON.stringify([item.runId,item.agent])}><strong>{item.kind}</strong><span>{item.agent} · {p.analysisHistorical?'Historical':'Saved'} AI analysis summary{p.analysisGeneratedAt?` · ${p.analysisGeneratedAt}`:''}</span><ul>{item.summary.map((text,i)=><li key={i}>{text}</li>)}</ul>
          <span className="muted">This is a saved AI summary, not the original report.{item.evidenceComplete===false?' The source analysis has incomplete run evidence.':''} Findings and implementation are not independently verified.</span>
          {item.runState && item.runState!=='succeeded' && <span>Recorded run state: {item.runState}</span>}</section>)}
        {!p.deliverables.length && p.agents.some(name=>name==='Posture Prioritization'||name==='Detection Authoring') && <span>No recommendation or detection proposal retained in the saved analysis.</span>}
        {!p.assessment && !p.deliverables.length && p.intake!=='alert-led' && <strong>{outcomeLabel(p)}</strong>}
        <span className="muted">Evidence: {outcomeCoverage(p).label}</span>
        {p.evidence.reportCount>0&&<span>{p.evidence.reportCount} readable reports saved; {p.evidence.extractedReports} classified.{p.evidence.oversizedReports>0?` ${p.evidence.oversizedReports} are longer than 60,000 characters; extraction uses only their first 60,000.`:''}{p.evidence.truncatedReports>0?` ${p.evidence.truncatedReports} classified reports have partial text coverage.`:''}</span>}
        {p.evidence.collectedAt&&<span className="muted">Report coverage as of {p.evidence.collectedAt}</span>}</div>
    </article>)}
    {pages>1 && <div className="pager"><button disabled={!current} onClick={()=>setPage(current-1)}>Previous paths</button><span>{current+1} / {pages}</span><button disabled={current+1>=pages} onClick={()=>setPage(current+1)}>Next paths</button></div>}
    </details>}
    <details><summary>AI extraction from original reports</summary>
      <BehaviorAnalysis outcomes availableReports={data.outcomeAnalysis?.availableReports||0} onPublished={onPublished}/>
      {data.outcomeAnalysis?.generatedAt && <p className="muted">Saved extraction: {data.outcomeAnalysis.generatedAt}. {data.outcomeAnalysis.reports.length} current source reports; {data.outcomeAnalysis.staleReports} changed or unavailable sources hidden.
        {data.outcomeAnalysis.coverage?.partial?' Source/extraction coverage is partial.':''}
        {data.outcomeAnalysis.coverage?.truncatedReports>0?` ${data.outcomeAnalysis.coverage.truncatedReports} reports were limited to their first 60,000 characters; later content was not reviewed.`:''}
        {data.outcomeAnalysis.coverage?.truncatedReports==null&&data.outcomeAnalysis.coverage?.oversizedReports>0?` The previous extraction skipped ${data.outcomeAnalysis.coverage.oversizedReports} long reports; retry now includes their first 60,000 characters.`:''}
        {data.outcomeAnalysis.usage?` Last extraction: ${data.outcomeAnalysis.usage.requests} request attempts; ${data.outcomeAnalysis.usage.totalTokens} reported tokens.`:''}</p>}
    </details>
    <p className="muted">A recorded objective takes precedence, followed by a recognized workflow name. Otherwise the map uses recorded agents when they indicate a single objective. Recorded intelligence assessments and reconnaissance findings are outputs, not proof of exploitation or remediation. Detection proposals and recommendations are not proof of implementation. Saved AI summaries retain their historical/source limitations and are not original artifacts. Agent presence alone does not establish an outcome.</p>
  </section>
}

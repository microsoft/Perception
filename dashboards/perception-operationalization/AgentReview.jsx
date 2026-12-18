import React,{useEffect,useMemo,useRef,useState} from 'react';
import {renderSankey} from './behavior/sankey.js';
import {agentReviewFlow,executionLabels,alignmentLabels} from './agentReview.js';

export default function AgentReview({review}){
  const [agent,setAgent]=useState(''),[execution,setExecution]=useState(''),[assessment,setAssessment]=useState(''),[picked,setPicked]=useState(''),[page,setPage]=useState(0);
  const svg=useRef(null),inspector=useRef(null);
  const rows=review?.rows||[];
  const filtered=useMemo(()=>rows.filter(r=>(!agent||r.agentKey===agent)&&(!execution||r.executionStatus===execution)&&(!assessment||r.alignment.status===assessment)),[rows,agent,execution,assessment]);
  const current=Math.min(page,Math.max(0,Math.ceil(filtered.length/12)-1));
  const visible=filtered.slice(current*12,current*12+12);
  const selected=filtered.find(r=>r.id===picked)||visible[0];
  useEffect(()=>{
    if(!svg.current)return;
    renderSankey(svg.current,agentReviewFlow(filtered),run=>{
      setPicked(run.row.id);setPage(Math.floor(filtered.indexOf(run.row)/12));
      inspector.current?.focus();
    });
  },[filtered]);
  function reset(set,value){set(value);setPage(0);setPicked('')}
  if(!review)return <p>No saved execution evidence is available for off-track review.</p>;
  return <section className="agent-review" aria-label="Agent off-track review">
    <h2>Execution and output alignment</h2>
    <p>{rows.length.toLocaleString()} recorded agent runs. Execution checks use saved metadata only. Report review compares sampled excerpts against the saved session title (a task proxy) and configured role expectations, not full user or agent instructions.</p>
    <p>{rows.filter(r=>r.executionStatus==='review').length} runs have execution signals to review. {new Set(rows.filter(r=>r.alignment.status==='potential-deviation').map(r=>r.sessionId)).size} sessions have potential report deviations. These are review prompts, not misconduct verdicts.</p>
    <p className="notice">{review.limitation}</p>
    <p className="muted">{review.failedSessionsMetadataOnly.toLocaleString()} failed sessions retained as metadata only; {review.sessionsWithoutRuns} other sessions have no run metadata. {review.staleReviews} changed reviews are hidden. {review.generatedAt?`Report review saved ${review.generatedAt}.`:'Report alignment has not been run.'}</p>
    {review.deferred>0&&<p className="notice">{review.deferred} sessions deferred at the request limit. They remain insufficient / not reviewed; another explicitly approved run can continue.</p>}
    {review.usage&&<p className="muted">Last review run: {review.usage.requests} requests, {review.reused} cached sessions reused. Provider usage: {review.usage.inputTokens.toLocaleString()} input / {review.usage.outputTokens.toLocaleString()} output tokens.{review.usage.usageMissingResponses>0&&' Usage is incomplete for some responses.'}</p>}
    <div className="tools">
      <label>Agent<select aria-label="Review agent" value={agent} onChange={e=>reset(setAgent,e.target.value)}><option value="">All agents</option>{[...new Set(rows.map(r=>r.agentKey).filter(Boolean))].sort().map(key=><option key={key}>{key}</option>)}</select></label>
      <label>Execution assessment<select aria-label="Execution assessment" value={execution} onChange={e=>reset(setExecution,e.target.value)}><option value="">All execution checks</option>{Object.entries(executionLabels).map(([key,label])=><option key={key} value={key}>{label}</option>)}</select></label>
      <label>Report assessment<select aria-label="Report assessment" value={assessment} onChange={e=>reset(setAssessment,e.target.value)}><option value="">All assessments</option>{Object.entries(alignmentLabels).map(([key,label])=><option key={key} value={key}>{label}</option>)}</select></label>
    </div>
    <section className="behavior-flow">
      <h3>Agent to execution check to report assessment</h3>
      <p>Execution checks are grouped across agents. Limited evidence means metadata or baseline history is missing, not observed misbehavior. Band width counts agent runs, not unique report findings. A session's report assessment is shared context for its agents, not a finding against each agent. Select a path to inspect a contributing run.</p>
      <div className="chart-scroll"><svg ref={svg} role="group" aria-label="Agent to execution check to session report assessment"/></div>
    </section>
    <div className="desk">
      <section className="queue" aria-label="Agent review runs">
        <div className="section-label">{filtered.length} matching runs</div>
        {visible.map(row=><button key={row.id} className={'item '+(selected?.id===row.id?'selected':'')} aria-pressed={selected?.id===row.id} onClick={()=>setPicked(row.id)}>
          <strong>{row.agent}</strong><span>{row.title}</span><span>{executionLabels[row.executionStatus]}</span><span>{alignmentLabels[row.alignment.status]}</span>
        </button>)}
        {!filtered.length&&<p>No runs match these filters.</p>}
        {filtered.length>12&&<div className="pager"><button disabled={!current} onClick={()=>setPage(current-1)}>Previous runs</button><span>{current+1} / {Math.ceil(filtered.length/12)}</span><button disabled={(current+1)*12>=filtered.length} onClick={()=>setPage(current+1)}>Next runs</button></div>}
      </section>
      <section ref={inspector} tabIndex="-1" className="inspector" aria-label="Selected agent review">{selected&&<>
        <h3>{selected.agent}</h3><p>{selected.title}</p>
        <p><strong>Configured role expectation:</strong> {selected.roleExpectation}</p>
        <dl className="fields"><div className="field"><dt>Run state</dt><dd>{selected.state||'Not recorded'}</dd></div><div className="field"><dt>Duration</dt><dd>{selected.durationMs==null?'Not recorded':`${Math.round(selected.durationMs/1000)} seconds`}</dd></div><div className="field"><dt>Evidence as of</dt><dd>{selected.evidenceAsOf||'Not recorded'}</dd></div></dl>
        <h3>{executionLabels[selected.executionStatus]}</h3>
        <ul>{selected.signals.map((text,i)=><li key={i}>{text}</li>)}</ul>
        <ul>{selected.gaps.map((text,i)=><li key={i}>{text}</li>)}</ul>
        <h3>{alignmentLabels[selected.alignment.status]}</h3><p>{selected.alignment.summary}</p>
        <p className="muted">Session-level report assessment, not proven per-agent authorship. {selected.reviewedReports} of {selected.reportCount} readable reports represented in the bounded excerpt packet; full reports and hidden execution were not reviewed.</p>
        {selected.alignment.findings.map((finding,i)=><article key={i}><p>{finding.reason}</p><blockquote>{finding.excerpt}</blockquote><p className="muted">Output <code>{finding.outputId}</code>, line {finding.sourceLine}</p></article>)}
        <details><summary>Source identities</summary><p>Session <code>{selected.sessionId}</code></p><p>Run <code>{selected.runId}</code></p><p>Agent <code>{selected.agentKey}</code></p></details>
      </>}</section>
    </div>
  </section>;
}

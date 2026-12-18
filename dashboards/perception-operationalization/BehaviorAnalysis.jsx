import React,{useEffect,useState} from 'react';

export function SavedAnalysisProgress({status,outcomes=false}){
  const operation=outcomes?'extract-outcomes':'review-alignment',unit=outcomes?'reports':'reviews';
  const retry=outcomes?'Retry report extraction':'Retry report alignment';
  const counts=status?.operation===operation?status.counts:null;
  const total=counts?.[outcomes?'totalReports':'totalSessions'];
  const completed=counts?.[outcomes?'completedReports':'completedSessions'];
  const remaining=counts?.[outcomes?'remainingReports':'remainingSessions'];
  const reused=counts?.[outcomes?'reusedReports':'reusedSessions'];
  const checkpoint=outcomes?status?.outcomeCheckpoint:status?.reviewCheckpoint;
  const saved=checkpoint?.[outcomes?'savedReports':'savedReviews'];
  return <>
    {total!=null && <p className="notice">{completed} of {total} {unit} saved; {remaining} remaining. {reused} unchanged {unit} reused.</p>}
    {outcomes && counts?.truncatedReports>0 && <p className="notice">{counts.truncatedReports} long reports use only their first 60,000 characters. These extractions have partial text coverage; later content is not reviewed.</p>}
    {saved>0 && <p className="notice">{saved} {saved===1?unit.slice(0,-1):unit} {saved===1?'is':'are'} saved in the retry checkpoint. Approve model use and select {retry} to resume. Only missing or changed {unit} for the configured model are requested; unchanged validated results are reused.</p>}
    {checkpoint?.error && <p role="alert">{checkpoint.error}</p>}
    {status?.state==='failed' && status.operation===operation && <p className="muted">Retry requires fresh approval and may incur charges for unfinished {unit}. Unchanged validated results are not repeated. Published results change only after a successful run.</p>}
  </>;
}

export const AnalysisContext=React.createContext({status:null,problem:''});
export function useAnalysisStatus(onPublished){
  const [status,setStatus]=useState(null),[problem,setProblem]=useState('');
  useEffect(()=>{
    const controller=new AbortController();
    let timer,lastPublication;
    async function poll(){
      try {
        const r=await fetch('/api/behavior-analysis',{signal:controller.signal});
        if(!r.ok)throw Error(`Cannot read analysis status (HTTP ${r.status}). Restart the v3 server after updating it.`);
        const next=await r.json();
        setStatus(next);setProblem('');
        if(next.state==='complete' && next.updatedAt!==lastPublication){
          lastPublication=next.updatedAt;onPublished(next.updatedAt);
        }
      } catch(e){if(!controller.signal.aborted)setProblem(e.message)}
      if(!controller.signal.aborted)timer=setTimeout(poll,2500);
    }
    poll();
    return ()=>{controller.abort();clearTimeout(timer)};
  },[onPublished]);
  return {status,setStatus,problem};
}

export default function BehaviorAnalysis({hasProfiles,outcomes=false,availableReports=0,signInOnly=false}){
  const {status,setStatus,problem}=React.useContext(AnalysisContext);
  const [source,setSource]=useState(''),[consent,setConsent]=useState(false);
  const [posting,setPosting]=useState(false),[startError,setStartError]=useState('');
  const [mode,setMode]=useState(outcomes?'extract-outcomes':'review-alignment');
  useEffect(()=>{
    if(status?.sources)setSource(current=>status.sources.some(s=>s.id===current)?current:status.sources[0]?.id||'');
  },[status?.sources]);
  useEffect(()=>setConsent(false),[source,mode]);
  async function start(action='analyze'){
    setPosting(true);setStartError('');
    try {
      const body=['analyze','analyze-content'].includes(action)?{action,source,consent}:['review-alignment','deepen-profiles','extract-outcomes'].includes(action)?{action,consent}:{action};
      const r=await fetch('/api/behavior-analysis',{method:'POST',headers:{'Content-Type':'application/json','X-Workspace-Analysis':'1'},body:JSON.stringify(body)});
      if(!r.ok){
        const body=r.headers.get('Content-Type')?.includes('application/json')?await r.json():null;
        throw Error(body?.error || `Could not start analysis (HTTP ${r.status}).`);
      }
      setConsent(false);setStatus(s=>({...s,state:'running',operation:action==='cancel-model-signin'?'signin-model':action,stage:['analyze','analyze-content','review-alignment','deepen-profiles','extract-outcomes'].includes(action)?'Preparing local v3 analysis':action==='signin-model'?'Opening Microsoft model sign-in in your browser...':'Cancelling model sign-in...',counts:null,usage:null,failure:null}));
    } catch(err){setStartError(err.message)} finally {setPosting(false)}
  }
  const busy=posting || status?.state==='running';
  if(signInOnly)return <>
    <p>Microsoft sign-in through Azure CLI is separate from collection and does not run analysis.</p>
    <button className="action" disabled={busy || !!problem || !status} onClick={()=>start('signin-model')}>Sign in to model</button>
    {status?.state==='running' && status.operation==='signin-model' && <button className="action" disabled={posting} onClick={()=>start('cancel-model-signin')}>Cancel model sign-in</button>}
    {status?.operation==='signin-model'&&<p role="status">{status.stage}</p>}
    {(problem||startError)&&<p role="alert">{problem||startError}</p>}
  </>;
  const profilesAvailable=hasProfiles || status?.profilesAvailable;
  const usesSource=['analyze','analyze-content'].includes(mode);
  const eligible=outcomes?availableReports>0:mode==='deepen-profiles'?profilesAvailable:!!source;
  const retryOperation=outcomes?'extract-outcomes':'review-alignment';
  const savedForRetry=outcomes?status?.outcomeCheckpoint?.savedReports:status?.reviewCheckpoint?.savedReviews;
  const retrySaved=(outcomes || mode==='review-alignment') && (savedForRetry>0 || status?.state==='failed' && status.operation===retryOperation);
  const Panel=outcomes?'section':'details';
  return <Panel className="behavior-analysis" aria-label={outcomes?'Extract report outcomes':'Analyze agent behavior profiles'}>
    {outcomes?<h2>Extract outcomes from saved reports</h2>:<summary>Agent execution and output review</summary>}
    {outcomes?<><p>Extract intelligence assessments, reconnaissance findings, detection rules and remediation recommendations from original Markdown saved by the unified collector. Each item cites its session, output and supporting excerpt; it is not proof of exploitation, implementation or attribution to one agent.</p>
      <p>{availableReports.toLocaleString()} saved text reports available. Only new or changed reports are sent, one request per report. Reports over 60,000 characters use only their first 60,000 characters, with partial coverage explicitly labeled. Original saved reports remain unchanged. Nothing runs automatically.</p>
      {!availableReports && <p className="notice">Collect reports in Data &amp; Settings first. Recollect time window also checks unchanged sessions modified within the selected window.</p>}</>:<>
      <p>Off-track review separates free execution checks from optional AI report alignment. It compares sampled excerpts from multiple saved reports to the session title (a task proxy) and configured role expectations, not full instructions. Exact citations support potential deviations. Session-owned reports are not automatically attributed to individual agents.</p>
      <p>At most 50 new or changed sessions per run, one request each, no automatic retries; unchanged reviews are cached. Each request sends at most 14,000 serialized payload characters plus the fixed review instructions, with at most 1,200 output tokens. This is a character/request limit, not a guaranteed token estimate. Hidden actions and tool use cannot be assessed. No automatic deeper pass runs.</p>
    <p>Analyze newly collected reports and saved content from the local v3 workspace. Failed and metadata-only sessions are excluded. Content analysis identifies themes and findings, not transcript-based agent behavior or baseline deviations. Content longer than 6,000 characters per session is explicitly marked truncated. Nothing collects evidence or runs automatically.</p>
    <p>Deeper analysis reuses saved run-level findings and metrics instead of repeating transcript/topic classification. Historical inputs remain historical; this is not a new observation of agent executions. Fresh profiles require saved, dated, agent-attributed run messages; titles and old AI findings are not substituted.</p>
    </>}
    <p>Configure Foundry and sign in to the model in <a href="#settings">Data &amp; Settings</a>. Approve each analysis here.</p>
    <form onSubmit={e=>{e.preventDefault();start(mode)}}>
      {!outcomes && <label>Analysis task<select aria-label="Analysis task" disabled={busy || hasProfiles===undefined} value={mode} onChange={e=>{setMode(e.target.value);setStartError('')}}><option value="review-alignment">Review report alignment with task and roles</option><option value="analyze-content">Analyze newly collected reports and content</option><option value="deepen-profiles" disabled={!profilesAvailable}>Deeper analysis of saved agent profiles</option><option value="analyze">Build fresh profiles from saved run evidence</option></select></label>}
      {usesSource && <label>Local v3 evidence<select aria-label="Local v3 evidence" disabled={busy || !status?.sources.length} value={source} onChange={e=>{setSource(e.target.value);setConsent(false);setStartError('')}}>
        {!status?.sources.length && <option value="">No saved collector output available</option>}
        {status?.sources.map(s=><option key={s.id} value={s.id}>{s.id} — saved {s.modifiedAt.slice(0,10)}</option>)}
      </select></label>}
      {usesSource && status && !status.sources.length && <p className="notice">No saved workspace is available. Use the existing combined workspace sync and reload saved data. No v2, parent-folder or separate run-evidence fallback is used.</p>}
      <label className="analysis-consent"><input type="checkbox" checked={consent} disabled={busy || !eligible} onChange={e=>setConsent(e.target.checked)}/>I approve sending {outcomes?'up to the first 60,000 characters of each original saved Markdown report':mode==='deepen-profiles'?'saved agent-run analyses and metrics':mode==='review-alignment'?'the saved session objective, agent roles and bounded report excerpts':mode==='analyze-content'?'saved reports and session content':'saved agent-run messages'} to the deployment in Foundry AI settings. Model usage may incur charges.</label>
      <button className="action" disabled={busy || !eligible || !consent || !!problem || !status}>{busy?'Analyzing...':outcomes?(retrySaved?'Retry report extraction':'Extract report outcomes'):mode==='deepen-profiles'?'Run deeper analysis':retrySaved?'Retry report alignment':mode==='review-alignment'?'Review report alignment':mode==='analyze-content'?'Analyze saved content':'Build fresh profiles'}</button>
    </form>
    <p role="status">{status?.stage || 'Checking analysis status...'}</p>
    {(outcomes || mode==='review-alignment') && <SavedAnalysisProgress status={status} outcomes={outcomes}/>}
    {!outcomes && status?.counts?.runs!=null && <p className="muted">{status.counts.runs.toLocaleString()} eligible saved {status.operation==='analyze-content'?'content records':'runs'} across {status.counts.sessions} sessions{status.counts.agents!=null?` and ${status.counts.agents} agents`:''}. {status.operation==='analyze-content'?'Reports are not conversation transcripts; baseline deviation is not assessed.':'Original history is retained; insufficient history is baseline-building, not an outlier.'}</p>}
    {status?.usage && <p className="muted">{status.usage.requests} model request attempts; {status.usage.responses} responses. Reported tokens: {status.usage.totalTokens.toLocaleString()} ({status.usage.inputTokens.toLocaleString()} input / {status.usage.outputTokens.toLocaleString()} output).{status.usage.usageMissingResponses>0?` Usage unavailable for ${status.usage.usageMissingResponses} responses; this is not a complete token total.`:''}</p>}
    {(problem || startError) && <p role="alert">{problem || startError}</p>}
  </Panel>
}

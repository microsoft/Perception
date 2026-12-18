import React,{useEffect,useState} from 'react';

export default function DataControl({onPublished,showSettings,data,analysis}){
  const [status,setStatus]=useState(null),[settings,setSettings]=useState(null);
  const [credentialMode,setCredentialMode]=useState(null);
  const [posting,setPosting]=useState(false),[problem,setProblem]=useState(''),[message,setMessage]=useState('');
  useEffect(()=>{
    const controller=new AbortController();
    let timer,lastPublication;
    async function poll(){
      try {
        const r=await fetch('/api/refresh-status',{signal:controller.signal});
        if(!r.ok)throw Error(`HTTP ${r.status}`);
        const next=await r.json();
        setStatus(next);setSettings(current=>current?{...current,tenantId:next.requiresSetup?current.tenantId:next.settings.tenantId}:next.settings);setProblem('');
        if(['complete','partial'].includes(next.state) && next.updatedAt!==lastPublication){
          lastPublication=next.updatedAt;onPublished(next.updatedAt);
        }
      } catch(e){if(!controller.signal.aborted)setProblem(`Cannot read data status: ${e.message}`)}
      if(!controller.signal.aborted)timer=setTimeout(poll,2500);
    }
    poll();
    return ()=>{controller.abort();clearTimeout(timer)};
  },[onPublished]);
  function change(key,value){setSettings(s=>({...s,[key]:value}));setMessage('')}
  async function request(action,secretInput){
    setPosting(true);setMessage('');
    try {
      const reload=action==='reload';
      const payload=action==='retry'?{action:'collect',settings:status.settings}:
        {action,settings:action==='remove-secret'?status.settings:settings};
      if(secretInput){
        payload.clientSecret=secretInput.value;
        secretInput.value='';
      }
      const options={method:'POST',
        headers:{'Content-Type':'application/json','X-Workspace-Sync':'1'},
        body:reload?undefined:JSON.stringify(payload)};
      delete payload.clientSecret;
      const r=reload?await fetch('/api/reload-local',options):await fetch('/api/collection',options);
      const body=r.headers.get('Content-Type')?.includes('application/json')?await r.json():null;
      if(!r.ok)throw Error(body?.error || (r.status===409?'Another workspace operation is in progress.':`Data operation failed (HTTP ${r.status}).`));
      if(body?.settings){
        setSettings(body.settings);setCredentialMode(null);
        setStatus(s=>({...s,settings:body.settings,secretAvailable:!!body.settings.secretPath,requiresSetup:false}));
      }
      if(body?.workspaceInitialized)onPublished(new Date().toISOString());
      if(action==='remove-secret')setMessage('Encrypted local secret removed. This does not revoke the credential in Microsoft Entra.');
      else if(action==='save-settings')setMessage('Registration saved locally. No sign-in or collection started.');
      else setStatus(s=>({...s,state:action==='cancel-signin'?'idle':reload?'running':'signIn',
        operationBusy:action!=='cancel-signin',records:0,stage:action==='cancel-signin'?'Sign-in cancelled. Saved evidence is unchanged.':reload?'Loading saved evidence...':'Complete Microsoft web sign-in to start the combined collection.'}));
    } catch(e){setMessage(e.message)} finally {setPosting(false)}
  }
  const busy=posting || status?.operationBusy || ['signIn','running'].includes(status?.state);
  const encrypted=status?.settings?.secretPath?.startsWith('dpapi:');
  const mode=credentialMode??(encrypted?'stored':status?.settings?.secretPath?'file':'new');
  const sameClient=settings?.clientId?.toLowerCase()===status?.settings?.clientId?.toLowerCase();
  const configured=settings?.tenantId&&settings?.clientId&&settings?.secretPath&&
    (mode==='file'||(mode==='stored'&&sameClient&&status?.secretAvailable));
  const windowValid=Number.isInteger(settings?.days) && settings.days>=1 && settings.days<=7;
  const canRefresh=status?.settings?.clientId&&status.secretAvailable&&!status.requiresSetup;
  const ai=analysis.status;
  const aiLabel=analysis.problem?'Status unavailable':!ai?'Checking':ai.state==='signedIn'?'Sign-in succeeded':
    ai.state==='running'?(ai.operation==='signin-model'?'Signing in':'Running'):ai.state==='failed'?'Last operation failed':
    ai.state==='complete'?'Analysis complete':'Idle';
  const health=problem?'Status unavailable':!status?'Checking':status.requiresSetup?'Setup required':
    status.state==='signIn'?'Awaiting sign-in':status.state==='running'?`Running · ${(status.records??0).toLocaleString()} records`:
    status.state==='failed'?'Failed':status.state==='partial'||data?.collectionCoverage&&data.collectionComplete===false?'Partial':
    data?.collectionComplete===true?'Complete':'Idle';
  return <>
    <div className="workspace-strip" role="group" aria-label="Workspace status">
      <span>Snapshot: {data?.asOf?String(data.asOf).slice(0,10):'Not recorded'}</span>
      <a href="#settings">Collection: {health}</a>
      <a href="#settings">AI: {aiLabel}</a>
      {!showSettings&&(canRefresh?<button className="action" disabled={busy||!!problem}
        title="Start collection with saved settings and Microsoft sign-in" onClick={()=>request('retry')}>Refresh</button>:
        <a href="#settings">Configure collection</a>)}
    </div>
    {!showSettings&&message&&<p role="alert">{message}</p>}
    {showSettings&&<section className="data-control" aria-label="Workspace data">
    <h2>Workspace data</h2>
    <p>One collector for Defender and Perception. Collection uses the existing Microsoft web sign-in; all views and AI analysis reuse its saved output.</p>
    {status?.requiresSetup&&<p className="notice">First-time setup: enter your tenant and existing registration below, then save. This creates an empty workspace and fixes its tenant. Saving does not sign in, collect evidence or run AI.</p>}
    <p className="muted">Failed sessions retain listing metadata only; their detail and report requests are skipped and their reports are excluded from outcome extraction. Other sessions in scope are saved with their full supported Graph records, inputs, agent-run metadata and report/output files, whether or not they link to Defender. The incident-ID join and comparisons then run locally. Conversation messages are not available through the verified Graph APIs.</p>
    <div className="data-options">
      <label>Refresh scope<select aria-label="Refresh scope" value={settings?.mode??'latest'} disabled={busy || !settings} onChange={e=>change('mode',e.target.value)}>
        <option value="latest">Since last successful pull</option>
        <option value="window">Recollect time window</option>
      </select></label>
      <label>Modified within (days)<input aria-label="Modified within (days)" type="number" min="1" max="7" value={settings?.days??7} disabled={busy || !settings} onChange={e=>change('days',Number(e.target.value))}/></label>
    </div>
    <p className="muted">Both sources use last modification time, not creation time. Latest refresh uses saved cursors where available; neither mode looks back beyond the selected window. Perception listing may return older metadata, but older or undated sessions are not downloaded. Older saved data stays available.</p>
    <details open={status?.settings?!status.settings.clientId || !status.secretAvailable:undefined}>
      <summary>Existing collection sign-in registration</summary>
      <form className="data-registration" autoComplete="off" onSubmit={e=>{
        e.preventDefault();
        request('save-settings',e.currentTarget.querySelector('input[type=password]'));
      }}>
        <label>Workspace tenant ID<input aria-label="Workspace tenant ID" required value={settings?.tenantId??''} readOnly={!status?.requiresSetup} disabled={busy || !settings} onChange={e=>change('tenantId',e.target.value.trim())}/></label>
        <label>Application (client) ID<input aria-label="Application (client) ID" required value={settings?.clientId??''} disabled={busy || !settings} onChange={e=>change('clientId',e.target.value.trim())}/></label>
        {mode==='stored'&&<>
          <p>{status.secretAvailable?'Client secret encrypted for this Windows user.':'Encrypted secret not found for this Windows user.'}</p>
          {!sameClient&&<p role="alert">Replace the secret for the new application ID.</p>}
          <div className="data-actions">
            <button type="button" className="action secondary" disabled={busy} onClick={()=>setCredentialMode('new')}>Replace secret</button>
            <button type="button" className="action secondary" disabled={busy} onClick={()=>{
              if(confirm('Remove the local encrypted secret? Collection will be disabled until you save a credential. This does not revoke it in Microsoft Entra.'))request('remove-secret');
            }}>Remove secret</button>
          </div>
        </>}
        {mode==='new'&&<>
          <label>Client secret<input type="password" required maxLength={2048} autoComplete="new-password" disabled={busy||!settings} placeholder="Enter the secret value, not the Secret ID"/></label>
          <p className="muted">Windows encrypts the value for this user on this device. The saved value cannot be displayed. Do not save it in your browser.</p>
          {!!status?.settings?.secretPath&&<button type="button" disabled={busy} onClick={()=>{setCredentialMode(null);change('secretPath',status.settings.secretPath)}}>Keep existing credential</button>}
        </>}
        <details open={mode==='file'}>
          <summary>Advanced: use an existing secret file</summary>
          {mode==='file'?<>
            <label>Protected client-secret file path<input aria-label="Protected client-secret file path" required placeholder="C:\protected\existing-app.secret" value={settings?.secretPath??''} disabled={busy || !settings} onChange={e=>change('secretPath',e.target.value)}/></label>
            <button type="button" className="action secondary" disabled={busy} onClick={()=>{setCredentialMode('new');change('secretPath','')}}>Use Windows encryption instead</button>
          </>:<button type="button" className="action secondary" disabled={busy||!settings} onClick={()=>{
            setCredentialMode('file');change('secretPath',encrypted?'':status.settings.secretPath);
          }}>Use file path instead</button>}
          <p className="muted">File mode reads a plain-text value from a restricted local file. Saving a file path replaces any encrypted copy. Switching to encryption does not delete your original file.</p>
        </details>
        <p className="muted">Use your existing web registration with delegated SecurityIncident.Read.All and Perception.Read.All. Its Web redirect must match this server: <code>http://localhost:{window.location.port}/auth/callback</code>.</p>
        <button className="action" disabled={busy || !settings || !windowValid || !!problem || (mode==='stored'&&!configured)}>{mode==='new'?'Save securely':'Save registration settings'}</button>
      </form>
    </details>
    <div className="data-actions">
      <button className="action" disabled={!status || busy || !configured || !windowValid || !!problem} onClick={()=>request('collect')}>Collect / refresh data</button>
      <button className="action secondary" title="Retry collection with the saved registration and refresh scope" disabled={busy || !canRefresh || !!problem} onClick={()=>request('retry')}>Retry</button>
      <button className="action secondary" disabled={!status?.canReloadLocal || busy || !!problem} onClick={()=>request('reload')}>Reload saved data</button>
      {status?.state==='signIn' && <button className="action secondary" disabled={posting} onClick={()=>request('cancel-signin')}>Cancel sign-in</button>}
    </div>
    {message && <p role="alert">{message}</p>}
    </section>}
    {showSettings&&<section className="data-control" aria-label="Collection health">
    <h2>Collection health</h2>
    <div className="fields">{['defender','perception'].map(source=>{
      const coverage=data?.collectionCoverage?.[source];
      const last=source==='defender'?status?.lastDefenderPull:status?.lastPerceptionPull;
      return <div key={source}><strong>{source==='defender'?'Defender':'Perception'}</strong>
        <p>Last successful pull: {last||'Not recorded'}</p>
        <p>Saved coverage: {coverage?.complete===true?'Complete':coverage?.complete===false?'Partial':'Not recorded'}</p>
      </div>;
    })}</div>
    {['failed','partial'].includes(status?.state) && <p className="notice">Retry with the same account to reuse eligible checkpoints. Retry uses saved settings, not unsaved edits. If the checkpoint has expired, collection starts in the current window.</p>}
    {status?.statusRecovery && <p className="muted">{Object.entries(status.statusRecovery).map(([name,result])=>`${name}: ${result.listed.toLocaleString()} listed (${result.complete?'listing complete':'listing incomplete'})`).join('; ')}</p>}
    {!configured && settings && <p className="notice">Configure the existing registration above to enable collection. Reloading saved data needs no sign-in and makes no Graph requests.</p>}
    <p role="status">{problem || status?.stage || 'Checking workspace data status...'}</p>
    {status?.state==='running' && <p className="muted">{(status.records??0).toLocaleString()} records in the current stage.</p>}
    </section>}
  </>
}

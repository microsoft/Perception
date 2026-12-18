import React,{useEffect,useState} from 'react';

export default function FoundrySettings({children}){
  const [model,setModel]=useState(null),[message,setMessage]=useState(''),[saving,setSaving]=useState(false);
  useEffect(()=>{
    const c=new AbortController();
    fetch('/api/foundry-settings',{signal:c.signal}).then(async r=>{
      if(!r.ok)throw Error(`Cannot load Foundry settings (HTTP ${r.status}).`);
      setModel(await r.json());
    }).catch(e=>{if(!c.signal.aborted)setMessage(e.message)});
    return ()=>c.abort();
  },[]);
  function field(name){return {value:model[name],onChange:e=>{setModel({...model,[name]:e.target.value});setMessage('')}}}
  async function save(e){
    e.preventDefault();setSaving(true);setMessage('');
    try {
      const r=await fetch('/api/foundry-settings',{method:'POST',headers:{'Content-Type':'application/json','X-Workspace-Settings':'1'},body:JSON.stringify(model)});
      if(!r.ok)throw Error((await r.json()).error || `Save failed (HTTP ${r.status}).`);
      setModel(await r.json());setMessage('Saved locally. No model request was made.');
    } catch(err){setMessage(err.message)} finally {setSaving(false)}
  }
  return <details><summary>Foundry AI settings</summary>
    <p>Configure the deployment for report extraction and behavior analysis. Use an approved Azure endpoint. Saving does not run analysis or change Defender sync.</p>
    {model && <form onSubmit={save}><fieldset disabled={saving} className="foundry-fields">
      <label>Inference endpoint<input required type="url" placeholder="https://RESOURCE.openai.azure.com/openai/v1/responses" {...field('endpoint')}/></label>
      <label>Deployment name<input required maxLength={128} {...field('deployment')}/></label>
      <label>API format<select {...field('apiFormat')}><option value="responses">Responses</option><option value="chat">Chat completions</option></select></label>
      <label>Model tenant ID (optional)<input {...field('tenantId')}/></label>
      <label>Entra token audience<select {...field('tokenResource')}><option>https://cognitiveservices.azure.com</option><option>https://ai.azure.com</option></select></label>
      <button className="action" type="submit">{saving?'Saving...':'Save Foundry settings'}</button>
    </fieldset></form>}
    <p role="status">{message || (!model?'Loading settings...':'')}</p>
    {children}
  </details>
}

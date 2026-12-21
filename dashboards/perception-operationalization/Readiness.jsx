import React,{useEffect,useMemo,useRef,useState} from 'react';
import {buildOutcomeMap,outcomeCoverage} from './outcomeMap.js';
import {discoverThreats,mappedReports,measure,reportSignals,threatSessions,protectionTimes,validateProtection} from './readiness.js';
import ReportCitation from './ReportCitation.jsx';
import './readiness.css';

const phases=[
  ['0–1 h','Understand the threat','Security lead','Confirm relevance and scope.','Threat Intelligence'],
  ['0–1 h','Find affected assets','Exposure team','Assign owners to the affected inventory.','Recon'],
  ['1–4 h','Validate exposure','Exposure team','Review Recon findings and confirm reachability for each asset.','Recon'],
  ['1–6 h','Detect the behavior','Detection engineering','Confirm tested, active rules and coverage gaps.','Detection Authoring'],
  ['4–24 h','Fix or shield','Service owner','Check patch availability. If delayed, review shielding. Verify protection and service health separately.','Posture Prioritization'],
  ['Days 1–3','Review prior activity','Hunting team','Document the lookback period and verdict.'],
  ['Ongoing','Triage and contain','SOC lead','Verify alert closure and containment decisions.']
];
const devices='https://security.microsoft.com/machines';
const shieldLinks=[
  ['Open Defender','https://security.microsoft.com/'],
  ['Routine-time shielding','https://learn.microsoft.com/en-us/security/agentic-security/routine-time-vulnerability-shielding'],
  ['Predictive shielding','https://learn.microsoft.com/en-us/defender-xdr/shield-predict-threats']
];
const controls=[
  ['Internet exposure','Review internet-facing assets and priority fixes. Select a device, then View Map.',[
    ['Device inventory',devices],
    ['Attack surface map guide','https://learn.microsoft.com/en-us/security-exposure-management/enterprise-exposure-map']]],
  ['Web apps and APIs','Check web application firewall policies and API protection in Defender for Cloud.',[
    ['Defender for Cloud','https://portal.azure.com/#view/Microsoft_Azure_Security/SecurityMenuBlade/~/overview'],
    ['API protection guide','https://learn.microsoft.com/en-us/azure/defender-for-cloud/defender-for-apis-introduction'],
    ['Azure WAF guide','https://learn.microsoft.com/en-us/azure/web-application-firewall/overview']]],
  ['Servers','Check onboarding and sensor health for exposed servers and domain controllers.',[
    ['Device inventory',devices],
    ['Inventory guide','https://learn.microsoft.com/en-us/defender-endpoint/machines-view-overview']]],
  ['User endpoints','Review laptop and desktop coverage, patching and protection.',[
    ['Device inventory',devices],
    ['Microsoft Intune','https://intune.microsoft.com/'],
    ['Security recommendations','https://security.microsoft.com/security-recommendations'],
    ['ASR rules guide','https://learn.microsoft.com/en-us/defender-endpoint/attack-surface-reduction-rules-reference']],
    'Check onboarding, sensor health, OS and app patches, and local admin rights. Review antivirus, cloud and tamper protection, ASR rules, network protection, SmartScreen, isolation and automated remediation.'],
  ['Sign-ins','Review Conditional Access policies and phishing-resistant MFA requirements.',[
    ['Conditional Access','https://entra.microsoft.com/#view/Microsoft_AAD_ConditionalAccess/ConditionalAccessBlade/~/Policies'],
    ['Policy guide','https://learn.microsoft.com/en-us/entra/identity/conditional-access/overview'],
    ['Authentication strengths','https://learn.microsoft.com/en-us/entra/identity/authentication/concept-authentication-strengths']]],
  ['Secrets and identities','Review credential rotation, permissions and consent grants.',[
    ['App registrations','https://entra.microsoft.com/#view/Microsoft_AAD_RegisteredApps/ApplicationsListBlade'],
    ['Enterprise applications','https://entra.microsoft.com/#view/Microsoft_AAD_IAM/StartboardApplicationsMenuBlade/~/AppAppsPreview'],
    ['App security guide','https://learn.microsoft.com/en-us/entra/identity-platform/security-best-practices-for-app-registration']]],
  ['Logging','Confirm that required sources cover the full hunt window.',[
    ['Advanced hunting','https://security.microsoft.com/v2/advanced-hunting'],
    ['Hunting guide','https://learn.microsoft.com/en-us/defender-xdr/advanced-hunting-overview'],
    ['Sentinel connectors guide','https://learn.microsoft.com/en-us/azure/sentinel/connect-data-sources']]],
  ['Response','Review pending and completed actions, automation coverage and escalation owners.',[
    ['Action center','https://security.microsoft.com/action-center'],
    ['Action center guide','https://learn.microsoft.com/en-us/defender-xdr/m365d-action-center']]],
  ['Posture','Review improvement actions, owners and the next review date.',[
    ['Microsoft Secure Score','https://security.microsoft.com/securescore'],
    ['Secure Score guide','https://learn.microsoft.com/en-us/defender-xdr/microsoft-secure-score']]],
  ['Vulnerability shielding','Check eligibility, approvals, exclusions, rollback and patch ownership.',shieldLinks,
    'Preview: In Defender, go to Perception → Playbooks → Reduce exposure risk. Confirm device eligibility, approval permissions and business-critical exclusions.']
];
function ReviewLinks({links}){
  return <div className="review-links">{links.map(([label,href])=>
    <a key={href} href={href} target="_blank" rel="noopener noreferrer">{label} ↗</a>
  )}</div>;
}
const metrics=[
  ['First response','time','Article published (UTC)','First playbook start (UTC)'],
  ['Time to protection','time','Article published (UTC)','Internet-facing assets patched or shielded (UTC)'],
  ['Asset status coverage','ratio','Assets with evidence-backed status','Flagged assets'],
  ['Detection coverage','ratio','Techniques with tested active detections','Identified techniques'],
  ['Lookback hunt','hunt','Full window reviewed'],
  ['Automated triage','ratio','Alerts closed by automated triage','In-scope alerts']
];
const sections=['Prepare','Respond','Measure','Decisions & gaps'];

function Review({storageKey,children,onSaved}){
  const [initial]=useState(()=>{
    try{
      const raw=localStorage.getItem(storageKey);
      const values=raw===null?{}:JSON.parse(raw);
      if(!values||typeof values!=='object'||Array.isArray(values)||Object.values(values).some(v=>typeof v!=='string'))throw Error('Invalid review record');
      return {values};
    }catch(error){return {error:error.message}}
  });
  const [values,setValues]=useState(initial.values);
  const [message,setMessage]=useState('');
  if(initial.error)return <p role="alert">Cannot load local review: {initial.error}</p>;
  function field(name,label,options){
    const props={value:values[name]??'',onChange:e=>{
      setValues({...values,[name]:e.target.value});setMessage('Unsaved changes');
    }};
    return <label>{label}{Array.isArray(options)?<select {...props}><option value="">Unknown</option>
      {options.map(x=><option key={x}>{x}</option>)}</select>:
      <input {...props} type={options||'text'} maxLength={300}/>}</label>;
  }
  function save(e){
    e.preventDefault();
    try{
      for(const [name,type] of metrics)measure(type,values[type==='time'?'published':name+'-a'],values[name+'-b']);
      validateProtection(values);
      for(const [name] of controls){
        if(values[name]==='Verified'&&!values[name+'ref']?.trim())throw Error(`${name}: add an evidence reference before marking verified.`);
      }
      const record={...values,saved:new Date().toISOString()};
      localStorage.setItem(storageKey,JSON.stringify(record));
      setValues(record);setMessage('');onSaved();
    }catch(error){setMessage(`Save failed: ${error.message}`)}
  }
  return <form onSubmit={save}>
    {children(values,field)}
    <button className="action">Save local review</button>
    <span role="status"> {message||(values.saved?`Saved ${values.saved}`:'')}</span>
  </form>;
}

function Metric({metric,values,field}){
  const [name,type,a,b]=metric;
  const key=name+'-';
  const first=type==='time'?'published':key+'a';
  let result,error;
  try{result=measure(type,values[first],values[key+'b'])}catch(e){error=e.message}
  const input=type==='time'?'datetime-local':'number';
  return <div className="value-metric"><h3>{name}</h3>
    {error?<p role="alert">{error}</p>:<strong>{result}</strong>}
    {type!=='time'&&field(first,a,type==='hunt'?['Complete','Partial','Not started']:input)}
    {b&&field(key+'b',b,input)}
    {field(key+'ref',type==='hunt'?'Window and verdict reference':'Evidence reference')}
  </div>;
}

const ReportBody=React.lazy(()=>import('./ReportBody.jsx'));

class ReportFallback extends React.Component{
  state={failed:false};
  static getDerivedStateFromError(){return {failed:true}}
  render(){
    return this.state.failed?<p role="alert">Formatting unavailable. Select Source to read the saved report.</p>:this.props.children;
  }
}

function ReportReader({files,label,onClose,inventory}){
  const dialog=useRef(null);
  const [index,setIndex]=useState(0);
  const [result,setResult]=useState(null);
  const [source,setSource]=useState(false);
  const [trail,setTrail]=useState([]);
  const file=trail.at(-1)??files[index];
  useEffect(()=>{dialog.current.showModal()},[]);
  useEffect(()=>{
    const controller=new AbortController();
    const query=new URLSearchParams({session:file.session,hash:file.hash});
    fetch(`/api/saved-report?${query}`,{headers:{'X-Workspace-Report':'read'},signal:controller.signal})
      .then(response=>{
        if(!response.ok)throw Error(`Report unavailable (HTTP ${response.status}). Reload saved data and try again.`);
        return response.text();
      }).then(text=>setResult({file,text})).catch(error=>{
        if(!controller.signal.aborted)setResult({file,error:error.message});
      });
    return ()=>controller.abort();
  },[file]);
  return <dialog ref={dialog} onClose={onClose} className="report-reader" aria-label="Saved Markdown reports">
    <div className="desk-heading"><h3>{label} · {index+1} / {files.length}</h3>
      <button className="action" onClick={()=>dialog.current.close()}>Close</button></div>
    {trail.length>0&&<button className="action" onClick={()=>setTrail(trail.slice(0,-1))}>Back to previous report</button>}
    <select aria-label="Select saved report" value={trail.length?'':index} onChange={e=>{setTrail([]);setIndex(Number(e.target.value))}}>
      {trail.length>0&&<option value="" disabled>Linked report</option>}
      {files.map((f,i)=><option key={i} value={i}>{i+1}. {[...new Set(f.items.map(x=>x.kind))].join(', ')||'No mapped outcome'} · {f.title}</option>)}
    </select>
    <p>{file.title}</p>
    <p className="muted">Collected: {file.collected||'Not recorded'}{file.retained?' · Retained from earlier collection':''}</p>
    <details><summary>Source and mapped outcomes ({file.items.length})</summary>
      <p>Session: {file.session}</p><p>Output: {file.outputId}</p><code>SHA-256: {file.hash}</code>
      {file.items.map(item=><p key={item.runId}><b>{item.kind} · line {item.sourceLine}</b> — {item.detail}</p>)}
    </details>
    <div className="modes" role="group" aria-label="Report view">
      <button aria-pressed={!source} onClick={()=>setSource(false)}>Formatted</button>
      <button aria-pressed={source} onClick={()=>setSource(true)}>Source</button>
    </div>
    {!source&&<p className="muted">External links ↗ open in a new tab. Check the destination before opening untrusted references.</p>}
    {result?.file!==file?<p role="status">Loading saved report…</p>:result.error?<p role="alert">{result.error}</p>:source?
      <pre tabIndex="0" aria-label="Original Markdown" key={index}>{result.text}</pre>:
      <ReportFallback key={index}><React.Suspense fallback={<p role="status">Formatting report…</p>}>
        <ReportBody text={result.text} related={inventory.filter(f=>f.session===file.session)} onOpen={next=>setTrail([...trail,next])}/>
      </React.Suspense></ReportFallback>}
  </dialog>;
}

function Evidence({rows,open}){
  return <details><summary>Inspect matching sessions ({rows.length})</summary>
    {rows.map(p=><details key={p.session}><summary>{p.title} · {outcomeCoverage(p).label}</summary>
      <code>{p.session}</code>
      {p.evidence.files?.length>0&&<button className="action" onClick={()=>open(mappedReports([p]),'Session reports')}>View Markdown ({p.evidence.files.length})</button>}
      {p.deliverables.filter(item=>item.source==='report').map(item=><div className="value-panel" key={item.runId}>
        <strong>{item.kind}</strong><p>{item.detail}</p><ReportCitation item={item} session={p.session}/>
        {p.evidence.files?.some(f=>f.outputId===item.outputId&&f.hash===item.hash)&&
          <button className="action" onClick={()=>open(mappedReports([p]).filter(f=>f.outputId===item.outputId&&f.hash===item.hash),item.kind)}>View original Markdown</button>}
      </div>)}
    </details>)}
  </details>;
}

export default function Readiness({data}){
  const paths=useMemo(()=>buildOutcomeMap(data),[data]);
  const threats=useMemo(()=>discoverThreats(paths),[paths]);
  const [selection,setTerm]=useState(null);
  const term=selection??threats[0]?.term??'';
  const [section,setSection]=useState('Respond');
  const rows=useMemo(()=>threatSessions(paths,term),[paths,term]);
  const key=JSON.stringify(['readiness-v1',data.tenantId,section==='Prepare'?null:term.trim().toLowerCase(),section==='Respond'?'Measure':section]);
  const reports=rows.filter(p=>p.evidence.reportCount>0).length;
  const signals=new Map();
  for(const [,,,,agent] of phases){
    if(agent&&!signals.has(agent))signals.set(agent,reportSignals(rows,agent).length);
  }
  const [reader,setReader]=useState(null);
  const open=(files,label)=>setReader({files,label});
  const files=mappedReports(rows);
  const [dirty,setDirty]=useState(false);
  function switchTo(fn){
    if(dirty&&!confirm('Discard unsaved readiness edits?'))return;
    setDirty(false);fn();
  }
  return <section className="readiness" aria-label="Readiness review">
    {reader&&<ReportReader {...reader} inventory={files} onClose={()=>setReader(null)}/>}
    <div className="modes">{sections.map(name=><button key={name} aria-pressed={section===name}
      onClick={()=>section!==name&&switchTo(()=>setSection(name))}>{name}</button>)}</div>
    {section!=='Prepare'&&<>
      <div className="tools">
        {threats.length>0&&<label className="select">Saved threats
          <select value={threats.some(t=>t.term===term)?term:''} onChange={e=>switchTo(()=>setTerm(e.target.value))}>
            <option value="">Custom search</option>
            {threats.map(t=><option key={t.term} value={t.term}>{t.term} · {t.count} sessions ({t.reports} with reports)</option>)}
          </select>
        </label>}
        <label className="search">Threat
        <input type="search" placeholder="Name, CVE or article title" value={term}
          onChange={e=>switchTo(()=>setTerm(e.target.value))}/></label>
        <span className="count">{rows.length} sessions · {reports} with saved reports</span>
        {files.length>0&&<button className="action" onClick={()=>open(files,'All saved reports')}>All Markdown ({files.length})</button>}</div>
      <p className="muted">Suggestions are ranked by sessions with reports, not severity. Matches use saved titles, including URLs. Check the matches before treating them as one threat.</p>
      {rows.length>0&&!reports&&<p className="notice">No saved reports for these sessions. Check collection health in Data &amp; Settings.</p>}
      {reports>0&&!files.some(f=>f.items.length)&&<p className="notice">No mapped outcomes. You can read saved Markdown directly. To classify reports, review AI extraction from original reports under Work &amp; Outcomes → Intake to outcome map.</p>}
    </>}
    {section==='Respond'&&rows.length>0&&<>
      <div className="value-grid">{[...signals].map(([agent,count])=><div className="value-metric" key={agent}>
        <h3>{agent}</h3><strong>{count}</strong> sessions with findings
      </div>)}</div>
      <div className="value-panel"><h3>First 72 hours</h3>
        <p>Targets start at publication. Counts use classified report findings, not withheld items. Findings do not verify protection.</p>
        <ol>{phases.map(([time,name,owner,check,agent])=><li key={name}>
          <b>{time}</b><div><strong>{name}</strong><p className="muted">{owner} · {check}</p></div>
          {signals.get(agent)?<div><span className="count">{signals.get(agent)} with findings</span>
            {mappedReports(rows,agent).length>0&&<button className="action" onClick={()=>open(mappedReports(rows,agent),name)}>View reports</button>}</div>:<span className="muted">Needs evidence</span>}
        </li>)}</ol>
      </div>
    </>}
    {section!=='Prepare'&&(rows.length?<Evidence rows={rows} open={open}/>:<p className="empty">
      {!data.tenantId?'Save your registration in Data & Settings, then select Collect / refresh data.':
        !paths.length?'No saved sessions yet. Use Data & Settings to collect or reload saved evidence.':
        !threats.length?'No threat profiles or CVEs detected. Search saved session titles or refresh after running a threat playbook.':
        'Select a saved threat or search for a name, CVE or article title.'}</p>)}
    {data.tenantId&&(section!=='Respond'||rows.length>0)&&(section==='Prepare'||term.trim())&&
      <div className="value-panel" onChange={()=>setDirty(true)}>
        <h3>{section==='Prepare'?'Standing readiness · tenant-wide':`${section==='Respond'?'Fix or shield':section} · ${term.trim()}`}</h3>
        <p>Analyst entries only, not independently verified. Saved in this browser for this tenant{section!=='Prepare'?' and search term':''}. Use references, not sensitive evidence or credentials.</p>
        <Review key={section+key} storageKey={key} onSaved={()=>setDirty(false)}>{(values,field)=>
          section==='Prepare'?<>
            <strong>{controls.filter(([name])=>values[name]==='Verified').length} of {controls.length} marked verified</strong>
            <p>Links open in a new tab. Check the portal tenant before reviewing settings. Access depends on licensing and permissions.</p>
            <div className="value-grid standing-grid">{controls.map(([name,check,links,details])=><div className="value-metric" key={name}>
              <h3>{name}</h3>
              <div><p>{check}</p>{details&&<details><summary>Review details</summary><p>{details}</p></details>}</div>
              <ReviewLinks links={links}/>
              <div className="standing-fields">{field(name,'Status',['Verified','Partial','Gap'])}{field(name+'ref','Evidence reference')}</div>
            </div>)}</div></>:section==='Measure'||section==='Respond'?<>
              {section==='Respond'&&<>
                <p>Review the Risk Reduction Agent plan in Defender. Approval does not apply a shield here. Predictive shielding during an attack is separate.</p>
                <ReviewLinks links={shieldLinks}/>
                <div className="value-grid">
                  {field('patchAvailable','Patch availability',['Available','Not available'])}
                  {field('shieldPlan','Shielding plan',['Recommended','Approved','Declined','Not applicable'])}
                </div>
              </>}
              <p>Respond and Measure share saved times. Record only verified milestones for the same scope, with separate evidence references. Leave unused milestones blank.</p>
              {field('published','Article published (UTC)','datetime-local')}
              <div className="value-grid">{(section==='Respond'?protectionTimes:[...protectionTimes,...metrics]).map(metric=><Metric key={metric[0]} {...{metric,values,field}}/>)}</div>
            </>:<>
              <p>Escalate overdue decisions to the security lead. Approval is not proof of implementation.</p>
              {phases.map(([,name,owner,check])=><details key={name}>
                <summary>{name} · {values[name]||'Decision not recorded'} · {values[name+'owner']||owner+' (suggested)'}</summary>
                <p>{check}</p><div className="value-grid">
                  {field(name,'Decision',['Pending','Approved','Redirected','Stopped','Risk accepted'])}
                  {field(name+'owner','Accountable owner')}{field(name+'due','Deadline (UTC)','datetime-local')}
                  {field(name+'gap','Gap or compensating control')}{field(name+'risk','Rationale and residual risk')}{field(name+'proof','Verification reference')}
                </div>
              </details>)}</>
        }</Review>
      </div>}
    {!data.tenantId&&<p className="empty">Set up a tenant to record readiness reviews.</p>}
  </section>;
}

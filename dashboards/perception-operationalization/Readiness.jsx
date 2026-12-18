import React,{useEffect,useMemo,useRef,useState} from 'react';
import {buildOutcomeMap,outcomeCoverage} from './outcomeMap.js';
import {discoverThreats,mappedReports,measure,reportSignals,threatSessions} from './readiness.js';
import ReportCitation from './ReportCitation.jsx';
import './readiness.css';

const phases=[
  ['0–1 h','Understand the threat','Security lead','Confirm relevance and scope.','Threat Intelligence'],
  ['0–1 h','Find affected assets','Exposure team','Assign owners to the affected inventory.','Recon'],
  ['1–4 h','Validate exposure','Exposure team','Record reachability for each asset.'],
  ['4–24 h','Fix or shield','Service owner','Verify the change and service health.','Posture Prioritization'],
  ['Day 1','Detect the behavior','Detection engineering','Confirm tested, active rules and coverage gaps.','Detection Authoring'],
  ['Days 1–3','Review prior activity','Hunting team','Document the lookback period and verdict.'],
  ['Ongoing','Triage and contain','SOC lead','Verify alert closure and containment decisions.']
];
const controls=[
  ['Internet exposure','External inventory and priority fixes'],
  ['Web apps and APIs','Prevention policies and access controls'],
  ['Servers','Endpoint coverage on exposed hosts and domain controllers'],
  ['Sign-ins','Conditional access and phishing-resistant MFA'],
  ['Secrets and identities','Rotation, least privilege and consent reviews'],
  ['Logging','Available sources and retention for the hunt window'],
  ['Response','Automated response coverage and escalation arrangements'],
  ['Posture','Recurring exposure reviews and ownership']
];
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

function ReportReader({files,label,onClose}){
  const dialog=useRef(null);
  const [index,setIndex]=useState(0);
  const [result,setResult]=useState(null);
  const file=files[index];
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
    <select aria-label="Select saved report" value={index} onChange={e=>setIndex(Number(e.target.value))}>
      {files.map((f,i)=><option key={i} value={i}>{i+1}. {[...new Set(f.items.map(x=>x.kind))].join(', ')||'No mapped outcome'} · {f.title}</option>)}
    </select>
    <p>{file.title}</p>
    <p className="muted">Collected: {file.collected||'Not recorded'}{file.retained?' · Retained from earlier collection':''}</p>
    <details><summary>Source and mapped outcomes ({file.items.length})</summary>
      <p>Session: {file.session}</p><p>Output: {file.outputId}</p><code>SHA-256: {file.hash}</code>
      {file.items.map(item=><p key={item.runId}><b>{item.kind} · line {item.sourceLine}</b> — {item.detail}</p>)}
    </details>
    {result?.file!==file?<p role="status">Loading saved Markdown…</p>:result.error?<p role="alert">{result.error}</p>:
      <pre tabIndex="0" aria-label="Original Markdown" key={index}>{result.text}</pre>}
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
  const key=JSON.stringify(['readiness-v1',data.tenantId,section==='Prepare'?null:term.trim().toLowerCase(),section]);
  const reports=rows.filter(p=>p.evidence.reportCount>0).length;
  const signals=phases.map(p=>p[4]?reportSignals(rows,p[4]):[]);
  const [reader,setReader]=useState(null);
  const open=(files,label)=>setReader({files,label});
  const files=mappedReports(rows);
  const [dirty,setDirty]=useState(false);
  function switchTo(fn){
    if(dirty&&!confirm('Discard unsaved readiness edits?'))return;
    setDirty(false);fn();
  }
  return <section className="readiness" aria-label="Readiness review">
    {reader&&<ReportReader {...reader} onClose={()=>setReader(null)}/>}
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
      <div className="value-grid">{phases.map((p,i)=>p[4]&&<div className="value-metric" key={p[4]}>
        <h3>{p[4]}</h3><strong>{signals[i].length}</strong> sessions with findings
      </div>)}</div>
      <div className="value-panel"><h3>First 72 hours</h3>
        <p>Targets start at publication. Counts use classified report findings, not withheld items. Findings do not verify protection.</p>
        <ol>{phases.map(([time,name,owner,check],i)=><li key={name}>
          <b>{time}</b><div><strong>{name}</strong><p className="muted">{owner} · {check}</p></div>
          {signals[i].length?<div><span className="count">{signals[i].length} with findings</span>
            {mappedReports(rows,phases[i][4]).length>0&&<button className="action" onClick={()=>open(mappedReports(rows,phases[i][4]),name)}>View reports</button>}</div>:<span className="muted">Needs evidence</span>}
        </li>)}</ol>
      </div>
    </>}
    {section!=='Prepare'&&(rows.length?<Evidence rows={rows} open={open}/>:<p className="empty">
      {!data.tenantId?'Save your registration in Data & Settings, then select Collect / refresh data.':
        !paths.length?'No saved sessions yet. Use Data & Settings to collect or reload saved evidence.':
        !threats.length?'No threat profiles or CVEs detected. Search saved session titles or refresh after running a threat playbook.':
        'Select a saved threat or search for a name, CVE or article title.'}</p>)}
    {section!=='Respond'&&data.tenantId&&(section==='Prepare'||term.trim())&&
      <div className="value-panel" onChange={()=>setDirty(true)}>
        <h3>{section==='Prepare'?'Standing readiness · tenant-wide':`${section} · ${term.trim()}`}</h3>
        <p>Analyst entries only, not independently verified. Saved in this browser for this tenant{section!=='Prepare'?' and search term':''}. Use references, not sensitive evidence or credentials.</p>
        <Review key={key} storageKey={key} onSaved={()=>setDirty(false)}>{(values,field)=>
          section==='Prepare'?<>
            <strong>{controls.filter(([name])=>values[name]==='Verified').length} of {controls.length} marked verified</strong>
            <div className="value-grid">{controls.map(([name,check])=><div className="value-metric" key={name}>
              <h3>{name}</h3><p>{check}</p>{field(name,'Status',['Verified','Partial','Gap'])}{field(name+'ref','Evidence reference')}
            </div>)}</div></>:section==='Measure'?<>
              {field('published','Article published (UTC)','datetime-local')}
              <div className="value-grid">{metrics.map(metric=><Metric key={metric[0]} {...{metric,values,field}}/>)}</div>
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

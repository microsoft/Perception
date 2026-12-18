import React,{useEffect,useState} from 'react';
import {applyCapacityDefaults,capacityBaselineKey,capacityResearchInputs,capacityResearchSources,emptyCapacityBaseline,estimateWorkflowCapacity,researchCapacityBaseline,validateCapacityBaseline,validateCapacityPlan,workflowCapacityScenario} from './operationalValue.js';

const hours=value=>value.toLocaleString(undefined,{maximumFractionDigits:2});
const emptyPlan=()=>({schemaVersion:2,workflows:{}});
export default function CapacityBaseline({data,workflows,unclassified,onBaseline,onInspectSession}){
  const storageKey=capacityBaselineKey(data);
  const [selected,setSelected]=useState('triage'),[scenario,setScenario]=useState('research-default'),[approved,setApproved]=useState(false);
  const [draft,setDraft]=useState({...emptyCapacityBaseline}),[saved,setSaved]=useState(null);
  const [problem,setProblem]=useState(''),[message,setMessage]=useState('');
  useEffect(()=>{
    setDraft({...emptyCapacityBaseline});setSaved(null);setProblem('');setMessage('');setSelected('triage');setScenario('research-default');setApproved(false);onBaseline(null);
    if(!storageKey)return;
    try {
      const raw=localStorage.getItem(storageKey);
      const plan=raw==null?emptyPlan():validateCapacityPlan(JSON.parse(raw));
      const effective=applyCapacityDefaults(plan),baseline=effective.workflows.triage;
      setDraft(baseline);setScenario(baseline.scenario);
      setSaved(plan);onBaseline(effective);
    } catch(error){setProblem(`Could not load saved capacity baselines: ${error.message}. Estimates are not applied. Reset all baselines to defaults to replace invalid data.`)}
  },[storageKey,onBaseline]);
  function chooseWorkflow(id){
    setSelected(id);setApproved(false);setMessage('');
    const baseline=saved?applyCapacityDefaults(saved).workflows[id]:researchCapacityBaseline(id);
    setDraft(baseline??{...emptyCapacityBaseline});setScenario(baseline?.scenario??'custom');
  }
  function chooseScenario(value){
    setScenario(value);setApproved(false);setMessage('');
    if(value==='custom')return;
    try {setDraft(value==='research-default'?researchCapacityBaseline(selected):workflowCapacityScenario(selected,value,new Date().toISOString().slice(0,10)))}
    catch(error){setProblem(error.message)}
  }
  function save(event){
    event.preventDefault();setProblem('');setMessage('');
    try {
      if(!storageKey)throw Error('Tenant and collection-window identity are required to save scoped baselines.');
      if(!saved)throw Error('Reset invalid saved baselines before saving an override.');
      if(!approved)throw Error('Review and approve the baseline and remaining human effort before applying.');
      const baseline=validateCapacityBaseline({...draft,scenario});
      const plan=validateCapacityPlan({...saved,workflows:{...saved.workflows,[selected]:baseline}});
      localStorage.setItem(storageKey,JSON.stringify(plan));
      setSaved(plan);onBaseline(applyCapacityDefaults(plan));setApproved(false);setMessage('Workflow override saved in this browser for this tenant and collection window.');
    } catch(error){setProblem(`Could not save workflow baseline: ${error.message}`)}
  }
  function clear(all=false){
    setProblem('');setMessage('');
    try {
      if(!storageKey)throw Error('Tenant and collection-window identity are required to reset scoped baselines.');
      if(!saved&&!all)throw Error('Reset all baselines to replace invalid saved data.');
      const remaining={...saved?.workflows};delete remaining[selected];
      const plan=all?emptyPlan():{schemaVersion:2,workflows:remaining};
      if(storageKey){
        if(Object.keys(plan.workflows).length)localStorage.setItem(storageKey,JSON.stringify(plan));
        else localStorage.removeItem(storageKey);
      }
      const effective=applyCapacityDefaults(plan);
      setSaved(plan);setDraft(effective.workflows[selected]);setScenario(effective.workflows[selected].scenario);setApproved(false);onBaseline(effective);
      setMessage(all?'All workflow overrides cleared; research-informed defaults restored.':'Selected workflow override cleared; research-informed default restored.');
    } catch(error){setProblem(`Could not clear capacity baselines: ${error.message}`)}
  }
  const effective=saved?applyCapacityDefaults(saved):null;
  const estimate=estimateWorkflowCapacity(workflows,effective);
  const field=(key,label,props={})=><label>{label}<input {...props} value={draft[key]} onChange={event=>{
    const changedDefaultMinutes=scenario==='research-default'&&(key==='manualMinutes'||key==='reviewMinutes');
    setDraft(current=>({...current,[key]:event.target.value,...(changedDefaultMinutes?{source:`Customer-edited minutes; starting model only: ${current.source}`}:{})}));
    setScenario('custom');setApproved(false);setMessage('');
  }}/></label>;
  return <details className="value-panel" aria-labelledby="capacity-baseline">
    <summary id="capacity-baseline">Workflow capacity scenarios</summary>
    <p>Every supported specialist starts with a research-informed estimate. Saved customer overrides take precedence. Review the sources, absolute-time assumptions and proxy mappings below before using these estimates in a business case.</p>
    <div className="notice"><div><strong>Research-informed default model - estimated, not measured savings</strong>
      <p>Defaults combine published task-specific time-reduction percentages with explicit manual-effort assumptions. Only the investigation default has an external absolute-time anchor, from one customer interview about a narrower log-correlation task. Other manual minutes are modeling assumptions; several research task mappings are proxies. Remaining human effort is modeled, not observed review time. Research concerns Security Copilot, not a measured evaluation of this Perception deployment.</p>
      <p>All values remain editable. Hypothetical low/base/high examples remain available but are not research findings or confidence intervals. Customer overrides require approval and save; opening the report does not write browser storage or call a model.</p>
    </div></div>
    <details aria-labelledby="capacity-research-heading"><summary id="capacity-research-heading">Estimate basis: foundational research and limits</summary>
      <h4>Sources used in default calculations</h4>
      <p>The existing Forrester inputs below are the calculation basis for defaults, not validation of customer-specific savings. Saved customer overrides use their own recorded assumptions instead. Additional studies are context only: they do not change manual minutes, reduction percentages, remaining human effort or calculated hours.</p>
      <div className="table-wrap"><table><caption>Research-default derivation for specialist workflows</caption><thead><tr><th>Workflow</th><th>Manual-time basis</th><th>Research time-reduction mapping</th><th>Modeled remaining human minutes</th></tr></thead><tbody>{workflows.filter(row=>!row.summaryOnly).map(row=>{
        const model=capacityResearchInputs[row.id],baseline=researchCapacityBaseline(row.id);
        return <tr key={row.id}><th>{row.label}</th><td>{model.manualBasis}</td><td>{model.reductionBasis}</td><td>{model.manualMinutes} × (1 − {model.reductionPercent}%) = {baseline.reviewMinutes}</td></tr>;
      })}</tbody></table></div>
      <ul>
        <li><a href={capacityResearchSources.reductions} target="_blank" rel="noreferrer">Forrester Projected TEI of Security Copilot (Microsoft-commissioned, November 2024)</a>: four interviewees and 307 surveyed SecOps decision-makers. Reported task-specific average time reductions are used as model inputs, not guaranteed improvements for this customer. The study advises readers to use their own estimates.</li>
        <li><a href={capacityResearchSources.manualInvestigation} target="_blank" rel="noreferrer">Forrester Security Copilot Spotlight (Microsoft-commissioned)</a>: one professional-services interview describes 1–2 hours of manual identity/access-log correlation. The 90-minute default is that interval’s midpoint, extrapolated to alert/attack investigation; not a universal investigation benchmark.</li>
      </ul>
      <h4>Additional research - context only</h4>
      <p>Evidence types are separated because a randomized task experiment, observational telemetry, customer interviews and vendor summaries answer different questions. None measures realized analyst hours saved by this Perception deployment. Percentages below are not averaged, combined or substituted into the model.</p>
      <div className="table-wrap"><table><caption>Supporting research by workflow; not used in calculations</caption><thead><tr><th>Source and evidence type</th><th>Relevant workflows and findings</th><th>Limits and use here</th></tr></thead><tbody>
        <tr><th><a href="https://cdn-dynmedia-1.microsoft.com/is/content/microsoftcorp/microsoft/final/en-us/microsoft-brand/documents/microsoft_security_copilot_economic_report_v4_accessible.pdf" target="_blank" rel="noreferrer">Microsoft Security Copilot randomized controlled task study (January 2024)</a><p>Controlled task experiment; Microsoft research.</p></th>
          <td>Alert triage and investigation context: professionals completed the overall tasks about 22% faster and incident summarization about 39% faster. In the accuracy-adjusted analysis, professionals took 26.3% longer on the response task.</td>
          <td>Effects differ by task and user experience; assistance can also increase task time. Summarization is not complete triage or investigation. These results do not set manual minutes or replace the existing reduction inputs.</td></tr>
        <tr><th><a href="https://arxiv.org/abs/2411.03116" target="_blank" rel="noreferrer">Microsoft: Generative AI and Security Operations Center Productivity (November 2024)</a><p>Observational live-operations telemetry; Microsoft research.</p></th>
          <td>Alert/attack investigation context: Security Copilot adoption was associated with a 30.13% reduction in incident mean time to resolution three months after adoption, relative to a control group.</td>
          <td>Unobserved confounders prevent causal identification. Incident resolution time is not active analyst effort and cannot be substituted into the capacity formula or used to claim faster response here.</td></tr>
        <tr><th><a href="https://arxiv.org/abs/2504.08805" target="_blank" rel="noreferrer">Microsoft: Generative AI in Live Operations (March 2025 paper; submitted to arXiv April 2025)</a><p>Observational security, DLP and endpoint-management telemetry; Microsoft research.</p></th>
          <td>Triage and investigation context: adoption was associated with 22.88% fewer alerts per incident and 18.38% shorter DLP-alert classification time.</td>
          <td>Alert counts are not minutes. DLP classification is a different task from general SOC triage. Associations are not causal proof or a universal time-reduction range for these workflows.</td></tr>
        <tr><th><a href="https://cloud.google.com/blog/products/identity-security/customers-cite-319-percent-roi-with-gemini-in-google-security-operations" target="_blank" rel="noreferrer">Google summary of IDC and Omdia research (December 2, 2026)</a><p><a href="https://cloud.google.com/resources/content/idc-business-value-google-secops-gemini-report" target="_blank" rel="noreferrer">IDC customer interviews</a> and <a href="https://cloud.google.com/resources/content/omdia-agentic-defense-google-secops" target="_blank" rel="noreferrer">Omdia technical first look</a>; vendor-published summary concerning Google Security Operations.</p></th>
          <td>Investigation, reconnaissance and detection context: Google reports IDC findings of 48% individual-investigation-task efficiency improvement and 38% team efficiency improvement. Its agent discussion describes manual hunts spanning multiple days and attack reverse-engineering plus rule writing, testing and deployment taking up to a week.</td>
          <td>Reported efficiency is not automatically an equivalent percentage reduction in time. Team-level capacity, elapsed workflow duration and active analyst minutes have different denominators. These broader, cross-product workflows do not establish that the 120-minute package assumptions are conservative.</td></tr>
        <tr><th><a href="https://www.prnewswire.com/news-releases/rezilion-and-ponemon-release-new-report-finds-thousands-of-hours-lost-to-vulnerability-backlog-management-due-to-lack-of-prioritization-and-automation-301623779.html" target="_blank" rel="noreferrer">Ponemon: The State of Vulnerability Management in DevSecOps (September 2022)</a><p>Rezilion-sponsored survey of 634 practitioners; findings reported in the sponsor's press release.</p></th>
          <td>Posture-prioritization context: 85% of respondents reported taking more than 16 minutes to prioritize one vulnerability in development.</td>
          <td>This is self-reported time per development vulnerability, not a measured posture package or AI time reduction. Package size and task comparability are unknown; no vulnerability-count multiplier is applied.</td></tr>
        <tr><th><a href="https://info.menlosecurity.com/rs/281-OWV-899/images/SANs-Threat-Hunting_Menlo-Security-Report.pdf" target="_blank" rel="noreferrer">SANS 2026 Threat Hunting Survey</a><p>Practitioner survey.</p></th>
          <td>Reconnaissance context: 31% of respondents report a typical hunt duration of 9–24 hours.</td>
          <td>Survey-reported duration is not established active analyst effort or a baseline for every threat assessment. It is not used in calculations.</td></tr>
      </tbody></table></div>
      <p><strong>Remaining uncertainty:</strong> the 60-minute threat-intelligence assessment baseline has no published minutes-per-report benchmark in these sources and remains a planning assumption. Lower assumed manual minutes do not necessarily offset higher reduction percentages; the resulting hours are not established as conservative.</p>
      <p className="muted">Use customer measurements to replace modeled inputs. A whole threat hunt, a threat assessment and a single alert investigation are different tasks. Do not mix their denominators or count each report, rule, recommendation or asset as a full investigation. This research does not establish financial savings, reinvested capacity or risk reduction.</p>
    </details>
    <div className="notice"><div><strong>Component-based calculation</strong><p>Each successful specialist is counted once per completed session, including inside whole-threat assessments. A session can contain several specialist packages. The total adds specialist hours only; whole-threat rows are summaries of those same hours, not additional estimates. Repeated runs, rules and report claims do not multiply a package. Component baselines must describe non-overlapping human tasks; orchestration overhead and actual savings are not established.</p></div></div>
    <p>Session and specialist-run success are required for hours. {unclassified} completed sessions have no supported successful specialist and are excluded from capacity, not hidden from activity. The old whole-threat baseline is inactive; any saved values are retained but no longer added.</p>
    <div className="table-wrap"><table><caption>Completed workflow sessions and applied estimates</caption><thead><tr><th>Workflow</th><th>Observed specialist work</th><th>Eligible sessions</th><th>Manual minutes / specialist package</th><th>Remaining human minutes / package</th><th>Estimated net hours</th><th>Estimate basis</th></tr></thead><tbody>
      {workflows.map(row=>{
        const baseline=effective?.workflows[row.id],calculation=estimate?.rows.find(value=>value.id===row.id);
        return <tr key={row.id}><th>{row.label}</th><td>{row.activity?<><strong>{row.activity.successfulRuns} successful {row.activity.successfulRuns===1?'run':'runs'} / {row.activity.successfulSessions} {row.activity.successfulSessions===1?'session':'sessions'}</strong>
          <br/><span className="value-evidence value-evidence-observed">Observed</span>
          {row.activity.allocations.map(allocation=><p key={allocation.workflowId||'unallocated'}>{allocation.sessions} {allocation.sessions===1?'session':'sessions'} {allocation.workflowId===row.id?'estimated in this row':allocation.workflowId?`included in ${allocation.label} (no additional hours here)`:'not eligible for capacity; inspect the reason below'}</p>)}
          {row.activity.bundledSessions>0&&<p>{row.activity.bundledSessions} also in the whole-threat summary; hours added only in this specialist row.</p>}
          {row.activity.runs.length>0&&<details><summary>Inspect {row.activity.runs.length} saved specialist {row.activity.runs.length===1?'run':'runs'}</summary><ul>{row.activity.runs.map(run=><li key={JSON.stringify([run.sessionId,run.runId])}>
            <p>{run.title||row.label} · Run: {run.state||'Unknown'} · Session: {run.sessionState||'Unknown'}</p>
            <p>Workflow: {run.workflow||'Not recorded'}. {run.capacityWorkflowLabel?`Capacity calculated in ${run.capacityWorkflowLabel}.`:run.exclusion}{run.inThreatAssessment?' Also shown in the whole-threat component summary.':''}</p>
            <p>Session: <code>{run.sessionId}</code><br/>Run: <code>{run.runId}</code></p>
            {onInspectSession&&<button type="button" className="action secondary" onClick={()=>onInspectSession(run.sessionId,({intelligence:'intelligence',reconnaissance:'reconnaissance',detection:'detection',posture:'remediation'})[row.id]||'')}>Inspect session report claims</button>}
          </li>)}</ul><p className="muted">Report claims are linked by session, not proven attribution to this individual run. Repeated runs do not multiply capacity. Missing published claims do not prove that the run produced no output.</p></details>}
          {row.activity.runs.length===0&&<p>No saved specialist runs in this evidence snapshot.</p>}
        </>:<>Component summary only; specialist hours are added on their own rows.</>}</td><td>{row.sessions.length}{row.summaryOnly&&<><br/>summary only</>}</td><td>{row.summaryOnly?'Component baselines':baseline?.manualMinutes??'Not set'}</td><td>{row.summaryOnly?'Component baselines':baseline?.reviewMinutes??'Not set'}</td>
          <td>{calculation?.hours!=null?`${hours(calculation.hours)} h`:'Not estimated'}{row.summaryOnly&&<p>Included component sum; not added to total.{calculation?.unconfiguredWorkPackages>0?' Partial: some component baselines are missing.':''}</p>}</td><td>{row.summaryOnly?'Sum of the observed specialists in these sessions. Any saved whole-threat baseline is retained but inactive.':baseline?<>{baseline.scenario==='research-default'?'Research-informed default':baseline.scenario==='custom'?'Customer baseline':`Hypothetical ${baseline.scenario}`}<br/>{baseline.source}<br/>{baseline.date}{baseline.scenario==='research-default'&&<><br/><a href={capacityResearchSources.reductions} target="_blank" rel="noreferrer">Reduction source (commissioned study)</a>{row.id==='investigation'&&<> · <a href={capacityResearchSources.manualInvestigation} target="_blank" rel="noreferrer">Manual-time interview</a></>}</>}</>:'Not applied'}</td></tr>;
      })}
    </tbody></table></div>
    <form className="capacity-inputs" onSubmit={save}>
      <label>Workflow to configure<select value={selected} onChange={event=>chooseWorkflow(event.target.value)}>{workflows.filter(row=>!row.summaryOnly).map(row=><option key={row.id} value={row.id}>{row.label}</option>)}</select></label>
      <label>Planning scenario<select value={scenario} onChange={event=>chooseScenario(event.target.value)}><option value="research-default">Research-informed default model</option><option value="custom">Customer-defined baseline</option><option value="low">Hypothetical low</option><option value="base">Hypothetical base</option><option value="high">Hypothetical high</option></select></label>
      {field('manualMinutes','Manual analyst minutes per comparable workflow session',{type:'number',min:0,max:1440,step:'any',required:true})}
      {field('reviewMinutes','Remaining human review, follow-up and rework minutes per session',{type:'number',min:0,max:1440,step:'any',required:true})}
      {field('source','Baseline source or assumption',{type:'text',maxLength:500,required:true,placeholder:'For example: measured sample of comparable investigations'})}
      {field('date','Baseline date',{type:'date',required:true})}
      <label className="capacity-approval"><input type="checkbox" checked={approved} onChange={event=>setApproved(event.target.checked)}/>I reviewed these assumptions and remaining human effort for this workflow. The result is a hypothetical estimate, not measured savings.</label>
      <div className="data-actions"><button className="action" disabled={!storageKey||!approved||!saved}>Save workflow baseline</button><button type="button" className="action secondary" disabled={!storageKey} onClick={()=>clear()}>Restore selected default</button><button type="button" className="action secondary" disabled={!storageKey} onClick={()=>clear(true)}>Reset all baselines to defaults</button></div>
    </form>
    {!storageKey&&<p role="alert">Tenant and collection window are not recorded. No baseline can be saved or applied.</p>}
    {problem&&<p role="alert">{problem}</p>}{message&&<p role="status">{message}</p>}
    {estimate&&<div className="notice"><div>
      <strong>{estimate.hours<0?'Estimated additional human effort':'Estimated workflow capacity released'}: {hours(Math.abs(estimate.hours))} hours <span className="value-evidence value-evidence-estimated">Estimated</span></strong>
      <p>Sum of specialist packages × (manual analyst minutes − remaining human minutes) ÷ 60. {estimate.workPackages} specialist packages across {estimate.sessions} distinct completed sessions. Whole-threat summaries are not added again. {estimate.unconfiguredWorkPackages} packages across {estimate.unconfiguredSessions} sessions lack a component baseline and remain unestimated.</p>
      <p>Negative rows reduce the total. Agent elapsed time is not subtracted. This is potential human capacity, not financial savings or proof of time reinvested.</p>
    </div></div>}
    <p className="muted">Defaults apply automatically to workflows without an override. Customer overrides are stored in this browser for this tenant and collection window, not shared across browsers or written to evidence files. Existing assumptions are retained. Restore/reset removes overrides and returns to defaults, not unknown values. No AI or collection request is made.</p>
    <details><summary>Inspect qualifying specialist packages and bundle summaries</summary>{workflows.filter(row=>row.sessions.length).map(row=><section key={row.id}><h4>{row.label} ({row.sessions.length}){row.summaryOnly?' - summary only':''}</h4><ul>{row.sessions.map(session=><li key={session.sessionId}>{session.title||row.label} <code>{session.sessionId}</code></li>)}</ul></section>)}</details>
  </details>;
}

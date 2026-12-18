import React,{useMemo,useState} from 'react';
import {buildOperationalValue,estimateWorkflowCapacity} from './operationalValue.js';
import BehaviorAnalysis from './BehaviorAnalysis.jsx';
import CapacityBaseline from './CapacityBaseline.jsx';
import CapacityHistory from './CapacityHistory.jsx';

const shown=value=>value==null?'Unknown':typeof value==='number'?value.toLocaleString():value;
const elapsed=ms=>ms==null?null:ms>=3600000?`${(ms/3600000).toFixed(1)} h`:ms>=60000?`${(ms/60000).toFixed(1)} min`:`${(ms/1000).toFixed(1)} sec`;
function Evidence({level='Observed'}){return <span className={`value-evidence value-evidence-${level.toLowerCase()}`}>{level}</span>}
function Metric({label,value,note,level=value==null?'Unknown':'Observed'}){
  return <article className="value-metric"><h3>{label}</h3><strong>{shown(value)}</strong><Evidence level={level}/><p>{note}</p></article>;
}
function UnknownRow({label,missing}){return <tr><th>{label}</th><td><Evidence level="Unknown"/></td><td>{missing}</td></tr>}

export default function OperationalValue({data,onPublished}){
  const report=useMemo(()=>buildOperationalValue(data),[data]);
  const {scope,outcomes,duration,baseline,alignment}=report;
  const [capacityBaseline,setCapacityBaseline]=useState(null);
  const capacity=estimateWorkflowCapacity(report.capacityWorkflows,capacityBaseline);
  return <section className="operational-value" aria-label="Operational Value">
    <div className="desk-heading"><div><span className="eyebrow">From activity to operational value</span><h2>Operational Value</h2></div></div>
    <p>What the saved evidence shows, what the reports claim, and what still needs measurement. This is not an ROI or independently verified security-impact statement.</p>
    <div className="notice"><div>
      <strong>{scope.partial?'Partial evidence coverage':'Saved snapshot scope'}</strong>
      <p>Snapshot: {scope.asOf||'Not recorded'}. Collection window: {scope.since||'Not recorded'} to {scope.until||'Not recorded'}.</p>
      <p>{shown(scope.inventorySessions)} session identities in the saved catalog; {shown(scope.evidenceSessions)} sessions represented in saved evidence.
        {' '}{shown(scope.classifiedReports)} current original reports classified of {shown(scope.eligibleReports)} eligible reports; {shown(scope.readableReports)} readable reports saved across the evidence cohort. The catalog is not a processed-alert denominator.</p>
      <p>{scope.generatedAt?`Published outcome extraction: ${scope.generatedAt}.`:'No published outcome extraction yet. Running checkpoint results are not counted as published outcomes.'}
        {scope.truncatedReports>0?` ${shown(scope.truncatedReports)} classified reports use only their first 60,000 characters.`:''}
        {scope.staleReports>0?` ${shown(scope.staleReports)} changed or unavailable report extractions are excluded.`:''}</p>
    </div></div>
    <div className="value-grid">
      <Metric label="Recorded output claims" value={outcomes.recorded} note="AI-extracted items from current original reports, excluding withheld candidates. Not unique threats, assets or verified fixes."/>
      <Metric label="Median successful agent-run time" value={elapsed(duration.medianMs)} note={`${duration.timedRuns} of ${duration.successfulRuns} successful runs have usable durations. Elapsed run time is not analyst effort avoided or end-to-end investigation time.`}/>
      <Metric label={capacity?.hours<0?'Additional human effort':'Estimated analyst time saved'} value={capacity?`${Math.abs(capacity.hours).toLocaleString(undefined,{maximumFractionDigits:2})} h`:null} level={capacity?'Estimated':'Unknown'} note={capacity?`Research-informed defaults / customer overrides applied to ${capacity.workPackages} specialist packages across ${capacity.sessions} completed sessions. Bundle summaries are not added. Not measured savings or elapsed response acceleration.`:'Workflow estimates are unavailable. Check tenant/window identity or baseline-loading errors below.'}/>
      <Metric label="Response readiness" value={null} note="Time to usable findings and a recommended action requires agreed readiness criteria. Comparable elapsed-time measurements are not yet available."/>
    </div>
    <CapacityHistory estimate={capacity}/>
    <CapacityBaseline key={JSON.stringify([data.tenantId,data.sessionWindow?.since,data.sessionWindow?.until])} data={data} workflows={report.capacityWorkflows} unclassified={report.unclassifiedCompletedSessions} onBaseline={setCapacityBaseline}/>

    <section className="value-panel" aria-labelledby="value-readiness">
      <h3 id="value-readiness">Response readiness and timing</h3>
      <p>Separate evidence preparation from the customer's decision and execution process. Tags may affect priority, routing and approval requirements; one workspace-wide response-time average could mix incomparable cases.</p>
      <div className="table-wrap"><table><caption>Response stages and timing evidence needed</caption><thead><tr><th>Stage</th><th>Evidence level / value</th><th>Evidence needed</th></tr></thead><tbody>
        <UnknownRow label="Time to decision-ready evidence" missing="Threat intake to usable findings and a recommended action that meet agreed readiness criteria. Requires linked timestamps and evidence of readiness; generating a report alone does not establish it."/>
        <UnknownRow label="Decision delay" missing="Decision-ready evidence to an approved response decision, including queueing, ownership and required human approvals. Requires linked decision and approval records."/>
        <UnknownRow label="Execution time" missing="Approved response decision to action completion and verification. Requires linked execution and verification timestamps, including actions in external systems."/>
      </tbody></table></div>
      <p>Compare only cases with similar workflows, threat type and severity, and tag/policy groups. Use tags and policies recorded at the time of each case, not just their current values. Missing context prevents a like-for-like comparison; no such comparison is calculated here yet.</p>
      <p className="muted">Estimated capacity hours and agent-run durations do not establish hours of faster response. Readiness is distinct from approval, completed action and independently verified risk reduction.</p>
    </section>

    <section className="value-panel" aria-labelledby="value-baseline"><h3 id="value-baseline">Baseline comparison - Defender and Perception</h3>
      <div className="value-grid">
        <Metric label="Comparable classification pairs" value={baseline.comparable} note={`${baseline.rows.length} saved incident/session pairs. Both classifications must be known and both saved evidence-completeness flags true.`}/>
        <Metric label="Recorded classification agreement" value={baseline.agreementPercent==null?null:`${baseline.agreementPercent.toFixed(1)}%`} note={`${baseline.matching} matching and ${baseline.different} differing comparable pairs. Agreement is not independently established accuracy.`}/>
      </div>
      <p className="muted">Human investigation time, human review effort, agent cost, rework and independent ground truth are not recorded. Comparison confidence is limited. Sources may have different collection times; a difference can reflect timing rather than an incorrect verdict.</p>
      <details><summary>Inspect recorded comparisons ({baseline.rows.length})</summary><div className="table-wrap"><table><caption>Saved classification pairs and missing evidence</caption><thead><tr><th>Incident / session</th><th>Defender</th><th>Perception</th><th>Comparison</th><th>Evidence limits</th></tr></thead><tbody>
        {baseline.rows.map(row=><tr key={JSON.stringify([String(row.incidentId),row.sessionId])}><td><a href={'#outcomes?incident='+encodeURIComponent(row.incidentId)}>Incident #{row.incidentId}</a><br/><code>{row.sessionId}</code></td>
          <td>{row.defenderClassification||'Not recorded'}<br/><span className="muted">Determination: {row.defenderDetermination||'Not recorded'}</span></td>
          <td>{row.perceptionClassification||'Not recorded'}<br/><span className="muted">Determination: {row.perceptionDetermination||'Not recorded'}</span></td>
          <td>{row.result==='not-comparable'?'Not comparable':row.result==='matching'?'Matching recorded classifications':'Different recorded classifications'} <Evidence/></td>
          <td>{row.limitation}<br/><span className="muted">Defender source: {row.defenderContentAsOf||'Not recorded'}<br/>Perception source: {row.perceptionContentAsOf||'Not recorded'}</span></td></tr>)}
      </tbody></table></div></details>
    </section>

    <section className="value-panel" aria-labelledby="value-adoption"><h3 id="value-adoption">Adoption and trust</h3>
      <p><Evidence/> {alignment.reviewed} distinct sessions have a saved report-alignment assessment
        {alignment.eligible==null?'':` from ${alignment.eligible} eligible saved sessions`}; {alignment.potentialDeviations} have a potential report deviation. Multiple agent runs sharing a session review count once.</p>
      <p className="muted">This is sampled AI report alignment, not a human review, override rate, execution audit or permission to expand autonomy.</p>
      <div className="table-wrap"><table><caption>Intake coverage within the saved evidence cohort</caption><thead><tr><th>Intake</th><th>Sessions</th><th>Classified reports</th><th>Output claims</th><th>Median successful run</th><th>Agent spend</th></tr></thead><tbody>
        {report.byIntake.map(row=><tr key={row.intake}><th>{row.intake}</th><td>{row.sessions.toLocaleString()}</td><td>{row.reports.toLocaleString()}</td><td>{scope.classifiedReports?row.outputs.toLocaleString():'Not published'}</td><td>{shown(elapsed(row.medianMs))}<br/><span className="muted">{row.timedRuns} timed runs</span></td><td><Evidence level="Unknown"/></td></tr>)}
      </tbody></table></div>
      <p className="muted"><Evidence/> Counts describe saved records, not tenant-wide adoption. Incident links do not multiply a session or its report claims. Unclassified intake remains visible.</p>
      <div className="table-wrap"><table><caption>Adoption evidence still needed</caption><thead><tr><th>Measure</th><th>Evidence level / value</th><th>Evidence needed</th></tr></thead><tbody>
        <UnknownRow label="Eligible alerts vs. alerts processed" missing="An authoritative eligible-alert denominator and a complete processed-alert inventory for the same window."/>
        <UnknownRow label="Workload / environment coverage" missing="Eligible workload and environment inventories linked to processed work."/>
        <UnknownRow label="Human-reviewed vs. autonomous outcomes; overrides" missing="Human decisions, review effort, overrides and recorded autonomy levels."/>
        <UnknownRow label="Budget and analyst-workload trends" missing="Time-series agent billing, budget limits and measured human workload."/>
      </tbody></table></div>
    </section>
    <section className="value-panel" aria-label="Metric evidence definitions"><h3>Evidence levels</h3><dl className="value-definitions">
      <div><dt><Evidence/></dt><dd>Directly recorded system values or counts of saved records. AI-extracted report claims retain their source limitations.</dd></div>
      <div><dt><Evidence level="Estimated"/></dt><dd>Calculated from a research-informed default model, customer-entered baseline or approved hypothetical scenario. Workflow capacity estimates are not observed savings or financial ROI.</dd></div>
      <div><dt><Evidence level="Verified"/></dt><dd>Confirmed by independent outcome evidence. Report statements and matching dispositions do not qualify.</dd></div>
      <div><dt><Evidence level="Unknown"/></dt><dd>Missing or insufficient evidence, not zero value or proof that no work occurred.</dd></div>
    </dl></section>
    {onPublished&&<details><summary>Original-report extraction progress and controls</summary>
      <p className="muted">This report uses published results only. Completing extraction updates saved data; starting or retrying extraction still requires explicit model-use consent.</p>
      <BehaviorAnalysis outcomes availableReports={scope.eligibleReports??0} onPublished={onPublished}/>
    </details>}
  </section>;
}

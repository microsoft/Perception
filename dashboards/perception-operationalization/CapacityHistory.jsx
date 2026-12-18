import React from 'react';
import {buildCapacityHistory} from './operationalValue.js';

const seriesStyles={
  triage:{stroke:'#3f6653',strokeDasharray:'2 3'},
  investigation:{stroke:'#a4593c',strokeDasharray:'8 3'},
  intelligence:{stroke:'#4f63a6'},
  reconnaissance:{stroke:'#896735',strokeDasharray:'12 3 2 3'},
  detection:{stroke:'#76528a',strokeDasharray:'5 3'},
  posture:{stroke:'#267580',strokeDasharray:'12 4'}
};
const hours=value=>value.toLocaleString(undefined,{maximumFractionDigits:2});
const dayTime=date=>Date.parse(`${date}T00:00:00Z`);
const dateLabel=time=>new Date(time).toLocaleDateString(undefined,{day:'numeric',month:'short',year:'numeric',timeZone:'UTC'});

export default function CapacityHistory({estimate}){
  const history=buildCapacityHistory(estimate);
  const points=history?.points||[];
  const workflows=history?.workflows||[];
  let chart=null;
  if(points.length){
    const left=70,right=875,top=24,bottom=228;
    const start=dayTime(points[0].date)-86400000,end=dayTime(points.at(-1).date);
    const values=workflows.flatMap(workflow=>workflow.points.map(point=>point.cumulativeHours));
    const minimum=Math.floor(Math.min(0,...values));
    const maximum=Math.max(minimum+1,Math.ceil(Math.max(0,...values)));
    const x=time=>left+(time-start)/(end-start)*(right-left);
    const y=value=>bottom-(value-minimum)/(maximum-minimum)*(bottom-top);
    const dates=[start,...points.map(point=>dayTime(point.date))],stride=Math.ceil((dates.length-1)/4);
    chart=<div className="capacity-history-chart" role="region" aria-label="Scrollable accumulated capacity chart" tabIndex={0}>
      <svg viewBox="0 0 910 300" role="img" aria-labelledby="capacity-history-title" aria-describedby="capacity-history-description">
        <title id="capacity-history-title">Accumulated estimated analyst time saved by workflow and completion date</title>
        <desc id="capacity-history-description">Each color and line pattern represents a specialist workflow, not an additional total. Daily cumulative net time saved is modeled manual effort minus remaining human effort for dated successful specialist packages. Not measured elapsed response acceleration or financial savings. Undated packages are excluded from the lines and reconciled separately. Exact workflow values are available in the daily data table.</desc>
        {Array.from({length:5},(_,index)=>{
          const value=minimum+(maximum-minimum)*index/4;
          return <g key={index}><line x1={left} x2={right} y1={y(value)} y2={y(value)} stroke="var(--edge)"/><text x={left-10} y={y(value)+4} textAnchor="end">{hours(value)}</text></g>;
        })}
        <line x1={left} x2={right} y1={y(0)} y2={y(0)} stroke="var(--dim)"/>
        {workflows.filter(workflow=>workflow.datedPackages).map(workflow=><g key={workflow.id} data-workflow={workflow.id}>
          <path d={`M${left},${y(0)} ${workflow.points.map(point=>`H${x(dayTime(point.date))} V${y(point.cumulativeHours)}`).join(' ')} H${right}`}
            fill="none" {...seriesStyles[workflow.id]} strokeWidth="3" strokeLinejoin="round"/>
          {workflow.points.map(point=><circle key={point.date} cx={x(dayTime(point.date))} cy={y(point.cumulativeHours)} r="4" fill={seriesStyles[workflow.id].stroke}>
            <title>{`${workflow.label} - ${point.date} UTC: ${hours(point.cumulativeHours)} cumulative hours; ${hours(point.hours)} net hours from ${point.packages} packages that day.`}</title>
          </circle>)}
        </g>)}
        {dates.filter((time,index)=>index%stride===0||index===dates.length-1).map(time=><text key={time} x={x(time)} y={bottom+24} textAnchor={time===start?'start':time===end?'end':'middle'}>{dateLabel(time)}</text>)}
        <text x="18" y="126" textAnchor="middle" transform="rotate(-90 18 126)">Estimated net hours saved</text>
        <text x={(left+right)/2} y="286" textAnchor="middle">Successful completion date (UTC)</text>
      </svg>
    </div>;
  }
  return <section className="value-panel" aria-labelledby="capacity-history-heading">
    <h3 id="capacity-history-heading">Accumulated estimated analyst time saved by workflow</h3>
    <p>Each line shows estimated analyst time saved: modeled manual effort minus remaining human effort, including review and follow-up. Less human effort can support faster investigation and response, but this chart does not measure elapsed response acceleration or financial savings. Each specialist package is credited once on its earliest dated successful completion in a completed session; whole-threat summaries are not added.</p>
    {history?<p><span className="value-evidence value-evidence-estimated">Estimated</span> Across workflows: <strong>{hours(history.datedHours)} h</strong> from {history.datedPackages} dated packages. Undated: <strong>{hours(history.undatedHours)} h</strong> from {history.undatedPackages} packages. Overall estimate: <strong>{hours(history.totalHours)} h</strong>.</p>:<p>Capacity assumptions are unavailable. Check baseline-loading errors in Workflow capacity scenarios.</p>}
    {workflows.length>0&&<ul className="capacity-history-legend" aria-label="Workflow legend and accumulated hours">
      {workflows.map(workflow=><li key={workflow.id}>
        <svg viewBox="0 0 36 12" aria-hidden="true"><line x1="0" x2="36" y1="6" y2="6" {...seriesStyles[workflow.id]} strokeWidth="3"/></svg>
        <span>{workflow.label}: <strong>{hours(workflow.datedHours)} h dated</strong>{workflow.undatedPackages>0&&<>; {hours(workflow.undatedHours)} h undated ({workflow.undatedPackages} packages)</>}{!workflow.datedPackages&&'; no dated packages to plot'}</span>
      </li>)}
    </ul>}
    {chart||<p>No dated completed specialist packages are available to plot. No dates are inferred from run creation, elapsed duration, report publication or collection time.</p>}
    <p className="muted">Daily cumulative totals use UTC completion dates and start at zero before the first dated completion day, not a lifetime balance. Gaps do not imply continuous observation. Current assumptions are applied retrospectively; editing a baseline recalculates the entire curve for that workflow. Negative estimates reduce it. Undated work remains in the overall estimate but is not assigned an invented date.</p>
    {points.length>0&&<details><summary>Inspect daily estimated time saved by workflow</summary><div className="table-wrap"><table><caption>Daily estimated time saved by workflow (UTC); rows show days with recorded completions</caption><thead><tr><th>Workflow</th><th>Completion date (UTC)</th><th>Specialist packages</th><th>Daily net estimated hours saved</th><th>Cumulative workflow hours saved</th></tr></thead><tbody>
      {workflows.flatMap(workflow=>workflow.points.map(point=>({...point,id:workflow.id,label:workflow.label}))).sort((a,b)=>a.date.localeCompare(b.date)||a.label.localeCompare(b.label)).map(point=><tr key={`${point.id}:${point.date}`}><th>{point.label}</th><td>{point.date}</td><td>{point.packages}</td><td>{hours(point.hours)}</td><td>{hours(point.cumulativeHours)}</td></tr>)}
    </tbody></table></div></details>}
  </section>;
}

export const executionLabels={
  review:'Execution signal to review',
  'insufficient-evidence':'Execution evidence limited',
  'no-signal':'No execution signal observed'
};
export const alignmentLabels={
  'potential-deviation':'Potential report deviation',
  'no-deviation-observed':'No deviation in reviewed excerpts',
  'insufficient-evidence':'Insufficient / not reviewed'
};
export function agentReviewFlow(rows){
  return {
    analysisScope:'agent-review',
    agents:[...new Set(rows.map(r=>r.agentKey||r.agent||'Unknown agent'))].sort().map(agent=>({agent})),
    runs:rows.map(row=>({row,agent:row.agentKey||row.agent||'Unknown agent',
      analysis:{executionStatus:row.executionStatus,topicTheme:executionLabels[row.executionStatus],driftStatus:row.alignment.status}}))
  };
}

export function triageCounts(rows){
  const alerts=new Map();
  for(const row of rows){
    for(const id of row.triageAlertIds??[]){
      if(!alerts.has(id))alerts.set(id,new Set());
      const outcome=row.triageOutcome?.trim().toLowerCase();
      if(['false positive','true positive','benign positive'].includes(outcome)||outcome?.startsWith('conflicting report values:')){
        alerts.get(id).add(outcome);
      }
    }
  }
  const counts={total:alerts.size,falsePositive:0,truePositive:0,benignPositive:0,noConclusion:0};
  for(const values of alerts.values()){
    const outcome=values.size===1?[...values][0]:null;
    counts[({'false positive':'falsePositive','true positive':'truePositive','benign positive':'benignPositive'})[outcome]??'noConclusion']++;
  }
  return counts;
}

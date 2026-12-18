import test from 'node:test';
import assert from 'node:assert/strict';
import {triageCounts} from '../triageCounts.js';
test('counts distinct linked alerts by report evidence, not incident or comparison count',()=>{
  const row=(ids,outcome)=>({triageAlertIds:ids,triageOutcome:outcome});
  const rows=[{},row(['a','a','b'],'False Positive'),row(['a'],'No saved report'),row(['b','c'],'True Positive'),
    row(['d'],'Not set'),row(['e'],'No saved report'),row(['f'],'Benign Positive')];
  assert.deepEqual(triageCounts(rows),{total:6,falsePositive:1,truePositive:1,benignPositive:1,noConclusion:3});
});

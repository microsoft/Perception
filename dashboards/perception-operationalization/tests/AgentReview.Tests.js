import test from 'node:test';
import assert from 'node:assert/strict';
import {agentReviewFlow} from '../agentReview.js';
import {renderSankey} from '../behavior/sankey.js';
import React from 'react';
import {renderToStaticMarkup} from 'react-dom/server';
import {readFile} from 'node:fs/promises';
import {transformWithEsbuild} from 'vite';

test('alignment retry progress distinguishes saved reviews from responses and survives sign-in',async()=>{
  const source=await readFile(new URL('../BehaviorAnalysis.jsx',import.meta.url),'utf8');
  const transformed=await transformWithEsbuild(source,'BehaviorAnalysis.jsx',{jsx:'transform'});
  const code=transformed.code.replace(/from (['"])react\1/g,`from ${JSON.stringify(import.meta.resolve('react'))}`);
  const {SavedAnalysisProgress}=await import(`data:text/javascript;base64,${Buffer.from(code).toString('base64')}`);
  const status={state:'failed',operation:'review-alignment',counts:{totalSessions:45,completedSessions:40,remainingSessions:5,reusedSessions:0},
    usage:{requests:41,responses:40},reviewCheckpoint:{savedReviews:40}};
  const failed=renderToStaticMarkup(React.createElement(SavedAnalysisProgress,{status}));
  assert.match(failed,/40 of 45 reviews saved; 5 remaining/);
  assert.match(failed,/Retry report alignment/);
  assert.match(failed,/requires fresh approval/);
  assert.doesNotMatch(failed,/41 of 45/);
  const signedIn=renderToStaticMarkup(React.createElement(SavedAnalysisProgress,{status:{state:'signedIn',operation:'signin-model',counts:null,reviewCheckpoint:{savedReviews:40}}}));
  assert.match(signedIn,/40 reviews are saved in the retry checkpoint/);
  assert.match(signedIn,/Only missing or changed reviews/);
  assert.doesNotMatch(signedIn,/of 45/);
  assert.equal(renderToStaticMarkup(React.createElement(SavedAnalysisProgress,{status:{state:'idle'}})),'');
  const extraction=renderToStaticMarkup(React.createElement(SavedAnalysisProgress,{outcomes:true,status:{
    state:'failed',operation:'extract-outcomes',counts:{totalReports:51,completedReports:1,remainingReports:50,reusedReports:1,truncatedReports:3},
    usage:{requests:2,responses:2},outcomeCheckpoint:{savedReports:1},reviewCheckpoint:{savedReviews:45}
  }}));
  assert.match(extraction,/1 of 51 reports saved; 50 remaining/);
  assert.match(extraction,/1 report is saved in the retry checkpoint/);
  assert.match(extraction,/Retry report extraction/);
  assert.match(extraction,/3 long reports use only their first 60,000 characters/);
  assert.match(extraction,/partial text coverage/);
  assert.doesNotMatch(extraction,/45|Retry report alignment|2 of 51|were not sent/);
});

class Element {
  constructor(tag){this.tag=tag;this.children=[];this.attributes={};this.events={};}
  setAttribute(key,value){this.attributes[key]=String(value);}
  append(value){this.children.push(value);}
  replaceChildren(){this.children=[];}
  addEventListener(name,fn){this.events[name]=fn;}
}
test('off-track Sankey preserves run weights, separate assessments and inspectable contributing runs',t=>{
  const previous=globalThis.document;
  globalThis.document={createElementNS:(_,tag)=>new Element(tag)};
  t.after(()=>{globalThis.document=previous;});
  const rows=[
    {id:'a1',agentKey:'A',executionStatus:'review',alignment:{status:'insufficient-evidence'}},
    {id:'a2',agentKey:'A',executionStatus:'review',alignment:{status:'no-deviation-observed'}},
    {id:'b1',agentKey:'B',executionStatus:'insufficient-evidence',alignment:{status:'potential-deviation'}}
  ];
  const report=agentReviewFlow(rows),svg=new Element('svg');
  let selected;
  renderSankey(svg,report,run=>{selected=run.row;});
  const texts=svg.children.filter(x=>x.tag==='text').map(x=>x.textContent);
  assert.ok(texts.includes('Execution check'));
  assert.ok(texts.includes('Session report assessment'));
  assert.ok(texts.includes('Execution signal to review (2)'));
  assert.ok(texts.includes('Potential report deviation (1)'));
  assert.ok(!texts.some(x=>/Expected|Conversation themes|Baseline building/.test(x)));
  const paths=svg.children.filter(x=>x.tag==='path');
  assert.equal(paths.length,5);
  assert.ok(paths.some(p=>p.children[0].textContent.endsWith('2 agent runs')));
  const deviation=paths.find(p=>p.children[0].textContent.includes('Potential report deviation'));
  deviation.events.keydown({key:'Enter',preventDefault(){}});
  assert.equal(selected,rows[2]);
  const noDeviation=paths.find(p=>p.children[0].textContent.includes('No deviation in reviewed excerpts'));
  noDeviation.events.click();
  assert.equal(selected,rows[1]);
  renderSankey(svg,agentReviewFlow([]),()=>{});
  assert.equal(svg.children.length,0);
});
test('execution categories are shared across agents without merging historical content topics',t=>{
  const previous=globalThis.document;
  globalThis.document={createElementNS:(_,tag)=>new Element(tag)};
  t.after(()=>{globalThis.document=previous;});
  const rows=[
    {id:'a1',agentKey:'A',executionStatus:'insufficient-evidence',alignment:{status:'no-deviation-observed'}},
    {id:'a2',agentKey:'A',executionStatus:'insufficient-evidence',alignment:{status:'potential-deviation'}},
    {id:'b1',agentKey:'B',executionStatus:'insufficient-evidence',alignment:{status:'no-deviation-observed'}},
    {id:'b2',agentKey:'B',executionStatus:'review',alignment:{status:'potential-deviation'}},
    {id:'c1',agentKey:'C',executionStatus:'no-signal',alignment:{status:'no-deviation-observed'}}
  ];
  const svg=new Element('svg');
  let selected;
  renderSankey(svg,agentReviewFlow(rows),run=>{selected=run.row;});
  const texts=svg.children.filter(x=>x.tag==='text').map(x=>x.textContent);
  const middleNodes=svg.children.filter(x=>x.tag==='rect'&&x.attributes.x==='650');
  assert.equal(middleNodes.length,3);
  assert.deepEqual(texts.filter(x=>x.startsWith('Execution evidence limited')),['Execution evidence limited (3)']);
  assert.ok(texts.includes('Execution signal to review (1)'));
  assert.ok(texts.includes('No execution signal observed (1)'));
  const paths=svg.children.filter(x=>x.tag==='path');
  assert.equal(paths.length,8);
  const shared=paths.find(p=>p.children[0].textContent==='Execution evidence limited \u2192 No deviation in reviewed excerpts: 2 agent runs');
  assert.ok(shared);
  shared.events.click();
  assert.equal(selected,rows[0]);
  const flagged=paths.find(p=>p.children[0].textContent==='Execution signal to review \u2192 Potential report deviation: 1 agent run');
  flagged.events.keydown({key:'Enter',preventDefault(){}});
  assert.equal(selected,rows[3]);
  renderSankey(svg,{
    analysisScope:'saved-content',
    agents:[{agent:'A'},{agent:'B'}],
    runs:['A','B'].map(agent=>({agent,analysis:{topicTheme:'Shared topic',driftStatus:'not-assessed'}}))
  },()=>{});
  assert.equal(svg.children.filter(x=>x.tag==='rect'&&x.attributes.x==='650').length,2);
  assert.equal(svg.children.filter(x=>x.tag==='text'&&x.textContent==='Shared topic (1)').length,2);
});

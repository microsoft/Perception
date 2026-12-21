import test from 'node:test';
import assert from 'node:assert/strict';
import React from 'react';
import {renderToStaticMarkup} from 'react-dom/server';
import ReportBody from '../ReportBody.jsx';

const render=text=>renderToStaticMarkup(<ReportBody text={text}/>);

test('formats JSON fields in standalone reports and Markdown code fences',()=>{
  const json='{"findings":[{"count":0,"verified":false}]}';
  for(const content of [json,'```json\n'+json+'\n```']){
    const html=render(content);
    assert.match(html,/<dt>count<\/dt><dd>.*>0</);
    assert.match(html,/<dt>verified<\/dt><dd>.*>false</);
  }
  assert.match(render('{"id":9007199254740993}'),/9007199254740993/);
});

test('formats references without executing HTML or loading images',()=>{
  const html=render('# Summary\n\n|Status|\n|---|\n|**Review**|\n\n- [Reference](https://example.org)\n- ![image](https://example.org/image)\n\n<script>test</script>');
  assert.match(html,/<h1>Summary<\/h1>/);
  assert.match(html,/<table>/);
  assert.match(html,/<strong>Review<\/strong>/);
  assert.match(html,/<li>/);
  assert.match(html,/<a href="https:\/\/example.org\/".*target="_blank" rel="noopener noreferrer"/);
  assert.doesNotMatch(html,/<(?:img|script)\b/);
});

test('scopes section markers and resolves only known Defender routes',()=>{
  const html=render('<a id="item"></a>\n\n[Jump](#item) [Device](/machines/v2/42) [Local](/api/settings) [Unsafe](javascript:bad) [Host](//example.org)');
  assert.match(html,/data-report-target="item"/);
  assert.match(html,/href="#item"/);
  assert.match(html,/href="https:\/\/security.microsoft.com\/machines\/v2\/42"/);
  assert.equal(html.match(/<a /g).length,2);
});

test('shared report links require one exact saved output',()=>{
  const path='shared/report.md';
  const file={outputId:btoa(path)};
  const view=related=>renderToStaticMarkup(<ReportBody text={`[Details](${path})`} related={related} onOpen={()=>{}}/>);
  assert.match(view([file]),/report-reference/);
  assert.doesNotMatch(view([file,file]),/report-reference/);
  assert.match(view([]),/not in saved reports/);
});

import React from 'react';
import Markdown from 'react-markdown';
import remarkGfm from 'remark-gfm';

function webUrl(href){
  if(!href||/[\s\\]/.test(href))return;
  const portal=/^\/(?:vulnerabilities\/vulnerability|machines|ai-readiness\/initiatives)(?:[/?#]|$)/;
  if(!portal.test(href)&&!/^https?:\/\/[^/]/i.test(href))return;
  try{
    const url=new URL(href,'https://security.microsoft.com');
    if(!url.username&&!url.password&&(!portal.test(href)||portal.test(url.pathname)))return url;
  }catch(error){if(!(error instanceof TypeError))throw error}
}

function WebReference({url,children}){
  return <a href={url.href} title={url.href} target="_blank" rel="noopener noreferrer">
    {children}{children!==url.href&&<small> ({url.host})</small>} ↗
  </a>;
}

// Recognize empty report anchor markers without parsing arbitrary HTML.
function reportTargets(){
  return tree=>{
    function visit(node){
      if(node.type==='raw'){
        const match=/^<a\s+id=["']([\w.:-]+)["']\s*>(?:<\/a>)?$/i.exec(node.value);
        if(match)Object.assign(node,{type:'element',tagName:'span',properties:{'data-report-target':match[1]},children:[]});
        else if(node.value==='</a>')Object.assign(node,{type:'text',value:''});
      }
      node.children?.forEach(visit);
    }
    visit(tree);
  };
}

function ReportLink({href,children,related,onOpen}){
  const url=webUrl(href);
  if(url)return <WebReference url={url}>{children}</WebReference>;
  if(href?.startsWith('#')&&href.length>1){
    function jump(event){
      event.preventDefault();
      const article=event.currentTarget.closest('article');
      const name=href.slice(1);
      const target=[...article.querySelectorAll('[data-report-target]')].find(el=>el.dataset.reportTarget===name)
        ||[...article.querySelectorAll('h1,h2,h3,h4,h5,h6')].find(el=>
          el.textContent.trim().toLowerCase().replace(/[^\p{L}\p{N}\s_-]/gu,'').replace(/\s+/g,'-')===name.toLowerCase());
      if(!target){article.querySelector('[role=status]').textContent='Section not found in this saved report.';return}
      article.querySelector('[role=status]').textContent='';
      target.tabIndex=-1;
      target.focus({preventScroll:true});
      target.scrollIntoView({block:'start'});
    }
    return <a href={href} onClick={jump}>{children}</a>;
  }
  if(href?.startsWith('shared/')&&onOpen){
    const encoded=btoa(Array.from(new TextEncoder().encode(href),byte=>String.fromCharCode(byte)).join('')).replace(/=+$/,'');
    const matches=related.filter(f=>f.outputId===href||f.outputId.replace(/=+$/,'').replace(/-/g,'+').replace(/_/g,'/')===encoded);
    if(matches.length===1)return <button className="report-reference" onClick={()=>onOpen(matches[0])}>{children}</button>;
  }
  return <span>{children} <small>({href?.startsWith('shared/')?'not in saved reports':'link unavailable'})</small></span>;
}

function JsonFields({value,depth=0}){
  const url=typeof value==='string'&&webUrl(value);
  if(url)return <WebReference url={url}>{value}</WebReference>;
  if(value===null||typeof value!=='object')
    return <span className="report-value">{value===''?'""':String(value)}</span>;
  const items=Object.entries(value);
  if(!items.length)return <code>{Array.isArray(value)?'[]':'{}'}</code>;
  if(depth>=8)return <pre>{JSON.stringify(value,null,2)}</pre>;
  if(Array.isArray(value))return <ol>{value.map((item,i)=>
    <li key={i}><JsonFields value={item} depth={depth+1}/></li>)}</ol>;
  return <dl>{items.map(([key,item])=><div key={key}>
    <dt>{key}</dt><dd><JsonFields value={item} depth={depth+1}/></dd>
  </div>)}</dl>;
}

function structured(text){
  if(!/^\s*[\[{]/.test(text))return null;
  try{
    const value=JSON.parse(text,(_,v)=>{
      if(typeof v==='number'&&(!Number.isFinite(v)||(Number.isInteger(v)&&!Number.isSafeInteger(v))))
        throw new RangeError('Numeric value requires source precision');
      return v;
    });
    return <JsonFields value={value}/>;
  }catch(error){
    if(!(error instanceof SyntaxError||error instanceof RangeError))throw error;
    return null;
  }
}

const components={
  img:({alt})=><span>[Image not loaded: {alt||'no description'}]</span>,
  table:({children})=><div className="report-table" tabIndex="0"><table>{children}</table></div>,
  pre:({children})=>{
    const code=children?.props;
    if(typeof code?.children==='string'&&(!code.className||code.className==='language-json')){
      const fields=structured(code.children);
      if(fields)return fields;
    }
    return <pre>{children}</pre>;
  }
};

export default function ReportBody({text,related=[],onOpen}){
  return <article className="report-document" tabIndex="0" aria-label="Formatted report">
    <div role="status"/>
    {structured(text)??<Markdown remarkPlugins={[remarkGfm]} rehypePlugins={[reportTargets]}
      components={{...components,a:props=><ReportLink {...props} related={related} onOpen={onOpen}/>}}>{text}</Markdown>}
  </article>;
}

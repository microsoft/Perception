export function threatSessions(paths,query){
  const term=query.trim().toLowerCase();
  const byId=new Map();
  if(!term)return [];
  const exactCve=/^cve-\d{4}-\d{4,}$/.test(term);
  for(const p of paths){
    if(!p.session||byId.has(p.session))continue;
    const title=p.title?.toLowerCase()||'';
    if(!title.includes(term))continue;
    if(exactCve&&!title.match(/\bcve-\d{4}-\d{4,}\b/g)?.includes(term))continue;
    byId.set(p.session,p);
  }
  return [...byId.values()];
}

export function discoverThreats(paths){
  const terms=new Map();
  for(const p of paths){
    if(!p.session||!p.title)continue;
    for(const cve of p.title.match(/\bCVE-\d{4}-\d{4,}\b/gi)||[])terms.set(cve.toLowerCase(),cve.toUpperCase());
    if(p.intake!=='threat-led')continue;
    const target=(p.threatTarget||p.title.replace(/^(?:protect against a threat|detect emerging threats|extract threat intelligence|analyze-article)\s*(?:[-–:]\s*|$)/i,''))
      .split(/[?#]/,1)[0].trim();
    if(!target||/^(external|unknown|not recorded)$/i.test(target))continue;
    if(!terms.has(target.toLowerCase()))terms.set(target.toLowerCase(),target);
  }
  return [...terms.values()].map(term=>{
    const rows=threatSessions(paths,term);
    return {term,count:rows.length,reports:rows.filter(p=>p.evidence?.reportCount>0).length};
  }).filter(x=>x.count).sort((a,b)=>b.reports-a.reports||b.count-a.count||a.term.localeCompare(b.term));
}

export function reportSignals(rows,agent){
  return rows.filter(row=>row.evidence.state?.toLowerCase()!=='failed'&&
    row.deliverables.some(item=>item.source==='report'&&item.agent===agent&&item.status!=='withheld'));
}

export function mappedReports(rows,agent){
  return rows.flatMap(row=>{
    if(row.evidence.state?.toLowerCase()==='failed')return [];
    return (row.evidence.files||[]).flatMap(file=>{
      const items=row.deliverables.filter(item=>item.source==='report'&&item.outputId===file.outputId&&
        item.hash===file.hash&&(!agent||(item.agent===agent&&item.status!=='withheld')));
      if(agent&&!items.length)return [];
      return [{...file,session:row.session,title:row.title,collected:row.evidence.collectedAt,items}];
    });
  });
}

export const protectionTimes=[
  ['Time to temporary protection','time','Article published (UTC)','Shield applied and verified (UTC)'],
  ['Time to permanent remediation','time','Article published (UTC)','Permanent fix verified (UTC)']
];

export function validateProtection(values){
  for(const [name] of protectionTimes){
    const end=values[name+'-b'];
    if(!end)continue;
    if(!values.published||!values[name+'-ref']?.trim())
      throw Error(`${name}: enter the publication time and an evidence reference.`);
    measure('time',values.published,end);
  }
}

export function measure(type,a,b){
  if(type==='hunt')return a||'Unknown';
  if(!a||!b)return 'Unknown';
  if(type==='time'){
    const minutes=(Date.parse(b+'Z')-Date.parse(a+'Z'))/60000;
    if(!Number.isFinite(minutes)||minutes<0)throw Error('End must be at or after publication.');
    return `${Math.floor(minutes/60)} h ${minutes%60} min`;
  }
  if(![a,b].every(x=>/^\d+$/.test(x)&&Number.isSafeInteger(Number(x)))||+b===0||+a>+b)
    throw Error('Use whole counts with a positive total at least as large as the first count.');
  return `${Math.round(1000*a/b)/10}% (${a}/${b})`;
}

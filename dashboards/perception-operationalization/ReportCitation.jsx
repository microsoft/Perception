import React from 'react';

export default function ReportCitation({item,session}){
  return <details><summary>Source report and supporting excerpt</summary>
    <code>{item.outputId} · line {item.sourceLine}</code><blockquote>{item.excerpt}</blockquote>
    <span>Session: {session}</span><span>AI extraction: {item.extractedAt}</span>
    <span>Report collected: {item.collectedAt||'Not recorded'}{item.retained?' · retained from an earlier pull':''}</span>
    <code>SHA-256: {item.hash}</code>
  </details>;
}

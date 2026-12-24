import { useEffect, useRef, useState } from 'react';
import { FileDown, Printer, RefreshCw } from 'lucide-react';
import { native } from './bridge';
import type { Translate } from './apps';
import './paper.css';
import './report.css';

type Snapshot = { token: string; html: string; available: boolean };

// Copy only receipt elements and presentation attributes from the inert template.
function paper(html: string, rtl: boolean) {
  const template = document.createElement('template');
  template.innerHTML = html;
  const root = template.content.querySelector('main.visit-paper');
  if (!root || !root.querySelector('h1') || !html.includes(rtl ? 'lang="ar"' : 'lang="en"')) throw Error();
  for (const el of [root, ...root.querySelectorAll('*')]) {
    if (el.namespaceURI !== 'http://www.w3.org/1999/xhtml' ||
        !/^(MAIN|HEADER|DIV|STRONG|TIME|H1|H2|P|SECTION|B|ASIDE|BDI|SMALL|TABLE|THEAD|TR|TH|TBODY|TD|CODE|BR)$/.test(el.tagName)) throw Error();
    for (const a of [...el.attributes]) {
      if (!['class','dir','data-label','scope'].includes(a.name) ||
          (a.name==='class' && !['visit-paper','incomplete'].includes(a.value))) throw Error();
    }
  }
  return root;
}

export function ClientReport({ t, rtl, selected }: { t: Translate; rtl: boolean; selected: string[] }) {
  const [frames, attach] = useState(false);
  const [available, allow] = useState(false);
  const [revision, refresh] = useState(0);
  const [token, setToken] = useState('');
  const [saving, saveBusy] = useState(false);
  const [message, status] = useState('');
  const preview = useRef<HTMLDivElement>(null);
  const loading = !token && !message;
  const text = (ar:string,en:string)=>rtl?ar:en;
  useEffect(()=>{
    let live=true;
    const container=preview.current!;
    container.replaceChildren();
    setToken(''); status('');
    native<Snapshot>('reportPreview',frames?'frames':'private',selected).then(result=>{
      if (!live) return;
      if (!result.token) throw Error();
      container.replaceChildren(paper(result.html,rtl));
      setToken(result.token);
      allow(result.available);
    }).catch(()=>{ if(live) status('failed'); });
    return ()=>{live=false};
  },[frames,revision,rtl,selected]);
  async function save(pdf=false){
    saveBusy(true); status('');
    const failure=pdf?'pdfError':'VisitReceiptError';
    try {
      const result=await native<string>(pdf?'reportPdf':'reportSave',token);
      status(result==='Cancelled'?'':result==='VisitReceiptSaved'?(pdf?'pdfSaved':result):failure);
    } catch { status(failure); }
    finally { saveBusy(false); }
  }
  return <section className="client-report">
    <div className="report-tools">
      <h1>{text('تقرير العميل','Client report')}</h1>
      <button className="secondary" disabled={loading||saving} onClick={()=>refresh(n=>n+1)}><RefreshCw size={16}/>{text('تحديث','Refresh')}</button>
      <button className="secondary" disabled={!token||saving} onClick={()=>window.print()}><Printer size={16}/>{text('طباعة','Print')}</button>
      <button className="secondary" disabled={!token||saving} onClick={()=>save()}><FileDown size={16}/>{text('حفظ HTML','Save HTML')}</button>
      <button className="primary" disabled={!token||saving} onClick={()=>save(true)}><FileDown size={16}/>{text('حفظ PDF','Save PDF')}</button>
    </div>
    <p>{text('يشمل عمليات الجلسة في البرامج والتعديلات وإعداد النظام والصيانة والتحديثات وOBS، وخيارات الاسترجاع المحفوظة. لا يعرض هوية الجهاز أو روابطك الخاصة.','Includes session activity for apps, tweaks, system setup, maintenance, updates and OBS, plus saved recovery options. Device identifiers and private links are excluded.')}</p>
    {(available||frames) && <label><input type="checkbox" checked={frames} disabled={loading||saving} onChange={e=>attach(e.target.checked)}/>
      {text('إرفاق أزمنة الإطارات من آخر قياس فتحته في الاختبارات','Include frame timings from the last measurement opened in Tests')}</label>}
    <p role="status">{saving?text('جارٍ الحفظ…','Saving…'):message==='pdfSaved'?text('تم حفظ تقرير PDF.','PDF report saved.'):message==='pdfError'?text('تعذّر حفظ PDF. اختر اسمًا جديدًا في مجلد قابل للكتابة.','Could not save PDF. Choose a new filename in a writable folder.'):loading?text('جارٍ إعداد المعاينة…','Preparing preview…'):message==='failed'?text('تعذّرت المعاينة. حدّث التقرير أو أعد فتح القياس.','Preview unavailable. Refresh the report or reopen the measurement.'):message?t(message):''}</p>
    <div ref={preview} className="report-preview" aria-busy={loading}/>
  </section>
}

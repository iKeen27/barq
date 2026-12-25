import { useContext, useEffect, useState } from 'react';
import './config.css';
import './updates.css';
import { ArrowUpRight, CalendarClock, CircleCheck, Eye, History as ClockHistory, LoaderCircle, Power, RefreshCw, RotateCcw, ShieldOff, TriangleAlert } from 'lucide-react';
import { native } from './bridge';
import type { Translate } from './apps';
import { BorderBeam } from './components/border-beam';
import { LimitedMotion } from './display';
import { useSystemChange } from './system-change';

type History = {profileState:string; restartRequired:boolean|null; historyStatus:string; history:{title:string; dateUtc:string; result:number}[]};
export default function Updates({ar,active,t}:{ar:boolean;active:boolean;t:Translate}) {
  const reduced=useContext(LimitedMotion);
  const [history,setHistory] = useState<History>();
  const [records,setRecords] = useState<string[]>();
  const {busy,notice,message,say,label,hint,perform,open,prepare,saveGuide,dialog}=useSystemChange({ar,updates:true,t,
    after:ids=>['Defer','Default','Disable'].includes(ids[0])?refreshHistory():undefined});
  const profile=history?.profileState ?? 'Unknown';
  const canRestoreProfile=['Disable','Defer','Partial','Additional'].includes(profile);
  async function refreshHistory() {
    setHistory(undefined);
    try { setHistory(await native<History>('systemHistory')); }
    catch { setHistory(undefined); }
  }
  const readHistory=()=>void perform(refreshHistory);
  useEffect(()=>{
    if(!active) return;
    let cancelled=false;
    void native<string[]>('systemRecords').then(ids=>{if(!cancelled)setRecords(ids);})
      .catch(()=>{if(!cancelled)setRecords(undefined);});
    return ()=>{cancelled=true;};
  },[active,notice,profile]);
  useEffect(()=>{ if(active) readHistory(); },[active]);
  const restart=history?.restartRequired;
  const restartText=restart==null?say('Restart status unknown','حالة إعادة التشغيل غير معروفة'):restart?say('Restart required','يلزم إعادة التشغيل'):say('No pending restart reported','لا توجد إعادة تشغيل معلّقة حسب Windows');
  return <div className="sys-page updates-page" aria-busy={busy}>
    <header><h1>{t('UpdatesTab')}</h1>
      <p>{say('Pro, Enterprise and Education • Restore before switching. Managed policies are blocked.','لإصدارات Pro وEnterprise وEducation. استرجع قبل التبديل. لن تُستبدل السياسات المُدارة.')}</p>
    </header>
    {(notice || busy) && <div className="sys-status" role="status">{busy?<><LoaderCircle className="animate-spin" size={16}/>{t('DesktopWorking')}</>:message}</div>}
    {records?.includes('Default') && <details className="mt-4 rounded-md border border-border p-3">
      <summary className="cursor-pointer">{say('Saved recovery records','سجلات الاسترجاع المحفوظة')}</summary>
      <p>{say('Barq checks these records before restoring. Manual recovery notes are in Registry Editor under','يتحقق Barq من السجلات قبل الاسترجاع. تعليمات الاسترجاع اليدوي موجودة في محرر Registry تحت')}</p>
      <code className="block break-all py-2" dir="ltr">HKLM\SOFTWARE\Barq\SystemRecovery</code>
      <button className="secondary mb-3" disabled={busy} title={t('SysGuideHelp')} onClick={saveGuide}>{t('SysGuideExport')}</button>
    </details>}
    <div className="update-state" data-profile={profile}>
      <div role="status">
        <strong>{t('SysProfileTitle')}</strong>
        <p>{!history && busy ? t('DesktopWorking') : t('SysProfile'+profile)}</p>
      </div>
      <button disabled={busy} className="secondary" onClick={readHistory}><RefreshCw size={15} aria-hidden/>{t('SysProfileRefresh')}</button>
    </div>
    <section className="sys-profiles" aria-label={t('UpdatesTab')}>
      {(['Defer','Default','Disable'] as const).map(id=>{
        const Icon={Defer:CalendarClock,Default:RotateCcw,Disable:ShieldOff}[id];
        const current=profile===id;
        const risk=id==='Disable';
        return <article key={id} data-profile={id} data-current={current}>
          {current&&active&&!reduced&&<BorderBeam size={138} duration={6} colorFrom={risk?'#ffdcdd':'#fff6ae'} colorTo={risk?'#ff6477':'#ffc827'} borderWidth={2} style={{offsetPath:'rect(0 auto auto 0 round 19px)'}}/>}
          <div className="profile-icon"><Icon size={23} aria-hidden/>
            {current&&<span><CircleCheck size={14} aria-hidden/>{say('Active','نشط')}</span>}
          </div>
          <h2>{label(id)}</h2>
          <p>{hint(id)}</p>
          <button className="sys-item" aria-label={say('Review','مراجعة')+' · '+label(id)} data-risk={risk} disabled={busy || (id==='Default' ? !canRestoreProfile : profile!=='None')} onClick={()=>prepare([id])}>
            <Eye size={16} aria-hidden/>{say('Review','مراجعة')}
          </button>
        </article>
      })}
    </section>
    <section><h2>{say('Windows controls','أدوات Windows')}</h2><div className="sys-grid">
      {['Updates','Advanced','History'].map(id=><button key={id} type="button" disabled={busy} className="sys-item" data-id={id} data-risk={false} title={label(id)} onClick={()=>open(id)}>{label(id)}<ArrowUpRight size={15} aria-hidden/></button>)}
      {['UpdateRepair','Cache'].map(id=><button key={id} type="button" disabled={busy} className="sys-item" data-id={id} data-risk={id==='Cache'} title={hint(id)} onClick={()=>prepare([id])}>{label(id)}</button>)}
    </div></section>
    <section className="update-log">
      <div className="log-heading">
        <h2><ClockHistory size={17} aria-hidden/>{say('Recent update activity','آخر عمليات التحديث')}</h2>
        {history&&<span data-restart={restart}><Power size={14} aria-hidden/>{restartText}</span>}
      </div>
      {!busy && !history && <p>{say('History unavailable','السجل غير متاح')}</p>}
      {history&&(history.historyStatus!=='Observed'?<p>{say('History unavailable','السجل غير متاح')}</p>:!history.history.length?<p>{say('No recent events','لا توجد عمليات حديثة')}</p>:
        history.history.map((event,i)=><div className="sys-event" key={i}>
          <bdi>{event.title}</bdi>
          <span data-result={event.result}>
            {event.result===2?<CircleCheck size={14} aria-hidden/>:[3,4,5].includes(event.result)&&<TriangleAlert size={14} aria-hidden/>}
            {([say('Not started','لم تبدأ'),say('In progress','جارية'),say('Succeeded','نجحت'),say('With errors','مع أخطاء'),say('Failed','فشلت'),say('Aborted','أُلغيت')])[event.result]??'—'}
          </span>
          <time dateTime={event.dateUtc}>{new Date(event.dateUtc).toLocaleDateString(ar?'ar-SA-u-ca-gregory':'en')}</time>
        </div>))}
    </section>
    {dialog}
  </div>;
}

import { useContext } from 'react';
import { LimitedMotion } from './display';
import { useEffect, useRef, useState } from 'react';
import './config.css';
import './updates.css';
import {BorderBeam} from './components/border-beam';
import {CalendarClock, RefreshCw, History as ClockHistory, ShieldOff, Eye, Power, CircleCheck, TriangleAlert} from 'lucide-react';
import { Tooltip } from 'radix-ui';
import { ArrowUpRight, LoaderCircle, Package, Monitor, Film, Gamepad2, Network, Box, Terminal, Layers, Cpu, RotateCcw, ShieldAlert, ChevronRight, Check } from 'lucide-react';
import { native } from './bridge';
import type { Translate } from './apps';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';

const features = ['Net35','Net4','HyperV','Media','Play','Nfs','Sandbox','Wsl','VmPlatform'];
const icons=[Package,Layers,Cpu,Film,Gamepad2,Network,Box,Terminal,Monitor];
const panels = ['Computer','Control','Mouse','Connections','PowerPanel','Printers','Programs','Region','Security','Sound','Properties','Time','Firewall','Restore'];
const repairs = ['WindowsIntegrity','ScanWindowsImage','RepairWindows'];
const links = [...panels,'Optional','AutoLogon','Network','WinGet','Updates','History','Advanced'];
type History = {profileState:string; restartRequired:boolean|null; historyStatus:string; history:{title:string; dateUtc:string; result:number}[]};
type Review = {ids:string[]; token:string};
export default function SystemTools({ar,updates,active,t}:{ar:boolean;updates:boolean;active:boolean;t:Translate}) {
  const reduced=useContext(LimitedMotion);
  const [group,setGroup]=useState('all');
  const [selected,select] = useState<string[]>([]);
  const [review,setReview] = useState<Review>();
  const [history,setHistory] = useState<History>();
  const [busy,setBusy] = useState(false);
  const [notice,setNotice] = useState('');
  const [records,setRecords] = useState<string[]>();
  const profile=history?.profileState ?? 'Unknown';
  const canRestoreProfile=['Disable','Defer','Partial','Additional'].includes(profile);
  const trigger=useRef<HTMLElement|null>(null);
  const lock = useRef(false);
  const say = (en:string,arabic:string) => ar ? arabic : en;
  const label = (id:string) => t(repairs.includes(id) ? id : 'Sys'+id);
  const hint = (id:string) => t(repairs.includes(id) ? id+'Question' : 'Sys'+id+'Hint');
  const statuses:Record<string,string> = {
    GuideSaved:t('SysGuideSaved'),
    GuideExists:t('SysGuideExists'),
    GuideError:t('SysGuideError'),
    SshReview:t('SysSshReview'),
    ServiceReview:t('SysServiceReview'),
    CachePartial:t('SysCachePartial'),
    Verified:say('Change verified.','تم التحقق من التغيير.'),
    Cancelled:say('Cancelled.','أُلغيت العملية.'),
    Unchanged:say('Nothing to change.','ما فيه تغيير مطلوب.'),
    Restart:say('Restart Windows and check the result. If restoring pending features, run Restore again after restart.','أعد تشغيل Windows وتحقق من النتيجة. إذا كنت تسترجع ميزات معلّقة، أعد الاسترجاع بعد التشغيل.'),
    Unsupported:say('Requires a standard PowerShell 7 installation.','يتطلب تثبيت PowerShell 7 في المسار القياسي.'),
    Conflict:say('Profile exists, has changed, or is not owned by Barq.','الملف موجود مسبقًا أو تغيّر أو ما أنشأه Barq.'),
    Failed:say('Could not verify completion. Check for partial changes before retrying.','تعذّر التحقق من اكتمال العملية. راجع التغييرات الجزئية قبل المحاولة مجددًا.'),
    Opened:say('Opening the external tool. Complete the remaining steps there.','جارٍ فتح الأداة الخارجية. أكمل الخطوات داخلها.')
  };
  async function perform(fn:()=>Promise<void>) {
    if (lock.current) return;
    lock.current=true; setBusy(true); setNotice('');
    try { await fn(); } catch { setNotice('Failed'); }
    finally { lock.current=false; setBusy(false); }
  }
  async function refreshHistory() {
    setHistory(undefined);
    try { setHistory(await native<History>('systemHistory')); }
    catch { setHistory(undefined); }
  }
  function readHistory() {
    void perform(refreshHistory);
  }
  useEffect(()=>{
    if(!active) return;
    let cancelled=false;
    void native<string[]>('systemRecords').then(ids=>{if(!cancelled)setRecords(ids);})
      .catch(()=>{if(!cancelled)setRecords(undefined);});
    return ()=>{cancelled=true;};
  },[active,notice,profile]);
  useEffect(()=>{ if(updates && active) readHistory(); },[updates,active]);
  function prepare(ids:string[]) {
    if(!ids.length) return;
    trigger.current=document.activeElement as HTMLElement|null;
    void perform(async()=>{
      const id=ids[0];
      if(links.includes(id)) { await native('systemPanel',id); setNotice('Opened'); return; }
      const token=repairs.includes(id) ? '' : (await native<{token:string}>('systemInspect',undefined,ids)).token;
      setReview({ids,token});
    });
  }
  function run({ids,token}:Review) {
    void perform(async()=>{
      if(repairs.includes(ids[0])) {
        setNotice((await native<{status:string}>('maintRepair',ids[0])).status);
      } else {
        const result=await native<string>('systemRun',token,ids).finally(async()=>{
          if(updates && ['Defer','Default','Disable'].includes(ids[0])) await refreshHistory();
        });
        setNotice(result);
        if(features.includes(ids[0]) && ['Restart','Verified','Unchanged'].includes(result)) select([]);
      }
    });
  }
  function describe(id:string,child:React.ReactElement) {
    const simple=links.includes(id)&&!['Network','AutoLogon','WinGet'].includes(id);
    if(updates||simple) return child;
    return <Tooltip.Root key={id}><Tooltip.Trigger asChild>{child}</Tooltip.Trigger>
      <Tooltip.Portal><Tooltip.Content className="config-tip" dir={ar?'rtl':'ltr'} sideOffset={7} collisionPadding={12}>{hint(id)}</Tooltip.Content></Tooltip.Portal>
    </Tooltip.Root>;
  }
  const buttons=(ids:string[]) => <div className="sys-grid">{ids.map(id=>{
    const risky=['Ssh','F8On','Cache','Disable','SshRestore'].includes(id);
    const Icon=links.includes(id)?ArrowUpRight:risky?ShieldAlert:id.endsWith('Restore')?RotateCcw:ChevronRight;
    return describe(id,<button key={id} type="button" disabled={busy} className="sys-item" onClick={()=>prepare([id])}
      data-id={id} data-risk={risky} title={updates?(links.includes(id)?label(id):hint(id)):undefined}>
      {label(id).replace(/ ↗$/,'')}{(!updates||links.includes(id)) && <Icon size={15} aria-hidden />}
    </button>);
  })}</div>;
  const section=(en:string,arabic:string,ids:string[])=><section><h2>{say(en,arabic)}</h2>{buttons(ids)}</section>;
  const show=(key:string)=>group==='all'||group===key;
  const mode=review?.ids[0] ?? '';
  const installing=features.includes(mode);
  const updateRisk=updates&&['Cache','Disable'].includes(mode);
  const restart=history?.restartRequired;
  const restartText=restart==null?say('Restart status unknown','حالة إعادة التشغيل غير معروفة'):restart?say('Restart required','يلزم إعادة التشغيل'):say('No pending restart reported','لا توجد إعادة تشغيل معلّقة حسب Windows');
  return <Tooltip.Provider delayDuration={400}><div className={updates?"sys-page updates-page":"sys-page config-page"} aria-busy={busy}>
    <header><h1>{t(updates?'UpdatesTab':'ConfigTab')}</h1>
      <p>{updates?say('Pro, Enterprise and Education • Restore before switching. Managed policies are blocked.','لإصدارات Pro وEnterprise وEducation. استرجع قبل التبديل. لن تُستبدل السياسات المُدارة.'):
        say('Review a change before running it. Arrows open Windows or publisher tools.','راجع كل تغيير قبل تنفيذه. السهم يفتح أداة Windows أو صفحة الناشر.')}</p>
    </header>
    {!updates&&<div className="config-filter" role="group" aria-label={t('ConfigTab')}>
      {[['all','All','الكل'],['features','Features','الميزات'],['repairs','Repairs','الإصلاحات'],['panels','Control panels','لوحات التحكم'],['advanced','Advanced','متقدم']].map(([key,en,arabic])=>
        <button key={key} aria-pressed={group===key} onClick={()=>setGroup(key)}>{say(en,arabic)}{key==='features'&&selected.length>0&&' · '+selected.length}</button>)}
    </div>}
    {(notice || busy) && <div className="sys-status" role="status">{busy?<><LoaderCircle className="animate-spin" size={16}/>{t('DesktopWorking')}</>:statuses[notice]??t(notice)}</div>}
    {records?.some(id=>(id==='Default')===updates) && <details className="mt-4 rounded-md border border-border p-3">
      <summary className="cursor-pointer">{say('Saved recovery records','سجلات الاسترجاع المحفوظة')}</summary>
      <p>{say('Barq checks these records before restoring. Manual recovery notes are in Registry Editor under','يتحقق Barq من السجلات قبل الاسترجاع. تعليمات الاسترجاع اليدوي موجودة في محرر Registry تحت')}</p>
      <code className="block break-all py-2" dir="ltr">HKLM\SOFTWARE\Barq\SystemRecovery</code>
      <button className="secondary mb-3" disabled={busy} title={t('SysGuideHelp')} onClick={()=>void perform(async()=>{
        try { setNotice(await native<string>('systemGuide',updates?'Updates':'Config')); }
        catch { setNotice('GuideError'); }
      })}>{t('SysGuideExport')}</button>
      {!updates && buttons(records.filter(id=>id!=='Default'))}
    </details>}
    {updates ? <>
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
      {section('Windows controls','أدوات Windows',['Updates','Advanced','History','UpdateRepair','Cache'])}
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
    </> : <>
      {show('features')&&<section>
        <h2>{say('Windows features','ميزات Windows')}</h2>
        <div className="config-options">{features.map((id,i)=>{
          const Icon=icons[i], checked=selected.includes(id);
          return describe(id,<button type="button" role="checkbox" key={id} aria-checked={checked} data-id={id} disabled={busy}
            className="config-option" onClick={()=>select(checked?selected.filter(x=>x!==id):[...selected,id])}>
            <Icon size={18} aria-hidden/><bdi>{label(id)}</bdi><span>{checked&&<Check size={14} aria-hidden/>}</span>
          </button>);
        })}</div>
        <div className="config-actions">
          <button className="primary" disabled={busy||!selected.length} onClick={()=>prepare(selected)}>{say('Review installation','مراجعة التثبيت')} ({selected.length})</button>
          {buttons(['Optional','FeatureRestore'])}
        </div>
      </section>}
      {show('repairs')&&section('Repairs','الإصلاحات',['AutoLogon','Network','Ntp','NtpRestore',...repairs,'UpdateRepair','WinGet'])}
      {show('panels')&&section('Control panels','لوحات التحكم',panels)}
      {show('advanced')&&<>
        {section('Boot and registry','الإقلاع وRegistry',['F8On','F8Off','F8Restore','Daily','DailyRestore'])}
        {section('PowerShell 7 · CTT','PowerShell 7 · CTT',['ProfileAdd','ProfileRemove'])}
        {section('Remote access','الوصول عن بُعد',['Ssh','SshRestore'])}
      </>}
    </>}
    <AlertDialog open={!!review} onOpenChange={open=>{if(!open)setReview(undefined)}}>
      <AlertDialogContent onCloseAutoFocus={event=>{
        if(trigger.current?.isConnected&&!trigger.current.matches(':disabled')){
          event.preventDefault();
          trigger.current.focus();
        }
      }} dir={ar?'rtl':'ltr'} className={'max-h-[88vh] overflow-auto '+(updateRisk?'config-review update-risk':'config-review')}>
        <AlertDialogHeader><AlertDialogTitle>{installing?say('Install Windows features','تثبيت ميزات Windows'):label(mode)}</AlertDialogTitle>
          <AlertDialogDescription>{mode.startsWith('Profile')?say('Current account only','الحساب الحالي فقط'):repairs.includes(mode)?say('Administrator permission required','يتطلب صلاحية مسؤول'):
          updates&&['Defer','Default','Disable'].includes(mode)?say('Applies to the whole device. After administrator approval, review the console and type YES to continue. Restart Windows after the change.','يشمل الجهاز بالكامل. بعد موافقة المسؤول راجع التفاصيل في النافذة واكتب YES للمتابعة. أعد تشغيل Windows بعد التغيير.'):
          say('Device-wide. After UAC, review the console and type YES to proceed. A restart may be required.','يشمل الجهاز بالكامل. بعد موافقة المسؤول راجع التفاصيل في النافذة واكتب YES للتنفيذ. قد يلزم إعادة التشغيل.')}</AlertDialogDescription></AlertDialogHeader>
        {review?.ids.map(id=><p key={id} className="text-sm">{installing&&<strong>{label(id)} · </strong>}{hint(id)}</p>)}
        <AlertDialogFooter><AlertDialogCancel>{t('DesktopCancel')}</AlertDialogCancel>
          <AlertDialogAction onClick={()=>review&&run(review)}>{t('DesktopConfirm')}</AlertDialogAction></AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  </div></Tooltip.Provider>;
}

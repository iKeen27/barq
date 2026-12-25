import { useContext, useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import './config.css';
import './updates.css';
import { ArrowUpRight, BellRing, CalendarClock, CalendarOff, Check, CircleAlert, CircleCheck, History as ClockHistory, LoaderCircle, Pause, Power, RefreshCw, ShieldAlert, ShieldCheck, TriangleAlert, Undo2 } from 'lucide-react';
import { native } from './bridge';
import type { Translate } from './apps';
import { BorderBeam } from './components/border-beam';
import { Reveal } from './components/reveal';
import { LimitedMotion } from './display';
import { useSystemChange } from './system-change';

type Mode = 'On' | 'Safe' | 'Off';
type Change = { path: string; name: string; before: string; after: string };
type State = { mode: Mode | 'Paused' | 'Delayed' | 'Ask'; token: string; block: string | null; home: boolean; until: string | null; policy: boolean;
  pinned: string | null; barq: Mode | null; undo: string; changes: Record<Mode | 'Original', Change[]> };
type History = { restartRequired: boolean | null; defenderDays: number | null; historyStatus: string; history: { title: string; dateUtc: string; result: number }[] };
type Pair = [string, string];

// The three choices a person actually has. The engine owns the exact values.
const modes: { id: Mode; Icon: typeof Power; title: Pair; text: Pair }[] = [
  { id: 'On', Icon: RefreshCw, title: ['Updates on', 'التحديثات شغّالة'],
    text: ['Windows downloads and installs by itself, as it did on day one. Clears any pause or block, even one made by another tool.', 'Windows ينزّل ويثبّت لحاله مثل أول يوم. يشيل أي إيقاف أو منع، حتى لو من أداة ثانية.'] },
  { id: 'Safe', Icon: ShieldCheck, title: ['Security only', 'أمان فقط'],
    text: ['Security fixes arrive four days late, so a bad one shows up first. The big yearly version waits a year, and drivers are left out.', 'إصلاحات الأمان توصل بعد 4 أيام، فلو فيها مشكلة تنكشف قبلك. النسخة السنوية الكبيرة تنتظر سنة، والتعريفات ما تتغيّر.'] },
  { id: 'Off', Icon: CalendarOff, title: ['Off for good', 'مطفية نهائيًا'],
    text: ['Pauses updates for 100 years and turns off automatic updating. New security holes stay open until you turn it back on.', 'يوقف التحديثات 100 سنة ويطفي التحديث التلقائي. أي ثغرة جديدة تبقى مفتوحة لين ترجّعها.'] },
];
const states: Record<State['mode'], [typeof Power, Pair, Pair]> = {
  On: [RefreshCw, ['Updates are on', 'التحديثات شغّالة'], ['Windows installs updates by itself.', 'Windows يثبّت التحديثات لحاله.']],
  Safe: [ShieldCheck, ['Security updates only', 'تحديثات الأمان فقط'], ['Security fixes arrive after four days. Big versions wait a year.', 'إصلاحات الأمان توصل بعد 4 أيام، والنسخ الكبيرة تنتظر سنة.']],
  Off: [CalendarOff, ['Updates are off', 'التحديثات مطفية'], ['Nothing installs by itself.', 'ما يتثبّت شي لحاله.']],
  Paused: [Pause, ['Updates are paused', 'التحديثات موقوفة مؤقتًا'], ['Windows resumes by itself on the date below.', 'Windows بيرجع يحدّث لحاله في التاريخ اللي تحت.']],
  Delayed: [CalendarClock, ['Updates are delayed', 'التحديثات مؤجلة'], ['Delay values that Barq did not set are active.', 'فيه قيم تأجيل شغّالة ما حطها Barq.']],
  Ask: [BellRing, ['Windows asks before it downloads', 'Windows يسألك قبل ما ينزّل'], ['You get a notice and decide. This was set outside Barq.', 'يجيك إشعار وأنت تقرر. هذا مضبوط من خارج Barq.']],
};
const blocks: Record<string, Pair> = {
  Managed: ['A company or school manages updates on this PC, so Barq leaves them alone.', 'شركة أو مدرسة تدير تحديثات هذا الجهاز، فما يلمسها Barq.'],
  Unsupported: ['An update setting has an unexpected type. Barq will not overwrite it.', 'فيه إعداد تحديث نوعه غريب، وBarq ما بيكتب فوقه.'],
  Record: ['The saved original settings cannot be read, so changes are blocked.', 'تعذّرت قراءة الإعدادات الأصلية المحفوظة، فالتغيير موقوف.'],
  Legacy: ['An older Barq version changed updates here. Restore that change first.', 'نسخة Barq قديمة غيّرت التحديثات هنا. رجّع تغييرها أول.'],
};
const plain = (value: string) => value === 'absent' ? '—' : value.replace(/^(DWord|String):/, '');

export default function Updates({ ar, active, t }: { ar: boolean; active: boolean; t: Translate }) {
  const reduced = useContext(LimitedMotion);
  const [state, setState] = useState<State | null>();
  const [history, setHistory] = useState<History | null>();
  const [records, setRecords] = useState<string[]>([]);
  const [asking, setAsking] = useState<Mode | 'Original'>();
  const [running, setRunning] = useState<Mode | 'Original'>();
  const [result, setResult] = useState<{ to: Mode | 'Original'; status: string }>();
  const latest = useRef(0);
  const { busy, notice, message, say, label, hint, open, prepare, saveGuide, dialog } = useSystemChange({ ar, updates: true, t, after: () => void read() });
  const pick = (pair: Pair) => pair[ar ? 1 : 0];
  const working = busy || !!running;

  // The state is quick to read. The log and Defender take longer, so they never hold it back.
  async function read() {
    const turn = ++latest.current;
    const keep = <T,>(set: (value: T) => void) => (value: T) => { if (turn === latest.current) set(value); };
    void native<string[]>('systemRecords').then(keep(setRecords)).catch(() => keep(setRecords)([]));
    void native<History>('systemHistory').then(keep(setHistory)).catch(() => keep(setHistory)(null));
    await native<State>('updateState').then(keep(setState)).catch(() => keep(setState)(null));
  }
  useEffect(() => { if (active) { setResult(undefined); setAsking(undefined); void read(); } }, [active]);

  async function change(to: Mode | 'Original') {
    if (!state || working) return;
    setAsking(undefined); setResult(undefined); setRunning(to);
    let status = 'Failed';
    try { status = (await native<{ status: string }>('updateSet', state.token, [to])).status; } catch { /* Reported below */ }
    // The answer comes from what Windows holds now, not from the exit code alone.
    let now: State | null = null;
    try { now = await native<State>('updateState'); } catch { /* Reported below */ }
    setState(now);
    if (status === 'Changed' && (!now || (to === 'Original' ? now.barq : now.mode !== to))) status = 'Failed';
    setResult({ to, status }); setRunning(undefined);
    void read();
  }

  const current = state?.mode;
  const [StateIcon, stateTitle, stateText] = current ? states[current] : [LoaderCircle, ['Reading…', 'جارٍ القراءة…'] as Pair, ['', ''] as Pair];
  const date = (value: string) => new Date(value).toLocaleDateString(ar ? 'ar-SA-u-ca-gregory-nu-latn' : 'en', { year: 'numeric', month: 'long', day: 'numeric' });
  const restart = history?.restartRequired;
  const days = history?.defenderDays;

  const strip = (id: Mode | 'Original') => <>
    <Reveal show={asking === id} className="update-strip">
      <p>{say('What changes:', 'وش بيتغيّر:')} <bdi>{state?.changes[id].length}</bdi> {say('values. Your current ones are saved first.', 'قيم. تنحفظ قيمك الحالية أول.')}
        <span className="tweak-note"><ShieldAlert className="size-3.5" aria-hidden="true" />{say('Needs administrator approval', 'يحتاج موافقة المسؤول')}</span></p>
      <details><summary>{say('Show the values', 'اعرض القيم')}</summary><ul dir="ltr">{state?.changes[id].map(row => <li key={row.path + row.name}><code>{row.name}</code><span>{plain(row.before)} → <strong>{plain(row.after)}</strong></span></li>)}</ul></details>
      <div className="actions"><button type="button" className="primary" autoFocus data-danger={id === 'Off' || undefined} onClick={() => void change(id)}>{say('Confirm', 'أكّد')}</button>
        <button type="button" className="quiet" onClick={() => setAsking(undefined)}>{say('Cancel', 'إلغاء')}</button></div>
    </Reveal>
    <Reveal show={result?.to === id && !asking} className="update-strip">
      <p role="status" data-ok={result?.status === 'Changed'}>{result?.status === 'Changed' ? <CircleCheck className="size-4" aria-hidden="true" /> : <CircleAlert className="size-4" aria-hidden="true" />}
        {result?.status === 'Changed' ? say('Done. Barq read the values back and they match.', 'تم. قرأ Barq القيم من جديد وطلعت صحيحة.')
          : result?.status === 'Cancelled' ? say('Cancelled. Nothing changed.', 'أُلغيت. ما تغيّر شي.') : say('It did not work. Read the state above before you try again.', 'ما ضبطت. شوف الحالة فوق قبل ما تعيد.')}</p>
    </Reveal>
  </>;

  return <div className="sys-page updates-page" aria-busy={working || state === undefined}>
    <header><h1>{t('UpdatesTab')}</h1><p>{say('Pick one of three. You can switch any time, and your original settings stay saved.', 'اختر واحد من ثلاثة. تقدر تبدّل متى ما تبي، وإعداداتك الأصلية محفوظة.')}</p></header>
    {(notice || busy) && <div className="sys-status" role="status">{busy ? <><LoaderCircle className="animate-spin" size={16} />{t('DesktopWorking')}</> : message}</div>}
    <section className="update-state" data-profile={current ?? (state === null ? 'Unknown' : 'Reading')}>
      <AnimatePresence mode="popLayout" initial={false}>
        <motion.span key={current ?? 'none'} className="state-orb" initial={{ scale: .5, rotate: -40, opacity: 0 }} animate={{ scale: 1, rotate: 0, opacity: 1 }} exit={{ scale: .5, opacity: 0 }}
          transition={{ type: 'spring', stiffness: 260, damping: 18 }}><StateIcon size={30} className={current === undefined && state !== null ? 'animate-spin' : undefined} aria-hidden="true" /></motion.span>
      </AnimatePresence>
      <div role="status"><strong>{state === null ? say('Could not read the update settings', 'تعذّرت قراءة إعدادات التحديث') : pick(stateTitle)}</strong>
        <p>{state === null ? say('Refresh to try again.', 'حدّث القراءة وجرّب ثانية.') : pick(stateText)}</p>
        <div className="state-facts">
          {state?.until && <span><CalendarClock size={14} aria-hidden="true" />{say('Until', 'لين')} <bdi>{date(state.until)}</bdi></span>}
          {current === 'Off' && !state?.policy && <span data-warn><TriangleAlert size={14} aria-hidden="true" />{say('Only the date holds it back. Pick “Off for good” to make it stick.', 'اللي موقفها التاريخ بس. اختر «مطفية نهائيًا» عشان تثبت.')}</span>}
          {current === 'Off' && state?.policy && !state.until && <span data-warn><TriangleAlert size={14} aria-hidden="true" />{say('Turned off outside Barq', 'مطفية من خارج Barq')}</span>}
          {state?.pinned && <span>{say('Stays on version', 'ثابت على نسخة')} <bdi>{state.pinned}</bdi></span>}
          {restart && <span data-warn data-restart="true"><Power size={14} aria-hidden="true" />{say('An update is waiting for a restart', 'فيه تحديث ينتظر إعادة التشغيل')}</span>}
          {days != null && <button type="button" data-warn={days > 7 || undefined} disabled={working} onClick={() => open('Defender')}><ShieldCheck size={14} aria-hidden="true" />{say('Defender virus list:', 'قائمة فيروسات Defender:')} {days === 0 ? say('updated today', 'محدّثة اليوم') : <><bdi>{days}</bdi> {say('days old', 'يوم من آخر تحديث')}</>}</button>}
        </div></div>
      <button type="button" disabled={working} className="secondary" onClick={() => void read()}><RefreshCw size={15} aria-hidden="true" />{say('Read again', 'اقرأ من جديد')}</button>
    </section>
    {state?.block && <p className="update-block" role="alert"><TriangleAlert size={16} aria-hidden="true" />{pick(blocks[state.block] ?? blocks.Unsupported)}
      {state.block === 'Legacy' && <button type="button" className="secondary" disabled={working} onClick={() => prepare(['Default'])}><Undo2 size={15} aria-hidden="true" />{label('Default')}</button>}
      {records.includes('Default') && <button type="button" className="quiet" disabled={working} title={t('SysGuideHelp')} onClick={saveGuide}>{t('SysGuideExport')}</button>}</p>}
    <section className="sys-profiles" aria-label={t('UpdatesTab')}>
      {modes.map(({ id, Icon, title, text }) => {
        // The dates move with the clock, so “off” counts when both the policy and the date are in place.
        const on = current === id && (id === 'Off' ? !!state?.policy && !!state.until : !state?.changes[id].length);
        const unsupported = id === 'Safe' && state?.home;
        return <article key={id} data-profile={id} data-current={on}>
          {on && active && !reduced && <BorderBeam size={138} duration={6} colorFrom={id === 'Off' ? '#ffdcdd' : '#fff6ae'} colorTo={id === 'Off' ? '#ff6477' : '#ffc827'} borderWidth={2} style={{ offsetPath: 'rect(0 auto auto 0 round 19px)' }} />}
          <div className="profile-icon"><Icon size={25} aria-hidden="true" />{on ? <span><CircleCheck size={14} aria-hidden="true" />{say('Active', 'نشط')}</span> : id === 'Safe' && !unsupported && <span>{say('Recommended', 'ننصح فيه')}</span>}</div>
          <h2>{pick(title)}</h2><p>{unsupported ? say('Windows Home ignores this mode. It needs Pro or higher.', 'نسخة Windows Home تتجاهل هذا الوضع. يحتاج Pro أو أعلى.') : pick(text)}</p>
          <button type="button" className="sys-item" data-mode={id} data-risk={id === 'Off'} aria-label={`${say('Choose', 'اختر')}: ${pick(title)}`} disabled={working || !state || !!state.block || on || unsupported}
            onClick={() => { setResult(undefined); setAsking(asking === id ? undefined : id); }}>
            {running === id ? <LoaderCircle className="animate-spin" size={16} aria-hidden="true" /> : on ? <Check size={16} aria-hidden="true" /> : null}{running === id ? say('Working…', 'جارٍ التنفيذ…') : on ? say('Selected', 'مختار') : say('Choose', 'اختر')}</button>
          {strip(id)}
        </article>;
      })}
    </section>
    {(state?.barq || result?.to === 'Original') && <section className="update-original">
      <div><strong>{say('Back to how it was', 'رجّعها مثل ما كانت')}</strong><p>{say('Brings back the update settings you had before Barq. A value someone else changed since stays as it is.', 'يرجّع إعدادات التحديث اللي كانت عندك قبل Barq. أي قيمة تغيّرت بعده من برنامج ثاني تبقى مثل ما هي.')}</p></div>
      {state?.barq && <button type="button" className="secondary" data-mode="Original" disabled={working || !!state.block} onClick={() => { setResult(undefined); setAsking(asking === 'Original' ? undefined : 'Original'); }}>
        {running === 'Original' ? <LoaderCircle className="animate-spin" size={16} aria-hidden="true" /> : <Undo2 size={16} aria-hidden="true" />}{say('Undo', 'تراجع')}</button>}
      <div className="original-strip">{strip('Original')}</div>
    </section>}
    <section><h2>{say('Windows controls', 'أدوات Windows')}</h2><div className="sys-grid">
      {['Updates', 'Advanced', 'History'].map(id => <button key={id} type="button" disabled={working} className="sys-item" data-id={id} data-risk={false} title={label(id)} onClick={() => open(id)}>{label(id)}<ArrowUpRight size={15} aria-hidden="true" /></button>)}
      {['UpdateRepair', 'Cache'].map(id => <button key={id} type="button" disabled={working} className="sys-item" data-id={id} data-risk={id === 'Cache'} title={hint(id)} onClick={() => prepare([id])}>{label(id)}</button>)}
    </div></section>
    <section className="update-log">
      <div className="log-heading"><h2><ClockHistory size={17} aria-hidden="true" />{say('Recent update activity', 'آخر عمليات التحديث')}</h2></div>
      {history === undefined ? <p>{say('Reading…', 'جارٍ القراءة…')}</p> : !history || history.historyStatus !== 'Observed' ? <p>{say('History unavailable', 'السجل غير متاح')}</p> : !history.history.length ? <p>{say('No recent events', 'لا توجد عمليات حديثة')}</p> :
        history.history.map((event, i) => <div className="sys-event" key={i}>
          <bdi>{event.title}</bdi>
          <span data-result={event.result}>
            {event.result === 2 ? <CircleCheck size={14} aria-hidden="true" /> : [3, 4, 5].includes(event.result) && <TriangleAlert size={14} aria-hidden="true" />}
            {([say('Not started', 'لم تبدأ'), say('In progress', 'جارية'), say('Succeeded', 'نجحت'), say('With errors', 'مع أخطاء'), say('Failed', 'فشلت'), say('Aborted', 'أُلغيت')])[event.result] ?? '—'}
          </span>
          <time dateTime={event.dateUtc}>{new Date(event.dateUtc).toLocaleDateString(ar ? 'ar-SA-u-ca-gregory' : 'en')}</time>
        </div>)}
    </section>
    {dialog}
  </div>;
}

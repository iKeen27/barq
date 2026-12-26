import { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { AppWindow, Boxes, Check, ChevronDown, CircleAlert, Cpu, FileClock, Gamepad2, HardDrive, LoaderCircle, PackageOpen, ScanSearch, ShieldCheck, Sparkles, Square, Trash2, Truck, Bug } from 'lucide-react';
import { native } from './bridge';
import { Confirm } from './care-dialog';
import { atLeast } from './display';
import type { Say, View } from './maintenance';
import { Checkbox } from './components/checkbox';
import { ScanScene } from './scan-scene';
import { NumberTicker } from './components/number-ticker';
import { Reveal } from './components/reveal';

type Row = { id: string; status: 'Ready' | 'InUse' | 'Cleaned' | 'Failed'; running: boolean; roots?: string[]; files: number; bytes: number; kept: number; skipped: number; largest?: { path: string; bytes: number }[] };
type Drive = { name: string; free: number; total: number; old: boolean };
type Pair = [string, string];
type Item = { group: 'safe' | 'effect' | 'forever'; title: Pair; text: Pair; image?: string; Icon?: typeof Cpu; admin?: boolean; close?: string };

// Grouped by what the user loses, never by how much space it frees.
const items: Record<string, Item> = {
  Temp: { group: 'safe', Icon: FileClock, title: ['Leftover temporary files', 'ملفات مؤقتة منسية'], text: ['Installers and programs left them. Anything from the last 7 days stays.', 'تركتها برامج التثبيت وغيرها. أي شي من آخر 7 أيام ما نلمسه.'] },
  WindowsTemp: { group: 'safe', Icon: AppWindow, admin: true, title: ['Windows temporary files', 'ملفات Windows المؤقتة'], text: ['The same, for services and updates. The last 7 days stay.', 'نفس الفكرة للخدمات والتحديثات. آخر 7 أيام تبقى.'] },
  Delivery: { group: 'safe', Icon: Truck, admin: true, title: ['Update sharing cache', 'كاش مشاركة التحديثات'], text: ['Finished updates Windows keeps to share with other PCs.', 'تحديثات خلصت ويحتفظ بها Windows عشان يشاركها مع أجهزة ثانية.'] },
  Edge: { group: 'safe', Icon: AppWindow, close: 'Microsoft Edge', title: ['Microsoft Edge cache', 'كاش Microsoft Edge'], text: ['Passwords, history and sign-ins stay. Pages load slower once.', 'كلمات السر والسجل وتسجيل الدخول تبقى. الصفحات تبطّئ أول مرة فقط.'] },
  Chrome: { group: 'safe', image: 'Google.Chrome', close: 'Chrome', title: ['Google Chrome cache', 'كاش Google Chrome'], text: ['Passwords, history and sign-ins stay. Pages load slower once.', 'كلمات السر والسجل وتسجيل الدخول تبقى. الصفحات تبطّئ أول مرة فقط.'] },
  Brave: { group: 'safe', image: 'Brave.Brave', close: 'Brave', title: ['Brave cache', 'كاش Brave'], text: ['Passwords, history and sign-ins stay. Pages load slower once.', 'كلمات السر والسجل وتسجيل الدخول تبقى. الصفحات تبطّئ أول مرة فقط.'] },
  Firefox: { group: 'safe', image: 'Mozilla.Firefox', close: 'Firefox', title: ['Firefox cache', 'كاش Firefox'], text: ['Passwords, history and sign-ins stay. Pages load slower once.', 'كلمات السر والسجل وتسجيل الدخول تبقى. الصفحات تبطّئ أول مرة فقط.'] },
  Shaders: { group: 'effect', Icon: Gamepad2, title: ['Game shader cache', 'كاش الشيدر للألعاب'], text: ['Games stutter for the first few sessions until it is rebuilt. Worth it only after a driver problem, or if you need the space.', 'الألعاب تقطّع أول كم جلسة إلين ينبني من جديد. سوّها بعد مشكلة تعريف، أو إذا محتاج المساحة.'] },
  Discord: { group: 'effect', image: 'Discord.Discord', close: 'Discord', title: ['Discord cache', 'كاش Discord'], text: ['You stay signed in. BleachBit warns that favorite GIFs can disappear.', 'حسابك يبقى مسجّل. أداة BleachBit تحذّر إن صور GIF المفضّلة ممكن تروح.'] },
  Teams: { group: 'effect', image: 'Microsoft.Teams', close: 'Teams', title: ['Microsoft Teams cache', 'كاش Microsoft Teams'], text: ['The next start is slower. Useful when Teams misbehaves.', 'أول تشغيل بعدها أبطأ. تفيد إذا Teams يعلّق.'] },
  Spotify: { group: 'effect', Icon: Boxes, close: 'Spotify', title: ['Spotify cache', 'كاش Spotify'], text: ['Songs saved for offline may download again.', 'الأغاني المحفوظة بدون نت ممكن تتنزّل من جديد.'] },
  CrashDumps: { group: 'effect', Icon: Bug, title: ['Program crash files', 'ملفات انهيار البرامج'], text: ['Keep them if someone is still looking into a crash.', 'خلّها إذا فيه أحد لسه يحقق في سبب انهيار.'] },
  SystemDumps: { group: 'effect', Icon: Bug, admin: true, title: ['Blue screen files', 'ملفات الشاشة الزرقاء'], text: ['The evidence for a blue screen. Remove them only after the problem is solved.', 'هي دليل سبب الشاشة الزرقاء. احذفها بعد ما تنحل المشكلة.'] },
  RecycleBin: { group: 'forever', Icon: Trash2, title: ['Recycle Bin', 'سلة المحذوفات'], text: ['Everything you deleted on every drive. Look inside first.', 'كل اللي حذفته على كل الأقراص. شيّك عليها قبل.'] },
  Components: { group: 'forever', Icon: PackageOpen, admin: true, title: ['Replaced update files', 'ملفات تحديثات قديمة انستبدلت'], text: ['Uses the Windows tool. Can take 5 to 20 minutes, and replaced versions cannot come back.', 'بأداة Windows نفسها. ممكن تاخذ من 5 إلى 20 دقيقة، والنسخ القديمة ما ترجع.'] },
};
const order = Object.keys(items);
const groups: { id: Item['group']; Icon: typeof Cpu; title: Pair; text: Pair }[] = [
  { id: 'safe', Icon: ShieldCheck, title: ['Safe to remove', 'آمنة'], text: ['Programs rebuild them when needed.', 'البرامج تبنيها من جديد وقت الحاجة.'] },
  { id: 'effect', Icon: CircleAlert, title: ['You will notice these', 'بتلاحظ أثرها'], text: ['Read the line under each one first.', 'اقرأ السطر اللي تحتها قبل ما تحددها.'] },
  { id: 'forever', Icon: Trash2, title: ['Gone for good', 'ما ترجع أبدًا'], text: ['There is no undo.', 'ما فيه تراجع.'] },
];
const machine = (id: string) => !!items[id].admin;

export function size(bytes: number, rtl: boolean) {
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  let step = 0;
  while (bytes >= 1024 && step < 4) { bytes /= 1024; step++; }
  return `\u2066${bytes.toLocaleString(rtl ? 'ar-u-nu-latn' : 'en', { maximumFractionDigits: step > 2 ? 1 : 0 })} ${units[step]}\u2069`;
}

export function CleanSpace({ rtl, say, busy, setBusy, go, active }: { rtl: boolean; say: Say; busy: boolean; setBusy: (busy: boolean) => void; show: (view: View) => void; go: (tab: string) => void; active: boolean }) {
  const pick = (pair: Pair) => pair[rtl ? 1 : 0];
  const [drive, setDrive] = useState<Drive>();
  const [rows, setRows] = useState<Record<string, Row>>();
  const [chosen, setChosen] = useState<string[]>([]);
  const [open, setOpen] = useState<string>();
  const [phase, setPhase] = useState<'idle' | 'scan' | 'ready' | 'clean' | 'done' | 'failed'>('idle');
  const [asking, setAsking] = useState(false);
  const [current, setCurrent] = useState<string[]>([]);
  const [results, setResults] = useState<Record<string, Row['status'] | 'Cancelled' | 'Skipped'>>({});
  const [outcome, setOutcome] = useState<{ bytes: number; skipped: number; before: number; after: number; stopped: boolean }>();
  const stop = useRef(false);
  const page = useRef<HTMLDivElement>(null);
  const [stopping, setStopping] = useState(false);
  const readDrive = async () => { const next = await native<Drive>('driveSpace'); setDrive(next); return next; };
  useEffect(() => { if (active) void readDrive().catch(() => {}); }, [active]);

  async function scan() {
    setPhase('scan'); setOutcome(undefined); setResults({}); setOpen(undefined);
    try {
      const reply = await atLeast(1700, native<{ items: Row[] }>('cleanScan'));
      const next = Object.fromEntries(reply.items.map(row => [row.id, row]));
      setRows(next);
      setChosen(order.filter(id => items[id].group === 'safe' && (machine(id) || next[id]?.bytes > 0 && !next[id].running)));
      setPhase('ready');
    } catch { setPhase('failed'); }
  }
  async function clean() {
    setAsking(false); setBusy(true); setPhase('clean'); setResults({}); setOpen(undefined); setStopping(false);
    stop.current = false;
    page.current?.closest('.care-page')?.scrollTo({ top: 0, behavior: 'smooth' });
    let bytes = 0, skipped = 0;
    const note = (id: string, status: Row['status'] | 'Cancelled' | 'Skipped') => setResults(old => ({ ...old, [id]: status }));
    const take = (row: Row) => {
      note(row.id, row.status);
      if (row.status !== 'Cleaned') return;
      bytes += row.bytes; skipped += row.skipped;
      setRows(old => old && { ...old, [row.id]: row });
    };
    const list = order.filter(id => chosen.includes(id));
    const before = (await readDrive().catch(() => drive))?.free ?? 0;
    // Items without administrator permission go one by one, so Stop takes effect between them.
    for (const id of list.filter(id => !machine(id))) {
      if (stop.current) { note(id, 'Skipped'); continue; }
      setCurrent([id]);
      try { take((await atLeast(900, native<{ items: Row[] }>('cleanRun', undefined, [id]))).items[0]); } catch { note(id, 'Failed'); }
    }
    const rest = list.filter(machine);
    if (rest.length && stop.current) rest.forEach(id => note(id, 'Skipped'));
    else if (rest.length) {
      setCurrent(rest);
      try {
        const reply = await atLeast(900, native<{ status: string; items?: Row[] }>('cleanRunMachine', undefined, rest));
        if (reply.items) reply.items.forEach(take); else rest.forEach(id => note(id, 'Cancelled'));
      } catch { rest.forEach(id => note(id, 'Failed')); }
    }
    const after = (await readDrive().catch(() => undefined))?.free ?? before;
    setCurrent([]); setChosen([]); setBusy(false);
    setOutcome({ bytes, skipped, before, after, stopped: stop.current });
    setPhase('done');
    page.current?.closest('.care-page')?.scrollTo({ top: 0, behavior: 'smooth' });
  }
  const toggle = (id: string) => setChosen(list => list.includes(id) ? list.filter(item => item !== id) : [...list, id]);
  const total = chosen.reduce((sum, id) => sum + (rows?.[id]?.bytes ?? 0), 0);
  const unknown = chosen.some(machine);
  const used = drive ? 1 - drive.free / drive.total : 0;
  const share = drive ? Math.min(used, total / drive.total) : 0;
  const working = phase === 'scan' || phase === 'clean';
  const listed = (group: Item['group']) => order.filter(id => items[id].group === group && (machine(id) || rows?.[id] && (rows[id].files > 0 || results[id])));
  const freed = outcome ? size(outcome.bytes, rtl).replace(/[\u2066\u2069]/g, '').split(' ') : [];

  return <div ref={page} className="space-page" data-phase={phase}>
    <div className="drive-hero">
      <div className="drive-icon"><HardDrive className="size-6" aria-hidden="true" /></div>
      <div className="drive-body">
        <div className="drive-line" role="status">{outcome
          ? <h2 className="freed"><motion.span initial={{ scale: 0, rotate: -90 }} animate={{ scale: 1, rotate: 0 }} transition={{ type: 'spring', stiffness: 260, damping: 14 }}><Sparkles className="size-5" aria-hidden="true" /></motion.span>{outcome.bytes > 0 ? <>{say('Removed', 'انحذف')} <bdi dir="ltr"><NumberTicker value={Number(freed[0].replace(/,/g, ''))} decimals={freed[0].includes('.') ? 1 : 0} /> {freed[1]}</bdi></> : say('Nothing was removed', 'ما انحذف شي')}</h2>
          : <h2>{drive ? <>{size(drive.free, rtl)} <small>{say(`free of ${size(drive.total, rtl)} on ${drive.name}`, `فاضي من ${size(drive.total, rtl)} على \u2066${drive.name}\u2069`)}</small></> : say('Windows drive', 'قرص Windows')}</h2>}</div>
        <div className="drive-bar" aria-hidden="true">
          <motion.i initial={{ width: 0 }} animate={{ width: `${(used - share) * 100}%` }} transition={{ duration: .8, ease: [.2, .8, .2, 1] }} data-full={used > .9 || undefined} />
          <motion.b animate={{ width: `${share * 100}%` }} transition={{ type: 'spring', stiffness: 220, damping: 28 }} />
          {working && <span className="drive-scan" />}
        </div>
        <p>{phase === 'scan' ? say('Measuring. Nothing is removed yet.', 'جارٍ القياس. ما انحذف شي للحين.')
          : phase === 'clean' ? say('Removing. Files that are in use are skipped.', 'جارٍ الحذف. الملفات المستخدمة نتخطاها.')
          : phase === 'failed' ? say('The check did not finish. Try again.', 'ما اكتمل الفحص. جرّب مرة ثانية.')
          : outcome ? <>{say(`Free space: ${size(outcome.before, rtl)} before, ${size(outcome.after, rtl)} now.`, `المساحة الفاضية: كانت ${size(outcome.before, rtl)} وصارت ${size(outcome.after, rtl)}.`)}{outcome.skipped > 0 && ' ' + say(`${outcome.skipped} locked files were left alone.`, `تركنا ${outcome.skipped} ملف لأنها مقفلة أو قيد الاستخدام.`)}{outcome.stopped && ' ' + say('You stopped the rest.', 'وقّفت الباقي.')}</>
          : phase === 'ready' ? say('Striped part of the bar: what you ticked.', 'الجزء المخطّط من الشريط: اللي محدده للحذف.')
          : say('Checks known cache folders only. Your documents, downloads and games are never touched.', 'نفحص مجلدات كاش معروفة فقط. ملفاتك وتنزيلاتك وألعابك ما نقرب منها.')}</p>
      </div>
      <button type="button" className={phase === 'idle' ? 'primary shimmer' : 'secondary'} data-action="scan" disabled={working || busy} onClick={() => void scan()}>
        {phase === 'scan' ? <LoaderCircle className="size-4 animate-spin" aria-hidden="true" /> : <ScanSearch className="size-4" aria-hidden="true" />}
        {phase === 'idle' ? say('Check what can go', 'شوف وش ينحذف') : say('Check again', 'افحص من جديد')}</button>
    </div>

    {phase === 'idle' && <div className="space-preview stagger">{groups.map(group => <article key={group.id} data-group={group.id}><header><group.Icon className="size-5" aria-hidden="true" /><h2>{pick(group.title)}</h2></header><p>{pick(group.text)}</p>
      <ul>{order.filter(id => items[id].group === group.id).map(id => <li key={id}>{pick(items[id].title)}</li>)}</ul></article>)}</div>}
    {phase === 'scan' && <ScanScene kind="disk" steps={rtl ? ['الملفات المؤقتة', 'كاش المتصفحات', 'كاش الألعاب', 'ملفات الأعطال', 'سلة المحذوفات'] : ['Temporary files', 'Browser caches', 'Game caches', 'Crash files', 'Recycle Bin']} />}
    {phase === 'clean' && <ScanScene kind="wipe" title={say('Removing leftovers', 'جارٍ حذف المخلفات')} share={Object.keys(results).length / Math.max(1, chosen.length)} steps={current.length ? current.map(id => pick(items[id].title)) : [say('Getting ready', 'جارٍ التجهيز')]} />}
    {rows && phase !== 'failed' && phase !== 'scan' && groups.map(group => {
      const ids = listed(group.id);
      return ids.length > 0 && <section key={group.id} className="space-group" data-group={group.id}>
        <header><group.Icon className="size-4" aria-hidden="true" /><h2>{pick(group.title)}</h2><p>{pick(group.text)}</p></header>
        <ul className="stagger">{ids.map(id => {
          const item = items[id], row = rows[id], result = results[id], ticked = chosen.includes(id);
          const blocked = !!row?.running;
          const doing = phase === 'clean' && current.includes(id);
          const why = blocked ? say(`${item.close} is open. Close it, then check again.`, `${item.close} مفتوح. سكّره وافحص من جديد.`) : undefined;
          return <li key={id} data-item={id} data-ticked={ticked || undefined} data-result={result}>
            <div className="space-row">
              {doing ? <LoaderCircle className="size-5 animate-spin row-state" aria-hidden="true" /> : result === 'Cleaned' ? <motion.span className="row-state" initial={{ scale: 0 }} animate={{ scale: 1 }}><Check className="size-5" aria-hidden="true" /></motion.span>
                : <Checkbox checked={ticked} disabled={blocked || working || busy || phase === 'done'} onCheckedChange={() => toggle(id)} aria-labelledby={`space-${id}`} />}
              <span className="space-icon">{item.image ? <img src={`/app-icons/${item.image}.png`} alt="" /> : item.Icon && <item.Icon className="size-5" aria-hidden="true" />}</span>
              <div className="space-text"><strong id={`space-${id}`}>{pick(item.title)}</strong><p>{why ?? pick(item.text)}</p></div>
              <div className="space-size">{result === 'Cancelled' ? say('Permission refused', 'رفضت الصلاحية') : result === 'Failed' ? say('Did not finish', 'ما اكتمل') : result === 'InUse' ? say('Open, skipped', 'مفتوح، تخطيناه') : result === 'Skipped' ? say('Stopped', 'توقّف')
                : row ? <b>{size(row.bytes, rtl)}</b> : <span title={say('Windows shows the size only with administrator permission.', 'Windows ما يعطي الحجم إلا بصلاحية المسؤول.')}><ShieldCheck className="size-3.5" aria-hidden="true" />{say('Measured on removal', 'يُحسب وقت الحذف')}</span>}</div>
              {row?.roots && phase !== 'done' ? <button type="button" className="space-more" aria-expanded={open === id} aria-label={say('Details', 'التفاصيل') + ' · ' + pick(item.title)} onClick={() => setOpen(open === id ? undefined : id)}><ChevronDown className="size-4" aria-hidden="true" /></button> : <span />}
            </div>
            {row?.roots && <Reveal show={open === id} className="space-detail">
              <p>{say(`${row.files.toLocaleString('en')} files.`, `${row.files.toLocaleString('en')} ملف.`)}{row.kept > 0 && ' ' + say(`${row.kept.toLocaleString('en')} stay because they are recent.`, `${row.kept.toLocaleString('en')} ملف يبقى لأنه جديد.`)}</p>
              {row.roots.map(root => <code key={root} dir="ltr">{root}</code>)}
              {!!row.largest?.length && <><h3>{say('Largest files', 'أكبر الملفات')}</h3><ul>{row.largest.map(file => <li key={file.path}><code dir="ltr" title={file.path}>{file.path.split('\\').slice(-2).join('\\')}</code><span>{size(file.bytes, rtl)}</span></li>)}</ul></>}
            </Reveal>}
          </li>;
        })}</ul>
      </section>;
    })}

    {(rows || phase === 'idle') && phase !== 'scan' && <div className="space-links">
      <button type="button" onClick={() => void native('tweakOpenSettings', 'StorageOverview')}>{say('Find big files and games', 'دوّر الملفات والألعاب الكبيرة')}</button>
      {drive?.old && <button type="button" onClick={() => void native('tweakOpenSettings', 'CleanupRecommendations')}>{say('Previous Windows (Windows.old)', 'نسخة Windows السابقة (Windows.old)')}</button>}
      <button type="button" onClick={() => void native('tweakOpenSettings', 'StorageSense')}>{say('Automatic cleanup by Windows', 'التنظيف التلقائي من Windows')}</button>
      <button type="button" onClick={() => go('AppsTab')}>{say('Remove programs', 'احذف برامج')}</button>
    </div>}

    <AnimatePresence>{(phase === 'ready' && chosen.length > 0 || phase === 'clean') && <motion.div className="space-dock" initial={{ y: 70, opacity: 0 }} animate={{ y: 0, opacity: 1 }} exit={{ y: 70, opacity: 0 }} transition={{ type: 'spring', stiffness: 320, damping: 30 }}>
      {phase === 'clean' ? <><p><strong>{pick(items[current[0]]?.title ?? ['Working', 'جارٍ التنفيذ'])}</strong><span>{say(`${Object.keys(results).length} of ${chosen.length} finished`, `خلص ${Object.keys(results).length} من ${chosen.length}`)}</span></p>
        <button type="button" className="secondary" disabled={stopping} onClick={() => { stop.current = true; setStopping(true); }}><Square className="size-3.5" aria-hidden="true" />{stopping ? say('Stops after this one', 'يوقف بعد هذا') : say('Stop', 'وقّف')}</button></>
        : <><p><strong>{size(total, rtl)}</strong><span>{say(`${chosen.length} selected`, `${chosen.length} محدد`)}{unknown && ' ' + say('+ items measured on removal', '+ عناصر تُحسب وقت الحذف')}</span></p>
          <button type="button" className="primary shimmer" data-action="clean" disabled={busy} onClick={() => setAsking(true)}><Trash2 className="size-4" aria-hidden="true" />{say('Remove', 'احذف')}</button></>}
    </motion.div>}</AnimatePresence>

    <Confirm open={asking} rtl={rtl} danger title={say('Remove these files?', 'تحذف هذي الملفات؟')} action={say('Remove', 'احذف')} onClose={() => setAsking(false)} onConfirm={() => void clean()}
      text={unknown ? say('They do not go to the Recycle Bin. Windows will ask for administrator permission once.', 'ما تروح لسلة المحذوفات. Windows يطلب صلاحية المسؤول مرة وحدة.') : say('They do not go to the Recycle Bin.', 'ما تروح لسلة المحذوفات.')}>
      <ul className="care-list">{order.filter(id => chosen.includes(id)).map(id => <li key={id} data-group={items[id].group}><span>{pick(items[id].title)}{items[id].group !== 'safe' && <small>{pick(items[id].text)}</small>}</span><b>{rows?.[id] ? size(rows[id].bytes, rtl) : '—'}</b></li>)}</ul>
    </Confirm>
  </div>;
}

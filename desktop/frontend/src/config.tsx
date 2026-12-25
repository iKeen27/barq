import './config.css';
import './health.css';
import './maintenance.css';
import { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { ArrowUpRight, Box, Check, Clock3, Cpu, Film, FolderCog, Gamepad2, Globe, History, KeyRound, Layers, LoaderCircle, Monitor, MousePointer2, Network, Package, PackageX, PanelsTopLeft, Plug, Printer, RotateCcw, Search, Server, Settings2, ShieldCheck, SquareTerminal, Terminal, Undo2, Volume2, Zap, type LucideIcon } from 'lucide-react';
import { native } from './bridge';
import type { Translate } from './apps';
import { features, useSystemChange } from './system-change';

type Pair = [string, string];
type States = { states: Record<string, number>; restart: boolean; build: number };
type Feature = { Icon: LucideIcon; windows: string; text: Pair; care?: Pair };
const info: Record<string, Feature> = {
  Net35: { Icon: Package, windows: 'NetFx3', text: ['Older programs and games ask for it by name.', 'برامج وألعاب قديمة تطلبه بالاسم.'] },
  Play: { Icon: Gamepad2, windows: 'DirectPlay', text: ['Some games from around 2000 do not start without it.', 'بعض ألعاب بداية الألفين ما تفتح بدونه.'] },
  Media: { Icon: Film, windows: 'WindowsMediaPlayer', text: ['The old player. Most people are better off with VLC.', 'المشغّل القديم. الأغلب يكفيهم VLC.'] },
  Net4: { Icon: Layers, windows: 'NetFx4-AdvSrvs', text: ['Extra services for company programs. Windows already has 4.x itself.', 'خدمات إضافية لبرامج الشركات. نسخة 4.x نفسها موجودة في Windows.'] },
  Sandbox: { Icon: Box, windows: 'Containers-DisposableClientVM', text: ['A clean Windows in a window. Open a suspicious file, close it, and everything is gone.', 'Windows نظيف داخل نافذة. افتح فيه ملف مشكوك فيه، سكّره، وكل شي يروح.'], care: ['Needs virtualization on in BIOS and a Pro edition.', 'يحتاج Virtualization شغّال في البايوس ونسخة Pro.'] },
  HyperV: { Icon: Cpu, windows: 'Microsoft-Hyper-V-All', text: ['Run whole computers inside yours.', 'شغّل أجهزة كاملة داخل جهازك.'], care: ['Can lower game performance and upset some anti-cheats. Not on Home.', 'ممكن ينزّل أداء الألعاب ويتعارض مع بعض برامج منع الغش. مو في نسخة Home.'] },
  Wsl: { Icon: Terminal, windows: 'Microsoft-Windows-Subsystem-Linux', text: ['Linux commands inside Windows. Tick the platform below too.', 'أوامر Linux داخل Windows. حدّد المنصة اللي تحت معه.'] },
  VmPlatform: { Icon: Monitor, windows: 'VirtualMachinePlatform', text: ['WSL 2 and some Android tools need it.', 'يحتاجه WSL 2 وبعض أدوات Android.'], care: ['Microsoft lists turning it off as a gaming fix on some PCs.', 'Microsoft نفسها تذكر إطفاءه كحل لأداء الألعاب في بعض الأجهزة.'] },
  Nfs: { Icon: Network, windows: 'ServicesForNFS-ClientOnly', text: ['Opens shared folders from Linux or a NAS.', 'يفتح مجلدات مشاركة من Linux أو NAS.'] },
};
const groups: { title: Pair; ids: string[] }[] = [
  { title: ['Older programs and games', 'برامج وألعاب قديمة'], ids: ['Net35', 'Play', 'Media', 'Net4'] },
  { title: ['Try things safely', 'تجربة بأمان'], ids: ['Sandbox', 'HyperV'] },
  { title: ['Developers and networks', 'للمطورين والشبكات'], ids: ['Wsl', 'VmPlatform', 'Nfs'] },
];
const panels: [string, LucideIcon, Pair][] = [
  ['Sound', Volume2, ['Default device, microphone level', 'السماعة الافتراضية ومستوى المايك']],
  ['Mouse', MousePointer2, ['Speed and buttons', 'السرعة والأزرار']],
  ['PowerPanel', Zap, ['Power plans', 'خطط الطاقة']],
  ['Connections', Plug, ['Adapters and fixed addresses', 'كروت الشبكة والعناوين الثابتة']],
  ['Programs', PackageX, ['The old uninstall list', 'قائمة إزالة البرامج القديمة']],
  ['Properties', Settings2, ['Virtual memory, PC name', 'الذاكرة الظاهرية واسم الجهاز']],
  ['Computer', FolderCog, ['Disks, devices, services', 'الأقراص والأجهزة والخدمات']],
  ['Restore', History, ['Go back to an earlier point', 'رجوع لنقطة سابقة']],
  ['Firewall', ShieldCheck, ['Allow or block a program', 'اسمح لبرنامج أو امنعه']],
  ['Printers', Printer, ['Add and remove printers', 'إضافة وحذف الطابعات']],
  ['Time', Clock3, ['Clock and time zone', 'الساعة والمنطقة الزمنية']],
  ['Region', Globe, ['Date format, old Arabic programs', 'شكل التاريخ والبرامج العربية القديمة']],
  ['Security', ShieldCheck, ['Security and maintenance alerts', 'تنبيهات الأمان والصيانة']],
  ['Optional', Layers, ['The full Windows feature list', 'قائمة ميزات Windows كاملة']],
  ['Control', PanelsTopLeft, ['The classic Control Panel', 'لوحة التحكم القديمة']],
];
// Each expert tool keeps its own way back. The restore button appears only when Barq holds a record for it.
const experts: { id: string; Icon: LucideIcon; title: Pair; text: Pair; run: [string, Pair][]; undo?: string; link?: string }[] = [
  { id: 'F8', Icon: RotateCcw, title: ['F8 at startup', 'زر F8 عند الإقلاع'], text: ['Brings back the old key for Safe Mode. Have the BitLocker recovery key ready first.', 'يرجّع الزر القديم للوضع الآمن. جهّز مفتاح استرداد BitLocker أول.'], run: [['F8On', ['Turn on', 'شغّل']], ['F8Off', ['Turn off', 'طفّ']]], undo: 'F8Restore' },
  { id: 'Daily', Icon: History, title: ['Daily registry backup', 'نسخة يومية للـRegistry'], text: ['Windows stopped doing this by itself. This schedules it every night at 00:30.', 'Windows وقّف يسويها من نفسه. هذا يجدولها كل ليلة 00:30.'], run: [['Daily', ['Turn on', 'شغّل']]], undo: 'DailyRestore' },
  { id: 'Profile', Icon: SquareTerminal, title: ['Handy PowerShell commands', 'أوامر جاهزة لـPowerShell'], text: ['Chris Titus’s short commands for PowerShell 7, for this account.', 'أوامر Chris Titus المختصرة لـPowerShell 7، لهذا الحساب.'], run: [['ProfileAdd', ['Add', 'أضف']], ['ProfileRemove', ['Remove', 'احذف']]] },
  { id: 'AutoLogon', Icon: KeyRound, title: ['Sign in without a password', 'الدخول بدون كلمة سر'], text: ['Opens Microsoft’s own tool. Anyone at this PC can then open your account.', 'يفتح أداة Microsoft نفسها. بعدها أي أحد عند الجهاز يدخل حسابك.'], run: [], link: 'AutoLogon' },
  { id: 'Ssh', Icon: Terminal, title: ['Remote control by SSH', 'التحكم عن بُعد بـSSH'], text: ['Opens this PC to connections from the network. Only on a network you trust.', 'يفتح الجهاز لاتصالات من الشبكة. فقط على شبكة تثق فيها.'], run: [['Ssh', ['Install', 'ثبّت']]], undo: 'SshRestore' },
  { id: 'Ntp', Icon: Server, title: ['Time server for other devices', 'خادم وقت لأجهزة ثانية'], text: ['For devices that take the time from this PC. It does not fix this PC’s clock.', 'لأجهزة تاخذ الوقت من هذا الكمبيوتر. ما يصلّح ساعة جهازك.'], run: [['Ntp', ['Turn on', 'شغّل']]], undo: 'NtpRestore' },
];
type View = 'features' | 'panels' | 'advanced';

export default function Config({ ar, active, t }: { ar: boolean; active: boolean; t: Translate }) {
  const pick = (pair: Pair) => pair[ar ? 1 : 0];
  const [view, setView] = useState<View>('features');
  const [windows, setWindows] = useState<States>();
  const [unread, setUnread] = useState(false);
  const [selected, select] = useState<string[]>([]);
  const [records, setRecords] = useState<string[]>([]);
  const [query, setQuery] = useState('');
  const top = useRef<HTMLElement>(null);
  const readStates = async () => { try { setWindows(await native<States>('systemFeatures')); setUnread(false); } catch { setUnread(true); } };
  const { busy, notice, message, say, label, open, prepare, saveGuide, dialog } = useSystemChange({ ar, updates: false, t, after: async (ids, result) => {
    if (features.includes(ids[0]) && ['Restart', 'Verified', 'Unchanged'].includes(result)) select([]);
    if (features.includes(ids[0]) || ids[0] === 'FeatureRestore') await readStates();
  } });
  useEffect(() => {
    if (!active) return;
    let cancelled = false;
    void native<string[]>('systemRecords').then(ids => { if (!cancelled) setRecords(ids); }).catch(() => {});
    return () => { cancelled = true; };
  }, [active, notice]);
  useEffect(() => { if (active) void readStates(); }, [active]);
  // Windows reports 1 for on, 2 for off and 3 when the files are missing. A feature it does not list is not in this edition.
  const state = (id: string) => !windows ? 'unknown' : windows.states[info[id].windows] === 1 ? 'on' : windows.states[info[id].windows] === undefined ? 'missing' : 'off';
  const words = { on: say('On', 'شغّالة'), off: say('Off', 'مطفية'), missing: say('Not in this Windows', 'مو في نسختك'), unknown: unread ? say('Unknown', 'غير معروفة') : '…' };
  const found = panels.filter(([id, , text]) => `${label(id)} ${text.join(' ')} ${id}`.toLowerCase().includes(query.trim().toLowerCase()));
  const tabs: [View, Pair][] = [['features', ['Windows features', 'ميزات Windows']], ['panels', ['Shortcuts', 'اختصارات']], ['advanced', ['For experts', 'للخبراء']]];
  return <section ref={top} className="config-page" aria-busy={busy}><div className="apps-workspace">
    <div className="work-heading"><div><h1>{t('ConfigTab')}</h1>
      <p>{view === 'features' ? say('Parts of Windows that ship turned off.', 'أجزاء من Windows تجي مطفية.') : view === 'panels' ? say('The old settings Windows hides, one click away.', 'الإعدادات القديمة اللي يخفيها Windows، بضغطة وحدة.') : say('Rarely needed. Each one shows what it changes before it runs.', 'نادرًا تحتاجها. كل وحدة تعرض التغيير قبل التنفيذ.')}</p></div>
      <div className="health-switch" role="tablist" aria-label={t('ConfigTab')}>{tabs.map(([key, title]) => <button key={key} type="button" role="tab" aria-selected={view === key} aria-pressed={view === key} data-view={key} onClick={() => { setView(key); top.current?.scrollTo({ top: 0 }); }}>
        {view === key && <motion.span layoutId="config-view" className="pill-glide" transition={{ type: 'spring', stiffness: 420, damping: 34 }} />}<span>{pick(title)}</span></button>)}</div></div>
    {(notice || busy) && <div className="sys-status" role="status">{busy ? <><LoaderCircle className="animate-spin" size={16} />{t('DesktopWorking')}</> : message}</div>}

    {view === 'features' && <>
      {windows?.restart && <div className="config-restart"><RotateCcw className="size-4" aria-hidden="true" />{say('Windows is waiting for a restart. Restart before you add anything.', 'Windows ينتظر إعادة تشغيل. أعد التشغيل قبل ما تضيف شي.')}</div>}
      {groups.map(group => <section key={group.ids[0]} className="config-group"><h2>{pick(group.title)}</h2>
        <div className="config-cards stagger">{group.ids.map(id => {
          const { Icon, text, care } = info[id], now = state(id), checked = selected.includes(id);
          return <button key={id} type="button" role="checkbox" aria-checked={checked || now === 'on'} data-id={id} data-state={now} disabled={busy || now === 'on' || now === 'missing'} className="config-card"
            onClick={() => select(checked ? selected.filter(item => item !== id) : [...selected, id])}>
            <span className="space-icon"><Icon className="size-5" aria-hidden="true" /></span>
            <span className="config-text"><strong><bdi dir={/[\u0600-\u06ff]/.test(label(id)) ? 'rtl' : 'ltr'}>{label(id)}</bdi></strong><span>{id === 'Net35' && now === 'missing' && (windows?.build ?? 0) >= 28000 ? say('This Windows gets it as a separate download from Microsoft.', 'في هذا الإصدار ينزل كبرنامج مستقل من موقع Microsoft.') : pick(text)}</span>{care && now !== 'on' && <em>{pick(care)}</em>}</span>
            <span className="config-state">{checked ? <motion.i initial={{ scale: 0 }} animate={{ scale: 1 }}><Check className="size-4" aria-hidden="true" /></motion.i> : words[now]}</span>
          </button>;
        })}</div></section>)}
      <div className="space-links"><button type="button" disabled={busy} onClick={() => open('Optional')}>{say('Full list in Windows', 'القائمة الكاملة في Windows')}<ArrowUpRight className="size-3.5" aria-hidden="true" /></button>
        {records.includes('FeatureRestore') && <button type="button" data-id="FeatureRestore" disabled={busy} onClick={() => prepare(['FeatureRestore'])}><Undo2 className="size-3.5" aria-hidden="true" />{say('Turn off what Barq turned on', 'طفّ اللي شغّله برق')}</button>}</div>
      <AnimatePresence>{selected.length > 0 && <motion.div className="space-dock" initial={{ y: 70, opacity: 0 }} animate={{ y: 0, opacity: 1 }} exit={{ y: 70, opacity: 0 }} transition={{ type: 'spring', stiffness: 320, damping: 30 }}>
        <p><strong>{say(`${selected.length} selected`, `${selected.length} محدد`)}</strong><span>{selected.map(label).join(' · ')}</span></p>
        <button type="button" className="primary shimmer" disabled={busy} onClick={() => prepare(selected)}>{say('Review and turn on', 'راجع وشغّل')}</button></motion.div>}</AnimatePresence>
    </>}

    {view === 'panels' && <>
      <label className="config-search"><Search className="size-4" aria-hidden="true" /><input type="search" value={query} onChange={event => setQuery(event.target.value)} placeholder={say('Search: sound, power, printer…', 'ابحث: صوت، طاقة، طابعة…')} aria-label={say('Search shortcuts', 'ابحث في الاختصارات')} /></label>
      <div className="config-tiles stagger">{found.map(([id, Icon, text]) => <button key={id} type="button" data-id={id} disabled={busy} className="config-tile" onClick={() => open(id)}>
        <span className="space-icon"><Icon className="size-5" aria-hidden="true" /></span><span className="config-text"><strong>{label(id)}</strong><span>{pick(text)}</span></span><ArrowUpRight className="size-4 config-go" aria-hidden="true" /></button>)}</div>
      {!found.length && <p className="space-empty">{say('No shortcut matches.', 'ما فيه اختصار مطابق.')}</p>}
    </>}

    {view === 'advanced' && <>
      <ul className="config-experts stagger">{experts.map(({ id, Icon, title, text, run, undo, link }) => {
        const saved = !!undo && records.includes(undo);
        return <li key={id} data-expert={id}><span className="space-icon"><Icon className="size-5" aria-hidden="true" /></span><div className="config-text"><strong>{pick(title)}</strong><span>{pick(text)}</span></div>
          <div className="expert-actions">{saved ? <button type="button" className="secondary" data-id={undo} disabled={busy} onClick={() => prepare([undo])}><Undo2 className="size-3.5" aria-hidden="true" />{say('Undo', 'تراجع')}</button>
            : run.map(([action, name]) => <button key={action} type="button" className="secondary" data-id={action} aria-label={`${pick(name)} · ${pick(title)}`} disabled={busy} onClick={() => prepare([action])}>{pick(name)}</button>)}
            {link && <button type="button" className="secondary" data-id={link} disabled={busy} onClick={() => open(link)}>{say('Open', 'افتح')}<ArrowUpRight className="size-3.5" aria-hidden="true" /></button>}</div></li>;
      })}</ul>
      {records.some(id => id !== 'Default') && <div className="space-links"><button type="button" title={t('SysGuideHelp')} disabled={busy} onClick={saveGuide}>{t('SysGuideExport')}</button></div>}
    </>}
    {dialog}
  </div></section>;
}

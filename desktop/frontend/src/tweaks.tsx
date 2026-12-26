import { useEffect, useMemo, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { Bluetooth, CalendarClock, Cog, Fingerprint, Network, Printer, Send, Ban, Bot, Crosshair, HardDrive, House, LifeBuoy, Megaphone, MonitorPlay, Moon, Palette, TriangleAlert, Zap, BrushCleaning, Check, CheckCircle2, ChevronDown, CircleAlert, EyeOff, Gamepad2, LoaderCircle, MonitorCheck, RefreshCw, Search, ShieldAlert, Undo2, X } from 'lucide-react';
import './tweaks.css';
import type { Translate } from './apps';
import { native } from './bridge';
import { matchesTweak, searchTerms } from './tweak-search';
import { gameSearch } from './tweak-impact';
import { TweakDetails } from './tweak-details';
import { goalProgress, goals, matches, oneClick, plan, planned, preferred, run, standing, type Mode, type States } from './tweak-plan';
import { guide, hidden, myths, type Part, type Section } from './tweak-guide';
import { Checkbox } from './components/checkbox';
import { Input } from './components/input';
import { ProgressRing } from './components/progress-ring';
import { Reveal } from './components/reveal';

export type Entry = { Id: string; Label: string; Category: string; Tier: string; Warning: string; Scope: string; Restart?: string;
  Page?: string; Destination?: string; Aliases?: string; Engine?: string; Admin?: boolean };
export type Change = { path: string; name: string; before: string; after: string };
export type Preview = { token: string | null; current: string; original?: string | null; options: { value: string; label: string }[];
  recovery: string | null; hasRecovery: boolean; canRestore: boolean; reason: string | null; context: string | null;
  changes?: Change[]; readings?: { label: string; value: string }[]; packages?: string[]; removable?: string[] };
type View = 'start' | Section | 'applied' | 'myths';
type Result = { status: string; ok: boolean; mode: Mode };
type Goal = keyof typeof goals;

const sections: { id: View; Icon: typeof Check; name: [string, string]; hint: [string, string] }[] = [
  { id: 'start', Icon: House, name: ['Start here', 'ابدأ من هنا'], hint: ['The few things that matter most on this PC.', 'أهم الأشياء الناقصة في جهازك.'] },
  { id: 'aim', Icon: Crosshair, name: ['Aim', 'التصويب'], hint: ['Mouse, keyboard and controller.', 'الماوس والكيبورد واليد.'] },
  { id: 'games', Icon: Gamepad2, name: ['Games', 'الألعاب'], hint: ['Lower delay and fewer interruptions. Real gains come from the PC check first.', 'تأخير أقل ومقاطعات أقل. الفرق الكبير يجي من فحص الجهاز أولًا.'] },
  { id: 'background', Icon: Moon, name: ['Background', 'الخلفية'], hint: ['Stop programs you did not ask for.', 'أوقف اللي يشتغل بدون ما تطلبه.'] },
  { id: 'ads', Icon: Megaphone, name: ['Ads and nagging', 'الإعلانات والإزعاج'], hint: ['Windows without promotions.', 'Windows بدون دعايات.'] },
  { id: 'ai', Icon: Bot, name: ['AI', 'الذكاء الاصطناعي'], hint: ['Copilot and Recall.', 'Copilot وRecall.'] },
  { id: 'privacy', Icon: EyeOff, name: ['Privacy', 'الخصوصية'], hint: ['What leaves this PC.', 'وش يطلع من جهازك.'] },
  { id: 'look', Icon: Palette, name: ['Look and comfort', 'الشكل والراحة'], hint: ['Mostly personal taste. No effect on frames.', 'أغلبها ذوق شخصي، وما تأثر على الفريمات.'] },
  { id: 'space', Icon: HardDrive, name: ['Space and apps', 'المساحة والتطبيقات'], hint: ['Bundled apps and storage.', 'التطبيقات المرفقة والتخزين.'] },
  { id: 'fix', Icon: LifeBuoy, name: ['Fix a problem', 'حل مشكلة'], hint: ['Find your symptom. Leave the rest alone.', 'دوّر المشكلة اللي عندك، واترك الباقي.'] },
  { id: 'services', Icon: Cog, name: ['Services', 'الخدمات'], hint: ['Turn off what you do not use, one thing at a time. It lightens the background and does not raise frames. It takes effect after a restart.', 'أوقف اللي ما تستخدمه، كل شي لحاله. يخفف الخلفية وما يرفع الفريمات. يثبت بعد إعادة التشغيل.'] },
  { id: 'tasks', Icon: CalendarClock, name: ['Scheduled tasks', 'المهام المجدولة'], hint: ['Jobs Windows starts by itself. The change works at once.', 'شغلات يبدأها Windows لحاله. التغيير يشتغل على طول.'] },
  { id: 'advanced', Icon: Zap, name: ['Advanced', 'متقدّم'], hint: ['Each one has a price. Read it before you apply.', 'كل واحد له ثمن. اقرأه قبل ما تطبّق.'] },
  { id: 'myths', Icon: Ban, name: ['Myths', 'خرافات'], hint: ['Popular tweaks Barq refuses to offer, and why.', 'تويكات مشهورة ما يحطها Barq لك، وليش.'] },
];
const parts: { id: Part; Icon: typeof Check; name: [string, string] }[] = [
  { id: 'print', Icon: Printer, name: ['Printer and scanner', 'الطابعة والسكانر'] },
  { id: 'xbox', Icon: Gamepad2, name: ['Xbox', 'اكس بوكس'] },
  { id: 'wireless', Icon: Bluetooth, name: ['Bluetooth and phone', 'البلوتوث والجوال'] },
  { id: 'speed', Icon: Search, name: ['Search and preloading', 'البحث والتحميل المسبق'] },
  { id: 'network', Icon: Network, name: ['Network and remote control', 'الشبكة والتحكم عن بعد'] },
  { id: 'sensors', Icon: Fingerprint, name: ['Location, sensors and sign-in', 'الموقع والحساسات والبصمة'] },
  { id: 'reports', Icon: Send, name: ['Reports and extras', 'التقارير والإضافات'] },
];
const levels = { strong: ['Strong effect', 'أثر قوي'], medium: ['Medium effect', 'أثر متوسط'], small: ['Small effect', 'أثر بسيط'], taste: ['Taste', 'ذوق'] } as const;
const order = { strong: 0, medium: 1, small: 2, taste: 3 };
const goalIcons = { NewPc: MonitorCheck, Privacy: EyeOff, Clean: BrushCleaning, Gaming: Gamepad2 };
const copy = {
  intro: ['Every title is the step we recommend. Barq saves the original value first, and Undo brings it back.', 'كل عنوان هو الخطوة اللي ننصح فيها. Barq يحفظ القيمة الأصلية، والتراجع يرجّعها.'],
  NewPc: ['New PC', 'جهاز جديد'], NewPcHint: ['The basics for a fresh setup', 'الأساسيات بعد الفورمات'],
  Privacy: ['Privacy', 'خصوصية'], PrivacyHint: ['Less tracking and data collection', 'تتبّع وجمع بيانات أقل'],
  Clean: ['Clean Windows', 'Windows نظيف'], CleanHint: ['No ads, widgets or Edge noise', 'بدون إعلانات وإزعاج Edge'],
  Gaming: ['Gaming', 'ألعاب'], GamingHint: ['Fewer interruptions while you play', 'مقاطعات أقل وقت اللعب'],
  goalDone: ['All set', 'كله مضبوط'], goalAdd: ['to apply', 'باقي'], goalReading: ['Reading…', 'جارٍ القراءة…'],
  applied: ['Applied by Barq', 'طبّقها Barq'], mine: ['Set on this PC', 'المضبوط عندك'], mineHint: ['Everything that already is the way we recommend, whoever set it.', 'كل شي مضبوط عندك، سواء سويته أنت أو Barq أو برنامج ثاني.'],
  yours: ['Set by you, Windows or another tool', 'مضبوطة منك أو من Windows أو أداة ثانية'], finish: ['Finish', 'كمّل'], of: ['of', 'من'],
  recommended: ['Recommended', 'ننصح فيها'], optional: ['Your choice', 'على راحتك'], guides: ['Step by step', 'بخطوات'], top: ['Most useful for you now', 'الأنفع لك الحين'],
  allGood: ['The important ones are already set. The other sections are optional.', 'المهم كله مضبوط عندك. باقي الأقسام اختيارية.'],
  sectionAdd: ['Select the recommended', 'حدّد اللي ننصح فيها'], now: ['Now:', 'الحالي:'], notSet: ['Not applied', 'غير مطبّق'], partial: ['Partly applied', 'مطبّق جزئيًا'],
  checkTitle: ['The biggest gains are not tweaks', 'أكبر فرق ما يجي من التعديلات'], checkText: ['Monitor refresh rate, memory profile (XMP) and drivers come first. Barq checks them for you.', 'تردد الشاشة وXMP للرام والتعريفات أولًا. Barq يفحصها لك.'], checkGo: ['Check my PC', 'افحص جهازي'],
  harmful: ['Harmful', 'يضر'], useless: ['No effect', 'بدون فايدة'], search: ['Search results', 'نتائج البحث'], refresh: ['Read again', 'اقرأ من جديد'], reading: ['Reading', 'جارٍ القراءة'],
  already: ['Already set', 'مضبوط'], blocked: ['Unavailable', 'غير متاح'], choose: ['Choose…', 'اختر…'],
  apply: ['Apply', 'طبّق'], undo: ['Undo', 'تراجع'], confirm: ['Confirm', 'أكّد'], confirmUndo: ['Confirm undo', 'أكّد التراجع'], cancel: ['Cancel', 'إلغاء'],
  set: ['Set', 'خلّه'], open: ['Open', 'افتح'], admin: ['Needs administrator approval', 'يحتاج موافقة المسؤول'],
  working: ['Working…', 'جارٍ التنفيذ…'], didApply: ['Applied and verified', 'تم التطبيق والتأكد منه'], didUndo: ['Original value is back', 'رجعت القيمة الأصلية'],
  selected: ['selected', 'محدّد'], needAdmin: ['need administrator approval (one prompt)', 'تحتاج موافقة المسؤول (نافذة وحدة)'],
  every: ['All', 'الكل'], off: ['off', 'موقفة'], pickPart: ['Select these', 'حدّد هذي'],
  clear: ['Clear', 'امسح'], back: ['Back', 'رجوع'], close: ['Done', 'تمام'], skipped: ['Skipped', 'متخطّى'],
  review: ['Check the list, then confirm', 'راجع القائمة ثم أكّد'], ok: ['Succeeded:', 'نجح:'], failed: ['Not changed:', 'ما تغيّر:'],
  explorer: ['Restart File Explorer', 'أعد تشغيل مستكشف الملفات'], explorerDone: ['File Explorer restarted', 'اشتغل مستكشف الملفات من جديد'],
  none: ['Barq has not applied any tweak on this PC.', 'Barq ما طبّق أي تعديل على هذا الجهاز.'], remove: ['Remove from selection', 'شيل من التحديد'],
  selectApplied: ['Select all to undo', 'حدّد الكل للتراجع'], details: ['Details', 'التفاصيل'], values: ['values', 'قيم'],
  seconds: ['seconds', 'ثانية'], never: ['Never', 'أبدًا'], balanced: ['Balanced', 'متوازنة'], high: ['High performance', 'أداء عالٍ'], ultimate: ['Ultimate Performance', 'أقصى أداء'],
} as const;
// Short answers for a row that has no button. The details keep the full sentence.
const blockedBy: Record<string, readonly [string, string]> = {
  TweakNotInstalled: ['Not installed', 'مو مثبّت'], TweakOneGpu: ['Not needed', 'ما تحتاجه'], TweakBatteryMissing: ['No battery', 'ما فيه بطارية'], TweakBatteryBuild: ['Needs a newer Windows', 'يحتاج Windows أحدث'],
  TweakComponentMissing: ['Not on this PC', 'مو موجود بجهازك'], TweakShellManaged: ['Set by a policy', 'تتحكم فيه سياسة'], TweakAntiCheat: ['Blocked by anti-cheat', 'يمنعه مانع الغش'], TweakAccessibilityInUse: ['In use', 'تستخدمه الحين'],
};
const plans: Record<string, 'balanced' | 'high' | 'ultimate'> = { 'Plan:Balanced': 'balanced', 'Plan:HighPerformance': 'high', 'Plan:UltimatePerformance': 'ultimate' };

export function Tweaks({ locale, t, active, onSelection, go }: { go: (tab: string) => void; locale: 'en' | 'ar'; t: Translate; active: boolean; onSelection: (ids: string[]) => void }) {
  const rtl = locale === 'ar';
  const arrow = rtl ? '←' : '→';
  const say = (key: keyof typeof copy) => copy[key][rtl ? 1 : 0];
  const [entries, setEntries] = useState<Entry[]>();
  const [states, setStates] = useState<States>({});
  const [failed, setFailed] = useState(false);
  const [reads, reread] = useState(0);
  const [query, setQuery] = useState('');
  const [part, setPart] = useState<Part | 'all'>('all');
  const [view, setView] = useState<View>('start');
  const [queue, setQueue] = useState<string[]>([]);
  const [choices, setChoices] = useState<Record<string, string>>({});
  const [expanded, setExpanded] = useState('');
  const [asking, setAsking] = useState<{ id: string; mode: Mode }>();
  const [running, setRunning] = useState<string[]>([]);
  const [results, setResults] = useState<Record<string, Result>>({});
  const [dock, setDock] = useState<{ mode: Mode; ids: string[]; finished: boolean }>();
  const [explorer, setExplorer] = useState<'' | 'busy' | 'done' | 'failed'>('');
  const searchBox = useRef<HTMLInputElement>(null);
  const busy = running.length > 0;
  useEffect(() => onSelection(queue), [queue, onSelection]);

  useEffect(() => {
    if (!active || entries) return;
    let stopped = false;
    native<Entry[]>('tweaksCatalog').then(rows => { if (!stopped) { setEntries(rows); setFailed(false); } })
      .catch(() => { if (!stopped) setFailed(true); });
    return () => { stopped = true; };
  }, [active, entries, reads]);
  useEffect(() => {
    if (!entries) return;
    let stopped = false;
    setStates({});
    // A row that cannot be read shows as unavailable. It never looks ready.
    const blank = Object.fromEntries(entries.filter(oneClick).map(row => [row.Id, null]));
    native<States>('tweakStates').then(found => { if (!stopped) setStates({ ...blank, ...found }); })
      .catch(() => { if (!stopped) { setStates(blank); setFailed(true); } });
    return () => { stopped = true; };
  }, [entries, reads]);
  useEffect(() => {
    if (!active) return;
    function focusSearch(event: KeyboardEvent) {
      if (event.ctrlKey && event.key.toLowerCase() === 'k' && !document.querySelector('[role=alertdialog],[role=dialog]')) {
        event.preventDefault();
        searchBox.current?.focus();
      }
    }
    window.addEventListener('keydown', focusSearch);
    return () => window.removeEventListener('keydown', focusSearch);
  }, [active]);

  function label(value: string) {
    if (value.startsWith('Value:')) return value.slice(6);
    if (value.startsWith('Seconds:')) {
      const seconds = Number(value.slice(8));
      return seconds ? `${seconds.toLocaleString(locale)} ${say('seconds')}` : say('never');
    }
    return plans[value] ? say(plans[value]) : t(value);
  }
  const pick = (pair: readonly [string, string]) => pair[rtl ? 1 : 0];
  const name = (id: string) => guide[id] ? pick(guide[id].title) : t(entries?.find(row => row.Id === id)?.Label ?? id);
  const chosen = (id: string) => choices[id] ?? preferred(id, states[id]) ?? (states[id]?.options.length === 1 ? states[id]?.options[0].value : undefined);
  const target = (id: string) => states[id]?.options.find(option => option.value === chosen(id))?.label;
  function transition(id: string, mode: Mode) {
    const state = states[id];
    const from = label(state?.current ?? 'TweakUnknownState');
    const to = label(mode === 'Restore' ? state?.original || 'TweakStateOriginal' : target(id) ?? 'TweakUnknownState');
    return <><bdi>{from}</bdi> {arrow} <strong><bdi>{to}</bdi></strong></>;
  }

  async function execute(mode: Mode, ids: string[]) {
    if (busy || !entries) return;
    const work = plan(mode, ids, entries, states, choices);
    const targets = planned(work);
    if (!targets.length) return;
    setAsking(undefined);
    setExplorer('');
    setRunning(targets);
    setResults(previous => Object.fromEntries(Object.entries(previous).filter(([id]) => !targets.includes(id))));
    await run(mode, work, native, (id, status, ok, state) => {
      setResults(previous => ({ ...previous, [id]: { status, ok, mode } }));
      if (state !== undefined) setStates(previous => ({ ...previous, [id]: state }));
      setRunning(previous => previous.filter(value => value !== id));
      if (ok) {
        setQueue(previous => previous.filter(value => value !== id));
        setChoices(previous => { const next = { ...previous }; delete next[id]; return next; });
      }
    });
    setRunning([]);
  }
  async function executeDock() {
    if (!dock) return;
    await execute(dock.mode, dock.ids);
    setDock(previous => previous && { ...previous, finished: true });
  }
  function ask(id: string, mode: Mode) {
    setResults(previous => { const next = { ...previous }; delete next[id]; return next; });
    setAsking({ id, mode });
  }
  function cancel(ids: string[]) {
    setAsking(undefined);
    void native('tweakCancelled', undefined, ids).catch(() => { /* The receipt is optional */ });
  }
  function toggle(id: string) {
    setDock(undefined);
    setQueue(previous => previous.includes(id) ? previous.filter(value => value !== id) : [...previous, id]);
  }
  function choose(id: string, value: string) {
    setChoices(previous => ({ ...previous, [id]: value }));
    if (value) ask(id, 'Apply'); else setAsking(undefined);
  }
  async function restartExplorer() {
    setExplorer('busy');
    try { await native('explorerRestart'); setExplorer('done'); } catch { setExplorer('failed'); }
  }

  const words = searchTerms(query);
  const applied = entries?.filter(row => states[row.Id]?.hasRecovery) ?? [];
  const shown = entries?.filter(row => !hidden.includes(row.Id)) ?? [];
  const mine = [...applied, ...shown.filter(row => oneClick(row) && standing(row, states[row.Id]) === 'already')];
  const byLevel = (a: Entry, b: Entry) => order[guide[a.Id]?.level ?? 'taste'] - order[guide[b.Id]?.level ?? 'taste'];
  const missing = (list: Entry[]) => list.filter(row => guide[row.Id]?.best && standing(row, states[row.Id]) === 'ready' && preferred(row.Id, states[row.Id]));
  const inSection = (id: View) => shown.filter(row => guide[row.Id]?.section === id);
  const progress = (list: Entry[]) => {
    const advised = list.filter(row => guide[row.Id]?.best && states[row.Id] && standing(row, states[row.Id]) !== 'blocked');
    return { total: advised.length, done: advised.filter(row => matches(row, states[row.Id], guide[row.Id].best!)).length };
  };
  const visible = (words.length ? shown.filter(row => matchesTweak(words, row.Id, [name(row.Id), pick(guide[row.Id]?.why ?? ['', '']), t(row.Label), row.Aliases, gameSearch[row.Id]]))
    : view === 'applied' ? [...mine] : view === 'start' ? missing(shown).filter(row => order[guide[row.Id].level] < 2) : inSection(view)).sort(byLevel);
  // The start page must keep a row in place after it is applied, so its result stays readable.
  const settled = view === 'start' && !words.length ? shown.filter(row => results[row.Id] && !visible.includes(row)) : [];
  const ready = useMemo(() => entries ? plan('Apply', queue, entries, states, choices) : undefined, [entries, queue, states, choices]);
  const undo = useMemo(() => entries ? plan('Restore', queue, entries, states, choices) : undefined, [entries, queue, states, choices]);
  const readyIds = ready ? planned(ready) : [];
  const undoIds = undo ? planned(undo) : [];
  const isReading = !!entries && !Object.keys(states).length;

  const explorerButton = <button type="button" className="secondary" disabled={!!explorer && explorer !== 'failed'} onClick={() => void restartExplorer()}>
    {explorer === 'busy' ? <LoaderCircle className="size-4 animate-spin" aria-hidden="true" /> : explorer === 'done' ? <Check className="size-4" aria-hidden="true" /> : <RefreshCw className="size-4" aria-hidden="true" />}
    {explorer === 'failed' ? t('TweakError') : say(explorer === 'done' ? 'explorerDone' : 'explorer')}
  </button>;

  function row(entry: Entry) {
    const id = entry.Id;
    const state = states[id];
    const direct = oneClick(entry);
    const place = standing(entry, state);
    const advice = guide[id];
    const result = results[id];
    const isRunning = running.includes(id);
    const isOpen = expanded === id;
    const confirming = asking?.id === id ? asking.mode : undefined;
    const pickable = direct && (place === 'ready' || (place === 'applied' && state?.canRestore));
    const many = direct && place === 'ready' && (state?.options.length ?? 0) > 1 && !preferred(id, state);
    const showState = place === 'already' ? say('already') : entry.Engine !== 'Registry' ? <>{say('now')} {label(state?.current ?? '')}</>
      : state?.current === 'TweakStateOn' ? say('didApply') : state?.current === 'TweakStatePartial' && state.changes ? <>{say('partial')} <span dir={rtl ? 'rtl' : 'ltr'}><bdi>{state.changes.filter(change => change.before === change.after).length}</bdi> {say('of')} <bdi>{state.changes.length}</bdi></span></> : say('notSet');
    return <div key={id} className="tweak-row" data-id={id} data-standing={direct ? place : 'guide'} data-queued={queue.includes(id) || undefined} data-open={isOpen || undefined}>
      <div className="tweak-line">
        {direct ? <Checkbox aria-label={name(id)} checked={queue.includes(id)} disabled={!pickable || busy} onCheckedChange={() => toggle(id)} /> : <span aria-hidden="true" />}
        <button type="button" className="tweak-name" aria-expanded={isOpen} aria-label={`${say('details')}: ${name(id)}`} onClick={() => setExpanded(isOpen ? '' : id)}>
          <strong>{name(id)}{advice?.care && <TriangleAlert className="tweak-care-icon" size={14} aria-hidden="true" />}</strong>
          <small>{advice ? pick(advice.why) : t(`TweakHover${id}`)}</small>
        </button>
        <div className="tweak-side">
          {advice && advice.level !== 'taste' && <span className="tweak-level" data-level={advice.level}>{pick(levels[advice.level])}</span>}
          {direct && (place === 'reading' ? <span className="tweak-state" data-kind="reading">{say('reading')}</span> :
            <AnimatePresence mode="popLayout" initial={false}>
              <motion.span key={place + state?.current} className="tweak-state" data-kind={place} initial={{ scale: .7, opacity: 0 }} animate={{ scale: 1, opacity: 1 }}
                exit={{ opacity: 0 }} transition={{ type: 'spring', stiffness: 420, damping: 24 }}>
                {place === 'applied' && <Check className="size-3" aria-hidden="true" />}
                <bdi>{state && place !== 'blocked' ? showState : pick(blockedBy[state?.reason ?? ''] ?? copy.blocked)}</bdi>
              </motion.span>
            </AnimatePresence>)}
          {many && <select aria-label={`${say('choose')} ${name(id)}`} value={choices[id] ?? ''} disabled={busy} onChange={event => choose(id, event.target.value)}>
            <option value="">{say('choose')}</option>
            {state!.options.map(option => <option key={option.value} value={option.value}>{label(option.label)}</option>)}
          </select>}
          {isRunning ? <span className="tweak-act" role="status"><LoaderCircle className="size-4 animate-spin" aria-label={say('working')} /></span>
            : direct && place === 'ready' && !many ? <button type="button" className="tweak-act primary" disabled={busy} onClick={() => ask(id, 'Apply')}>
              {entry.Admin && <ShieldAlert className="size-3.5" aria-label={say('admin')} />}
              {state?.current === 'TweakStatePartial' ? say('finish') : entry.Engine === 'Registry' || advice?.best ? say('apply') : `${say('set')}: ${label(state!.options[0].label)}`}
            </button>
            : direct && place === 'applied' && state?.canRestore ? <button type="button" className="tweak-act secondary" disabled={busy} onClick={() => ask(id, 'Restore')}>
              {entry.Admin ? <ShieldAlert className="size-3.5" aria-label={say('admin')} /> : <Undo2 className="size-3.5" aria-hidden="true" />}{say('undo')}
            </button>
            : !direct && <button type="button" className="tweak-act secondary" onClick={() => setExpanded(isOpen ? '' : id)}>{say('open')}</button>}
          <button type="button" className="tweak-more" aria-hidden="true" tabIndex={-1} onClick={() => setExpanded(isOpen ? '' : id)}><ChevronDown className="size-4" /></button>
        </div>
      </div>
      <Reveal show={!!confirming || (!!result && !dock)} className="tweak-strip" >
        {confirming ? <>
          <p>{transition(id, confirming)}{confirming === 'Apply' && advice?.care && <span className="tweak-note tweak-care"><TriangleAlert className="size-3.5" aria-hidden="true" />{pick(advice.care)}</span>}{entry.Admin && <span className="tweak-note"><ShieldAlert className="size-3.5" aria-hidden="true" />{say('admin')}</span>}
            {entry.Restart && entry.Restart !== 'TweakRestartNone' && <span className="tweak-note"><RefreshCw className="size-3.5" aria-hidden="true" />{t(entry.Restart)}</span>}</p>
          <div className="actions">
            <button type="button" className="primary" autoFocus onClick={() => void execute(confirming, [id])}>{say(confirming === 'Apply' ? 'confirm' : 'confirmUndo')}</button>
            <button type="button" className="quiet" onClick={() => cancel([id])}>{say('cancel')}</button>
          </div>
        </> : result && <>
          <p role="status" data-ok={result.ok}>
            {result.ok ? <motion.span className="tweak-tick" initial={{ scale: 0 }} animate={{ scale: 1 }} transition={{ type: 'spring', stiffness: 380, damping: 15 }}><CheckCircle2 className="size-5" aria-hidden="true" /></motion.span>
              : <CircleAlert className="size-5" aria-hidden="true" />}
            <span>{result.ok ? say(result.mode === 'Apply' ? 'didApply' : 'didUndo') : t(result.status)}
              {result.ok && entry.Restart && entry.Restart !== 'TweakRestartNone' && <> · {t(entry.Restart)}</>}</span>
          </p>
          <div className="actions">
            {result.ok && entry.Restart === 'TweakRestartExplorer' && explorerButton}
            <button type="button" className="tweak-close" aria-label={say('close')} onClick={() => setResults(previous => { const next = { ...previous }; delete next[id]; return next; })}><X className="size-4" /></button>
          </div>
        </>}
      </Reveal>
      <Reveal show={isOpen} className="tweak-details"><TweakDetails entry={entry} state={state} locale={locale} t={t} label={label} /></Reveal>
    </div>;
  }

  const dockWork = dock?.mode === 'Restore' ? undo : ready;
  const dockResults = dock?.ids.filter(id => results[id]) ?? [];
  const good = dockResults.filter(id => results[id].ok).length;
  const adminCount = (dock ? dockWork?.machine.length : (ready?.machine.length ?? 0) + (undo?.machine.length ?? 0)) ?? 0;
  const wantsExplorer = dockResults.some(id => results[id].ok && entries?.find(row => row.Id === id)?.Restart === 'TweakRestartExplorer');

  return <div className="tweak-frame">
    <div className="tweak-scroll"><div className="apps-workspace tweaks-workspace">
      <div className="work-heading">
        <div><h1>{t('TweaksTab')}</h1><p>{say('intro')}</p></div>
        <button type="button" className="secondary" disabled={busy || isReading} onClick={() => { setFailed(false); reread(value => value + 1); }}>
          <RefreshCw className={isReading ? 'size-4 animate-spin' : 'size-4'} aria-hidden="true" />{say(isReading ? 'reading' : 'refresh')}
        </button>
      </div>
      {failed && <p role="alert">{t('TweakError')}</p>}
      {entries && <>
        <div className="tweaks-controls">
          <div className="tweaks-search-wrap">
            <Search className="tweaks-search-icon" aria-hidden="true" />
            <Input ref={searchBox} aria-keyshortcuts="Control+k" type="search" className="tweaks-search-input" aria-label={t('TweakPersonalSearch')} placeholder={t('TweakPersonalSearch')}
              value={query} onChange={event => setQuery(event.target.value)} />
          </div>
          <div className="tweaks-filter-pills tweak-sections" role="group" aria-label={t('TweaksTab')}>
            {[...sections, ...(mine.length ? [{ id: 'applied' as View, Icon: CheckCircle2, name: copy.mine }] : [])].map(({ id, Icon, name: title }) => {
              const left = id === 'applied' ? mine.length : id === 'start' || id === 'myths' ? 0 : missing(inSection(id)).length;
              return <button key={id} type="button" className="filter-pill" data-view={id} data-active={view === id && !words.length} aria-pressed={view === id && !words.length}
                onClick={() => { setView(id); setPart('all'); setQuery(''); setExpanded(''); }}>
                {view === id && !words.length && <motion.span layoutId="tweak-view" className="pill-glide" transition={{ type: 'spring', stiffness: 420, damping: 34 }} />}
                <Icon size={15} aria-hidden="true" /><span>{pick(title)}</span>{left > 0 && <bdi className="filter-pill-count">{left}</bdi>}
              </button>;
            })}
          </div>
        </div>
        <div className="tweak-stage stagger" key={words.length ? 'search' : view}>
          {words.length ? <h2 className="tweak-title">{say('search')}</h2> : view === 'start' ? <>
            <button type="button" className="tweak-check" onClick={() => go('HealthTab')}><MonitorCheck size={26} aria-hidden="true" />
              <span><strong>{say('checkTitle')}</strong><small>{say('checkText')}</small></span><em>{say('checkGo')}</em></button>
            <div className="tweak-goals">
              {(Object.keys(goals) as Goal[]).map(key => {
                const Icon = goalIcons[key];
                const { done, missing: left, total } = goalProgress(goals[key], entries, states);
                return <button key={key} type="button" className="tweak-goal" data-goal={key} data-done={!isReading && !left.length || undefined} disabled={isReading || !left.length || busy} onClick={() => {
                  setDock(undefined);
                  setQueue(previous => [...new Set([...previous, ...left])]);
                  setChoices(previous => ({ ...previous, ...Object.fromEntries(left.map(id => [id, goals[key][id]])) }));
                }}>
                  <ProgressRing value={total ? done / total : 0} size={46}>{!isReading && !left.length ? <Check className="size-5" /> : <Icon className="size-5" />}</ProgressRing>
                  <span><strong>{say(key)}</strong><small>{say(`${key}Hint`)}</small>
                    <em>{isReading ? say('goalReading') : left.length ? <><bdi>{left.length}</bdi> {say('goalAdd')}</> : say('goalDone')}</em></span>
                </button>;
              })}
            </div>
          </> : <header className="tweak-title"><div><h2>{view === 'applied' ? say('mine') : pick(sections.find(item => item.id === view)!.name)}</h2>
            <p>{view === 'applied' ? say('mineHint') : pick(sections.find(item => item.id === view)!.hint)}</p></div>
            {view === 'applied' ? applied.length > 0 && <button type="button" className="secondary" disabled={busy} onClick={() => { setDock(undefined); setQueue(applied.filter(row => states[row.Id]?.canRestore).map(row => row.Id)); }}><Undo2 className="size-4" aria-hidden="true" />{say('selectApplied')}</button>
              : progress(visible).total > 0 && !isReading && <div className="tweak-score"><ProgressRing value={progress(visible).done / progress(visible).total} size={44}><bdi dir="ltr">{progress(visible).done}/{progress(visible).total}</bdi></ProgressRing>
                {missing(visible).length > 0 && <button type="button" className="secondary" data-section-add disabled={busy} onClick={() => { setDock(undefined); setQueue(previous => [...new Set([...previous, ...missing(visible).map(row => row.Id)])]); }}>{say('sectionAdd')} (<bdi>{missing(visible).length}</bdi>)</button>}</div>}
          </header>}
          {view === 'services' && !words.length && <div className="tweak-parts" role="group" aria-label={say('every')}>
            {[{ id: 'all' as const, Icon: Cog, name: copy.every }, ...parts].map(({ id, Icon, name: title }) => <button key={id} type="button" data-part={id} aria-pressed={part === id} onClick={() => setPart(id)}>
              {part === id && <motion.span layoutId="tweak-part" className="pill-glide" transition={{ type: 'spring', stiffness: 420, damping: 34 }} />}<Icon size={16} aria-hidden="true" /><span>{pick(title)}</span></button>)}</div>}
          {view === 'myths' && !words.length ? <div className="tweak-myths">{myths.map(myth => <article key={myth.name} data-harm={myth.harm || undefined}>
            <header><Ban size={17} aria-hidden="true" /><strong>{pick(myth.claim)}</strong><em>{say(myth.harm ? 'harmful' : 'useless')}</em></header>
            <p>{pick(myth.truth)}</p><footer><code dir="ltr">{myth.name}</code><small dir="ltr">{myth.source}</small></footer></article>)}</div>
          : view === 'services' && !words.length ? <div className="tweaks-groups stagger" key={part}>{parts.filter(item => part === 'all' || part === item.id).map(({ id, Icon, name: title }) => {
            const rows = visible.filter(row => guide[row.Id]?.part === id);
            const off = rows.filter(row => ['applied', 'already'].includes(standing(row, states[row.Id]))).length;
            const open = rows.filter(row => standing(row, states[row.Id]) === 'ready' && !queue.includes(row.Id)).map(row => row.Id);
            return <section key={id} className="tweak-group" data-group={id}>
              <header className="tweak-group-header tweak-part-header"><Icon size={19} aria-hidden="true" /><h2>{pick(title)}</h2>
                {!isReading && <small><bdi dir="ltr">{off}/{rows.length}</bdi> {say('off')}</small>}
                {open.length > 0 && <button type="button" className="quiet" disabled={busy} onClick={() => { setDock(undefined); setQueue(previous => [...new Set([...previous, ...open])]); }}>{say('pickPart')} (<bdi>{open.length}</bdi>)</button>}</header>
              {rows.map(row)}
            </section>;
          })}</div>
          : <div className="tweaks-groups">
            {!visible.length && !settled.length && <div className="tweak-group"><p className="p-4" role="status">{isReading ? say('reading') : view === 'applied' && !words.length ? say('none') : view === 'start' && !words.length ? say('allGood') : t('TweakPersonalSearchEmpty')}</p></div>}
            {(view === 'applied' && !words.length ? [['applied', applied] as const, ['yours', mine.slice(applied.length)] as const] : view === 'start' || view === 'fix' || words.length ? [['top', [...settled, ...visible]] as const]
              : [['recommended', visible.filter(row => guide[row.Id]?.best)] as const, ['optional', visible.filter(row => !guide[row.Id]?.best && oneClick(row))] as const, ['guides', visible.filter(row => !guide[row.Id]?.best && !oneClick(row))] as const])
              .map(([key, rows]) => rows.length > 0 && <section key={key} className="tweak-group" data-group={key}>
                {(key !== 'top' || view === 'start') && !words.length && <header className="tweak-group-header"><h2>{say(key)}</h2><bdi className="tweak-group-count">{rows.length}</bdi></header>}
                {rows.map(row)}
              </section>)}
          </div>}
        </div>
      </>}
    </div></div>

    <AnimatePresence>
      {entries && (queue.length > 0 || dock) && <motion.aside className="tweak-dock" aria-label={say('selected')} data-phase={dock ? dock.finished ? 'done' : busy ? 'running' : 'confirm' : 'select'}
        initial={{ y: 60, opacity: 0 }} animate={{ y: 0, opacity: 1 }} exit={{ y: 60, opacity: 0 }} transition={{ type: 'spring', stiffness: 360, damping: 32 }}>
        {dock ? <>
          <p className="dock-title" role="status">{dock.finished ? <>{say('ok')} <bdi>{good}</bdi>{dockResults.length > good && <> · {say('failed')} <bdi>{dockResults.length - good}</bdi></>}</>
            : busy ? <>{say('working')} <bdi>{dockResults.length}/{dock.ids.length}</bdi></> : say('review')}</p>
          {(busy || dock.finished) && <span className="dock-bar" aria-hidden="true"><motion.span animate={{ scaleX: dockResults.length / dock.ids.length }} /></span>}
          <ul className="dock-list">
            {dock.ids.map(id => <li key={id} data-id={id}>
              {running.includes(id) ? <LoaderCircle className="size-4 animate-spin" aria-hidden="true" /> : results[id] ? results[id].ok
                ? <motion.span initial={{ scale: 0 }} animate={{ scale: 1 }} data-ok="true"><CheckCircle2 className="size-4" aria-hidden="true" /></motion.span>
                : <CircleAlert className="size-4 text-red-300" aria-hidden="true" /> : <span className="dock-dot" aria-hidden="true" />}
              <strong>{name(id)}</strong>
              <span>{results[id] ? results[id].ok ? say(results[id].mode === 'Apply' ? 'didApply' : 'didUndo') : t(results[id].status) : <>{transition(id, dock.mode)}{dock.mode === 'Apply' && guide[id]?.care && <small className="dock-care"><TriangleAlert size={13} aria-hidden="true" />{pick(guide[id].care!)}</small>}</>}</span>
            </li>)}
          </ul>
          <div className="actions">
            {!dock.finished && !busy && adminCount > 0 && <span className="tweak-note"><ShieldAlert className="size-3.5" aria-hidden="true" /><bdi>{adminCount}</bdi> {say('needAdmin')}</span>}
            {dock.finished ? <>{wantsExplorer && explorerButton}<button type="button" className="primary" onClick={() => {
              setResults(previous => Object.fromEntries(Object.entries(previous).filter(([id]) => !dock.ids.includes(id)))); setDock(undefined);
            }}>{say('close')}</button></> : <>
              <button type="button" className="primary" autoFocus disabled={busy} onClick={() => void executeDock()}>{say(dock.mode === 'Apply' ? 'confirm' : 'confirmUndo')} (<bdi>{dock.ids.length}</bdi>)</button>
              <button type="button" className="quiet" disabled={busy} onClick={() => { cancel(dock.ids); setDock(undefined); }}>{say('back')}</button>
            </>}
          </div>
        </> : <>
          <p className="dock-title"><bdi>{queue.length}</bdi> {say('selected')}{adminCount > 0 && <span className="tweak-note"><ShieldAlert className="size-3.5" aria-hidden="true" /><bdi>{adminCount}</bdi> {say('needAdmin')}</span>}</p>
          <div className="dock-chips">{queue.map(id => {
            const reason = readyIds.includes(id) || undoIds.includes(id) ? undefined : ready?.skipped[id];
            return <span key={id} className="tweak-chip" title={reason && t(reason)} data-skip={reason ? true : undefined}>{name(id)}
              <button type="button" aria-label={`${say('remove')}: ${name(id)}`} disabled={busy} onClick={() => toggle(id)}><X className="size-3" aria-hidden="true" /></button></span>;
          })}</div>
          <div className="actions">
            {readyIds.length > 0 && <button type="button" className="primary" disabled={busy} onClick={() => { setAsking(undefined); setResults({}); setDock({ mode: 'Apply', ids: readyIds, finished: false }); }}>{say('apply')} (<bdi>{readyIds.length}</bdi>)</button>}
            {undoIds.length > 0 && <button type="button" className="secondary" disabled={busy} onClick={() => { setAsking(undefined); setResults({}); setDock({ mode: 'Restore', ids: undoIds, finished: false }); }}><Undo2 className="size-4" aria-hidden="true" />{say('undo')} (<bdi>{undoIds.length}</bdi>)</button>}
            <button type="button" className="quiet" disabled={busy} onClick={() => { setQueue([]); setChoices({}); }}>{say('clear')}</button>
          </div>
        </>}
      </motion.aside>}
    </AnimatePresence>
  </div>;
}

import { useEffect, useMemo, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { BrushCleaning, Check, CheckCircle2, ChevronDown, CircleAlert, EyeOff, Gamepad2, LoaderCircle, MonitorCheck, RefreshCw, Search, ShieldAlert, Undo2, X } from 'lucide-react';
import './tweaks.css';
import type { Translate } from './apps';
import { native } from './bridge';
import { matchesTweak, searchTerms } from './tweak-search';
import { gameSearch } from './tweak-impact';
import { TweakDetails } from './tweak-details';
import { goalProgress, goals, oneClick, plan, planned, run, standing, type Mode, type States } from './tweak-plan';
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
type View = 'direct' | 'guided' | 'applied' | 'all';
type Result = { status: string; ok: boolean; mode: Mode };
type Goal = keyof typeof goals;

const categories = ['Essential', 'Personalization', 'Privacy', 'Maintenance', 'Network', 'Competitive', 'Advanced', 'Removal', 'Experimental', 'Troubleshooting'];
const goalIcons = { NewPc: MonitorCheck, Privacy: EyeOff, Clean: BrushCleaning, Gaming: Gamepad2 };
const copy = {
  intro: ['Apply or undo any tweak from its own row. Barq saves the original value first.', 'طبّق أو تراجع من نفس السطر. Barq يحفظ القيمة الأصلية قبل أي تغيير.'],
  NewPc: ['New PC', 'جهاز جديد'], NewPcHint: ['The basics for a fresh setup', 'الأساسيات بعد الفورمات'],
  Privacy: ['Privacy', 'خصوصية'], PrivacyHint: ['Less tracking and data collection', 'تتبّع وجمع بيانات أقل'],
  Clean: ['Clean Windows', 'Windows نظيف'], CleanHint: ['No ads, widgets or Edge noise', 'بدون إعلانات وإزعاج Edge'],
  Gaming: ['Gaming', 'ألعاب'], GamingHint: ['Fewer interruptions while you play', 'مقاطعات أقل وقت اللعب'],
  goalDone: ['All set', 'كله مضبوط'], goalAdd: ['to apply', 'باقي'], goalReading: ['Reading…', 'جارٍ القراءة…'],
  direct: ['One click', 'بضغطة'], guided: ['Guides', 'إرشادات'], applied: ['Applied by Barq', 'طبّقها Barq'], all: ['Everything', 'الكل'],
  allCategories: ['All', 'الكل'], refresh: ['Read again', 'اقرأ من جديد'], reading: ['Reading', 'جارٍ القراءة'],
  already: ['Already set', 'مضبوط أصلًا'], blocked: ['Unavailable', 'غير متاح'], choose: ['Choose…', 'اختر…'],
  apply: ['Apply', 'طبّق'], undo: ['Undo', 'تراجع'], confirm: ['Confirm', 'أكّد'], confirmUndo: ['Confirm undo', 'أكّد التراجع'], cancel: ['Cancel', 'إلغاء'],
  set: ['Set', 'خلّه'], open: ['Open', 'افتح'], admin: ['Needs administrator approval', 'يحتاج موافقة المسؤول'],
  working: ['Working…', 'جارٍ التنفيذ…'], didApply: ['Applied and verified', 'تم التطبيق والتأكد منه'], didUndo: ['Original value is back', 'رجعت القيمة الأصلية'],
  selected: ['selected', 'محدّد'], needAdmin: ['need administrator approval (one prompt)', 'تحتاج موافقة المسؤول (نافذة وحدة)'],
  clear: ['Clear', 'امسح'], back: ['Back', 'رجوع'], close: ['Done', 'تمام'], skipped: ['Skipped', 'متخطّى'],
  review: ['Check the list, then confirm', 'راجع القائمة ثم أكّد'], ok: ['Succeeded:', 'نجح:'], failed: ['Not changed:', 'ما تغيّر:'],
  explorer: ['Restart File Explorer', 'أعد تشغيل مستكشف الملفات'], explorerDone: ['File Explorer restarted', 'اشتغل مستكشف الملفات من جديد'],
  none: ['Barq has not applied any tweak on this PC.', 'Barq ما طبّق أي تعديل على هذا الجهاز.'], remove: ['Remove from selection', 'شيل من التحديد'],
  selectApplied: ['Select all to undo', 'حدّد الكل للتراجع'], details: ['Details', 'التفاصيل'], values: ['values', 'قيم'],
  seconds: ['seconds', 'ثانية'], never: ['Never', 'أبدًا'], balanced: ['Balanced', 'متوازنة'], high: ['High performance', 'أداء عالٍ'], ultimate: ['Ultimate Performance', 'أقصى أداء'],
} as const;
const plans: Record<string, 'balanced' | 'high' | 'ultimate'> = { 'Plan:Balanced': 'balanced', 'Plan:HighPerformance': 'high', 'Plan:UltimatePerformance': 'ultimate' };

export function Tweaks({ locale, t, active, onSelection }: { locale: 'en' | 'ar'; t: Translate; active: boolean; onSelection: (ids: string[]) => void }) {
  const rtl = locale === 'ar';
  const arrow = rtl ? '←' : '→';
  const say = (key: keyof typeof copy) => copy[key][rtl ? 1 : 0];
  const [entries, setEntries] = useState<Entry[]>();
  const [states, setStates] = useState<States>({});
  const [failed, setFailed] = useState(false);
  const [reads, reread] = useState(0);
  const [query, setQuery] = useState('');
  const [category, setCategory] = useState('All');
  const [view, setView] = useState<View>('direct');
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
  const name = (id: string) => t(entries?.find(row => row.Id === id)?.Label ?? id);
  const chosen = (id: string) => choices[id] ?? (states[id]?.options.length === 1 ? states[id]?.options[0].value : undefined);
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
  const inView = (row: Entry, filter: View) => filter === 'all' || (filter === 'applied' ? !!states[row.Id]?.hasRecovery
    : (oneClick(row) || row.Tier === 'Dns' || row.Category === 'Removal') === (filter === 'direct'));
  // Search covers every type so a guide is never reported as missing.
  const found = entries?.filter(row => words.length
    ? matchesTweak(words, row.Id, [t(row.Label), t(`TweakCategory${row.Category}`), row.Aliases, gameSearch[row.Id]])
    : inView(row, view)) ?? [];
  const visible = category === 'All' ? found : found.filter(row => row.Category === category);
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
    const place = standing(state);
    const result = results[id];
    const isRunning = running.includes(id);
    const isOpen = expanded === id;
    const confirming = asking?.id === id ? asking.mode : undefined;
    const pickable = direct && (place === 'ready' || (place === 'applied' && state?.canRestore));
    const many = direct && place === 'ready' && (state?.options.length ?? 0) > 1;
    const showState = entry.Engine === 'Registry' ? place === 'already' ? say('already') : label(state?.current ?? '') : label(state?.current ?? '');
    return <div key={id} className="tweak-row" data-id={id} data-standing={direct ? place : 'guide'} data-queued={queue.includes(id) || undefined} data-open={isOpen || undefined}>
      <div className="tweak-line">
        {direct ? <Checkbox aria-label={t(entry.Label)} checked={queue.includes(id)} disabled={!pickable || busy} onCheckedChange={() => toggle(id)} /> : <span aria-hidden="true" />}
        <button type="button" className="tweak-name" aria-expanded={isOpen} aria-label={`${say('details')}: ${t(entry.Label)}`} onClick={() => setExpanded(isOpen ? '' : id)}>
          <strong>{t(entry.Label)}</strong>
          <small>{t(`TweakHover${id}`)}</small>
        </button>
        <div className="tweak-side">
          {entry.Category === 'Experimental' && <span className="tweak-badge" data-kind="risk">{t('TweakCategoryExperimental')}</span>}
          {direct && (place === 'reading' ? <span className="tweak-state" data-kind="reading">{say('reading')}</span> :
            <AnimatePresence mode="popLayout" initial={false}>
              <motion.span key={place + state?.current} className="tweak-state" data-kind={place} initial={{ scale: .7, opacity: 0 }} animate={{ scale: 1, opacity: 1 }}
                exit={{ opacity: 0 }} transition={{ type: 'spring', stiffness: 420, damping: 24 }}>
                {place === 'applied' && <Check className="size-3" aria-hidden="true" />}
                <bdi>{state ? showState : say('blocked')}</bdi>
              </motion.span>
            </AnimatePresence>)}
          {many && <select aria-label={`${say('choose')} ${t(entry.Label)}`} value={choices[id] ?? ''} disabled={busy} onChange={event => choose(id, event.target.value)}>
            <option value="">{say('choose')}</option>
            {state!.options.map(option => <option key={option.value} value={option.value}>{label(option.label)}</option>)}
          </select>}
          {isRunning ? <span className="tweak-act" role="status"><LoaderCircle className="size-4 animate-spin" aria-label={say('working')} /></span>
            : direct && place === 'ready' && !many ? <button type="button" className="tweak-act primary" disabled={busy} onClick={() => ask(id, 'Apply')}>
              {entry.Admin && <ShieldAlert className="size-3.5" aria-label={say('admin')} />}
              {entry.Engine === 'Registry' ? say('apply') : `${say('set')}: ${label(state!.options[0].label)}`}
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
          <p>{transition(id, confirming)}{entry.Admin && <span className="tweak-note"><ShieldAlert className="size-3.5" aria-hidden="true" />{say('admin')}</span>}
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
        <div className="tweak-goals">
          {(Object.keys(goals) as Goal[]).map(key => {
            const Icon = goalIcons[key];
            const { done, missing, total } = goalProgress(goals[key], entries, states);
            return <button key={key} type="button" className="tweak-goal" data-goal={key} data-done={!isReading && !missing.length || undefined} disabled={isReading || !missing.length || busy} onClick={() => {
              setDock(undefined);
              setQueue(previous => [...new Set([...previous, ...missing])]);
              setChoices(previous => ({ ...previous, ...Object.fromEntries(missing.map(id => [id, goals[key][id]])) }));
            }}>
              <ProgressRing value={total ? done / total : 0} size={46}>{!isReading && !missing.length ? <Check className="size-5" /> : <Icon className="size-5" />}</ProgressRing>
              <span><strong>{say(key)}</strong><small>{say(`${key}Hint`)}</small>
                <em>{isReading ? say('goalReading') : missing.length ? <><bdi>{missing.length}</bdi> {say('goalAdd')}</> : say('goalDone')}</em></span>
            </button>;
          })}
        </div>
        <div className="tweaks-controls">
          <div className="tweaks-search-wrap">
            <Search className="tweaks-search-icon" aria-hidden="true" />
            <Input ref={searchBox} aria-keyshortcuts="Control+k" type="search" className="tweaks-search-input" aria-label={t('TweakPersonalSearch')} placeholder={t('TweakPersonalSearch')}
              value={query} onChange={event => setQuery(event.target.value)} />
          </div>
          <div className="tweaks-filter-pills tiers" role="group">
            {(['direct', 'applied', 'guided', 'all'] as const).map(key => <button key={key} type="button" className="filter-pill" data-view={key} data-active={view === key} aria-pressed={view === key} onClick={() => { setView(key); setCategory('All'); }}>
              {view === key && <motion.span layoutId="tweak-view" className="pill-glide" transition={{ type: 'spring', stiffness: 420, damping: 34 }} />}
              <span>{say(key)}</span>{key === 'applied' && applied.length > 0 && <bdi className="filter-pill-count">{applied.length}</bdi>}
            </button>)}
          </div>
          <div className="tweaks-filter-pills tweaks-filter-row" role="group" aria-label={t('TweaksTab')}>
            {['All', ...categories].map(key => {
              const count = key === 'All' ? found.length : found.filter(row => row.Category === key).length;
              if (!count && category !== key) return null;
              return <button key={key} type="button" className="filter-pill" data-active={category === key} aria-pressed={category === key} onClick={() => setCategory(key)}>
                <span>{key === 'All' ? say('allCategories') : t(`TweakCategory${key}`)}</span><bdi className="filter-pill-count">{count}</bdi>
              </button>;
            })}
          </div>
        </div>
        {view === 'applied' && !words.length && applied.length > 0 && <button type="button" className="secondary" disabled={busy} onClick={() => { setDock(undefined); setQueue(applied.filter(row => states[row.Id]?.canRestore).map(row => row.Id)); }}><Undo2 className="size-4" aria-hidden="true" />{say('selectApplied')}</button>}
        <div className="tweaks-groups">
          {!visible.length && <div className="tweak-group"><p className="p-4" role="status">{view === 'applied' && !words.length ? isReading ? say('reading') : say('none') : t('TweakPersonalSearchEmpty')}</p></div>}
          {categories.map(key => {
            const rows = visible.filter(entry => entry.Category === key);
            return rows.length > 0 && <section key={key} className="tweak-group" aria-label={t(`TweakCategory${key}`)}>
              <header className="tweak-group-header"><h2>{t(`TweakCategory${key}`)}</h2><bdi className="tweak-group-count">{rows.length}</bdi></header>
              {rows.map(row)}
            </section>;
          })}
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
              <span>{results[id] ? results[id].ok ? say(results[id].mode === 'Apply' ? 'didApply' : 'didUndo') : t(results[id].status) : transition(id, dock.mode)}</span>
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

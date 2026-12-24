import { useEffect, useRef, useState } from 'react';
import { ChevronLeft, ChevronRight, Search, SlidersHorizontal, X, Zap } from 'lucide-react';
import { Impact, gameSearch } from './tweak-impact';
import './tweaks.css';
import { AdapterDns } from './adapter-dns';
import { Tooltip } from 'radix-ui';
import type { Translate } from './apps';
import { native } from './bridge';
import { BatchSheet, type Batch } from './tweak-batch-sheet';
import { matchesTweak, searchTerms } from './tweak-search';
import { advancedReview, presets, supportsBatch } from './tweak-batch';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';
import { Checkbox } from './components/checkbox';
import { Input } from './components/input';
import { Sheet, SheetClose, SheetContent, SheetDescription, SheetHeader, SheetTitle } from './components/sheet';

export type Entry = { Id: string; Label: string; Category: string; Tier: string; Warning: string; Scope: string; Restart: string; Page?: string; Destination?: string; Aliases?: string };
type Choice = { value: string; label: string };
type Reading = { label: string; value: string };
export type Preview = { token: string | null; current: string; original?: string | null; options: Choice[]; recovery: string | null; hasRecovery: boolean; canRestore: boolean; reason: string | null; context: string | null; readings?: Reading[]; packages?: string[] };
type Decision = { action: 'tweakApply' | 'tweakRestore' | 'appReviewConfirm'; choice?: Choice; token: string };
type TierFilter = 'all' | 'direct' | 'guided';

const categories = ['Essential', 'Personalization', 'Privacy', 'Maintenance', 'Network', 'Competitive', 'Advanced', 'Removal', 'Experimental', 'Troubleshooting'];
const isReview = (entry: Entry) => ['PreferenceReview','EssentialReview','AdvancedReview','PackageReview','PrivacyReview','CloudReview'].includes(entry.Page ?? '');
const copy = {
  intro: ['Select a preset or build a list. Review values before applying.', 'اختر مجموعة جاهزة أو حدّد بنفسك، وراجع القيم قبل التطبيق.'],
  review: ['Review', 'مراجعة'], current: ['Current value', 'القيمة الحالية'], proposed: ['Proposed value', 'القيمة المقترحة'],
  scope: ['Scope', 'النطاق'], restart: ['Restart or reload', 'إعادة التشغيل أو التحميل'], recovery: ['Recovery', 'الاسترجاع'],
  queue: ['Selected tweaks', 'التعديلات المحددة'], empty: ['Select tweaks to build a review list.', 'حدّد التعديلات اللي تبي تراجعها.'],
  clear: ['Clear selection', 'امسح الاختيارات'],
  next: ['Review next selected tweak', 'راجع التعديل المحدّد التالي'],
  recoverySaved: ['The recovery copy remains available after you move Barq.', 'تبقى نسخة الاسترجاع متاحة حتى بعد نقل مجلد Barq.'],
  recoveryOnApply: ['Barq creates the independent recovery copy before writing the setting.', 'Barq ينشئ نسخة الاسترجاع المستقلة قبل تغيير القيمة.'],
  unavailable: ['This change is unavailable with the current device or permissions.', 'التعديل غير متاح مع حالة الجهاز أو الصلاحيات الحالية.'],
  original: ['The original value stored by Barq', 'القيمة الأصلية التي حفظها Barq'],
  classic: ['Open this tweak in classic Barq', 'افتح هذا التعديل في واجهة Barq السابقة'],
  guided: ['Use classic Barq for this setting’s instructions and controls.', 'إرشادات هذا التعديل وتحكّماته متاحة في واجهة Barq السابقة.'],
  apply: ['Apply this choice', 'طبّق هذا الاختيار'], refreshing: ['Reading the current setting…', 'جارٍ قراءة الإعداد الحالي…'],
  refresh: ['Read again', 'اقرأ القيمة مجددًا'], close: ['Close', 'إغلاق'],
  gameModeEffect: ['Turns on Windows Game Mode for this account.', 'يفعّل وضع اللعب في Windows لهذا الحساب.'],
  powerPlanEffect: ['Switch between available plans. Ultimate Performance is offered only when installed and accessible. It can increase battery use. Restore returns to the previous plan.', 'بدّل بين الخطط المتاحة. تظهر Ultimate Performance إذا كانت مثبّتة ومسموح تفعيلها. قد تزيد استهلاك البطارية. الاسترجاع يعيد الخطة السابقة.'],
  alreadyOn: ['Game Mode is already on.', 'وضع اللعب مفعّل بالفعل.'],
  balanced: ['Balanced', 'متوازنة'], high: ['High performance', 'أداء عالٍ'], ultimate: ['Ultimate Performance', 'أقصى أداء'],
  seconds: ['seconds', 'ثانية'], never: ['Never', 'أبدًا'],
  allCategories: ['All', 'الكل'],
  allTiers: ['All types', 'كل الأنواع'],
  directOnly: ['Direct', 'مباشر'],
  guidedOnly: ['Guided', 'إرشادي'],
  badgeDirect: ['Direct', 'مباشر'],
  badgeGuided: ['Guided', 'إرشادي'],
  badgeExperimental: ['Experimental', 'تجريبي'],
  selectedCount: ['selected', 'محدّد'],
  reviewedCount: ['reviewed', 'تمت مراجعته'],
  removeFromQueue: ['Remove from selection', 'إزالة من التحديد'],
} as const;

export function Tweaks({ locale, t, active, onSelection }: { locale: 'en' | 'ar'; t: Translate; active: boolean; onSelection: (ids: string[]) => void }) {
  const [entries, setEntries] = useState<Entry[]>();
  const [query, setQuery] = useState('');
  const [packageQuery, setPackageQuery] = useState('');
  const [selectionStatus, setSelectionStatus] = useState('');
  const [selectedCategory, setSelectedCategory] = useState<string>('All');
  const [selectedTier, setSelectedTier] = useState<TierFilter>('direct');
  const [queue, setQueue] = useState<string[]>([]);
  useEffect(() => onSelection(queue), [queue, onSelection]);
  const [batch, setBatch] = useState<Batch>();
  const [targets, setTargets] = useState<Record<string, string>>({});
  const [reviewed, setReviewed] = useState<string[]>([]);
  const [item, setItem] = useState<Entry>();
  const [preview, setPreview] = useState<Preview>();
  const [choice, setChoice] = useState<Choice>();
  const [decision, setDecision] = useState<Decision>();
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');
  const [catalogError, setCatalogError] = useState(false);
  const [hint, setHint] = useState('');
  useEffect(() => { setHint(''); }, [active,query,selectedCategory,selectedTier]);
  const hoverStart = useRef(0);
  const searchBox = useRef<HTMLInputElement>(null);
  useEffect(() => {
    if (!active || item || batch) return;
    function focusSearch(e: KeyboardEvent) {
      if (e.ctrlKey && e.key.toLowerCase() === 'k' && !document.querySelector('[role="alertdialog"],[role="dialog"]')) {
        e.preventDefault();
        searchBox.current?.focus();
      }
    }
    window.addEventListener('keydown', focusSearch);
    return () => window.removeEventListener('keydown', focusSearch);
  }, [active,item,batch]);
  const origin = useRef<HTMLElement | null>(null);
  const confirmOrigin = useRef<HTMLElement | null>(null);
  const readVersion = useRef(0);
  const rtl = locale === 'ar';
  const Chevron = rtl ? ChevronLeft : ChevronRight;
  const say = (key: keyof typeof copy) => copy[key][rtl ? 1 : 0];
  const isDirect = (entry: Entry) => entry.Tier === 'Direct' || entry.Tier === 'Setting' || entry.Id === 'AdapterDns' ||
    (entry.Category === 'Removal' && entry.Page === 'AppReview');
  const isExperimental = (entry: Entry) => entry.Category === 'Experimental';

  useEffect(() => {
    if (!active || entries || catalogError) return;
    let cancelled = false;
    void native<Entry[]>('tweaksCatalog').then(result => { if (!cancelled) setEntries(result); })
      .catch(() => { if (!cancelled) setCatalogError(true); });
    return () => { cancelled = true; };
  }, [active, entries, catalogError]);

  function label(value: string) {
    if (value.startsWith('Value:')) return value.slice(6);
    if (value.startsWith('Seconds:')) {
      const seconds = Number(value.slice(8));
      return seconds ? `${seconds.toLocaleString(locale)} ${say('seconds')}` : say('never');
    }
    const plans: Record<string, 'balanced' | 'high' | 'ultimate'> = { 'Plan:Balanced': 'balanced', 'Plan:HighPerformance': 'high', 'Plan:UltimatePerformance': 'ultimate' };
    return plans[value] ? say(plans[value]) : t(value);
  }

  function toggle(id: string) {
    if (selectionStatus !== 'TweakBatchReading') setSelectionStatus('');
    setTargets(previous => { const updated = { ...previous }; delete updated[id]; return updated; });
    setQueue(previous => previous.includes(id) ? previous.filter(value => value !== id) : [...previous, id]);
    setReviewed(previous => previous.filter(value => value !== id));
  }

  async function selectSaved() {
    setSelectionStatus('TweakBatchReading');
    try {
      const ids = await native<string[]>('tweakRecoverySelection');
      const saved = entries?.filter(row => ids.includes(row.Id) && ['Direct','Setting'].includes(row.Tier)).map(row => row.Id) ?? [];
      setQueue(previous => [...new Set([...previous, ...saved])]);
      setReviewed(previous => previous.filter(id => !saved.includes(id)));
      setSelectionStatus(saved.length ? 'TweakSavedAdded' : 'TweakSavedNone');
    } catch { setSelectionStatus('TweakError'); }
  }

  function reviewBatch(mode: Batch['mode'], scan = false) {
    origin.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    const selected = scan ? entries?.filter(supportsBatch) ?? [] :
      queue.flatMap(id => entries?.filter(entry => entry.Id === id) ?? []);
    setBatch({ entries: selected, mode, targets, scan });
  }

  async function read(row: Entry) {
    const version = ++readVersion.current;
    setPreview(undefined);
    setChoice(undefined);
    try {
      const result = await native<Preview>('tweakInspect', row.Id);
      if (readVersion.current === version) { setPreview(result); setChoice(result.options[0]); }
    } catch { if (readVersion.current === version) setNotice('TweakError'); }
  }

  function open(row: Entry) {
    origin.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    setReviewed(previous => [...new Set([...previous, row.Id])]);
    setItem(row);
    setPackageQuery('');
    setNotice('');
    setPreview(undefined);
    setChoice(undefined);
    if (row.Id !== 'AdapterDns' && row.Page !== 'ShutUpPublisher') void read(row);
  }

  function choose(action: Decision['action']) {
    if (!preview?.token) return;
    confirmOrigin.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    setDecision({ action, choice: action === 'tweakApply' ? choice : undefined, token: preview.token });
  }

  async function perform(row: Entry, request: Decision) {
    setDecision(undefined);
    setBusy(true);
    try {
      const args = request.choice ? [request.token, request.choice.value] : [request.token];
      const result = await native<{ status: string }>(request.action, row.Id, args);
      setNotice(result.status);
    } catch { setNotice('TweakError'); }
    finally { await read(row); setBusy(false); }
  }

  async function openSettings(page: string) {
    setBusy(true);
    setNotice('');
    try { await native('tweakOpenSettings', page, item ? [item.Id] : undefined); }
    catch { setNotice(page === 'ShutUpPublisher' ? 'TweakPublisherError' : 'TweakPersonalOpenError'); }
    finally { setBusy(false); }
  }

  const words = searchTerms(query);
  const tierAndQueryEntries = entries?.filter(entry => {
    // Search covers every type so a guided entry is never reported as missing.
    if (selectedTier === 'direct' && !query.trim() && !isDirect(entry)) return false;
    if (selectedTier === 'guided' && isDirect(entry)) return false;
    if (!words.length) return true;
    return matchesTweak(words, entry.Id, [t(entry.Label), t(`TweakCategory${entry.Category}`), entry.Aliases, gameSearch[entry.Id]]);
  }) ?? [];
  const visibleEntries = selectedCategory === 'All'
    ? tierAndQueryEntries
    : tierAndQueryEntries.filter(entry => entry.Category === selectedCategory);
  const next = entries?.find(entry => queue.includes(entry.Id) && !reviewed.includes(entry.Id));
  const reviewedInQueue = queue.filter(id => reviewed.includes(id)).length;
  const inDesktop = item?.Tier === 'Direct' || item?.Tier === 'Setting';
  const proposed = decision?.action === 'tweakRestore' ? preview?.original : decision?.choice?.label;
  const confirmKey = decision?.action === 'appReviewConfirm' ? item?.Label + 'Confirm'
    : decision?.action === 'tweakRestore' ? (item?.Id === 'StorageSense' ? 'TweakStorageConfirmRestore' : 'TweakConfirmRestore')
    : 'TweakConfirmApply';
  const page = item?.Page;
  const packages = preview?.packages?.filter(name => name.toLowerCase().includes(packageQuery.trim().toLowerCase())) ?? [];
  const removal = item?.Category === 'Removal';
  const windowsOnly = preview?.current === 'TweakAppWindowsOnly';
  const reviewReady = preview?.current === 'TweakAppReady' || windowsOnly;
  const tierFilters: { key: TierFilter; label: string }[] = [
    { key: 'all', label: say('allTiers') },
    { key: 'direct', label: say('directOnly') },
    { key: 'guided', label: say('guidedOnly') },
  ];

  return <div className="tweak-frame">
    <div className="tweak-scroll">
    <div className="apps-workspace tweaks-workspace">
    <div className="work-heading">
      <div><h1>{t('TweaksTab')}</h1><p>{say('intro')}</p></div>
      <div className="actions flex-wrap">
        {(['Minimal','Standard','Competitive'] as const).map(key =>
          <button key={key} type="button" className="secondary" disabled={!entries} onClick={() => {
            const ids = Object.keys(presets[key]).filter(id => entries?.some(row => row.Id === id && supportsBatch(row)));
            setQueue(previous => [...new Set([...previous, ...ids])]);
            setTargets(previous => ({ ...previous, ...presets[key] }));
            setReviewed(previous => previous.filter(id => !ids.includes(id)));
          }}>{key === 'Competitive' && <Zap className="size-4" aria-hidden="true" />}{t('TweakBatch' + key)}</button>)}
        <button type="button" className="secondary" disabled={!entries} onClick={() => {
          const ids = advancedReview.filter(id => entries?.some(row => row.Id === id && row.Category === 'Advanced'));
          setQueue(previous => [...new Set([...previous, ...ids])]);
          setReviewed(previous => previous.filter(id => !ids.includes(id)));
        }}>{t('TweakBatchAdvanced')}</button>
        <button type="button" className="secondary" disabled={!entries || selectionStatus === 'TweakBatchReading'} onClick={() => void selectSaved()}>{t('TweakSelectSaved')}</button>
        <button type="button" className="quiet" disabled={!entries} onClick={() => reviewBatch('restore', true)}>{t('TweakBatchSaved')}</button>
      </div>
    </div>
    {catalogError && <p role="alert">{t('TweakError')}</p>}
    {selectionStatus && <p role="status">{t(selectionStatus)}</p>}
    {!entries && !catalogError && <p role="status">{say('refreshing')}</p>}
    {entries && <>
      <div className="tweaks-controls">
        <div className="tweaks-search-wrap">
          <Search className="tweaks-search-icon" aria-hidden="true" />
          <Input ref={searchBox} aria-keyshortcuts="Control+k" type="search" className="tweaks-search-input" aria-label={t('TweakPersonalSearch')} placeholder={t('TweakPersonalSearch')}
            value={query} onChange={event => setQuery(event.target.value)} />
        </div>
          <div className="tweaks-filter-pills tiers" role="group" aria-label={say('allTiers')}>
            {tierFilters.map(filter => (
              <button key={filter.key} type="button" className="filter-pill"
                data-active={selectedTier === filter.key} aria-pressed={selectedTier === filter.key}
                onClick={() => setSelectedTier(filter.key)}>
                {filter.label}
              </button>
            ))}
          </div>
        <div className="tweaks-filter-row">
          <div className="tweaks-filter-pills" role="group" aria-label={t('TweaksTab')}>
            <button type="button" className="filter-pill" data-active={selectedCategory === 'All'} aria-pressed={selectedCategory === 'All'}
              onClick={() => setSelectedCategory('All')}>
              <span>{say('allCategories')}</span>
              <span className="filter-pill-count"><bdi>{tierAndQueryEntries.length}</bdi></span>
            </button>
            {categories.map(category => {
              const totalInCategory = entries.filter(entry => entry.Category === category).length;
              if (!totalInCategory) return null;
              const matchCount = tierAndQueryEntries.filter(entry => entry.Category === category).length;
              return <button key={category} type="button" className="filter-pill"
                data-active={selectedCategory === category} aria-pressed={selectedCategory === category}
                onClick={() => setSelectedCategory(category)}>
                <span>{t(`TweakCategory${category}`)}</span>
                <span className="filter-pill-count"><bdi>{matchCount}</bdi></span>
              </button>;
            })}
          </div>
        </div>
      </div>

      <div className="tweaks-groups">
        {!visibleEntries.length && <div className="tweak-group"><p className="p-4" role="status">{t('TweakPersonalSearchEmpty')}</p></div>}
        <Tooltip.Provider delayDuration={400}>
          {categories.map(category => {
            const rows = visibleEntries.filter(entry => entry.Category === category);
            if (!rows.length) return null;
            return <section key={category} className="tweak-group" aria-label={t(`TweakCategory${category}`)}>
              <header className="tweak-group-header">
                <h2>{t(`TweakCategory${category}`)}</h2>
                <span className="tweak-group-count"><bdi>{rows.length}</bdi></span>
              </header>
              {rows.map(entry => {
                const queued = queue.includes(entry.Id);
                const isReviewed = reviewed.includes(entry.Id);
                return <div key={entry.Id} className="tweak-row" data-id={entry.Id} data-queued={queued ? 'true' : undefined} data-reviewed={isReviewed ? 'true' : undefined}>
                  {entry.Category === 'Removal' ? <span aria-hidden="true" /> :
                    <Checkbox aria-label={t(entry.Label)} checked={queued} onCheckedChange={() => toggle(entry.Id)} />}
                  <Tooltip.Root disableHoverableContent open={active && hint === entry.Id}
                    onOpenChange={show => setHint(current => show ? entry.Id : current === entry.Id ? '' : current)}>
                    <Tooltip.Trigger asChild>
                      <button type="button" className="tweak-name" onPointerEnter={() => hoverStart.current = performance.now()}
                        onFocus={() => hoverStart.current = performance.now()} aria-label={`${say('review')} ${t(entry.Label)}`} onClick={() => open(entry)}>
                        {isReviewed && <span className="tweak-reviewed-dot" aria-hidden="true" />}
                        <span>{t(entry.Label)}</span>
                      </button>
                    </Tooltip.Trigger>
                    <Tooltip.Portal>
                      <Tooltip.Content aria-label={t(`TweakHover${entry.Id}`)} className="tweak-tooltip" dir={rtl ? 'rtl' : 'ltr'} align="start" sideOffset={5} collisionPadding={12}>
                        {t(`TweakHover${entry.Id}`)}
                        <Impact id={entry.Id} rtl={rtl} start={hoverStart}/>
                      </Tooltip.Content>
                    </Tooltip.Portal>
                  </Tooltip.Root>
                  <div className="tweak-meta">
                    <span className="tweak-scope">{t(entry.Scope)}</span>
                    {entry.Category === 'Removal' && entry.Page !== 'PackageReview'
                      ? <span className="tweak-badge tweak-badge-experimental">{t('TweakCategoryRemoval')}</span>
                      : isExperimental(entry)
                      ? <span className="tweak-badge tweak-badge-experimental">{say('badgeExperimental')}</span>
                      : isDirect(entry)
                        ? <span className="tweak-badge tweak-badge-direct">{say('badgeDirect')}</span>
                        : <span className="tweak-badge tweak-badge-guided">{isReview(entry) && !entry.Destination ? t('TweakReviewBadge') : say('badgeGuided')}</span>}
                    <Chevron className="tweak-chevron size-4" aria-hidden="true" />
                  </div>
                </div>;
              })}
            </section>;
          })}
        </Tooltip.Provider>
      </div>

    </>}
    </div>
    </div>
      {entries && queue.length > 0 && <aside className="tweaks-sticky-bar" aria-label={say('queue')}>
        <div className="tweaks-sticky-info">
          <div className="tweaks-sticky-summary">
            <SlidersHorizontal className="size-3.5 text-muted-foreground" aria-hidden="true" />
            <span><bdi>{queue.length}</bdi> {say('selectedCount')}</span>
            {reviewedInQueue > 0 && <span className="text-muted-foreground">· <bdi>{reviewedInQueue}</bdi> {say('reviewedCount')}</span>}
          </div>
          <div className="tweaks-sticky-chips">
            {queue.map(id => {
              const row = entries.find(entry => entry.Id === id);
              const labelText = t(row?.Label ?? id);
              return <span key={id} className="tweak-chip">
                <button type="button" className="tweak-chip-open" onClick={() => { if (row) open(row); }}>{labelText}</button>
                <button type="button" className="tweak-chip-remove" aria-label={`${say('removeFromQueue')}: ${labelText}`} onClick={() => toggle(id)}>
                  <X className="size-3" aria-hidden="true" />
                </button>
              </span>;
            })}
          </div>
        </div>
        <div className="tweaks-sticky-actions">
          {entries.some(row => queue.includes(row.Id) && supportsBatch(row)) && <>
            <button className="primary" onClick={() => reviewBatch('apply')}>{t('TweakBatchReview')}</button>
            <button className="secondary" onClick={() => reviewBatch('restore')}>{t('TweakBatchReviewRestore')}</button>
          </>}
          {next && <button type="button" className="quiet" onClick={() => open(next)}>{say('next')}</button>}
          <button type="button" className="quiet" disabled={selectionStatus === 'TweakBatchReading'} onClick={() => { setQueue([]); setTargets({}); setReviewed([]); setSelectionStatus(''); }}>{say('clear')}</button>
        </div>
      </aside>}

    {batch && <BatchSheet batch={batch} t={t} rtl={rtl} close={() => { setBatch(undefined); origin.current?.focus(); }} />}
    <Sheet open={!!item} onOpenChange={open => { if (!open && !busy) { ++readVersion.current; setItem(undefined); } }}>
      {item && <SheetContent side={rtl ? 'left' : 'right'} className="tweak-sheet" showCloseButton={false}
        onCloseAutoFocus={event => { event.preventDefault(); origin.current?.focus(); }}>
        <SheetHeader><SheetTitle>{t(item.Label)}</SheetTitle><SheetDescription>{item.Id === 'PowerPlans' ? say('powerPlanEffect') : item.Id === 'GameMode' ? say('gameModeEffect') : t(item.Warning)}</SheetDescription></SheetHeader>
        <div className="tweak-sheet-body">
          <details className="impact-details">
            <summary>{rtl?'شرح الخيار وأثره المتوقع':'How this works and expected impact'}</summary>
            <p>{t(`TweakHover${item.Id}`)}</p>
            <Impact id={item.Id} rtl={rtl}/>
          </details>
          {item.Id === 'AdapterDns' ? <AdapterDns locale={locale} busy={busy} setBusy={setBusy} /> : inDesktop ? <>
            <dl className="tweak-summary">
              <dt>{say('current')}</dt><dd><bdi>{preview ? label(preview.current) : notice ? '—' : say('refreshing')}</bdi></dd>
              <dt>{say('proposed')}</dt><dd>
                {preview?.options.length ? <select aria-label={say('proposed')} disabled={busy} value={choice?.value ?? ''}
                  onChange={event => setChoice(preview.options.find(option => option.value === event.target.value))}>
                  {preview.options.map(option => <option key={option.value} value={option.value}>{label(option.label)}</option>)}
                </select> : <span>{preview?.original ? label(preview.original) : preview?.canRestore ? say('original') : '—'}</span>}
              </dd>
              <dt>{say('scope')}</dt><dd>{t(item.Scope)}</dd>
              <dt>{say('restart')}</dt><dd>{t(item.Restart)}</dd>
            </dl>
            {preview?.context && <code dir="ltr">{preview.context}</code>}
            {preview?.recovery && (preview.hasRecovery || preview.options.length > 0) && <section className="support-panel">
              <h2>{say('recovery')}</h2><p>{say(preview.hasRecovery ? 'recoverySaved' : 'recoveryOnApply')}</p>
              <code dir="ltr">{preview.recovery}</code>
            </section>}
            {preview?.reason && <p>{t(preview.reason)}</p>}
            {preview && !preview.options.length && !preview.canRestore && !preview.reason && <p>{preview.current === 'GameModeOn' ? say('alreadyOn') : say('unavailable')}</p>}
            <div className="actions">
              {choice && <button className="primary" disabled={busy} onClick={() => choose('tweakApply')}>{say('apply')}</button>}
              {preview?.canRestore && <button className="secondary" disabled={busy} onClick={() => choose('tweakRestore')}>{t('TweakRestoreChoice')}</button>}
              <button className="quiet" disabled={busy} onClick={() => { setNotice(''); void read(item); }}>{say('refresh')}</button>
            </div>
          </> : page === 'AppReview' ? <>
            <p role="status">{preview ? t(preview.current) : notice ? '—' : say('refreshing')}</p>
            {!!preview?.readings?.length && <>
              <p>{t('TweakBrowserPolicyNote')}</p>
              <dl className="tweak-summary">
                {preview.readings.map(reading => <div key={reading.label} className="contents">
                  <dt>{t(reading.label)}</dt><dd>{t(reading.value)}</dd>
                </div>)}
              </dl>
            </>}
            {removal && <section className="support-panel">
              <h2>{say('recovery')}</h2><p>{t(item.Label + 'Recovery')}</p>
            </section>}
            <button className="quiet" disabled={busy} onClick={() => { setNotice(''); void read(item); }}>{say('refresh')}</button>
          </> : page ? <>
            {isReview(item) && page !== 'PackageReview' && <p>{t('TweakReviewNote')}</p>}
            {page === 'ShutUpPublisher' && <code dir="ltr">www.oo-software.com/en/shutup10</code>}
            {preview?.readings?.length ? <dl className="tweak-summary">
              {preview.readings.map(reading => <div key={reading.label} className="contents">
                <dt>{t(reading.label)}</dt><dd><bdi>{label(reading.value)}</bdi></dd>
              </div>)}
            </dl> : isReview(item) ? <p role="status">{preview || notice ? t('TweakReviewUnknown') : say('refreshing')}</p>
              : item.Category === 'Maintenance' || item.Category === 'Advanced' ? null : <p>{preview ? t(item.Category === 'Privacy' ? 'TweakPrivacyCheckInSettings' : 'TweakPersonalCheckInSettings') : notice ? '—' : say('refreshing')}</p>}
            {!!preview?.packages?.length && <div className="space-y-2">
              <Input type="search" aria-label={t('TweakPackageSearch')} placeholder={t('TweakPackageSearch')}
                value={packageQuery} onChange={event => setPackageQuery(event.target.value)} />
              {packages.length ? <ul dir="ltr" tabIndex={0} aria-label={t('TweakPackageCount')}
                className="max-h-64 overflow-y-auto divide-y divide-border rounded-md border border-border text-sm">
                {packages.map(name => <li key={name} className="break-all px-3 py-2 select-text">{name}</li>)}
              </ul> : <p role="status">{t('TweakPersonalSearchEmpty')}</p>}
            </div>}
          </> : <p>{say('guided')}</p>}
          <div className="actions">
            {isReview(item) ? <>
              {item.Destination && <button className="primary" disabled={busy} onClick={() => void openSettings(item.Destination!)}>{t(page === 'PrivacyReview' ? 'TweakOpenSettings' : item.Label + 'Open')}</button>}
              <button className="quiet" disabled={busy || (!preview && !notice)} onClick={() => { setNotice(''); void read(item); }}>{say('refresh')}</button>
            </>
            : page === 'AppReview' ? <button className="primary" disabled={busy || !reviewReady} onClick={() => {
              if (!preview?.token) return;
              if (removal) choose('appReviewConfirm');
              else void perform(item, { action: 'appReviewConfirm', token: preview.token });
            }}>{t(windowsOnly ? 'TweakAppWindowsButton' : item.Label + 'Open')}</button> : page ? <button className="primary" disabled={busy} onClick={() => void openSettings(page)}>
              {item.Category === 'Advanced' || page === 'FolderOptions' ? t(item.Label + 'Open') : t(page === 'TempPreview' ? 'TweakOpenTempPreview' : page === 'Explorer' ? 'TweakPersonalOpenExplorer' : 'TweakOpenSettings')}
            </button> : item.Id === 'AdapterDns' ? null : <button className="secondary" disabled={busy} onClick={() => void native('tweakClassic', item.Id).catch(() => setNotice('TweakError'))}>{say('classic')}</button>}
            <SheetClose asChild><button className="quiet" disabled={busy}>{say('close')}</button></SheetClose>
          </div>
          {!!notice && <p role="status">{notice === 'TweakUnavailable' ? say('unavailable') : t(notice)}</p>}
        </div>
      </SheetContent>}
    </Sheet>
    <AlertDialog open={!!decision} onOpenChange={open => { if (!open) setDecision(undefined); }}>
      {item && decision && <AlertDialogContent onEscapeKeyDown={() => void native('tweakCancelled', item.Id).catch(() => setNotice('TweakError'))} onCloseAutoFocus={event => { event.preventDefault(); confirmOrigin.current?.focus(); }}>
        <AlertDialogHeader>
          <AlertDialogTitle>{t(item.Label)}</AlertDialogTitle>
          <AlertDialogDescription>{t(confirmKey)}{proposed && <span className="block pt-2">{label(preview?.current ?? 'TweakUnknownState')} {rtl ? '←' : '→'} {label(proposed)}</span>}</AlertDialogDescription>
        </AlertDialogHeader>
        <AlertDialogFooter>
          <AlertDialogCancel onClick={() => void native('tweakCancelled', item.Id).catch(() => setNotice('TweakError'))}>{t('DesktopCancel')}</AlertDialogCancel>
          <AlertDialogAction onClick={() => void perform(item, decision)}>{t(removal ? windowsOnly ? 'TweakAppWindowsButton' : 'TweakAppConfirm' : 'DesktopConfirm')}</AlertDialogAction>
        </AlertDialogFooter>
      </AlertDialogContent>}
    </AlertDialog>
  </div>;
}

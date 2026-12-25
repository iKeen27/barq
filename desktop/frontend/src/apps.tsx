import { useEffect, useRef, useState } from 'react';
import {
  AlertTriangle,
  CheckCircle2,
  Copy,
  Download,
  ExternalLink,
  FolderOpen,
  RefreshCw,
  Save,
  Search,
  Trash2,
  Wrench, LayoutGrid, List, Plus, ChevronUp,
} from 'lucide-react';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';
import { Checkbox } from './components/checkbox';
import { Input } from './components/input';
import { Table, TableBody, TableCell, TableHead, TableHeader, TableRow } from './components/table';
import { useDisplayChoice } from './display';
import { Sheet, SheetContent, SheetTitle, SheetDescription } from './components/sheet';
import { native } from './bridge';
import { Bundles, OfficialLinks } from './apps-extra';

type AppEntry = { id: string; name: string; category: string; source: string; hasIcon?: boolean; note?: 'Personal' | 'Paid' | 'Old' };
type Tool = { id: string; name: string; mode: 'Local' | 'Page' | 'Bundled'; version?: string; guide?: string };
type Run = { status: string; networkAvailable?: boolean | null; retryIds: string[]; run: null | { id: string; action: string; rows: { id: string; installed: string; outcome: string; operationCode: number | null; listCode: number | null }[] } };
type Readiness = { client: string; source: string };
const readinessBackoff = [2000, 5000, 10000];
type Confirmation = { action: string; ids: string[]; runId?: string };
export type Catalog = { apps: AppEntry[]; tools: Tool[] };
export type Translate = (key: string) => string;

const categories = ['AppAll', 'AppBrowsers', 'AppGaming', 'AppHardware', 'AppMedia', 'AppChat', 'AppOffice', 'AppUtilities', 'AppRepair', 'AppAi', 'AppDev'];
const emptyRun: Run = { status: '', retryIds: [], run: null };
const questions: Record<string, string> = { Install: 'WingetInstallQuestion', InstallBatch: 'WingetBatchQuestion', Uninstall: 'WingetUninstallQuestion', Retry: 'WingetRetryConfirm' };

function AppIcon({ app, size }: { app: AppEntry; size: number }) {
  const [failed, setFailed] = useState('');
  if (app.hasIcon === false || failed === app.id) {
    const initials = app.name.match(/[A-Za-z0-9]+/g)?.slice(0, 2).map(word => word[0]).join('').toUpperCase();
    return <bdi aria-hidden="true" className="app-initials" style={{width:size, height:size, fontSize:size * .4}}>{initials}</bdi>;
  }
  return <img src={`/app-icons/${encodeURIComponent(app.id)}.png`} alt="" width={size} height={size} onError={() => setFailed(app.id)} />;
}

export function Apps({ catalog, t, active }: { catalog: Catalog; t: Translate; active: boolean }) {
  const [search, setSearch] = useState('');
  const [category, setCategory] = useState('AppAll');
  const [selected, setSelected] = useState('');
  const [list, setList] = useDisplayChoice('list');
  const [expanded, expand] = useState(false);
  const origin = useRef<HTMLButtonElement | null>(null);
  const searchInput = useRef<HTMLInputElement | null>(null);

  const [queue, setQueue] = useState<string[]>([]);
  useEffect(() => { if (!queue.length) expand(false); }, [queue.length]);
  const [run, setRun] = useState<Run>(emptyRun);
  const [readiness, setReadiness] = useState<Readiness>();
  const [checking, setChecking] = useState(false);
  const [probeDue, setProbeDue] = useState<{ at: number; attempt: number }>();
  const [networkRevision, setNetworkRevision] = useState(0);
  const lastNetwork = useRef<boolean | undefined>(undefined);
  const probeActive = useRef(false);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');
  const [updating, setUpdating] = useState(false);
  const [confirmation, setConfirmation] = useState<Confirmation>();
  const [retrySelection, setRetrySelection] = useState<{ runId: string; ids: string[] }>();
  const [toolId, setToolId] = useState(catalog.tools[0]?.id);
  const [toolHelp, setToolHelp] = useState('');
  const reviewOrigin = useRef<HTMLElement | null>(null);
  useEffect(() => {
    if (!active || selected || confirmation) return;
    function key(e: KeyboardEvent) {
      if (e.ctrlKey && e.key.toLowerCase() === 'k' && !document.querySelector('[role="alertdialog"],[role="dialog"]')) {
        e.preventDefault();
        searchInput.current?.focus();
      }
    }
    window.addEventListener('keydown', key);
    return () => window.removeEventListener('keydown', key);
  }, [active, selected, confirmation]);
  const searchQuery = search.trim().toLowerCase();
  const searchMatches = catalog.apps.filter(app => `${app.name} ${app.id}`.toLowerCase().includes(searchQuery));
  const matches = searchMatches.filter(app => category === 'AppAll' || app.category === category);
  const app = catalog.apps.find(item => item.id === selected);
  const tool = catalog.tools.find(item => item.id === toolId);
  const running = run.status === 'WingetRunRunning';
  const blocked = !!readiness && (readiness.client !== 'WingetClientResponded' || readiness.source === 'WingetSourceUnexpected');
  const readinessWarning = readiness && readiness.source !== 'WingetSourceResponded'
    ? readiness.client !== 'WingetClientResponded' ? readiness.client : readiness.source : '';
  const readinessOk = !checking && readiness?.source === 'WingetSourceResponded' && !readinessWarning;
  const retryIds = retrySelection?.runId === run.run?.id ? retrySelection?.ids ?? [] : run.retryIds;

  function appName(id: string) { return catalog.apps.find(item => item.id === id)?.name ?? id; }

  function toggle(id: string) {
    setQueue(current => current.includes(id) ? current.filter(item => item !== id) : [...current, id]);
  }

  async function action<T>(operation: () => Promise<T>, success?: (value: T) => void, failure = 'DesktopError') {
    setBusy(true);
    setNotice('');
    try { const value = await operation(); success?.(value); }
    catch { setNotice(failure); }
    finally { setBusy(false); }
  }

  async function checkReadiness(attempt = 0) {
    if (probeActive.current) return;
    probeActive.current = true;
    setProbeDue(undefined);
    setChecking(true);
    function retryLater() {
      if (attempt >= readinessBackoff.length) return;
      const at = Date.now() + readinessBackoff[attempt];
      // A network transition during this probe takes priority over its retry.
      setProbeDue(current => current ?? { at, attempt: attempt + 1 });
    }
    try {
      const result = await native<Readiness>('readiness');
      setReadiness(result);
      if (result.client === 'WingetClientUnavailable' || result.client === 'WingetClientUnknown' ||
          result.source === 'WingetSourceUnavailable') retryLater();
    }
    catch {
      retryLater();
      if (attempt >= readinessBackoff.length) setNotice('DesktopError');
    }
    finally { probeActive.current = false; setChecking(false); }
  }

  useEffect(() => {
    let timer: number;
    function invalidate() {
      window.clearTimeout(timer);
      timer = window.setTimeout(() => setNetworkRevision(value => value + 1), 2000);
    }
    window.addEventListener('online', invalidate);
    window.addEventListener('offline', invalidate);
    return () => {
      window.clearTimeout(timer);
      window.removeEventListener('online', invalidate);
      window.removeEventListener('offline', invalidate);
    };
  }, []);

  useEffect(() => {
    if (!active || busy || running || checking || confirmation || probeDue === undefined) return;
    const timer = window.setTimeout(() => void checkReadiness(probeDue.attempt), Math.max(0, probeDue.at - Date.now()));
    return () => window.clearTimeout(timer);
  }, [active, busy, running, checking, confirmation, probeDue]);

  useEffect(() => {
    if (!active) return;
    let cancelled = false;
    let first = true;
    let timer: number;
    async function refresh() {
      let delay = 15000;
      try {
        const next = await native<Run>('runStatus');
        if (cancelled) return;
        setRun(next);
        // WebView can miss adapter events. Reuse the existing status poll.
        if (first || (next.networkAvailable != null && next.networkAvailable !== lastNetwork.current)) {
          setProbeDue({ at: Date.now() + (first ? 0 : 2000), attempt: 0 });
        }
        if (next.networkAvailable != null) lastNetwork.current = next.networkAvailable;
        if (next.status === 'WingetRunRunning') delay = 1800;
      } catch {
        if (!cancelled) setRun({ ...emptyRun, status: 'WingetRunUnreadable' });
        if (!cancelled && first) setProbeDue({ at: Date.now(), attempt: 0 });
      } finally {
        first = false;
        if (!cancelled) timer = window.setTimeout(() => void refresh(), delay);
      }
    }
    void refresh();
    return () => { cancelled = true; window.clearTimeout(timer); };
  }, [active, running, networkRevision]);

  function perform(request: Confirmation) {
    setConfirmation(undefined);
    void action(async () => {
      await native(request.action === 'Retry' ? 'retry' : 'package', request.runId ?? request.action, request.ids);
      setRun(await native<Run>('runStatus'));
      setRetrySelection(undefined);
    });
  }

  function review(request: Confirmation) {
    reviewOrigin.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    setConfirmation(request);
  }

  function toolAction(command: string) {
    if (!tool) return;
    setToolHelp('');
    void action(() => native<{ status?: string; text?: string } | null>('tool', command, [tool.id]), result => {
      if (result?.text) setToolHelp(result.text);
      if (result?.status) setNotice(result.status);
    });
  }

  return (
    <div className="apps-frame">
    <div className="apps-body">
    <div className="apps-workspace">
      <div className="work-heading">
        <div><h1>{t('AppsTab')}</h1><p>{t('AppsHint')}</p></div>
        <div className="actions">
          <span
            className={`readiness-pill ${readinessOk ? 'readiness-pill-ok' : readinessWarning ? 'readiness-pill-warn' : 'readiness-pill-idle'}`}
            role="status"
          >
            {readinessOk ? <CheckCircle2 className="size-3.5 shrink-0" aria-hidden="true" />
              : readinessWarning ? <AlertTriangle className="size-3.5 shrink-0" aria-hidden="true" />
                : <RefreshCw className="size-3.5 shrink-0" aria-hidden="true" />}
            <span>
              {checking ? t('WingetReadinessRunning')
                : readinessWarning ? t(readinessWarning)
                  : readiness?.source === 'WingetSourceResponded' ? t('WingetReadinessResponded')
                    : t('InstallerStatus')}
            </span>
          </span>
          <button className="secondary update-all" disabled={busy || running || checking || blocked} onClick={() => setUpdating(true)}>
            <RefreshCw className="size-4" aria-hidden="true" />
            {t('AppUpdateAll')}
          </button>
          <button className="secondary" disabled={busy} onClick={() => void action(() => native('installedApps'))}>
            <ExternalLink className="size-4" aria-hidden="true" />
            {t('InstalledApps')}
          </button>
        </div>
      </div>

      <Bundles apps={catalog.apps} queue={queue} rtl={document.dir === 'rtl'} add={ids => setQueue(current => [...new Set([...current, ...ids])])} />
      <div className="apps-grid">
        <section className="catalog-panel" aria-label={t('WingetCatalog')}>
          <div className="catalog-toolbar overview-toolbar">
            <div className="catalog-controls">
              <div className="tweaks-search-wrap flex-1 min-w-44">
              <Search className="tweaks-search-icon" aria-hidden="true" />
              <Input ref={searchInput} aria-keyshortcuts="Control+k" value={search} onChange={event => setSearch(event.target.value)} aria-label={t('WingetSearchLabel')} placeholder={t('WingetSearchLabel')} className="tweaks-search-input" />
            </div>
            <button className="quiet" disabled={busy} onClick={() => void action(() => native<{ apps: AppEntry[] } | null>('openList'), result => {
                if (!result) return;
                setQueue(current => Array.from(new Set([...current, ...result.apps.map(item => item.id)])));
                setNotice('WingetListOpened');
              }, 'WingetListOpenError')}>
                <FolderOpen className="size-3.5" aria-hidden="true" />
                {t('WingetQueueOpen')}
              </button>
            <div className="view-switch">
              <button aria-pressed={!list} aria-label={t('CardsView')} title={t('CardsView')} onClick={() => setList(false)}><LayoutGrid size={17}/></button>
              <button aria-pressed={list} aria-label={t('ListView')} title={t('ListView')} onClick={() => setList(true)}><List size={18}/></button>
            </div>
            </div>
            <div className="tweaks-filter-pills" role="group" aria-label={t('WingetCategory')}>
              {categories.map(item => {
                const count = item === 'AppAll'
                  ? searchMatches.length
                  : searchMatches.filter(entry => entry.category === item).length;
                return (
                  <button
                    key={item}
                    type="button"
                    className="filter-pill"
                    data-active={category === item}
                    aria-pressed={category === item}
                    onClick={() => setCategory(item)}
                  >
                    <span>{t(item)}</span>
                    <span className="filter-pill-count"><bdi>{count}</bdi></span>
                  </button>
                );
              })}
            </div>
          </div>
          {!list ? <div className="programs">
            {matches.map(item => {
              const queued = queue.includes(item.id);
              const label = t(queued ? 'WingetQueueRemove' : 'WingetQueueAdd');
              return <article className="program-card" key={item.id} data-queued={queued}>
                <button className="catalog-app" aria-haspopup="dialog" onClick={e => {origin.current = e.currentTarget; setSelected(item.id);}}>
                  <AppIcon app={item} size={40} />
                  <span><bdi>{item.name}</bdi><small>{t(item.category)}{item.note && <em className="app-note" title={t(`AppNote${item.note}`)}>{t(`AppNote${item.note}Short`)}</em>}</small></span>
                </button>
                <div className="card-base">
                  <code dir="ltr">{item.id}</code>
                  <span className="pick-program"><Checkbox checked={queued} onCheckedChange={() => toggle(item.id)} aria-label={label+' '+item.name} title={label}/>{!queued && <Plus size={16}/>}</span>
                </div>
              </article>
            })}
            {!matches.length && <p>{t('WingetNoMatch')}</p>}
          </div> : <div className="catalog-scroll">
            <Table>
              <TableHeader><TableRow><TableHead className="w-12"><span className="sr-only">{t('WingetQueueAdd')}</span></TableHead><TableHead>{t('WingetCatalog')}</TableHead><TableHead className="category-column">{t('WingetCategory')}</TableHead></TableRow></TableHeader>
              <TableBody>
                {matches.map(item => (
                  <TableRow key={item.id} data-inspected={selected === item.id} data-queued={queue.includes(item.id)}>
                    <TableCell><Checkbox checked={queue.includes(item.id)} onCheckedChange={() => toggle(item.id)} aria-label={`${t(queue.includes(item.id) ? 'WingetQueueRemove' : 'WingetQueueAdd')} ${item.name}`} /></TableCell>
                    <TableCell>
                      <button className="catalog-app" aria-pressed={selected === item.id} aria-haspopup="dialog" onClick={e => {origin.current = e.currentTarget; setSelected(item.id);}}>
                        <AppIcon app={item} size={26} />
                        <span><bdi>{item.name}</bdi><small dir="ltr">{item.id}</small></span>
                      </button>
                    </TableCell>
                    <TableCell className="category-column">{t(item.category)}</TableCell>
                  </TableRow>
                ))}
                {!matches.length && <TableRow><TableCell colSpan={3}>{t('WingetNoMatch')}</TableCell></TableRow>}
              </TableBody>
            </Table>
          </div>}
          <div className="catalog-count">{t('WingetMatchCount').replace('{0}', String(matches.length))}</div>
        </section>

      </div>
      <Sheet open={!!app} onOpenChange={open => {if (!open) setSelected('');}}>
        {app && <SheetContent className="program-sheet" side={document.dir === 'rtl' ? 'left' : 'right'} onCloseAutoFocus={event => {event.preventDefault(); origin.current?.focus();}}>
          <AppIcon app={app} size={52} />
          <SheetTitle><bdi>{app.name}</bdi></SheetTitle>
          <SheetDescription>{t(app.category)}{app.note && <> · {t(`AppNote${app.note}`)}</>}</SheetDescription>
          <div className="id-row"><code dir="ltr">{app.id}</code><button className="quiet" aria-label={t('WingetCopyIdLabel')} onClick={() => void action(() => navigator.clipboard.writeText(app.id), () => setNotice('WingetIdCopied'), 'WingetIdCopyFailed')}><Copy className="size-3.5" aria-hidden="true" />{t('WingetCopyId')}</button></div>
            <div className="actions">
              <button className="secondary" disabled={busy || running || checking || blocked} onClick={() => perform({ action: 'Check', ids: [app.id] })}>{t('WingetCheck')}</button>
              <button className="secondary" disabled={busy || running || checking || blocked} onClick={() => review({ action: 'Install', ids: [app.id] })}>{t('WingetInstall')}</button>
              <button className="quiet" disabled={busy || running || checking || blocked} onClick={() => review({ action: 'Uninstall', ids: [app.id] })}>{t('WingetUninstall')}</button>
            </div>
          {readinessWarning && <p role="status">{t(readinessWarning)}</p>}
          {notice && <p role="status">{t(notice)}</p>}
        </SheetContent>}
      </Sheet>

      <div className="operation-status" role="status" aria-live="polite">
        {notice ? t(notice) : busy ? t('DesktopWorking') : ''}
      </div>
      <OfficialLinks rtl={document.dir === 'rtl'} t={t} />
      <div className="support-grid">
        <div>
          <details className="support-panel">
            <summary>{t('InstallerStatus')}<span>{checking ? t('WingetReadinessRunning') : readiness?.source === 'WingetSourceResponded' ? t('WingetReadinessResponded') : ''}</span></summary>
            {readiness && <><p>{t(readiness.client)}</p><p>{t(readiness.source)}</p></>}
            <div className="actions">
              <button className="secondary" disabled={checking || busy || running} onClick={() => void checkReadiness()}>
                <RefreshCw className="size-3.5" aria-hidden="true" />
                {t('WingetReadinessCheck')}
              </button>
              <button className="quiet" disabled={busy} onClick={() => void action(() => native('installerHelp'))}>{t('WingetInstallerHelp')}</button>
            </div>
          </details>
          <section className="support-panel" aria-label={t('WingetRunHeading')}>
            <h2>{t('WingetRunHeading')}</h2>
            <p role="status">{run.status ? t(run.status) : t('DesktopNoRun')}</p>
            {run.run && <>
              <p>{t(`WingetRunAction${run.run.action}`)}</p>
              {!!run.retryIds.length && !running && <p>{t('DesktopRetrySelection')}</p>}
              <ul className="results-list">{run.run.rows.map(row => <li key={row.id}>
                {!running && run.retryIds.includes(row.id) && <Checkbox aria-label={`${t('WingetRetry')} ${appName(row.id)}`} checked={retryIds.includes(row.id)} onCheckedChange={() => setRetrySelection({ runId: run.run!.id, ids: retryIds.includes(row.id) ? retryIds.filter(id => id !== row.id) : [...retryIds, row.id] })} />}
                <div><bdi>{appName(row.id)}</bdi><small>{t(`WingetOutcome${!running && ['Pending', 'Working'].includes(row.outcome) ? 'Incomplete' : row.outcome}`)} · {t(`WingetInstalled${row.installed}`)}</small></div>
                {row.operationCode !== null && <code dir="ltr">{row.operationCode}</code>}
              </li>)}</ul>
              {!!run.retryIds.length && !running && <button className="secondary" disabled={!retryIds.length || busy || checking || blocked} onClick={() => review({ action: 'Retry', ids: [...retryIds], runId: run.run!.id })}>{t('WingetRetry')}</button>}
            </>}
          </section>
        </div>
        <details className="support-panel">
          <summary className="inline-flex items-center gap-2"><Wrench className="size-3.5 text-muted-foreground" aria-hidden="true" />{t('PortableTools')}</summary>
          <select value={toolId} aria-label={t('PortableTools')} onChange={event => { setToolId(event.target.value); setToolHelp(''); }}>
            {catalog.tools.map(item => <option key={item.id} value={item.id}>{item.name}</option>)}
          </select>
          {tool && <>
            {tool.version && <p><bdi>{tool.version}</bdi></p>}
            {tool.id === 'WizTree' && <p>{t('PortableWizTreeLicense')}</p>}
            <div className="actions">
              {tool.mode === 'Bundled' && <button className="secondary" disabled={busy} onClick={() => toolAction('Verify')}>{t('DesktopVerifyTool')}</button>}
              {tool.mode !== 'Page' && <button className="secondary" disabled={busy} onClick={() => toolAction('Run')}>{t(tool.mode === 'Bundled' ? 'PortableCliHelp' : 'PortableChoose')}</button>}
              <button className="quiet" disabled={busy} onClick={() => toolAction('OpenPage')}>{t('PortablePage')}</button>
              {tool.guide && <button className="quiet" disabled={busy} onClick={() => toolAction('OpenGuide')}>{t(tool.id === 'WizTree' ? 'PortableLicense' : 'PortableUndo')}</button>}
            </div>
            {toolHelp && <pre dir="ltr">{toolHelp}</pre>}
          </>}
        </details>
      </div>

      <AlertDialog open={updating} onOpenChange={setUpdating}><AlertDialogContent>
        <AlertDialogHeader><AlertDialogTitle>{t('AppUpdateAll')}</AlertDialogTitle><AlertDialogDescription>{t('AppUpdateAllQuestion')}</AlertDialogDescription></AlertDialogHeader>
        <AlertDialogFooter><AlertDialogCancel>{t('DesktopCancel')}</AlertDialogCancel>
          <AlertDialogAction onClick={() => void action(() => native('upgradeAll'), () => setNotice('AppUpdateStarted'))}>{t('DesktopConfirm')}</AlertDialogAction></AlertDialogFooter>
      </AlertDialogContent></AlertDialog>
      <AlertDialog open={!!confirmation} onOpenChange={open => { if (!open) setConfirmation(undefined); }}>
        {confirmation && <AlertDialogContent onCloseAutoFocus={event => { event.preventDefault(); reviewOrigin.current?.focus(); }}>
          <AlertDialogHeader>
            <AlertDialogTitle>{t(confirmation.action === 'Retry' ? 'WingetRetry' : `WingetRunAction${confirmation.action}`)}</AlertDialogTitle>
            <AlertDialogDescription>{t(questions[confirmation.action])}</AlertDialogDescription>
          </AlertDialogHeader>
          <ul className="confirmation-list">{confirmation.ids.map(id => <li key={id}><bdi>{appName(id)}</bdi><code dir="ltr">{id}</code></li>)}</ul>
          <AlertDialogFooter>
            <AlertDialogCancel>{t('DesktopCancel')}</AlertDialogCancel>
            <AlertDialogAction onClick={() => perform(confirmation)}>{t('DesktopConfirm')}</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>}
      </AlertDialog>
    </div>
    </div>
      {!!queue.length && <aside className="apps-rail">
          <section className="queue-panel" aria-label={t('WingetQueuedApps').replace('{0}', String(queue.length))}>
            <button className="queue-toggle" aria-expanded={expanded} onClick={() => expand(!expanded)}><ChevronUp size={16}/>{t('WingetQueuedApps').replace('{0}', String(queue.length))}</button>
            {expanded && <ul className="queue-list">{queue.map(id => <li key={id}><bdi>{appName(id)}</bdi><button className="quiet" aria-label={`${t('DesktopRemove')} ${appName(id)}`} onClick={() => toggle(id)}>{t('DesktopRemove')}</button></li>)}</ul>}
            <button className="primary" disabled={!queue.length || busy || running || checking || blocked} onClick={() => review({ action: 'InstallBatch', ids: [...queue] })}>
              <Download className="size-4" aria-hidden="true" />
              {t('DesktopReview')}
            </button>
            {readinessWarning && <p className="readiness-warning" role="status">{t(readinessWarning)}</p>}
            <div className="actions compact-actions">
              <button className="quiet" disabled={!queue.length || busy} onClick={() => void action(() => native('saveList', undefined, queue), result => { if (result) setNotice('WingetListSaved'); }, 'WingetListSaveError')}>
                <Save className="size-3.5" aria-hidden="true" />
                {t('WingetQueueSave')}
              </button>
              {!!queue.length && <button className="quiet" onClick={() => setQueue([])}>
                <Trash2 className="size-3.5" aria-hidden="true" />
                {t('WingetQueueClear')}
              </button>}
            </div>
          </section>
        </aside>}
    </div>
  );
}

import { useEffect, useRef, useState } from 'react';
import type { Translate } from './apps';
import type { Entry, Preview } from './tweaks';
import { native } from './bridge';
import { inspectBatch, planBatch, runBatch, type BatchMode, type BatchRow } from './tweak-batch';
import { Sheet, SheetContent, SheetDescription, SheetHeader, SheetTitle } from './components/sheet';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';

export type Batch = { entries: Entry[]; mode: BatchMode; targets: Record<string, string>; scan?: boolean };

export function BatchSheet({ batch, t, rtl, close }: {
  batch: Batch; t: Translate; rtl: boolean; close: () => void;
}) {
  const [rows, setRows] = useState<BatchRow[]>([]);
  const [results, setResults] = useState<Record<string, string>>({});
  const [phase, setPhase] = useState<'reading' | 'ready' | 'running' | 'done' | 'stopped'>('reading');
  const [confirm, setConfirm] = useState(false);
  const locked = useRef(false);
  const restoring = batch.mode === 'restore';
  const requests = planBatch(rows, batch.mode);
  const action = t(restoring ? 'TweakBatchRestore' : 'TweakBatchApply');
  useEffect(() => {
    let cancelled = false;
    async function load() {
      const loaded: BatchRow[] = [];
      for (const entry of batch.entries) {
        const row = await inspectBatch(entry, batch.mode, batch.targets[entry.Id],
          id => native<Preview>('tweakInspect', id));
        if (cancelled) return;
        loaded.push(row);
        setRows([...loaded]);
      }
      setPhase('ready');
    }
    void load();
    return () => { cancelled = true; };
  }, [batch]);

  async function execute() {
    if (locked.current || phase !== 'ready' || !requests.length) return;
    locked.current = true;
    setConfirm(false);
    setPhase('running');
    const ok = await runBatch(batch.mode, requests, native, (id, status) =>
      setResults(previous => ({ ...previous, [id]: status })));
    setPhase(ok ? 'done' : 'stopped');
  }

  const visible = rows.filter(row => !batch.scan || row.skip !== 'TweakBatchNoBackup');
  const finished = phase === 'done' || phase === 'stopped';
  return <Sheet open onOpenChange={open => { if (!open && phase !== 'running' && !confirm) close(); }}>
    <SheetContent side={rtl ? 'left' : 'right'} className="tweak-sheet" showCloseButton={false} dir={rtl ? 'rtl' : 'ltr'}>
      <SheetHeader>
        <SheetTitle>{t(batch.scan ? 'TweakBatchSaved' : restoring ? 'TweakBatchReviewRestore' : 'TweakBatchReview')}</SheetTitle>
        <SheetDescription>{t(restoring ? 'TweakBatchRestoreHint' : 'TweakBatchHint')}</SheetDescription>
      </SheetHeader>
      <div className="px-4 divide-y divide-border">
        {visible.map(({ entry, preview, choice, skip }) => {
          const id = entry.Id;
          const original = preview?.original ? t(preview.original) : t('TweakRestoreChoice');
          return <section key={id} className="space-y-1.5 py-3">
            <h3 className="text-sm font-semibold">{t(entry.Label)}</h3>
            {preview && <p className="text-sm">{t('TweakBatchCurrent')} · <bdi>{t(preview.current)}</bdi></p>}
            {skip ? <p className="text-sm text-muted-foreground">{t(skip)}</p> : <>
              <p className="text-xs text-muted-foreground">{t(!restoring && (entry.Category === 'Competitive' || ['EndTask', 'ExplorerExtensions', 'WindowsColors'].includes(id)) ? entry.Warning : 'TweakHover' + id)} {t(entry.Restart)}</p>
              {preview?.context && <code dir="ltr" className="block break-all text-xs">{preview.context}</code>}
              <select className="w-full" aria-label={t(entry.Label)} disabled={phase !== 'ready'} value={choice ?? ''}
                onChange={event => {
                  const value = event.target.value;
                  setRows(previous => previous.map(row => row.entry.Id === id ? { ...row, choice: value } : row));
                }}>
                <option value="">{t('TweakBatchSkip')}</option>
                {restoring ? <option value="restore">{original}</option> :
                  preview?.options.map(option => <option key={option.value} value={option.value}>{t(option.label)}</option>)}
              </select>
            </>}
            {results[id] && <p role="status" className="text-sm font-medium">{t(results[id])}</p>}
          </section>;
        })}
        {!visible.length && phase === 'ready' && <p>{t('TweakBatchNoBackup')}</p>}
      </div>
      <div className="sticky bottom-0 mt-auto space-y-2 border-t border-border bg-card p-4">
        <p role="status" className="text-sm">{phase === 'reading' ? <>{t('TweakBatchReading')} <bdi>{rows.length}/{batch.entries.length}</bdi></>
          : phase === 'ready' ? <>{t('TweakBatchCount')} <bdi>{requests.length}</bdi></>
          : t(phase === 'done' ? 'TweakBatchDone' : phase === 'stopped' ? 'TweakBatchStopped' : 'TweakBatchRunning')}</p>
        <div className="actions">
          {!finished && <button className="primary" disabled={phase !== 'ready' || !requests.length} onClick={() => setConfirm(true)}>{action}</button>}
          <button className="quiet" disabled={phase === 'running'} onClick={close}>{t('TweakBatchClose')}</button>
        </div>
      </div>
      <AlertDialog open={confirm} onOpenChange={open => {
        if (!open && !locked.current) void native('tweakCancelled', undefined, requests.map(request => request.id))
          .catch(() => setPhase('stopped'));
        setConfirm(open);
      }}>
        <AlertDialogContent dir={rtl ? 'rtl' : 'ltr'}>
          <AlertDialogHeader>
            <AlertDialogTitle>{action} ({requests.length})</AlertDialogTitle>
            <AlertDialogDescription>{t('TweakBatchConfirm')}</AlertDialogDescription>
          </AlertDialogHeader>
          <ul className="max-h-52 overflow-y-auto text-sm">
            {rows.filter(row => requests.some(request => request.id === row.entry.Id)).map(({entry, preview, choice}) =>
              <li key={entry.Id}>{t(entry.Label)} · {t(preview!.current)} {rtl ? '←' : '→'} {t(restoring ? preview!.original || 'TweakRestoreChoice' : preview!.options.find(option => option.value === choice)!.label)}</li>)}
          </ul>
          <AlertDialogFooter>
            <AlertDialogCancel>{t('DesktopCancel')}</AlertDialogCancel>
            <AlertDialogAction onClick={() => void execute()}>{t('DesktopConfirm')}</AlertDialogAction>
          </AlertDialogFooter>
        </AlertDialogContent>
      </AlertDialog>
    </SheetContent>
  </Sheet>;
}

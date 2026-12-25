import { useState } from 'react';
import { Check, ChevronDown, Clock, LoaderCircle, TriangleAlert, X } from 'lucide-react';
import { BorderBeam } from './components/border-beam';
import { Checkbox } from './components/checkbox';
import { Reveal } from './components/reveal';
import type { Translate } from './apps';

export type Run = { status: string; networkAvailable?: boolean | null; retryIds: string[]; run: null | { id: string; action: string; rows: { id: string; installed: string; outcome: string; operationCode: number | null; listCode: number | null }[] } };
const good = ['Verified', 'AlreadySatisfied', 'Checked', 'RestartRequired'];
const waiting = ['Pending', 'Working'];

// One strip for the current or latest package operation. It stays out of the way when there is nothing to report.
export function RunStrip({ run, running, limited, rtl, t, name, retryIds, setRetry, retry, blocked, dismiss }: {
  run: Run; running: boolean; limited: boolean; rtl: boolean; t: Translate; name: (id: string) => string;
  retryIds: string[]; setRetry: (ids: string[]) => void; retry: () => void; blocked: boolean; dismiss: () => void;
}) {
  const [open, setOpen] = useState(false);
  if (run.status === 'WingetRunUnreadable') return <div className="run-strip" data-state="warn" role="status"><div className="run-head"><TriangleAlert size={18} aria-hidden="true" /><strong>{t(run.status)}</strong></div></div>;
  if (!run.run) return null;
  const rows = run.run.rows;
  const passed = rows.filter(row => good.includes(row.outcome)).length;
  const finished = rows.filter(row => !waiting.includes(row.outcome)).length;
  const current = running ? rows.find(row => row.outcome === 'Working') : undefined;
  const state = running ? 'running' : passed === rows.length ? 'good' : 'warn';
  const Icon = running ? LoaderCircle : state === 'good' ? Check : TriangleAlert;
  return <section className="run-strip" data-state={state} aria-label={t('WingetRunHeading')}>
    {running && !limited && <BorderBeam size={90} duration={5} colorFrom="#ffda45" colorTo="#ff9d2e" />}
    <div className="run-head">
      <Icon size={18} className={running ? 'animate-spin' : ''} aria-hidden="true" />
      <div role="status"><strong>{t(`WingetRunAction${run.run.action}`)}</strong>
        <small>{running
          ? <>{current && <><bdi>{name(current.id)}</bdi> · </>}{rtl ? `${finished} من ${rows.length}` : `${finished} of ${rows.length}`}</>
          : rtl ? `نجح ${passed} من ${rows.length}` : `${passed} of ${rows.length} succeeded`}</small></div>
      <button className="quiet" aria-expanded={open} onClick={() => setOpen(!open)}>{rtl ? 'التفاصيل' : 'Details'}<ChevronDown size={15} aria-hidden="true" /></button>
      {!running && <button className="quiet" aria-label={rtl ? 'إخفاء' : 'Dismiss'} onClick={dismiss}><X size={15} aria-hidden="true" /></button>}
    </div>
    <div className="run-bar" aria-hidden="true"><i style={{ width: `${finished / Math.max(rows.length, 1) * 100}%` }} /></div>
    <Reveal show={open} className="run-detail">
      {!running && <p>{t(run.status)}</p>}
      <ul className="results-list">{rows.map(row => {
        const outcome = !running && waiting.includes(row.outcome) ? 'Incomplete' : row.outcome;
        const RowIcon = good.includes(outcome) ? Check : waiting.includes(outcome) ? Clock : TriangleAlert;
        return <li key={row.id} data-ok={good.includes(outcome)}>
          {!running && run.retryIds.includes(row.id)
            ? <Checkbox aria-label={`${t('WingetRetry')} ${name(row.id)}`} checked={retryIds.includes(row.id)} onCheckedChange={() => setRetry(retryIds.includes(row.id) ? retryIds.filter(id => id !== row.id) : [...retryIds, row.id])} />
            : <RowIcon size={15} aria-hidden="true" />}
          <div><bdi>{name(row.id)}</bdi><small>{t(`WingetOutcome${outcome}`)} · {t(`WingetInstalled${row.installed}`)}</small></div>
          {!!row.operationCode && <code dir="ltr">{row.operationCode}</code>}
        </li>;
      })}</ul>
      {!!run.retryIds.length && !running && <button className="secondary" disabled={!retryIds.length || blocked} onClick={retry}>{t('WingetRetry')}</button>}
    </Reveal>
  </section>;
}

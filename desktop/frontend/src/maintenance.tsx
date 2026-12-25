import './maintenance.css';
import './health.css';
import { useRef, useState } from 'react';
import { motion } from 'motion/react';
import { CleanSpace } from './clean-space';
import { FixProblem } from './fix-problem';
import { MemoryUse } from './memory-use';
import { StartupApps } from './startup-apps';

export type View = 'space' | 'memory' | 'startup' | 'fix';
export type Say = (en: string, ar: string) => string;
const views: [View, string, string][] = [['space', 'Free up space', 'وفّر مساحة'], ['memory', 'Memory', 'الرام'], ['startup', 'Startup apps', 'برامج بدء التشغيل'], ['fix', 'Fix a problem', 'حل مشكلة']];

export function Maintenance({ locale, active, go }: { locale: 'en' | 'ar'; active: boolean; go: (tab: string) => void }) {
  const rtl = locale === 'ar';
  const say: Say = (en, ar) => rtl ? ar : en;
  const [view, setView] = useState<View>('space');
  const [seen, setSeen] = useState<View[]>(['space']);
  // Only one job talks to Windows at a time, whichever part of the page started it.
  const [busy, setBusy] = useState(false);
  const top = useRef<HTMLElement>(null);
  function show(next: View) {
    setView(next);
    setSeen(list => list.includes(next) ? list : [...list, next]);
    top.current?.scrollTo({ top: 0 });
  }
  const shared = { rtl, say, busy, setBusy, show, go };
  return <section ref={top} className="care-page"><div className="apps-workspace care-workspace">
    <div className="work-heading"><div><h1>{say('Cleanup & maintenance', 'التنظيف والصيانة')}</h1>
      <p>{say('Free up space, see what fills memory, choose what starts with Windows, or fix something that broke.', 'فضّي مساحة، شوف مين ماكل الرام، اختر وش يشتغل مع Windows، أو صلّح شي تعطّل.')}</p></div>
      <div className="health-switch" role="tablist" aria-label={say('Cleanup & maintenance', 'التنظيف والصيانة')}>
        {views.map(([key, en, ar]) => <button key={key} type="button" role="tab" aria-selected={view === key} aria-pressed={view === key} data-view={key} onClick={() => show(key)}>
          {view === key && <motion.span layoutId="care-view" className="pill-glide" transition={{ type: 'spring', stiffness: 420, damping: 34 }} />}
          <span>{say(en, ar)}</span></button>)}
      </div></div>
    <div hidden={view !== 'space'}><CleanSpace {...shared} active={active && view === 'space'} /></div>
    {seen.includes('memory') && <div hidden={view !== 'memory'}><MemoryUse {...shared} active={active && view === 'memory'} /></div>}
    {seen.includes('startup') && <div hidden={view !== 'startup'}><StartupApps {...shared} active={active && view === 'startup'} /></div>}
    {seen.includes('fix') && <div hidden={view !== 'fix'}><FixProblem {...shared} /></div>}
  </div></section>;
}

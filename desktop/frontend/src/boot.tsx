import { useEffect, useState, useSyncExternalStore, type CSSProperties } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { Activity, Cpu, HeartPulse, RefreshCw, Rocket, SlidersHorizontal, type LucideIcon } from 'lucide-react';
import { warm } from './bridge';
import { Progress } from './components/progress';
import './boot.css';

type Stage = { id: string; Icon: LucideIcon; name: [string, string]; reads: [action: string, value?: string][] };
// Every slow read a page would otherwise make on its first visit. None of them changes Windows.
const stages: Stage[] = [
  { id: 'live', Icon: Activity, name: ['Live readings', 'القراءات الحية'], reads: [['resourceSample']] },
  { id: 'parts', Icon: Cpu, name: ['Hardware', 'قطع الجهاز'], reads: [['overviewRead', 'hardware'], ['overviewRead', 'windows'], ['overviewRead', 'registry'], ['overviewRead', 'firmware']] },
  { id: 'health', Icon: HeartPulse, name: ['PC check', 'فحص الأخطاء'], reads: [['healthRead']] },
  { id: 'tweaks', Icon: SlidersHorizontal, name: ['Tweaks', 'التعديلات'], reads: [['tweaksCatalog'], ['tweakStates']] },
  { id: 'startup', Icon: Rocket, name: ['Startup apps', 'برامج البدء'], reads: [['startupList']] },
  { id: 'updates', Icon: RefreshCw, name: ['Updates', 'التحديثات'], reads: [['updateState'], ['systemHistory'], ['systemFeatures']] },
];
let done: readonly string[] = [];
let begun = false;
const listeners = new Set<() => void>();
const watch = (listener: () => void) => { listeners.add(listener); return () => { listeners.delete(listener); }; };

// Runs once, right after the language and the catalog arrive.
export function beginLoading() {
  if (begun) return;
  begun = true;
  for (const stage of stages)
    void Promise.allSettled(stage.reads.map(([action, value]) => warm(action, value))).then(() => {
      done = [...done, stage.id];
      listeners.forEach(listener => listener());
    });
}

// A fixed scatter, so nothing jumps between runs.
const sparks = Array.from({ length: 12 }, (_, index) => ({ '--x': `${(index * 67) % 200 - 100}px`, '--d': `${(index * .37) % 2.6}s`, '--s': 2 + index % 3 + 'px' }) as CSSProperties);

// Closes when everything has been read. A slow PC gets in after 15 seconds, and a click or key opens Barq at once.
export function BootScreen({ intro, limited, close, rtl, failed }: { intro: number; limited: boolean; close: () => void; rtl: boolean; failed: boolean }) {
  const finished = useSyncExternalStore(watch, () => done);
  const ready = finished.length === stages.length || failed;
  const share = ready ? 1 : finished.length / stages.length;
  const current = stages.find(stage => !finished.includes(stage.id));
  const [shown, setShown] = useState(false);
  useEffect(() => {
    if (!intro) { setShown(false); return; }
    const least = window.setTimeout(() => setShown(true), limited ? 300 : 1600);
    const most = window.setTimeout(close, 15000);
    const dismiss = (event: KeyboardEvent) => { event.preventDefault(); event.stopPropagation(); close(); };
    window.addEventListener('keydown', dismiss, true);
    window.addEventListener('pointerdown', close);
    return () => { clearTimeout(least); clearTimeout(most); window.removeEventListener('keydown', dismiss, true); window.removeEventListener('pointerdown', close); };
  }, [intro]);
  useEffect(() => { if (intro && shown && ready) { const timer = window.setTimeout(close, limited ? 0 : 520); return () => clearTimeout(timer); } }, [intro, shown, ready]);
  const pick = (pair: [string, string]) => pair[rtl ? 1 : 0];
  return <AnimatePresence>{intro > 0 && <motion.div key={intro} className="barq-intro" data-ready={ready || undefined} role="status" dir={rtl ? 'rtl' : 'ltr'}
    exit={{ opacity: 0 }} transition={{ duration: limited ? 0 : .42, ease: 'easeInOut' }}>
    <i className="boot-glow" aria-hidden="true" />
    <div className="boot-mark">
      <span className="boot-ring" aria-hidden="true" /><span className="boot-ring" aria-hidden="true" />
      <div className="boot-sparks" aria-hidden="true">{sparks.map((style, index) => <i key={index} style={style} />)}</div>
      {/* Turning rings and icons are plain CSS on their own layers. They keep moving while Barq builds its pages. */}
      <ul className="boot-stages">{stages.map(({ id, Icon, name }, index) => {
        const angle = index * 360 / stages.length;
        return <li key={id} data-done={finished.includes(id) || undefined} style={{ transform: `rotate(${angle}deg) translateY(-118px) rotate(${-angle}deg)` }}>
          <span title={pick(name)}><Icon aria-hidden="true" /></span></li>;
      })}</ul>
      <div className="boot-logo" aria-hidden="true">
        <img src="/Barq.svg" alt="" />
        {/* The bright bolt rises behind a window as the readings arrive. */}
        <div className="boot-fill" style={{ transform: `translateY(${(1 - share) * 100}%)` }}><img src="/Barq.svg" alt="" style={{ transform: `translateY(${(share - 1) * 100}%)` }} /></div>
        <i className="boot-shine" />
      </div>
    </div>
    <strong className="boot-name" dir="ltr">Barq</strong>
    <div className="boot-now"><AnimatePresence mode="popLayout" initial={false}><motion.span key={ready ? 'ready' : current?.id} initial={limited ? false : { opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }}
      exit={limited ? undefined : { opacity: 0, y: -12 }} transition={{ duration: .22 }}>{ready ? pick(['Ready', 'جاهز']) : current && pick(current.name)}</motion.span></AnimatePresence></div>
    <Progress className="boot-bar" value={Math.max(4, share * 100)} aria-label={pick(['Loading', 'جارٍ التحميل'])} />
    <p><bdi dir="ltr">{finished.length}/{stages.length}</bdi> · {pick(['Click to skip', 'اضغط للتخطّي'])}</p>
  </motion.div>}</AnimatePresence>;
}

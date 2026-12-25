import { useEffect, useState, useSyncExternalStore } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { Activity, Check, Cpu, HeartPulse, RefreshCw, Rocket, SlidersHorizontal, type LucideIcon } from 'lucide-react';
import { warm } from './bridge';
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

const bolt = 'M12 4H34C47 4 47 18 36 23C46 28 39 44 26 44H3L12 4ZM19 12H34L24 21H33L12 38L19 26H12L19 12Z';

// Closes when everything has been read. A slow PC gets in after 15 seconds, and a click or key opens Barq at once.
export function BootScreen({ intro, limited, close, rtl, failed }: { intro: number; limited: boolean; close: () => void; rtl: boolean; failed: boolean }) {
  const finished = useSyncExternalStore(watch, () => done);
  const ready = finished.length === stages.length || failed;
  const share = Math.max(.06, finished.length / stages.length);
  const [shown, setShown] = useState(false);
  useEffect(() => {
    if (!intro) { setShown(false); return; }
    const least = window.setTimeout(() => setShown(true), limited ? 300 : 1100);
    const most = window.setTimeout(close, 15000);
    const dismiss = (event: KeyboardEvent) => { event.preventDefault(); event.stopPropagation(); close(); };
    window.addEventListener('keydown', dismiss, true);
    window.addEventListener('pointerdown', close);
    return () => { clearTimeout(least); clearTimeout(most); window.removeEventListener('keydown', dismiss, true); window.removeEventListener('pointerdown', close); };
  }, [intro]);
  useEffect(() => { if (intro && shown && ready) { const timer = window.setTimeout(close, limited ? 0 : 350); return () => clearTimeout(timer); } }, [intro, shown, ready]);
  const pick = (pair: [string, string]) => pair[rtl ? 1 : 0];
  return <AnimatePresence>{intro > 0 && <motion.div key={intro} className="barq-intro" data-ready={ready || undefined} role="status" dir={rtl ? 'rtl' : 'ltr'}
    exit={limited ? { opacity: 0 } : { opacity: 0, scale: 1.12 }} transition={{ duration: limited ? 0 : .32, ease: [.6, 0, .8, .3] }}>
    <div className="boot-mark">
      <span className="boot-ring" aria-hidden="true" /><span className="boot-ring" aria-hidden="true" />
      <svg viewBox="0 0 48 48" width="116" height="116" aria-hidden="true">
        <defs><clipPath id="boot-bolt"><path d={bolt} clipRule="evenodd" /></clipPath></defs>
        <path d={bolt} fillRule="evenodd" className="boot-empty" />
        <g clipPath="url(#boot-bolt)">
          <motion.g initial={{ y: 48 }} animate={{ y: 48 - 48 * share }} transition={{ type: 'spring', stiffness: 60, damping: 16 }}>
            <path className="boot-wave" d="M-48 3C-42 -1 -30 -1 -24 3S-6 7 0 3S18 -1 24 3S42 7 48 3S66 -1 72 3S90 7 96 3V60H-48Z" />
          </motion.g>
        </g>
      </svg>
    </div>
    <strong className="boot-name" dir="ltr">Barq</strong>
    <ul className="boot-stages">{stages.map(({ id, Icon, name }) => {
      const read = finished.includes(id);
      return <li key={id} data-done={read || undefined}><span>{read
        ? <motion.i key="done" initial={limited ? false : { scale: 0 }} animate={{ scale: 1 }} transition={{ type: 'spring', stiffness: 500, damping: 18 }}><Check aria-hidden="true" /></motion.i>
        : <Icon aria-hidden="true" />}</span>{pick(name)}</li>;
    })}</ul>
    <p>{pick(ready ? ['Ready', 'جاهز'] : ['Reading your PC. Click to skip.', 'أقرأ جهازك. اضغط للدخول على طول.'])}</p>
  </motion.div>}</AnimatePresence>;
}

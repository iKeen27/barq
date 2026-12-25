import { useContext, useEffect, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { LimitedMotion } from './display';
import './scan-scene.css';

// A drawing of the work, not a progress bar. Windows does not say how far a check has come, so no number is invented.
export function ScanScene({ kind, steps }: { kind: 'board' | 'disk'; steps: string[] }) {
  const limited = useContext(LimitedMotion);
  const [step, setStep] = useState(0);
  useEffect(() => {
    const timer = window.setInterval(() => setStep(value => (value + 1) % steps.length), 1100);
    return () => window.clearInterval(timer);
  }, [steps.length]);
  return <motion.div className="scan-scene" data-kind={kind} initial={limited ? false : { opacity: 0, y: 14 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }}>
    <div className="scan-stage" dir="ltr" aria-hidden="true">
      {kind === 'board' ? <Board /> : <Blocks />}
      <i className="scan-beam" />
    </div>
    <div className="scan-words"><AnimatePresence mode="wait" initial={false}>
      <motion.span key={step} initial={limited ? false : { opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} exit={limited ? undefined : { opacity: 0, y: -10 }} transition={{ duration: .2 }}>{steps[step]}</motion.span>
    </AnimatePresence></div>
  </motion.div>;
}

// Each part lights up as the beam reaches it. --x is its place across the drawing.
const part = (x: number) => ({ '--x': x / 420 }) as React.CSSProperties;
function Board() {
  return <svg viewBox="0 0 420 210">
    <rect x="4" y="4" width="412" height="202" rx="16" className="pcb" />
    <g className="traces"><path d="M168 70H228M168 86H228M168 102H228" /><path d="M118 126V152H60M134 126V160" /><path d="M250 118V146H330V120" /><path d="M46 70H88M46 86H88" /></g>
    <g className="part" style={part(34)}><rect x="18" y="38" width="28" height="70" rx="4" /><path d="M24 50H40M24 62H40M24 74H40M24 86H40" /></g>
    <g className="part" style={part(128)}><rect x="88" y="46" width="80" height="80" rx="8" /><rect x="106" y="64" width="44" height="44" rx="4" /><path d="M100 40V46M116 40V46M132 40V46M148 40V46M100 126V132M116 126V132M132 126V132M148 126V132" /></g>
    {[228, 242, 256, 270].map(x => <g key={x} className="part" style={part(x)}><rect x={x} y="36" width="9" height="82" rx="2" /><path d={`M${x + 4.5} 44V110`} strokeDasharray="7 5" /></g>)}
    <g className="part" style={part(330)}><rect x="304" y="40" width="92" height="26" rx="4" /><circle cx="386" cy="53" r="4" /><path d="M312 48H340V58H312ZM346 48H372V58H346Z" /></g>
    <g className="part" style={part(350)}><circle cx="350" cy="98" r="22" /><path className="fan" d="M350 98C350 86 360 82 366 86C364 94 358 98 350 98ZM350 98C362 98 366 108 362 114C354 112 350 106 350 98ZM350 98C350 110 340 114 334 110C336 102 342 98 350 98ZM350 98C338 98 334 88 338 82C346 84 350 90 350 98Z" /></g>
    <g className="part" style={part(200)}><rect x="42" y="146" width="292" height="42" rx="7" /><circle cx="102" cy="167" r="14" /><circle cx="188" cy="167" r="14" /><circle cx="274" cy="167" r="14" /><path d="M58 188V194H168V188" /></g>
  </svg>;
}
function Blocks() {
  return <div className="disk-blocks">{Array.from({ length: 84 }, (_, index) => {
    const column = index % 14;
    // A fixed pattern, so the drawing looks scattered but never changes between runs.
    const junk = (index * 7 + column * 5) % 11 < 3;
    return <i key={index} data-junk={junk || undefined} style={{ '--x': (column + .5) / 14 } as React.CSSProperties} />;
  })}</div>;
}

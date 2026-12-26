import { useContext, useEffect, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { Archive, Check, FileClock, FileCog, FileText, FileWarning, Film, Image, Sparkles, Trash2, type LucideIcon } from 'lucide-react';
import { LimitedMotion } from './display';
import { Progress } from './components/progress';
import './scan-scene.css';

// A drawing of the work, not a progress bar. Windows does not say how far a check has come, so no number is invented.
export function ScanScene({ kind, steps, title, share }: { kind: 'board' | 'disk' | 'wipe'; steps: string[]; title?: string; share?: number }) {
  const limited = useContext(LimitedMotion);
  const [turn, setStep] = useState(0);
  const step = turn % steps.length;
  useEffect(() => {
    const timer = window.setInterval(() => setStep(value => value + 1), 1100);
    return () => window.clearInterval(timer);
  }, []);
  return <motion.div className="scan-scene" data-kind={kind} initial={limited ? false : { opacity: 0, y: 14 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }}>
    {title && <h2 className="scan-title">{title}</h2>}
    <div className="scan-stage" dir="ltr" aria-hidden="true">
      {kind === 'board' ? <><Board /><i className="scan-beam" /></> : <><Belt wipe={kind === 'wipe'} /><Belt after wipe={kind === 'wipe'} />
        <div className="belt-gate"><i /><i /><b>{kind === 'wipe' ? <Trash2 /> : <Sparkles />}</b></div></>}
    </div>
    <div className="scan-words"><AnimatePresence mode="wait" initial={false}>
      <motion.span key={steps[step]} initial={limited ? false : { opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} exit={limited ? undefined : { opacity: 0, y: -10 }} transition={{ duration: .2 }}>{steps[step]}</motion.span>
    </AnimatePresence></div>
    {share != null && <Progress className="scan-progress" value={share * 100} />}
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
// Files ride through a gate. The same belt is drawn twice, before and after the gate, so nothing has to be timed by code:
// after it, leftovers glow and your files get a tick. While cleaning, leftovers come out as dust.
const files: [LucideIcon, string, boolean][] = [[FileText, 'doc', false], [FileClock, 'tmp', true], [Image, 'png', false], [FileCog, 'cache', true], [FileClock, 'tmp', true], [Film, 'mp4', false], [FileWarning, 'dmp', true], [FileText, 'doc', false], [FileCog, 'cache', true], [Archive, 'log', true]];
function Belt({ after, wipe }: { after?: boolean; wipe?: boolean }) {
  const list = wipe ? files.filter(file => file[2]) : files;
  const cards = [...list, ...list, ...(wipe ? list : [])];
  return <div className="belt-half" data-after={after || undefined}><div className="belt" style={{ '--n': list.length } as React.CSSProperties}>
    {cards.map(([Icon, type, junk], index) => <span key={index} data-junk={junk || undefined}>
      {after && wipe ? <i className="dust">{[0, 1, 2, 3, 4, 5, 6, 7, 8].map(dot => <b key={dot} style={{ '--a': dot } as React.CSSProperties} />)}</i> : <>
        <Icon />{type}{after && !junk && <em><Check /></em>}</>}
    </span>)}
  </div></div>;
}

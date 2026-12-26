import { useEffect, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { CircleAlert, CircleCheck, History, ShieldPlus } from 'lucide-react';
import { native } from './bridge';
import { atLeast } from './display';
import { AlertDialog, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';
import './restore-point.css';

type State = { on: boolean; blocked: boolean; made: string | null };
type Phase = 'ask' | 'work' | 'Created' | 'Cancelled' | 'Policy' | 'NotKept' | 'Unsupported' | 'ServiceOff' | 'Failed';
const answers: Partial<Record<Phase, [string, string]>> = {
  Created: ['Restore point saved', 'انحفظت نقطة الاستعادة'], Cancelled: ['Cancelled. Nothing changed.', 'أُلغيت. ما تغيّر شي.'],
  Policy: ['A policy on this PC blocks restore points.', 'فيه سياسة في الجهاز تمنع نقاط الاستعادة.'],
  NotKept: ['Windows did not keep the point. Check the free space on the Windows drive.', 'Windows ما احتفظ بالنقطة. شيّك المساحة الفاضية في قرص Windows.'],
  Unsupported: ['This version of Windows has no restore points.', 'نسخة Windows هذي ما فيها نقاط استعادة.'],
  ServiceOff: ['The Volume Shadow Copy service is disabled. Set it to Manual in Services, then try again.', 'خدمة Volume Shadow Copy معطّلة. خلّها Manual من نافذة الخدمات ثم جرّب.'],
  Failed: ['It did not work. Open System Protection and create the point there.', 'ما ضبطت. افتح «حماية النظام» وسوّ النقطة من هناك.'],
};

// One button that is always in reach. The answer comes from the list Windows keeps, not from the command alone.
export function RestorePoint({ rtl }: { rtl: boolean }) {
  const say = (en: string, ar: string) => rtl ? ar : en;
  const [open, setOpen] = useState(false);
  const [state, setState] = useState<State>();
  const [phase, setPhase] = useState<Phase>('ask');
  const read = () => native<State>('restorePointState').then(setState).catch(() => { /* The button still works without the hint */ });
  useEffect(() => { if (open) { setPhase('ask'); void read(); } }, [open]);
  async function create() {
    setPhase('work');
    let answer: Phase = 'Failed';
    try { answer = await atLeast(1800, native<Phase>('restorePointRun')); } catch { /* Failed */ }
    setPhase(answer);
    void read();
  }
  const working = phase === 'work', done = phase === 'Created', answer = answers[phase];
  const title = say('Restore point', 'نقطة استعادة');
  return <>
    <button type="button" className="lang-toggle restore-trigger" title={title} aria-label={title} onClick={() => setOpen(true)}>
      <ShieldPlus className="size-4 shrink-0" aria-hidden="true" /><span className="lang-label">{title}</span></button>
    <AlertDialog open={open} onOpenChange={next => { if (!working) setOpen(next); }}>
      <AlertDialogContent dir={rtl ? 'rtl' : 'ltr'} className="care-dialog restore-dialog" data-phase={phase}>
        <div className="restore-orb" aria-hidden="true"><i /><i /><i />
          <AnimatePresence mode="popLayout" initial={false}><motion.span key={done ? 'done' : answer ? 'no' : 'ask'} initial={{ scale: .3, opacity: 0, rotate: -40 }} animate={{ scale: 1, opacity: 1, rotate: 0 }} exit={{ scale: .3, opacity: 0 }}
            transition={{ type: 'spring', stiffness: 300, damping: 18 }}>{done ? <CircleCheck /> : answer ? <CircleAlert /> : <ShieldPlus />}</motion.span></AnimatePresence></div>
        <AlertDialogHeader><AlertDialogTitle role={answer ? 'status' : undefined}>{working ? say('Saving a restore point…', 'أحفظ نقطة استعادة…') : answer ? answer[rtl ? 1 : 0] : say('Save a restore point?', 'نحفظ نقطة استعادة؟')}</AlertDialogTitle>
          <AlertDialogDescription>{working ? say('This can take a minute. Keep the PC on.', 'ممكن تاخذ دقيقة. خلّ الجهاز شغّال.')
            : done ? say('If something goes wrong, open the restore window, pick the point named Barq and Windows goes back to it.', 'لو تعطّل شي، افتح نافذة الاستعادة واختر النقطة اللي اسمها Barq، ويرجع Windows لها.')
            : answer ? say('Your files and settings are as they were.', 'ملفاتك وإعداداتك زي ما هي.')
            : say('Windows keeps a copy of system files, drivers and settings as they are now. It does not copy your photos or games. Windows asks for administrator permission.', 'Windows يحتفظ بنسخة من ملفات النظام والتعريفات والإعدادات بحالتها الحين. ما ينسخ صورك ولا ألعابك. Windows بيطلب صلاحية المسؤول.')}</AlertDialogDescription></AlertDialogHeader>
        {phase === 'ask' && state && <p className="restore-note">{state.blocked ? answers.Policy![rtl ? 1 : 0] : !state.on ? say('System protection is off here. Barq turns it on for the Windows drive first, and it uses a little space.', 'حماية النظام مطفية عندك. برق بيشغّلها على قرص Windows أول، وتاخذ شوية مساحة.')
          : state.made ? <>{say('Last one Barq saved:', 'آخر نقطة حفظها برق:')} <bdi>{new Date(state.made).toLocaleString(rtl ? 'ar-SA-u-ca-gregory-nu-latn' : 'en', { dateStyle: 'medium', timeStyle: 'short' })}</bdi></> : say('Barq has not saved one on this PC yet.', 'برق ما حفظ نقطة في هذا الجهاز للحين.')}</p>}
        <AlertDialogFooter>
          {!working && <button type="button" className="quiet" onClick={() => void native('systemPanel', phase === 'Failed' || phase === 'NotKept' ? 'Protection' : 'Restore').catch(() => {})}><History className="size-4" aria-hidden="true" />{phase === 'Failed' || phase === 'NotKept' ? say('System Protection', 'حماية النظام') : say('Go back to a point', 'ارجع لنقطة سابقة')}</button>}
          {!working && <button type="button" className={answer ? 'primary' : 'secondary'} onClick={() => setOpen(false)}>{answer ? say('Done', 'تمام') : say('Not now', 'مو الحين')}</button>}
          {phase === 'ask' && <button type="button" className="primary shimmer" autoFocus disabled={state?.blocked} onClick={() => void create()}><ShieldPlus className="size-4" aria-hidden="true" />{say('Save it', 'احفظها')}</button>}
        </AlertDialogFooter>
      </AlertDialogContent>
    </AlertDialog>
  </>;
}

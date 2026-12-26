import { useEffect, useState } from 'react';
import { motion } from 'motion/react';
import { AppWindow, Check, LoaderCircle, MemoryStick, RefreshCw, X } from 'lucide-react';
import { native } from './bridge';
import { atLeast } from './display';
import { Skeleton } from './components/skeleton';
import type { Say } from './maintenance';
import { size } from './clean-space';
import { NumberTicker } from './components/number-ticker';
import { ProgressRing } from './components/progress-ring';

type Program = { path: string; name: string; bytes: number; count: number; closable: boolean; system: boolean; picture?: string | null };
type Reading = { total: number; available: number; items: Program[] };

export function MemoryUse({ rtl, say, busy, setBusy, active }: { rtl: boolean; say: Say; busy: boolean; setBusy: (busy: boolean) => void; active: boolean }) {
  const [reading, setReading] = useState<Reading>();
  const [failed, setFailed] = useState(false);
  const [asking, setAsking] = useState<string>();
  const [working, setWorking] = useState<string>();
  const [refreshing, setRefreshing] = useState(active);
  const [updated, setUpdated] = useState<{ at: Date; change: number }>();
  const [notice, setNotice] = useState<{ ok: boolean; text: string }>();
  async function read(wait = 1100) {
    setFailed(false); setRefreshing(true);
    try {
      const next = await atLeast(wait, native<Reading>('memoryRead'));
      setUpdated({ at: new Date(), change: reading ? next.available - reading.available : 0 });
      setReading(next);
      return next;
    } catch { setFailed(true); } finally { setRefreshing(false); }
  }
  useEffect(() => { if (active) { setAsking(undefined); setNotice(undefined); void read(0); } }, [active]);
  async function closeProgram(program: Program) {
    setAsking(undefined); setNotice(undefined); setBusy(true); setWorking(program.path);
    let status = 'Failed';
    try { status = await native<string>('memoryClose', program.path); } catch { /* The new list shows what is still open. */ }
    const before = reading?.available;
    const next = await read();
    const freed = before != null && next ? next.available - before : 0;
    const name = `\u2068${program.name}\u2069`;
    setNotice(status === 'Closed' ? { ok: true, text: freed > 0 ? say(`${name} is closed. ${size(freed, rtl)} more is free now.`, `تقفّل ${name}. زاد الفاضي ${size(freed, rtl)}.`) : say(`${name} is closed.`, `تقفّل ${name}.`) }
      : status === 'StillOpen' ? { ok: false, text: say(`${name} is still open. It may be asking to save, or it stays near the clock.`, `${name} لسه مفتوح. ممكن ينتظرك تحفظ شغلك، أو يبقى شغّال جنب الساعة.`) }
      : { ok: false, text: say(`Could not close ${name}.`, `ما قدرنا نقفل ${name}.`) });
    setWorking(undefined); setBusy(false);
  }
  const used = reading ? Math.round(100 * (1 - reading.available / reading.total)) : 0;
  const most = reading?.items[0]?.bytes || 1;
  return <div className="memory-page" data-reading={refreshing || undefined} aria-busy={refreshing}>
    <div className="drive-hero" data-tight={used >= 85 || undefined}>
      <ProgressRing value={used / 100} size={64} stroke={6}><MemoryStick className="size-6" /></ProgressRing>
      <div className="drive-body" role="status"><h2>{failed ? say('Could not read memory', 'تعذّرت قراءة الرام') : !reading ? say('Reading…', 'جارٍ القراءة…') : <><bdi dir="ltr"><NumberTicker value={used} />%</bdi> <small>{say('of memory is in use', 'من الرام مستخدم')}</small></>}</h2>
        <p>{reading && (used >= 85 ? say(`${size(reading.available, rtl)} is left. Close what you do not need before you play.`, `باقي ${size(reading.available, rtl)}. اقفل اللي ما تحتاجه قبل اللعب.`)
          : say(`${size(reading.available, rtl)} is free. There is nothing to fix here.`, `فاضي ${size(reading.available, rtl)}. رامك مرتاح وما يحتاج شي.`))}</p>
        {updated && !refreshing && <motion.small key={updated.at.getTime()} className="memory-fresh" initial={{ opacity: 0, y: 6 }} animate={{ opacity: 1, y: 0 }}><Check className="size-3.5" aria-hidden="true" />{say('Updated', 'تحدّثت')} <bdi dir="ltr">{updated.at.toLocaleTimeString('en', { hour: 'numeric', minute: '2-digit', second: '2-digit' })}</bdi>{Math.abs(updated.change) > 50 * 2 ** 20 && <> · {updated.change > 0 ? say(`${size(updated.change, rtl)} more free`, `زاد الفاضي ${size(updated.change, rtl)}`) : say(`${size(-updated.change, rtl)} less free`, `نقص الفاضي ${size(-updated.change, rtl)}`)}</>}</motion.small>}</div>
      <button type="button" className="secondary" disabled={busy || refreshing} onClick={() => { setNotice(undefined); void read(); }}><RefreshCw className={`size-4 ${refreshing ? 'animate-spin' : ''}`} aria-hidden="true" />{refreshing ? say('Reading…', 'أقرأ الرام…') : say('Refresh', 'حدّث')}</button>
    </div>
    {notice && <p className="memory-notice" role={notice.ok ? 'status' : 'alert'}>{notice.text}</p>}
    {reading && <section className="space-group"><header><h2>{say('What is using it', 'مين ماكل الرام')}</h2></header>
      <ul className="stagger">{reading.items.map(program => <motion.li layout="position" transition={{ type: 'spring', stiffness: 380, damping: 34 }} key={program.path} data-program={program.name}><div className="startup-row memory-row">
        <span className="space-icon">{program.picture ? <img src={`data:image/png;base64,${program.picture}`} alt="" /> : <AppWindow className="size-5" aria-hidden="true" />}</span>
        <div className="space-text"><strong title={program.path}><bdi>{program.name}</bdi></strong>
          <div className="memory-bar" aria-hidden="true"><motion.i initial={{ scaleX: 0 }} animate={{ scaleX: program.bytes / most }} transition={{ duration: .6, ease: [.2, .8, .2, 1] }} /></div>
          {asking === program.path && <p role="alert">{/obs|streamlabs|meld/i.test(program.name) ? say('This can be recording or streaming right now. Close it?', 'ممكن يكون يبث أو يسجّل الحين. نقفله؟') : say('Save your work in it first. Close it?', 'احفظ شغلك فيه أول. نقفله؟')}</p>}</div>
        <bdi className="memory-size">{size(program.bytes, rtl)}</bdi>
        <div className="memory-act">{working === program.path ? <LoaderCircle className="size-5 animate-spin" aria-label={say('Closing', 'جارٍ الإغلاق')} />
          : asking === program.path ? <><button type="button" className="primary" onClick={() => void closeProgram(program)}>{say('Close it', 'اقفله')}</button><button type="button" className="quiet" onClick={() => setAsking(undefined)}>{say('Keep', 'خلّه')}</button></>
          : program.closable ? <button type="button" className="secondary" disabled={busy} onClick={() => setAsking(program.path)} aria-label={`${say('Close', 'اقفل')} ${program.name}`}><X className="size-4" aria-hidden="true" />{say('Close', 'اقفل')}</button>
          : <small>{program.system ? say('Windows part', 'جزء من Windows') : say('Runs in the background', 'يشتغل بالخلفية')}</small>}</div>
      </div></motion.li>)}</ul></section>}
    {!reading && !failed && <ul className="space-skeletons">{[0, 1, 2, 3].map(key => <li key={key}><Skeleton className="memory-skeleton" /></li>)}</ul>}
    <details className="memory-myth"><summary>{say('Why is there no “RAM boost” button?', 'ليه ما فيه زر «Boost للرام»؟')}</summary>
      <p>{say('Those buttons push programs out of memory so the free number looks bigger. Programs then read everything back from the disk, which can cause stutter. Windows already gives cached memory to a game when it asks for it. Closing a program you do not need is what really helps.',
        'هذي الأزرار تطرد البرامج من الرام عشان رقم الفاضي يكبر. بعدها البرامج ترجع تقرأ كل شي من القرص، وهذا ممكن يسبب تقطيع. وWindows أصلًا يعطي اللعبة الرام المحجوز للكاش أول ما تطلبه. اللي يفيد فعلًا هو تقفل برنامج ما تحتاجه.')}</p></details>
  </div>;
}

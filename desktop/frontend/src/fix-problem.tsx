import { useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { ArrowUpRight, Check, Clock3, FileWarning, Gamepad2, HardDrive, LoaderCircle, PanelBottom, Play, Printer, RefreshCw, RotateCcw, Search, ShieldCheck, ShoppingBag, Snail, TriangleAlert, Volume2, WifiOff } from 'lucide-react';
import { native } from './bridge';
import { Confirm } from './care-dialog';
import type { Say, View } from './maintenance';

type Pair = [string, string];
type Run = { repair?: string; console?: string; explorer?: true; panel?: string; page?: string; tab?: string; view?: View };
type Step = Run & { title: Pair; text: Pair; time?: Pair; admin?: true; restart?: true; loses?: Pair };
type Problem = { id: string; Icon: typeof Clock3; title: Pair; steps: Step[] };

const seconds: Pair = ['Seconds', 'ثواني'];
const minutes = (range: string): Pair => [`${range} min`, `${range} دقيقة`];
const repairFiles: Step = { console: 'RepairWindows', title: ['Repair damaged Windows files', 'صلّح ملفات Windows التالفة'], text: ['Runs DISM, then SFC, in a window you can watch. Leave it open until both finish.', 'يشغّل DISM ثم SFC في نافذة تشوفها. خلها مفتوحة إلين يخلصون.'], time: minutes('10–40'), admin: true };
const health: Step = { tab: 'HealthTab', title: ['Check the PC first', 'افحص الجهاز أول'], text: ['Finds a slow drive, low space, old drivers, a wrong refresh rate and memory running slow.', 'يكشف القرص البطيء، وقلة المساحة، والتعريفات القديمة، والتردد الغلط، والرام البطيئة.'], time: seconds };
// Steps go from the gentlest to the strongest. The first one is enough most of the time.
const problems: Problem[] = [
  { id: 'net', Icon: WifiOff, title: ['No internet', 'النت ما يشتغل'], steps: [
    { repair: 'NetRenew', title: ['Get a new network address', 'خذ عنوان شبكة جديد'], text: ['Clears saved site addresses and asks the router for a new address. The connection drops for a moment.', 'يمسح عناوين المواقع المحفوظة ويطلب عنوان جديد من الراوتر. النت يفصل لحظة.'], time: seconds, admin: true },
    { repair: 'NetReset', title: ['Reset Windows networking', 'اضبط شبكة Windows من جديد'], text: ['Fixes leftovers from a VPN or an antivirus. Barq saves your current addresses to a file first.', 'يصلّح بقايا VPN أو مكافح فيروسات. برق يحفظ عناوينك الحالية في ملف قبل.'], time: seconds, admin: true, restart: true, loses: ['An address you typed by hand, and VPN hooks', 'العنوان اللي كتبته يدويًا، وربط الـVPN'] },
    { panel: 'Network', title: ['Network reset in Windows', 'إعادة ضبط الشبكة من Windows'], text: ['The last resort. Windows reinstalls every network adapter.', 'آخر حل. Windows يعيد تثبيت كل كروت الشبكة.'], loses: ['VPN apps, and possibly saved Wi-Fi', 'برامج VPN، وممكن شبكات Wi-Fi المحفوظة'] }] },
  { id: 'sound', Icon: Volume2, title: ['No sound', 'ما فيه صوت'], steps: [
    { panel: 'Sound', title: ['Check the output device', 'تأكد من جهاز الصوت'], text: ['Windows often switches to the monitor or a controller by itself. Pick your headset and set it as default.', 'Windows كثير يحوّل للشاشة أو يد التحكم من نفسه. اختر سماعتك وخلها الافتراضية.'] },
    { repair: 'Sound', title: ['Restart Windows sound', 'أعد تشغيل صوت Windows'], text: ['Sound cuts out everywhere for a moment. Reopen a game that stays silent.', 'الصوت يقطع لحظة في كل شي. إذا اللعبة بقت بدون صوت سكّرها وافتحها.'], time: seconds, admin: true },
    { page: 'DeviceManager', title: ['Look at the sound driver', 'شيّك على تعريف الصوت'], text: ['A yellow mark next to the sound device means the driver needs a reinstall.', 'علامة صفراء جنب جهاز الصوت يعني التعريف يحتاج إعادة تثبيت.'] }] },
  { id: 'slow', Icon: Snail, title: ['The PC is slow', 'الجهاز بطيء'], steps: [health,
    { view: 'startup', title: ['Turn off what starts by itself', 'طفّ اللي يشتغل من نفسه'], text: ['The usual cause of a slow start.', 'السبب المعتاد لبطء الإقلاع.'] },
    { view: 'space', title: ['Free up space', 'فضّي مساحة'], text: ['Only helps when the Windows drive is nearly full.', 'يفرق فقط إذا قرص Windows قريب يمتلي.'] }] },
  { id: 'stutter', Icon: Gamepad2, title: ['Games stutter', 'الألعاب تقطّع'], steps: [health,
    { view: 'space', title: ['Clear the shader cache', 'امسح كاش الشيدر'], text: ['Only if it started after a driver or game update. Tick “Game shader cache”. The first matches will stutter more.', 'فقط إذا بدأ التقطيع بعد تحديث تعريف أو لعبة. حدّد "كاش الشيدر للألعاب". أول المباريات بتقطّع أكثر.'] },
    { tab: 'TestsTab', title: ['Measure it', 'قِس بنفسك'], text: ['Record frame times before and after, so you know whether a change really helped.', 'سجّل زمن الفريمات قبل وبعد عشان تعرف إذا التغيير فرق فعلًا.'] }] },
  { id: 'update', Icon: RefreshCw, title: ['Windows Update fails', 'تحديث Windows يفشل'], steps: [
    { page: 'WindowsUpdate', title: ['Restart, then try once more', 'أعد التشغيل وجرّب مرة ثانية'], text: ['Many failed updates finish after a normal restart.', 'كثير من التحديثات الفاشلة تكمل بعد إعادة تشغيل عادية.'] },
    { repair: 'UpdateReset', title: ['Give Windows Update a fresh folder', 'أعطِ Windows Update مجلد جديد'], text: ['The old download folders are renamed, not deleted. Windows builds new ones and downloads again.', 'مجلدات التنزيل القديمة يتغيّر اسمها وما تنحذف. Windows يبني جديدة وينزّل من جديد.'], time: ['About a minute', 'حوالي دقيقة'], admin: true, loses: ['The update history list', 'قائمة سجل التحديثات'] }, repairFiles] },
  { id: 'store', Icon: ShoppingBag, title: ['Store or WinGet is broken', 'المتجر أو WinGet خربان'], steps: [
    { repair: 'Installer', title: ['Register WinGet again', 'سجّل WinGet من جديد'], text: ['WinGet is the Microsoft tool Barq installs programs with. This brings it back for your account.', 'WinGet أداة Microsoft اللي يثبّت بها برق البرامج. هذا يرجّعها لحسابك.'], time: seconds },
    { repair: 'Store', title: ['Reset the Store cache', 'صفّر كاش المتجر'], text: ['A blank window opens, then the Store starts. Your apps stay.', 'تفتح نافذة فاضية ثم يشتغل المتجر. تطبيقاتك تبقى.'], time: ['About a minute', 'حوالي دقيقة'] },
    { panel: 'WinGet', title: ['Reinstall App Installer', 'ثبّت App Installer من جديد'], text: ['Opens its page in Microsoft Store.', 'يفتح صفحته في Microsoft Store.'] }] },
  { id: 'files', Icon: FileWarning, title: ['Odd crashes and errors', 'أخطاء وانهيارات غريبة'], steps: [
    { console: 'WindowsIntegrity', title: ['Check Windows files only', 'افحص ملفات Windows بس'], text: ['SFC reports damage and changes nothing.', 'SFC يبلّغك إذا فيه تلف بدون ما يغيّر شي.'], time: minutes('5–15'), admin: true }, repairFiles,
    { ...health, title: ['Look for hardware errors', 'دوّر أعطال في القطع'], text: ['If the files are fine, look at memory, disk and graphics errors.', 'إذا الملفات سليمة، شوف أعطال الرام والقرص والكرت.'] }] },
  { id: 'disk', Icon: HardDrive, title: ['The drive may have errors', 'القرص ممكن فيه أخطاء'], steps: [
    { console: 'DiskScan', title: ['Scan the Windows drive', 'افحص قرص Windows'], text: ['CHKDSK runs while you work. Copy important files first if the drive makes noise or files vanish.', 'CHKDSK يشتغل وأنت تستخدم الجهاز. إذا القرص يطلع صوت أو ملفات تختفي، انسخ المهم أول.'], time: minutes('1–15'), admin: true },
    { ...health, title: ['Read the drive’s health', 'اقرأ حالة القرص'], text: ['A drive that reports a problem needs replacing, not repairing.', 'القرص اللي يبلّغ عن مشكلة يحتاج تبديل مو إصلاح.'] }] },
  { id: 'taskbar', Icon: PanelBottom, title: ['Taskbar or Start is frozen', 'شريط المهام أو ابدأ معلّق'], steps: [
    { explorer: true, title: ['Restart the Windows shell', 'أعد تشغيل واجهة Windows'], text: ['The taskbar disappears and comes back. Programs stay open.', 'شريط المهام يختفي ويرجع. برامجك تبقى مفتوحة.'], time: seconds, loses: ['Open folder windows', 'نوافذ المجلدات المفتوحة'] }, repairFiles] },
  { id: 'search', Icon: Search, title: ['Search finds nothing', 'البحث ما يلقى شي'], steps: [
    { repair: 'Search', title: ['Restart Windows search', 'أعد تشغيل بحث Windows'], text: ['Your index stays as it is.', 'الفهرس يبقى مثل ما هو.'], time: seconds, admin: true },
    { page: 'IndexingOptions', title: ['Rebuild the index', 'ابنِ الفهرس من جديد'], text: ['Advanced, then Rebuild. Search is incomplete for up to a couple of hours.', 'خيارات متقدمة ثم إعادة إنشاء. البحث يكون ناقص لين ساعتين تقريبًا.'] }] },
  { id: 'printer', Icon: Printer, title: ['The printer is stuck', 'الطابعة معلّقة'], steps: [
    { repair: 'Printer', title: ['Clear the print queue', 'فضّي قائمة الطباعة'], text: ['Stops printing, removes stuck jobs and starts it again.', 'يوقف الطباعة، يشيل المهام العالقة، ويشغّلها من جديد.'], time: seconds, admin: true, loses: ['Everything waiting to print', 'كل اللي ينتظر الطباعة'] },
    { panel: 'Printers', title: ['Open printers', 'افتح الطابعات'], text: ['Remove the printer and add it again.', 'احذف الطابعة وأضفها من جديد.'] }] },
  { id: 'clock', Icon: Clock3, title: ['The clock is wrong', 'الساعة غلط'], steps: [
    { repair: 'Clock', title: ['Sync the clock now', 'زامن الساعة الحين'], text: ['A wrong clock breaks sign-in to games and sites. If it keeps drifting, replace the coin battery on the motherboard.', 'الساعة الغلط تخرّب الدخول للألعاب والمواقع. إذا تتأخر دايم، بدّل بطارية اللوحة الأم الصغيرة.'], time: seconds, admin: true },
    { page: 'ClockSettings', title: ['Check the time zone', 'تأكد من المنطقة الزمنية'], text: ['The minutes are right but the hour is off? It is the zone.', 'الدقايق صح والساعة غلط؟ السبب المنطقة الزمنية.'] }] },
];
const outcomes: Record<string, { text: Pair; ok?: boolean }> = {
  Fixed: { ok: true, text: ['It ran without an error. Try again now.', 'اشتغل بدون خطأ. جرّب الحين.'] },
  RestartNeeded: { ok: true, text: ['Restart Windows to finish.', 'أعد تشغيل Windows عشان يكتمل.'] },
  Opened: { ok: true, text: ['Opened. Continue there.', 'انفتحت. كمّل من هناك.'] },
  Console: { ok: true, text: ['Opened in a separate window. Read the result there.', 'انفتح في نافذة مستقلة. اقرأ النتيجة هناك.'] },
  ServiceOff: { text: ['The Windows service behind this is turned off, usually by an older tweak. Barq left it off. Turn it on in Services first.', 'خدمة Windows المسؤولة مطفية، غالبًا من تعديل قديم. برق ما شغّلها. شغّلها من Services أول.'] },
  RestartFirst: { text: ['Windows is in the middle of an update. Restart first.', 'Windows في نص تحديث. أعد التشغيل أول.'] },
  Cancelled: { text: ['Permission refused. Nothing ran.', 'رفضت الصلاحية. ما اشتغل شي.'] },
  Failed: { text: ['It did not finish. Try the next step.', 'ما اكتمل. جرّب الخطوة اللي بعدها.'] },
};

export function FixProblem({ rtl, say, busy, setBusy, show, go }: { rtl: boolean; say: Say; busy: boolean; setBusy: (busy: boolean) => void; show: (view: View) => void; go: (tab: string) => void }) {
  const pick = (pair: Pair) => pair[rtl ? 1 : 0];
  const [selected, select] = useState('net');
  const [working, setWorking] = useState<string>();
  const [done, setDone] = useState<Record<string, string>>({});
  const [ask, setAsk] = useState<{ step: Step; key: string }>();
  const problem = problems.find(entry => entry.id === selected)!;
  async function run(step: Step, key: string) {
    setAsk(undefined);
    if (step.tab) return go(step.tab);
    if (step.view) return show(step.view);
    setBusy(true); setWorking(key);
    let status = 'Failed';
    try {
      if (step.repair) status = await native<string>('repairRun', step.repair);
      else if (step.console) status = (await native<{ status: string }>('maintRepair', step.console)).status.endsWith('Cancelled') ? 'Cancelled' : 'Console';
      else if (step.explorer) { await native('explorerRestart'); status = 'Fixed'; }
      else { await (step.panel ? native('systemPanel', step.panel) : native('tweakOpenSettings', step.page)); status = 'Opened'; }
    } catch { status = 'Failed'; }
    setDone(old => ({ ...old, [key]: status })); setWorking(undefined); setBusy(false);
  }
  return <div className="fix-page">
    <div className="fix-list" role="tablist" aria-orientation="vertical" aria-label={say('What is wrong?', 'وش المشكلة؟')}>
      {problems.map(({ id, Icon, title }) => <button key={id} type="button" role="tab" id={`fix-${id}`} aria-selected={selected === id} aria-controls="fix-steps" data-problem={id} onClick={() => select(id)}>
        {selected === id && <motion.span layoutId="fix-glide" className="pill-glide" transition={{ type: 'spring', stiffness: 420, damping: 36 }} />}
        <Icon className="size-[18px]" aria-hidden="true" /><span>{pick(title)}</span></button>)}
    </div>
    <AnimatePresence mode="wait"><motion.div key={selected} className="fix-panel" id="fix-steps" role="tabpanel" aria-labelledby={`fix-${selected}`} initial={{ opacity: 0, y: 10 }} animate={{ opacity: 1, y: 0 }} exit={{ opacity: 0 }} transition={{ duration: .16 }}>
      <header><span className="drive-icon"><problem.Icon className="size-6" aria-hidden="true" /></span><div><h2>{pick(problem.title)}</h2><p>{say('Start at the top. Go on only if it did not help.', 'ابدأ من فوق. انزل للي بعدها فقط إذا ما نفعت.')}</p></div></header>
      <ol>{problem.steps.map((step, index) => {
        const key = selected + index, result = outcomes[done[key]], doing = working === key, leaves = step.panel || step.page || step.tab || step.view;
        return <li key={key} data-ok={result?.ok}>
          <b aria-hidden="true">{result?.ok ? <Check className="size-4" /> : index + 1}</b>
          <div><h3>{pick(step.title)}</h3><p>{pick(step.text)}</p>
            {(step.time || step.admin || step.restart || step.loses) && <ul className="fix-chips">
              {step.time && <li><Clock3 className="size-3.5" aria-hidden="true" />{pick(step.time)}</li>}
              {step.admin && <li><ShieldCheck className="size-3.5" aria-hidden="true" />{say('Asks for permission', 'يطلب صلاحية')}</li>}
              {step.restart && <li><RotateCcw className="size-3.5" aria-hidden="true" />{say('Needs a restart', 'يحتاج إعادة تشغيل')}</li>}
              {step.loses && <li data-loses><TriangleAlert className="size-3.5" aria-hidden="true" />{say('You lose: ', 'تخسر: ')}{pick(step.loses)}</li>}</ul>}
            {result && <motion.p role="status" className="fix-result" data-ok={result.ok} initial={{ opacity: 0, y: 6 }} animate={{ opacity: 1, y: 0 }}>{pick(result.text)}</motion.p>}</div>
          <button type="button" className={index || leaves ? 'secondary' : 'primary'} disabled={busy} onClick={() => step.loses && !leaves ? setAsk({ step, key }) : void run(step, key)}>
            {doing ? <LoaderCircle className="size-4 animate-spin" aria-hidden="true" /> : leaves ? <ArrowUpRight className="size-4" aria-hidden="true" /> : <Play className="size-4" aria-hidden="true" />}
            {doing ? say('Working…', 'جارٍ التنفيذ…') : leaves ? say('Open', 'افتح') : say('Run', 'نفّذ')}</button>
        </li>;
      })}</ol>
    </motion.div></AnimatePresence>
    <Confirm open={!!ask} rtl={rtl} title={ask ? pick(ask.step.title) : ''} text={ask ? pick(ask.step.text) : ''} action={say('Run it', 'نفّذ')} onClose={() => setAsk(undefined)} onConfirm={() => ask && void run(ask.step, ask.key)}>
      {ask?.step.loses && <p className="care-loses"><TriangleAlert className="size-4" aria-hidden="true" />{say('You lose: ', 'تخسر: ')}{pick(ask.step.loses)}</p>}
    </Confirm>
  </div>;
}

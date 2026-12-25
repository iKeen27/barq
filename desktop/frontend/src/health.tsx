import { useEffect, useRef, useState } from 'react';
import { AnimatePresence, motion } from 'motion/react';
import { ArrowUpRight, Check, CircleHelp, Info, LoaderCircle, OctagonAlert, ScanSearch, TriangleAlert } from 'lucide-react';
import type { Translate } from './apps';
import { native } from './bridge';
import { BiosGuide } from './bios-guide';
import { ScanScene } from './scan-scene';
import { NumberTicker } from './components/number-ticker';
import { ProgressRing } from './components/progress-ring';
import './health.css';

type Level = 'problem' | 'warn' | 'info' | 'ok' | 'unknown';
type Data = Record<string, unknown>;
export type HealthCheck = { id: string; level: Level; data?: Data | null };
export type Facts = { board?: string | null; vendor?: 'asus' | 'msi' | 'gigabyte' | 'asrock' | null; biosVersion?: string | null; biosDate?: string | null; cpu?: string | null;
  smt?: boolean | null; portable?: boolean; virtualization?: boolean | null; iommu?: boolean | null; integrity?: boolean | null };
type Reading = { checks: HealthCheck[]; facts: Facts };
type Pair = [string, string];
type Fix = { text: Pair; page?: string; tab?: string; link?: string; bios?: boolean };
type Rule = { title: Pair; ok: Pair | ((data: Data) => Pair); bad: Pair | ((data: Data, level: Level) => Pair); fix?: Fix | ((data: Data) => Fix | undefined) };

const list = (value: unknown) => (Array.isArray(value) ? value : value ? [value] : []).map(String);
// Keeps a number and its unit in reading order inside Arabic text.
const ltr = (text: string) => `\u2066${text}\u2069`;
const biosFix: Fix = { text: ['Open the BIOS guide', 'افتح دليل البايوس'], bios: true };
const page = (name: string, en: string, ar: string): Fix => ({ text: [en, ar], page: name });

// Titles say what was checked. The bad text says what it costs and what to do about it.
const rules: Record<string, Rule> = {
  refresh: { title: ['Monitor refresh rate', 'تردد الشاشة'],
    ok: d => [`${ltr(`${d.width}×${d.height}`)} runs at ${d.current} Hz, the highest it reports.`, `الشاشة ${ltr(`${d.width}×${d.height}`)} شغّالة على ${d.current} هرتز، وهو أعلى تردد تدعمه.`],
    bad: d => [`This ${ltr(`${d.width}×${d.height}`)} monitor runs at ${d.current} Hz but supports ${d.best} Hz. You are paying for frames you never see.`, `الشاشة ${ltr(`${d.width}×${d.height}`)} شغّالة على ${d.current} هرتز وهي تدعم ${d.best}. يعني فيه فريمات ما تشوفها.`],
    fix: page('Display', 'Change the refresh rate', 'غيّر التردد') },
  displayCable: { title: ['Monitor cable', 'مكان كيبل الشاشة'],
    ok: ['Every monitor is connected to the graphics card.', 'كل الشاشات موصولة بكرت الشاشة.'],
    bad: d => [`A monitor is plugged into the motherboard, not the ${d.gpu}. Games can run on the weak built-in graphics. Move the cable to the card.`, `فيه شاشة موصولة باللوحة الأم مو بكرت ${d.gpu}. الألعاب ممكن تشتغل على الكرت المدمج الضعيف. انقل الكيبل للكرت.`] },
  memorySpeed: { title: ['Memory speed (XMP / EXPO)', 'سرعة الرام (XMP / EXPO)'],
    ok: d => [`Memory runs at ${ltr(`${d.running} MT/s`)}.`, `الرام شغّالة على ${ltr(`${d.running} MT/s`)}.`],
    bad: (d, level) => level === 'info'
      ? [`Memory runs at ${ltr(`${d.running} MT/s`)}, a default speed. If the kit is rated higher, XMP or EXPO is off. Compare with the label on the box.`, `الرام على ${ltr(`${d.running} MT/s`)}، وهي سرعة افتراضية. إذا مكتوب على العلبة رقم أعلى فـXMP أو EXPO مطفي.`]
      : [`Memory runs at ${ltr(`${d.running} MT/s`)} but is rated for ${d.rated}. XMP or EXPO is probably off in BIOS.`, `الرام على ${ltr(`${d.running} MT/s`)} وهي مصنّعة لـ${d.rated}. غالبًا XMP أو EXPO مطفي في البايوس.`],
    fix: biosFix },
  memoryChannel: { title: ['Dual-channel memory', 'الرام على قناتين (Dual channel)'],
    ok: d => [`${d.modules} modules run across two channels.`, `${d.modules} قطع رام موزّعة على قناتين.`],
    bad: (d, level) => level === 'info'
      ? ['Windows did not report the channel layout. In CPU-Z, the Memory tab shows it.', 'Windows ما وضّح توزيع القنوات. تقدر تشوفه في CPU-Z من تبويب Memory.']
      : Number(d.modules) === 1 ? ['There is one memory module, so half the bandwidth is missing. Adding a matching module helps games clearly.', 'فيه قطعة رام وحدة، يعني نص سرعة النقل ضايعة. إضافة قطعة مطابقة تفرق بوضوح في الألعاب.']
      : ['Both modules share one channel. Move them to slots 2 and 4 counted from the CPU, or as the board manual shows.', 'القطعتين على نفس القناة. انقلهم للفتحة 2 و4 من جهة المعالج، أو حسب دليل اللوحة.'] },
  gpuDriver: { title: ['Graphics driver', 'تعريف كرت الشاشة'],
    ok: d => [`${d.gpu}: the driver is about ${d.months} months old.`, `${d.gpu}: عمر التعريف حوالي ${d.months} شهر.`],
    bad: d => d.missing ? ['The graphics driver is missing. Windows is using a basic one, so games will barely run.', 'تعريف كرت الشاشة ناقص، وWindows يستخدم تعريف بدائي. الألعاب بالكاد تشتغل.']
      : [`${d.gpu}: the driver is about ${d.months} months old. New games may need a newer one.`, `${d.gpu}: عمر التعريف حوالي ${d.months} شهر. الألعاب الجديدة ممكن تحتاج أحدث.`],
    fix: d => { const gpu = String(d.gpu ?? ''); const link = /nvidia/i.test(gpu) ? 'nvidia' : /amd|radeon/i.test(gpu) ? 'amd' : /intel/i.test(gpu) ? 'intel' : undefined;
      return link ? { text: ['Official driver page', 'صفحة التعريف الرسمية'], link } : page('WindowsUpdate', 'Open Windows Update', 'افتح Windows Update'); } },
  devices: { title: ['Missing drivers', 'تعريفات ناقصة'],
    ok: ['Every connected device has a working driver.', 'كل القطع الموصولة تعريفها شغّال.'],
    bad: d => [`${d.count} device(s) have no working driver: ${list(d.names).join(', ')}. Install the chipset drivers from the board maker first.`, `${d.count} قطعة بدون تعريف شغّال: ${ltr(list(d.names).join(', '))}. ابدأ بتعريفات الشيبست من موقع اللوحة الأم.`],
    fix: page('DeviceManager', 'Open Device Manager', 'افتح إدارة الأجهزة') },
  systemDisk: { title: ['Windows disk', 'قرص Windows'],
    ok: ['Windows is on a healthy SSD.', 'Windows على SSD وحالته سليمة.'],
    bad: (d, level) => level === 'info' ? ['Windows did not report the disk type.', 'Windows ما وضّح نوع القرص.']
      : d.health !== 'Healthy' ? ['Windows reports a problem with this disk. Copy important files now, before anything else.', 'Windows يبلّغ عن مشكلة في القرص. انسخ ملفاتك المهمة الحين قبل أي شي.']
      : ['Windows is on a hard drive. Moving it to an SSD is the biggest speed upgrade for this PC.', 'Windows على هارد عادي. نقله لـSSD أكبر ترقية ممكنة لسرعة الجهاز.'] },
  diskSpace: { title: ['Free space', 'المساحة الفاضية'],
    ok: d => [`${ltr(`${d.free} GB`)} free on the Windows drive.`, `${ltr(`${d.free} GB`)} فاضية على قرص Windows.`],
    bad: d => [`Only ${ltr(`${d.free} GB`)} (${d.percent}%) is free on the Windows drive. Updates and games slow down or fail.`, `باقي ${ltr(`${d.free} GB`)} فقط (${d.percent}%) على قرص Windows. التحديثات والألعاب تبطّئ أو تفشل.`],
    fix: { text: ['Open cleanup', 'افتح التنظيف'], tab: 'MaintenanceTab' } },
  crashes: { title: ['Hardware errors, last 30 days', 'أعطال القطع آخر 30 يوم'],
    ok: ['No repeated hardware, disk or graphics errors.', 'ما فيه أعطال متكررة في القطع أو القرص أو الكرت.'],
    bad: d => [`Hardware ${d.hardware}, sudden power loss ${d.power}, graphics resets ${d.display}, disk ${d.disk}. Return any overclock to default first, then test memory.`, `أعطال قطع ${d.hardware}، انقطاع مفاجئ ${d.power}، توقف الكرت ${d.display}، القرص ${d.disk}. رجّع أي كسر سرعة للافتراضي أولًا، وبعدها افحص الرام.`],
    fix: { text: ['Get MemTest86+', 'حمّل MemTest86+'], link: 'memtest' } },
  power: { title: ['Power plan', 'خطة الطاقة'],
    ok: ['The processor can reach full speed.', 'المعالج يقدر يوصل لأقصى سرعته.'],
    bad: d => [d.saver ? 'Power saver is on, so the processor stays slow.' : `The power plan caps the processor at ${d.limit}%.`, d.saver ? 'وضع توفير الطاقة شغّال، فالمعالج بطيء.' : `خطة الطاقة تحد المعالج عند ${d.limit}%.`],
    fix: page('Power', 'Open power settings', 'افتح إعدادات الطاقة') },
  ethernet: { title: ['Network cable speed', 'سرعة كيبل النت'],
    ok: d => [`The wired connection runs at ${ltr(`${d.mbps} Mbps`)}.`, `الاتصال السلكي على ${ltr(`${d.mbps} Mbps`)}.`],
    bad: d => [`The cable is linked at only ${ltr(`${d.mbps} Mbps`)}. A damaged or old cable is the usual cause. Try a Cat 5e cable or newer.`, `الكيبل شابك على ${ltr(`${d.mbps} Mbps`)} فقط. السبب غالبًا كيبل تالف أو قديم. جرّب Cat 5e أو أحدث.`] },
  rebar: { title: ['Resizable BAR', 'Resizable BAR'],
    ok: ['Resizable BAR is on.', 'Resizable BAR شغّال.'],
    bad: ['Resizable BAR is off. Turning it on gives a few percent in supported games, if the card and processor support it.', 'Resizable BAR مطفي. تشغيله يعطي نسبة بسيطة في الألعاب الداعمة، إذا الكرت والمعالج يدعمونه.'], fix: biosFix },
  microcode: { title: ['Intel 13th/14th gen fix', 'إصلاح Intel جيل 13 و14'],
    ok: d => [`The protective microcode is loaded (${d.revision}).`, `تحديث الحماية موجود (${d.revision}).`],
    bad: d => [`This processor runs microcode ${d.revision}, older than 0x12F. That can wear the chip permanently. Update the BIOS soon.`, `المعالج على microcode ${d.revision}، أقدم من 0x12F. هذا ممكن يضر المعالج بشكل دائم. حدّث البايوس قريب.`], fix: biosFix },
  secureBoot: { title: ['Secure Boot', 'Secure Boot'], ok: ['Secure Boot is on.', 'Secure Boot شغّال.'],
    bad: ['Secure Boot is off. Some anti-cheats, including Fortnite tournaments, ask for it.', 'Secure Boot مطفي. بعض برامج منع الغش تطلبه، ومنها بطولات Fortnite.'], fix: biosFix },
  tpm: { title: ['TPM 2.0', 'TPM 2.0'], ok: ['A TPM is present.', 'TPM موجود.'],
    bad: ['Windows sees no TPM. Turn on fTPM (AMD) or PTT (Intel) in BIOS.', 'Windows ما يشوف TPM. شغّل fTPM في AMD أو PTT في Intel من البايوس.'], fix: biosFix },
  bootOptions: { title: ['Leftover boot limits', 'قيود إقلاع منسية'], ok: ['No processor, memory or test limits at boot.', 'ما فيه قيود على المعالج أو الرام عند الإقلاع.'],
    bad: d => [`Windows starts with ${list(d.names).join(', ')}. Usually an old msconfig tweak or tool left it. Undo it in msconfig, Boot tab.`, `Windows يقلع مع ${ltr(list(d.names).join(', '))}. غالبًا بقايا تعديل قديم. شيله من msconfig تبويب Boot.`] },
  antivirus: { title: ['Antivirus', 'مكافح الفيروسات'], ok: d => [`${list(d.names).join(', ')} is registered.`, `المسجّل: ${ltr(list(d.names).join(', '))}.`],
    bad: d => list(d.names).length ? [`Several antivirus programs are installed: ${list(d.names).join(', ')}. They slow each other down. Keep one.`, `فيه أكثر من مكافح: ${ltr(list(d.names).join(', '))}. يبطّئون بعض. خلّ واحد.`] : ['No antivirus is registered with Windows.', 'ما فيه مكافح فيروسات مسجّل في Windows.'],
    fix: d => list(d.names).length ? page('InstalledApps', 'Open installed apps', 'افتح البرامج المثبتة') : page('Security', 'Open Windows Security', 'افتح أمان Windows') },
  restart: { title: ['Restart', 'إعادة التشغيل'], ok: d => [`Nothing is waiting. Last restart: ${d.days} day(s) ago.`, `ما فيه شي ينتظر. آخر إعادة تشغيل قبل ${d.days} يوم.`],
    bad: d => d.pending ? ['Windows is waiting for a restart to finish an update.', 'Windows ينتظر إعادة تشغيل عشان يكمّل تحديث.'] : [`Windows has been running for ${d.days} days. Restart it before looking for other problems.`, `Windows شغّال من ${d.days} يوم. أعد تشغيله قبل ما تدوّر على مشاكل ثانية.`],
    fix: page('WindowsUpdate', 'Open Windows Update', 'افتح Windows Update') },
  activation: { title: ['Windows activation', 'تفعيل Windows'], ok: ['Windows is activated.', 'Windows مفعّل.'], bad: ['Windows is not activated.', 'Windows مو مفعّل.'], fix: page('Activation', 'Open activation', 'افتح التفعيل') },
};
const order: Record<Level, number> = { problem: 0, warn: 1, info: 2, unknown: 3, ok: 4 };
const icons = { problem: OctagonAlert, warn: TriangleAlert, info: Info, unknown: CircleHelp, ok: Check };

export function Health({ active, rtl, t, go }: { active: boolean; rtl: boolean; t: Translate; go: (tab: string) => void }) {
  const pick = (pair: Pair) => pair[rtl ? 1 : 0];
  const [data, setData] = useState<Reading>();
  const [phase, setPhase] = useState<'idle' | 'reading' | 'done' | 'failed'>('idle');
  const [view, setView] = useState<'checks' | 'bios'>('checks');
  const [notice, setNotice] = useState(false);
  const top = useRef<HTMLElement>(null);
  async function scan() {
    setPhase('reading');
    setNotice(false);
    try { setData(await native<Reading>('healthRead')); setPhase('done'); } catch { setPhase('failed'); }
  }
  useEffect(() => { if (active && phase === 'idle') void scan(); }, [active]);

  const checks = [...(data?.checks ?? [])].filter(check => rules[check.id]).sort((a, b) => order[a.level] - order[b.level]);
  const attention = checks.filter(check => check.level === 'problem' || check.level === 'warn').length;
  const good = checks.filter(check => check.level === 'ok').length;
  const judged = good + attention;
  const words = (check: HealthCheck): Pair => {
    const rule = rules[check.id], values = check.data ?? {};
    if (check.level === 'unknown') return ['Windows did not return this reading.', 'Windows ما رجّع هذه القراءة.'];
    if (check.level === 'ok') return typeof rule.ok === 'function' ? rule.ok(values) : rule.ok;
    return typeof rule.bad === 'function' ? rule.bad(values, check.level) : rule.bad;
  };
  function open(fix: Fix) {
    setNotice(false);
    if (fix.bios) { setView('bios'); top.current?.scrollTo({ top: 0 }); return; }
    if (fix.tab) return go(fix.tab);
    void (fix.link ? native('ownerLink', fix.link) : native('tweakOpenSettings', fix.page)).catch(() => setNotice(true));
  }

  return <section ref={top} className="health-page"><div className="apps-workspace health-workspace">
    <div className="work-heading"><div><h1>{t('HealthTab')}</h1>
      <p>{rtl ? 'يلقط الأخطاء اللي تنسى بعد التركيب: تردد الشاشة، XMP، التعريفات، وغيرها. قراءة فقط.' : 'Finds setup mistakes that are easy to miss: refresh rate, XMP, drivers and more. Read-only.'}</p></div>
      <div className="health-switch" role="group">
        {(['checks', 'bios'] as const).map(key => <button key={key} type="button" aria-pressed={view === key} onClick={() => setView(key)}>
          {view === key && <motion.span layoutId="health-view" className="pill-glide" transition={{ type: 'spring', stiffness: 420, damping: 34 }} />}
          <span>{key === 'checks' ? rtl ? 'الفحص' : 'Checks' : rtl ? 'دليل البايوس' : 'BIOS guide'}</span></button>)}
      </div></div>
    {view === 'bios' ? <BiosGuide facts={data?.facts} checks={data?.checks ?? []} rtl={rtl} reading={phase === 'reading'} /> : <>
      <div className="health-hero" data-phase={phase} data-clean={phase === 'done' && !attention || undefined}>
        <ProgressRing key={phase} value={phase === 'done' && judged ? good / judged : 0} size={104} stroke={8} className={phase === 'reading' ? 'scanning' : undefined}>
          {phase === 'reading' ? <ScanSearch className="size-8" /> : phase === 'done' ? <strong><NumberTicker value={good} /><small>/<bdi>{judged}</bdi></small></strong> : <TriangleAlert className="size-8" />}
        </ProgressRing>
        <div role="status"><h2>{phase === 'reading' ? rtl ? 'جارٍ فحص الجهاز…' : 'Checking this PC…' : phase === 'failed' ? rtl ? 'ما اكتمل الفحص' : 'The check did not finish'
          : attention ? rtl ? attention === 1 ? 'فيه شي واحد يحتاج انتباهك' : attention === 2 ? 'فيه شيئين تحتاج انتباهك' : <>فيه <bdi>{attention}</bdi> {attention > 10 ? 'شي يحتاج' : 'أشياء تحتاج'} انتباهك</> : <><bdi>{attention}</bdi> thing{attention > 1 && 's'} need attention</> : rtl ? 'كل اللي قدرنا نفحصه سليم' : 'Everything we could check looks right'}</h2>
          <p>{phase === 'reading' ? rtl ? 'ياخذ ثواني قليلة. ما يغيّر شي.' : 'This takes a few seconds and changes nothing.' : [data?.facts.board, data?.facts.cpu].filter(Boolean).map((item, index) => <bdi key={index} dir="ltr">{item}</bdi>)}</p></div>
        <button type="button" className="primary" disabled={phase === 'reading'} onClick={() => void scan()}>{phase === 'reading' && <LoaderCircle className="size-4 animate-spin" aria-hidden="true" />}{rtl ? 'افحص من جديد' : 'Check again'}</button>
      </div>
      {notice && <p role="alert">{t('TweakPersonalOpenError')}</p>}
      {phase === 'reading' && <ScanScene kind="board" steps={rtl ? ['المعالج والبايوس', 'سرعة الرام وقنواتها', 'كرت الشاشة وتعريفه', 'تردد الشاشات', 'الأقراص والمساحة', 'سجل الأعطال'] : ['Processor and BIOS', 'Memory speed and channels', 'Graphics card and driver', 'Monitor refresh rates', 'Disks and free space', 'Error history']} />}
      <ul className="health-list">
        {phase !== 'reading' && <AnimatePresence>
          {checks.map((check, index) => {
            const rule = rules[check.id], Icon = icons[check.level];
            const fix = check.level === 'ok' || check.level === 'unknown' ? undefined : typeof rule.fix === 'function' ? rule.fix(check.data ?? {}) : rule.fix;
            return <motion.li key={check.id + index} data-check={check.id} data-level={check.level} initial={{ opacity: 0, y: 12 }} animate={{ opacity: 1, y: 0 }} transition={{ delay: Math.min(index, 12) * .035, duration: .25 }}>
              <Icon className="health-icon" aria-hidden="true" />
              <div><strong>{pick(rule.title)}</strong><p>{pick(words(check))}</p></div>
              {fix && <button type="button" className="secondary" onClick={() => open(fix)}>{pick(fix.text)}{!fix.bios && !fix.tab && <ArrowUpRight className="size-4" aria-hidden="true" />}</button>}
            </motion.li>;
          })}</AnimatePresence>}
      </ul>
    </>}
  </div></section>;
}

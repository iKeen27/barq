import { useState } from 'react';
import { ArrowUpRight, ChevronDown, Power } from 'lucide-react';
import { native } from './bridge';
import type { Facts, HealthCheck } from './health';
import { Reveal } from './components/reveal';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';

type Pair = [string, string];
type Item = { id: string; name: Pair; gain: Pair; text: Pair; source?: string; check?: string; cpu?: 'amd' | 'intel' };
type Group = { id: 'do' | 'expert' | 'avoid' | 'leave'; title: Pair; hint: Pair; items: Item[] };

const steps: Pair[] = [
  ['Take phone photos of the current BIOS pages.', 'صوّر صفحات البايوس الحالية بجوالك.'],
  ['Save the BitLocker recovery key, then suspend BitLocker. A BIOS change can ask for the key at the next start.', 'احفظ مفتاح BitLocker وعلّق الحماية مؤقتًا. تغيير البايوس ممكن يخلي Windows يطلب المفتاح.'],
  ['Know how to clear CMOS on this board before you need it.', 'اعرف طريقة Clear CMOS في لوحتك قبل ما تحتاجها.'],
  ['Change one group at a time, then test before the next.', 'غيّر مجموعة وحدة كل مرة، واختبر قبل اللي بعدها.'],
];
const groups: Group[] = [
  { id: 'do', title: ['Worth doing', 'يستاهل تسويه'], hint: ['Low risk and useful on most PCs', 'خطره قليل ويفيد أغلب الأجهزة'], items: [
    { id: 'xmp', check: 'memorySpeed', name: ['XMP / EXPO', 'XMP / EXPO'], gain: ['Rated memory speed', 'سرعة الرام الحقيقية'], source: 'srcMemory',
      text: ['Without it, memory runs at a slow default. The gain depends on the processor: a test with the Ryzen 7 9800X3D found only about 2%, while chips without the large cache usually gain more. It is technically an overclock, so go back to default if crashes start.', 'بدونه الرام تشتغل على سرعة افتراضية بطيئة. الفرق يعتمد على المعالج: اختبار على Ryzen 7 9800X3D لقى حوالي 2% بس، والمعالجات بدون الكاش الكبير تستفيد عادة أكثر. تقنيًا هو كسر سرعة، فإذا بدت أعطال رجّعه.'] },
    { id: 'rebar', check: 'rebar', name: ['Resizable BAR + Above 4G Decoding', 'Resizable BAR + Above 4G Decoding'], gain: ['2–4% in supported games', '2–4% في الألعاب الداعمة'], source: 'srcRebar',
      text: ['Turn on both and turn CSM off. Before turning CSM off, make sure the Windows disk uses GPT. A disk that uses MBR will not start without CSM.', 'شغّل الاثنين وأوقف CSM. قبل إيقاف CSM تأكد أن قرص Windows نوعه GPT. القرص اللي نوعه MBR ما يقلع بدون CSM.'] },
    { id: 'microcode', check: 'microcode', cpu: 'intel', name: ['BIOS update + Intel Default Settings', 'تحديث البايوس + Intel Default Settings'], gain: ['Protects the processor', 'يحمي المعالج'], source: 'srcMicrocode',
      text: ['Essential on 13th and 14th gen desktop chips. Use a BIOS with microcode 0x12F or newer, then choose Intel Default Settings. It cannot repair damage that already happened.', 'ضروري لمعالجات الجيل 13 و14 المكتبية. ركّب بايوس فيه microcode 0x12F أو أحدث، ثم اختر Intel Default Settings. ما يصلّح ضرر صار من قبل.'] },
    { id: 'security', check: 'secureBoot', name: ['Secure Boot + fTPM / PTT', 'Secure Boot + fTPM / PTT'], gain: ['Anti-cheat access', 'يفتح لك ألعاب منع الغش'], source: 'srcVanguard',
      text: ['Fortnite tournaments, Vanguard and FACEIT ask for some of these. Some also need IOMMU (AMD) or VT-d (Intel). No FPS cost worth noting.', 'بطولات Fortnite وVanguard وFACEIT يطلبون بعضها. وبعضهم يطلب IOMMU في AMD أو VT-d في Intel. ما لها أثر يُذكر على FPS.'] },
    { id: 'fans', name: ['Fan curves', 'منحنى المراوح'], gain: ['Less noise and heat', 'إزعاج وحرارة أقل'],
      text: ['Tie case fans to processor temperature with a smooth curve. Avoid sharp steps, which make fans speed up and down constantly.', 'اربط مراوح الكيس بحرارة المعالج مع منحنى تدريجي. لا تسوي قفزات حادة، تخلي المراوح ترتفع وتنزل باستمرار.'] },
    { id: 'eco', cpu: 'amd', name: ['ECO mode', 'ECO Mode'], gain: ['Much less heat', 'حرارة أقل بكثير'], source: 'srcTdp',
      text: ['Caps power on chips that run hot. Games rarely use the full limit: raising a 9700X to 105 W made almost no difference in games.', 'يحد استهلاك المعالجات الحارّة. الألعاب نادرًا ما توصل للحد: رفع 9700X إلى 105 واط ما فرق تقريبًا في الألعاب.'] },
  ] },
  { id: 'expert', title: ['Experts only', 'للخبراء فقط'], hint: ['Needs hours of testing. Can crash or void the warranty', 'يحتاج ساعات اختبار، وممكن يسبب أعطال أو يلغي الضمان'], items: [
    { id: 'pbo', cpu: 'amd', name: ['PBO + Curve Optimizer', 'PBO + Curve Optimizer'], gain: ['Cooler, slightly faster', 'أبرد وأسرع شوي'], source: 'srcPbo',
      text: ['Start small with a negative offset per core and test each core with CoreCycler. An unstable value can look fine for days. AMD does not cover damage from overclocking.', 'ابدأ بقيمة سالبة صغيرة لكل نواة واختبر كل نواة بـCoreCycler. القيمة غير المستقرة ممكن تبان سليمة أيام. AMD ما تغطي ضرر كسر السرعة.'] },
    { id: 'timings', name: ['Memory sub-timings', 'توقيتات الرام الفرعية'], gain: ['Mostly 1% lows', 'يحسّن أقل الفريمات'],
      text: ['Real gains on some systems, but bad timings corrupt files silently. Test with MemTest86+ before trusting the PC with data.', 'فيه مكاسب حقيقية على بعض الأجهزة، لكن التوقيت الغلط يخرّب ملفاتك بصمت. اختبر بـMemTest86+ قبل ما تعتمد على الجهاز.'] },
    { id: 'undervolt', name: ['Undervolting and power limits', 'تقليل الفولت وحدود الطاقة'], gain: ['Less heat', 'حرارة أقل'],
      text: ['Useful when cooling is weak. Lower the voltage in small steps and test after every step.', 'مفيد إذا التبريد ضعيف. نزّل الفولت بخطوات صغيرة واختبر بعد كل خطوة.'] },
    { id: '200s', cpu: 'intel', name: ['200S Boost (Core Ultra 200S)', '200S Boost (Core Ultra 200S)'], gain: ['Depends on memory', 'حسب الرام'], source: 'src200s',
      text: ['An Intel profile covered by warranty on supported K chips, boards and memory. Most of the gain comes from faster memory.', 'بروفايل من Intel مغطى بالضمان على معالجات K واللوحات والرامات المدعومة. أغلب الفرق يجي من سرعة الرام.'] },
  ] },
  { id: 'avoid', title: ['Avoid', 'ابعد عنها'], hint: ['Popular online, but harmful or pointless', 'منتشرة، لكنها تضر أو ما تفيد'], items: [
    { id: 'ecores', cpu: 'intel', name: ['Turning off E-cores', 'إيقاف أنوية E-cores'], gain: ['0.1% average', '0.1% كمتوسط'], source: 'srcEcores',
      text: ['A 53-game test on the 13900K found no average gain. You lose cores for streaming and background work.', 'اختبار 53 لعبة على 13900K ما لقى فرق كمتوسط. وتخسر أنوية تفيدك في البث والخلفية.'] },
    { id: 'soc', cpu: 'amd', name: ['SOC voltage over 1.30 V', 'رفع فولت SOC فوق 1.30'], gain: ['Can burn the chip', 'ممكن يحرق المعالج'], source: 'srcSoc',
      text: ['AMD capped it at 1.30 V on Ryzen 7000 after chips burned out.', 'AMD حدّته عند 1.30 فولت على Ryzen 7000 بعد ما احترقت معالجات.'] },
    { id: 'llc', name: ['Extreme load-line calibration', 'LLC على أعلى مستوى'], gain: ['Voltage spikes', 'قفزات فولت'], text: ['It raises voltage spikes when load changes. Leave it on Auto.', 'يزيد قفزات الفولت لما يتغير الحمل. خلّه Auto.'] },
    { id: 'cstates', name: ['Turning off C-states or SMT', 'إيقاف C-states أو SMT'], gain: ['More heat, mixed results', 'حرارة أكثر ونتائج متفاوتة'], text: ['Idle power rises and some games get slower. Measure your own game before keeping it.', 'يزيد الاستهلاك وقت الخمول وبعض الألعاب تبطّئ. قِس لعبتك قبل ما تعتمده.'] },
  ] },
  { id: 'leave', title: ['Leave on default', 'خلّها على الافتراضي'], hint: ['No proven gain', 'ما فيه مكسب مثبت'], items: [
    { id: 'defaults', name: ['HPET, Spread Spectrum, ErP, Fast Boot, ASPM, PCIe generation', 'HPET وSpread Spectrum وErP وFast Boot وASPM وجيل PCIe'], gain: ['No change', 'بدون فرق'], text: ['Change one only to solve a specific problem, such as a riser cable that needs an older PCIe generation.', 'غيّر واحد منها فقط لحل مشكلة محددة، مثل كيبل Riser يحتاج جيل PCIe أقدم.'] },
  ] },
];
const xmpNames = { asus: 'Ai Tweaker → Ai Overclock Tuner', msi: 'A-XMP / EXPO', gigabyte: 'Tweaker → XMP/EXPO Profile', asrock: 'OC Tweaker → XMP / EXPO' };
const vendors = { asus: 'ASUS', msi: 'MSI', gigabyte: 'Gigabyte', asrock: 'ASRock' };

export function BiosGuide({ facts, checks, rtl, reading }: { facts?: Facts; checks: HealthCheck[]; rtl: boolean; reading: boolean }) {
  const pick = (pair: Pair) => pair[rtl ? 1 : 0];
  const [open, setOpen] = useState('');
  const [confirm, setConfirm] = useState(false);
  const [status, setStatus] = useState('');
  const maker = /amd|ryzen/i.test(facts?.cpu ?? '') ? 'amd' : /intel/i.test(facts?.cpu ?? '') ? 'intel' : undefined;
  const flag = (value?: boolean | null) => value == null ? rtl ? 'غير معروف' : 'Unknown' : value ? rtl ? 'شغّال' : 'On' : rtl ? 'مطفي' : 'Off';
  const link = (id: string) => { setStatus(''); void native('ownerLink', id).catch(() => setStatus('open')); };
  async function restart() {
    setStatus('');
    try { setStatus(await native<string>('firmwareRestart')); } catch { setStatus('failed'); }
  }
  const messages: Record<string, Pair> = {
    FirmwareRestarting: ['Restarting into BIOS…', 'الجهاز بيعيد التشغيل ويدخل البايوس…'], Cancelled: ['Cancelled. Nothing changed.', 'تم الإلغاء. ما تغيّر شي.'],
    FirmwareUnsupported: ['This PC cannot enter BIOS from Windows. Restart and press Del or F2.', 'هذا الجهاز ما يدعم الدخول من Windows. أعد التشغيل واضغط Del أو F2.'],
    failed: ['Could not restart into BIOS.', 'تعذّر الدخول للبايوس.'], open: ['Could not open the page.', 'تعذّر فتح الصفحة.'],
  };
  const known = [
    [rtl ? 'اللوحة الأم' : 'Motherboard', facts?.board], [rtl ? 'إصدار البايوس' : 'BIOS version', [facts?.biosVersion, facts?.biosDate].filter(Boolean).join(' · ')], [rtl ? 'المعالج' : 'Processor', facts?.cpu],
    [rtl ? 'المحاكاة الافتراضية' : 'Virtualization', flag(facts?.virtualization)], ['IOMMU / VT-d', flag(facts?.iommu)], ['SMT / Hyper-Threading', flag(facts?.smt)],
  ];
  return <div className="bios-guide">
    <div className="bios-facts"><dl>{known.map(([name, value]) => <div key={name}><dt>{name}</dt><dd dir="auto">{reading ? '…' : value || '—'}</dd></div>)}</dl>
      <div className="actions">
        <button type="button" className="primary" onClick={() => setConfirm(true)}><Power className="size-4" aria-hidden="true" />{rtl ? 'أعد التشغيل وادخل البايوس' : 'Restart into BIOS'}</button>
        {facts?.vendor && <button type="button" className="secondary" onClick={() => link(facts.vendor!)}>{rtl ? 'صفحة دعم' : 'Support page:'} {vendors[facts.vendor]}<ArrowUpRight className="size-4" aria-hidden="true" /></button>}
        {status && messages[status] && <p role="status">{pick(messages[status])}</p>}
      </div></div>
    <section className="bios-steps"><h2>{rtl ? 'قبل ما تلمس البايوس' : 'Before touching BIOS'}</h2>
      <ol>{steps.map((step, index) => <li key={index}><b><bdi>{index + 1}</bdi></b>{pick(step)}</li>)}</ol>
      <button type="button" className="quiet" onClick={() => link('recoverykey')}>{rtl ? 'مفاتيح BitLocker في حساب Microsoft' : 'BitLocker keys in your Microsoft account'}<ArrowUpRight className="size-4" aria-hidden="true" /></button></section>
    {groups.map(group => {
      const items = group.items.filter(item => !item.cpu || !maker || item.cpu === maker);
      return <section key={group.id} className="bios-group" data-group={group.id}><header><h2>{pick(group.title)}</h2><p>{pick(group.hint)}</p></header>
        {items.map(item => {
          const check = checks.find(value => value.id === item.check);
          const isOpen = open === item.id;
          return <div key={item.id} className="bios-item" data-item={item.id}>
            <button type="button" aria-expanded={isOpen} onClick={() => setOpen(isOpen ? '' : item.id)}>
              <strong dir="auto">{pick(item.name)}</strong><span className="bios-gain">{pick(item.gain)}</span>
              {check && check.level !== 'unknown' && <em data-ok={check.level === 'ok'}>{check.level === 'ok' ? rtl ? 'مضبوط عندك' : 'OK on this PC' : rtl ? 'راجعه عندك' : 'Check this PC'}</em>}
              <ChevronDown className="size-4" aria-hidden="true" /></button>
            <Reveal show={isOpen} className="bios-text"><p>{pick(item.text)}</p>
              {item.id === 'xmp' && facts?.vendor && <p>{rtl ? 'الاسم المعتاد في' : 'Usual name on'} {vendors[facts.vendor]}: <code dir="ltr">{xmpNames[facts.vendor]}</code> {rtl ? 'وممكن يختلف حسب الموديل.' : 'It can differ by model.'}</p>}
              {item.source && <button type="button" className="quiet" onClick={() => link(item.source!)}>{rtl ? 'المصدر' : 'Source'}<ArrowUpRight className="size-4" aria-hidden="true" /></button>}</Reveal>
          </div>;
        })}</section>;
    })}
    <AlertDialog open={confirm} onOpenChange={setConfirm}><AlertDialogContent dir={rtl ? 'rtl' : 'ltr'}>
      <AlertDialogHeader><AlertDialogTitle>{rtl ? 'إعادة التشغيل للبايوس' : 'Restart into BIOS'}</AlertDialogTitle>
        <AlertDialogDescription>{rtl ? 'الجهاز بيعيد التشغيل خلال ثواني. احفظ شغلك وأقفل برامجك الحين. يحتاج موافقة المسؤول.' : 'The PC restarts within seconds. Save your work and close your apps now. Needs administrator approval.'}</AlertDialogDescription></AlertDialogHeader>
      <AlertDialogFooter><AlertDialogCancel>{rtl ? 'إلغاء' : 'Cancel'}</AlertDialogCancel><AlertDialogAction onClick={() => void restart()}>{rtl ? 'أعد التشغيل' : 'Restart'}</AlertDialogAction></AlertDialogFooter>
    </AlertDialogContent></AlertDialog>
  </div>;
}

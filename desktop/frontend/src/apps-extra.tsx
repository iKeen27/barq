import { useState } from 'react';
import { ArrowUpRight, Briefcase, Check, Clapperboard, Gamepad2, Play, Plus, ShieldCheck, Wrench } from 'lucide-react';
import type { Catalog, Tool, Translate } from './apps';
import { native } from './bridge';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';

type Pair = [string, string];
// Starting lists only. They fill the queue, and the user reviews it before anything installs.
const bundles: { id: string; name: Pair; hint: Pair; Icon: typeof Wrench; apps: string[] }[] = [
  { id: 'basics', name: ['Everyday PC', 'جهاز عادي'], hint: ['Browser, archives, video, PDF', 'متصفح وضغط ملفات وفيديو وPDF'], Icon: Briefcase,
    apps: ['Google.Chrome', '7zip.7zip', 'VideoLAN.VLC', 'SumatraPDF.SumatraPDF', 'ONLYOFFICE.DesktopEditors', 'Microsoft.VCRedist.2015+.x64', 'Microsoft.VCRedist.2015+.x86'] },
  { id: 'gamer', name: ['Gamer', 'جيمر'], hint: ['Stores, chat and game runtimes', 'متاجر ومحادثة وملفات تشغيل الألعاب'], Icon: Gamepad2,
    apps: ['Valve.Steam', 'EpicGames.EpicGamesLauncher', 'Discord.Discord', 'Guru3D.Afterburner', 'Microsoft.VCRedist.2015+.x64', 'Microsoft.VCRedist.2015+.x86', 'Microsoft.DirectX'] },
  { id: 'streamer', name: ['Streamer', 'ستريمر'], hint: ['Broadcast, audio and editing', 'بث وصوت ومونتاج'], Icon: Clapperboard,
    apps: ['OBSProject.OBSStudio', 'streamerbot.streamerbot', 'VB-Audio.Voicemeeter.Banana', 'ByteDance.CapCut', 'Audacity.Audacity', 'Discord.Discord'] },
  { id: 'technician', name: ['Technician', 'فني'], hint: ['Diagnosis, drivers and rescue', 'فحص وتعريفات وإنقاذ'], Icon: Wrench,
    apps: ['CPUID.CPU-Z', 'TechPowerUp.GPU-Z', 'REALiX.HWiNFO', 'CrystalDewWorld.CrystalDiskInfo', 'Wagnardsoft.DisplayDriverUninstaller', 'GlennDelahoy.SnappyDriverInstallerOrigin', 'Microsoft.Sysinternals.Autoruns', 'Ventoy.Ventoy'] },
];

export function Bundles({ apps, queue, rtl, add }: { apps: Catalog['apps']; queue: string[]; rtl: boolean; add: (ids: string[]) => void }) {
  const pick = (pair: Pair) => pair[rtl ? 1 : 0];
  return <div className="app-bundles"><span>{rtl ? 'قوائم جاهزة' : 'Starting lists'}</span>{bundles.map(({ id, name, hint, Icon, apps: wanted }) => {
    const ids = wanted.filter(value => apps.some(app => app.id === value));
    const all = ids.length > 0 && ids.every(value => queue.includes(value));
    return <button key={id} type="button" className="app-bundle" title={pick(hint)} data-bundle={id} data-added={all || undefined} disabled={all || !ids.length} onClick={() => add(ids)}>
      <Icon className="size-4" aria-hidden="true" /><strong>{pick(name)}</strong>
      <em>{all ? <Check className="size-4" aria-hidden="true" /> : <Plus className="size-4" aria-hidden="true" />}<bdi>{ids.length}</bdi></em>
    </button>;
  })}</div>;
}

const links: { id: string; name: string; text: Pair; warn?: Pair }[] = [
  { id: 'nvidia', name: 'NVIDIA App', text: ['NVIDIA drivers and settings', 'تعريفات NVIDIA وإعداداتها'] },
  { id: 'amd', name: 'AMD Adrenalin', text: ['AMD graphics and chipset drivers', 'تعريفات كرت AMD والشيبست'] },
  { id: 'intel', name: 'Intel Drivers', text: ['Intel drivers and downloads', 'تعريفات Intel وتنزيلاتها'] },
  { id: 'tiktok', name: 'TikTok LIVE Studio', text: ['Official TikTok streaming app', 'برنامج بث TikTok الرسمي'] },
  { id: 'memtest', name: 'MemTest86+', text: ['Tests memory from a USB drive', 'يفحص الرام من فلاش USB'] },
  { id: 'occt', name: 'OCCT', text: ['Stability test. The free version is for personal use', 'اختبار ثبات. النسخة المجانية للاستخدام الشخصي'] },
  { id: 'corecycler', name: 'CoreCycler', text: ['Tests each core after an undervolt', 'يختبر كل نواة بعد تقليل الفولت'] },
  { id: 'ycruncher', name: 'y-cruncher', text: ['Heavy processor and memory test', 'اختبار ثقيل للمعالج والرام'] },
  { id: 'zentimings', name: 'ZenTimings', text: ['Shows memory timings on Ryzen', 'يعرض توقيتات الرام على Ryzen'] },
  { id: 'cru', name: 'CRU', text: ['Custom monitor resolutions', 'دقات مخصصة للشاشة'], warn: ['A wrong mode can leave the screen black until you reset it in Safe Mode. Read the reset steps on the page first.', 'الوضع الغلط ممكن يخلي الشاشة سوداء لين ترجّعها من Safe Mode. اقرأ خطوات الرجوع في الصفحة أولًا.'] },
  { id: 'inspector', name: 'NVIDIA Profile Inspector', text: ['Hidden driver settings per game', 'إعدادات تعريف مخفية لكل لعبة'], warn: ['Settings differ by driver version. Export your current profiles before changing anything.', 'الإعدادات تختلف حسب نسخة التعريف. صدّر ملفاتك الحالية قبل أي تغيير.'] },
  { id: 'dlss', name: 'DLSS Swapper', text: ['Changes the DLSS version in a game', 'يبدّل نسخة DLSS داخل اللعبة'], warn: ['It replaces game files. Anti-cheat in online games can block you for that. Use it in single-player games only.', 'يستبدل ملفات اللعبة، وأنظمة منع الغش في ألعاب الأونلاين ممكن تحظرك. استخدمه في الألعاب الفردية فقط.'] },
  { id: 'lossless', name: 'Lossless Scaling', text: ['Paid. Upscaling and frame generation', 'مدفوع. تكبير الصورة وتوليد فريمات'] },
  { id: 'lasso', name: 'Process Lasso', text: ['Processor rules per app. Has a paid edition', 'قواعد معالج لكل برنامج. له نسخة مدفوعة'] },
  { id: 'iperf', name: 'iPerf3', text: ['Measures speed inside your network', 'يقيس السرعة داخل شبكتك'] },
];

export function OfficialLinks({ rtl, t }: { rtl: boolean; t: Translate }) {
  const pick = (pair: Pair) => pair[rtl ? 1 : 0];
  const [asked, ask] = useState<typeof links[number]>();
  const [failed, setFailed] = useState(false);
  const open = (id: string) => { setFailed(false); void native('ownerLink', id).catch(() => setFailed(true)); };
  return <section className="official-links">
    <header><h2>{rtl ? 'أدوات من موقعها الرسمي' : 'Tools from their official site'}</h2>
      <p>{rtl ? 'هذي مو متوفرة بشكل موثوق في WinGet، فنفتح لك صفحة الناشر.' : 'WinGet has no trusted package for these, so Barq opens the publisher page.'}</p></header>
    <div>{links.map(link => <button key={link.id} type="button" data-link={link.id} onClick={() => link.warn ? ask(link) : open(link.id)}>
      <span><bdi dir="ltr">{link.name}</bdi><small>{pick(link.text)}</small></span>{link.warn && <em>{rtl ? 'تنبيه' : 'Caution'}</em>}<ArrowUpRight className="size-4" aria-hidden="true" /></button>)}</div>
    {failed && <p role="alert">{t('DesktopError')}</p>}
    <AlertDialog open={!!asked} onOpenChange={value => { if (!value) ask(undefined); }}>{asked && <AlertDialogContent dir={rtl ? 'rtl' : 'ltr'}>
      <AlertDialogHeader><AlertDialogTitle><bdi>{asked.name}</bdi></AlertDialogTitle><AlertDialogDescription>{pick(asked.warn!)}</AlertDialogDescription></AlertDialogHeader>
      <AlertDialogFooter><AlertDialogCancel>{t('DesktopCancel')}</AlertDialogCancel><AlertDialogAction onClick={() => open(asked.id)}>{rtl ? 'افتح الصفحة' : 'Open page'}</AlertDialogAction></AlertDialogFooter>
    </AlertDialogContent>}</AlertDialog>
  </section>;
}

const toolText: Record<string, Pair> = {
  PresentMon: ['Records frame times. Included with Barq', 'يسجّل زمن الفريمات. مرفق مع Barq'],
  Autoruns: ['Shows everything that starts with Windows', 'يعرض كل شي يشتغل مع Windows'],
  ProcessExplorer: ['A deeper Task Manager from Microsoft', 'مدير مهام أعمق من Microsoft'],
  Ooshutup: ['Windows privacy switches', 'مفاتيح خصوصية Windows'],
  CrystalDiskInfo: ['Drive health, without installing', 'صحة القرص بدون تثبيت'],
  UsbTreeView: ['Shows what each USB port is connected to', 'يعرض وش موصول بكل منفذ USB'],
  LibreHardwareMonitor: ['Temperatures, fans and voltages', 'الحرارة والمراوح والفولت'],
  WizTree: ['Finds what fills the disk', 'يكشف وش ماكل مساحة القرص'],
};
type Act = <T>(operation: () => Promise<T>, success?: (value: T) => void, failure?: string) => Promise<void>;

export function PortableTools({ tools, rtl, t, busy, act, notify }: { tools: Tool[]; rtl: boolean; t: Translate; busy: boolean; act: Act; notify: (key: string) => void }) {
  const [help, setHelp] = useState('');
  const run = (tool: Tool, command: string) => {
    setHelp('');
    void act(() => native<{ status?: string; text?: string } | null>('tool', command, [tool.id]), result => {
      if (result?.text) setHelp(result.text);
      if (result?.status) notify(result.status);
    });
  };
  return <section className="official-links portable-tools">
    <header><h2>{rtl ? 'أدوات تشتغل بدون تثبيت' : 'Tools that run without installing'}</h2>
      <p>{rtl ? 'تنزّلها من ناشرها وتفتحها على طول. مناسبة لجهاز عميل ما تبي تترك فيه شي.' : 'Download from the publisher and open. Good for a customer PC where nothing should stay behind.'}</p></header>
    <div>{tools.map(tool => <article key={tool.id} data-tool={tool.id}>
      <span><bdi dir="ltr">{tool.name}</bdi><small>{toolText[tool.id]?.[rtl ? 1 : 0]}</small>{tool.id === 'WizTree' && <small>{t('PortableWizTreeLicense')}</small>}</span>
      <div>
        {tool.mode === 'Bundled' && <button type="button" disabled={busy} onClick={() => run(tool, 'Verify')}><ShieldCheck size={14} aria-hidden="true" />{rtl ? 'تحقّق' : 'Verify'}</button>}
        {tool.mode !== 'Page' && <button type="button" disabled={busy} title={t(tool.mode === 'Bundled' ? 'PortableCliHelp' : 'PortableChoose')} onClick={() => run(tool, 'Run')}><Play size={14} aria-hidden="true" />{tool.mode === 'Bundled' ? (rtl ? 'الأوامر' : 'Commands') : (rtl ? 'شغّل' : 'Run')}</button>}
        {tool.guide && <button type="button" disabled={busy} onClick={() => run(tool, 'OpenGuide')}>{t(tool.id === 'WizTree' ? 'PortableLicense' : 'PortableUndo')}</button>}
        <button type="button" disabled={busy} title={t('PortablePage')} onClick={() => run(tool, 'OpenPage')}>{rtl ? 'الموقع' : 'Site'}<ArrowUpRight size={14} aria-hidden="true" /></button>
      </div>
    </article>)}</div>
    {help && <pre dir="ltr">{help}</pre>}
  </section>;
}

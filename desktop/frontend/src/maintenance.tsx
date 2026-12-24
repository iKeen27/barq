import './maintenance.css';
import { useRef, useState } from 'react';
import {
  ChevronDown,
  Cpu,
  Download,
  ExternalLink,
  Flame,
  FolderOpen,
  Gamepad2,
  HardDrive,
  RefreshCw,
  ShieldCheck,
  BrushCleaning,
  Wrench,
} from 'lucide-react';
import { native } from './bridge';
import {
  AlertDialog,
  AlertDialogAction,
  AlertDialogCancel,
  AlertDialogContent,
  AlertDialogDescription,
  AlertDialogFooter,
  AlertDialogHeader,
  AlertDialogTitle,
} from './components/alert-dialog';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from './components/collapsible';

type AgeDays = 14 | 30 | 60 | 90;
type CleanupSample = { relativePath: string; logicalBytes: number };
type CleanupPreview = {
  planId: string;
  planPath: string | null;
  status: string;
  count: number;
  logicalBytes: number;
  scannedEntries: number;
  scanLimitReached: boolean;
  skippedEntries: number;
  minimumAgeDays: number;
  sample: CleanupSample[];
};

type StartupEntry = {
  name: string;
  source: string;
  state: string;
  publisher: string | null;
  protection: string | null;
  workingSetMiB: number | null;
  meanCpuPct: number | null;
};
type StartupSection = {
  key: string;
  status: string;
  count: number;
  entries: StartupEntry[];
};
type StartupReview = {
  sampleSeconds: number;
  reportPath: string | null;
  sections: StartupSection[];
};

type XboxService = {
  name: string;
  feature: string;
  presence: string;
  runtime: string;
  startMode: string;
  delayed: string;
  startTriggers: number | null;
  stopTriggers: number | null;
  requires: string[] | null;
  dependents: string[] | null;
  groupPolicy: string;
  policyMode: string;
};

type ConfirmKind = 'ShaderCache' | 'ScanWindowsImage' | 'WindowsIntegrity' | 'RepairWindows';

const ages: AgeDays[] = [14, 30, 60, 90];

const copy = {
  title: ['Cleanup & Maintenance', 'التنظيف والصيانة'],
  intro: ['Review temporary files, storage and Windows health.', 'راجع الملفات المؤقتة والتخزين وصحة Windows.'],
  tempTitle: ['Temporary files', 'الملفات المؤقتة'],
  tempDesc: [
    'Scan your account’s Temp folder for old .tmp files. Scanning saves a local report and deletes nothing.',
    'يفحص مجلد Temp لحسابك بحثًا عن ملفات ‎.tmp القديمة ويحفظ تقريرًا محليًا بدون حذف أي ملف.',
  ],
  reviewNote: ['The helper scans again. Select files there before confirming permanent deletion.', 'تعيد الأداة الفحص. حدّد فيها الملفات اللي تبي تحذفها قبل تأكيد الحذف النهائي.'],
  rescan: ['Scan again','إعادة الفحص'],
  partial: ['Partial scan','فحص جزئي'],
  ageLabel: ['Older than', 'أقدم من'],
  days: ['days', 'يوم'],
  previewBtn: ['Start scan', 'ابدأ الفحص'],
  scanning: ['Scanning…', 'جارٍ الفحص…'],
  openHelper: ['Open cleanup helper', 'فتح أداة التنظيف'],
  exportHelper: ['Export cleanup ZIP', 'تصدير أداة التنظيف ZIP'],
  showReport: ['Show report', 'فتح مكان التقرير'],
  eligibleFiles: ['Eligible .tmp files', 'ملفات .tmp المؤهلة'],
  totalSize: ['Candidate size', 'حجم الملفات المرشحة'],
  scannedItems: ['Scanned items', 'العناصر المفحوصة'],
  scanLimitNote: [
    'Scan reached the 10,000-entry safety cap; older items may remain.',
    'توقف الفحص عند حد الأمان (10,000 عنصر)؛ قد توجد ملفات إضافية.',
  ],
  skippedNote: ['skipped protected/reparse items', 'عنصر تم تجاوزه للحماية'],
  noCandidates: ['No eligible .tmp files matched this age range.', 'لا توجد ملفات .tmp مطابقة لهذه المدة.'],
  largestCandidates: ['Largest candidates', 'أكبر الملفات المرشحة'],
  storageTitle: ['Windows Storage & Shader Cache', 'تخزين Windows وذاكرة التظليل'],
  storageDesc: [
    'Open built-in Windows Storage settings or review DirectX Shader Cache safely.',
    'افتح إعدادات التخزين الرسمية في Windows أو راجع ذاكرة DirectX Shader Cache.',
  ],
  storageSense: ['Storage Sense', 'استشعار التخزين (Storage Sense)'],
  storageSenseHint: ['Automatic periodic cleanup schedule and scope', 'جدول ونطاق التنظيف التلقائي الدوري'],
  cleanupRecs: ['Cleanup recommendations', 'توصيات التنظيف'],
  cleanupRecsHint: ['Review temporary files and unused items in Settings', 'مراجعة الملفات المؤقتة والعناصر غير المستخدمة'],
  shaderCache: ['DirectX Shader Cache (Fortnite DX12)', 'ذاكرة DirectX Shader Cache (فورتنايت DX12)'],
  shaderCacheHint: ['Manual troubleshooting guide via Windows Storage', 'إرشاد يدوي لحل التقطيع عبر إعدادات التخزين'],
  integrityTitle: ['Windows Integrity & Repair', 'سلامة وإصلاح ملفات Windows'],
  integrityDesc: [
    'Verify system files in read-only mode or run elevated DISM + SFC repair when corruption is detected.',
    'افحص ملفات النظام بوضع القراءة فقط، أو نفّذ إصلاح DISM + SFC بصلاحية المسؤول عند وجود تلف.',
  ],
  dismScan: ['DISM ScanHealth', 'فحص صورة النظام (DISM ScanHealth)'],
  dismScanHint: ['Read-only image check in elevated Console', 'فحص قراءة فقط لصورة Windows عبر موجه الأوامر'],
  sfcVerify: ['SFC Verify Only', 'فحص ملفات النظام (SFC Verify)'],
  sfcVerifyHint: ['Verify protected system files without repairing', 'التحقق من سلامة الملفات المحمية بدون تعديل'],
  repairAll: ['Repair Windows (DISM + SFC)', 'إصلاح Windows (DISM + SFC)'],
  repairAllHint: ['Runs RestoreHealth then sfc /scannow as Administrator', 'يشغّل RestoreHealth ثم sfc /scannow كمسؤول'],
  repairBadge: ['Admin', 'مسؤول'],
  startupTitle: ['Startup & Running Processes', 'برامج بدء التشغيل والعمليات'],
  startupDesc: [
    'Read-only inventory of logon items, services, scheduled tasks, Startup folders, and active process usage.',
    'جرد قراءة فقط لبرامج بدء التشغيل، الخدمات، المهام المجدولة، واستهلاك العمليات الحالية.',
  ],
  runStartup: ['Inspect startup', 'فحص بدء التشغيل'],
  xboxTitle: ['Xbox & Gaming Services', 'خدمات Xbox والألعاب'],
  xboxDesc: [
    'Read-only state, startup mode, triggers, and Group Policy status for the six Xbox services.',
    'عرض حالة التشغيل ونوع البدء والمحفزات وسياسة المجموعة لخدمات Xbox الست (قراءة فقط).',
  ],
  runXbox: ['Inspect Xbox services', 'فحص خدمات Xbox'],
  serviceCol: ['Service', 'الخدمة'],
  featureCol: ['Feature', 'الوظيفة'],
  stateCol: ['Runtime', 'الحالة'],
  modeCol: ['Startup', 'بدء التشغيل'],
  triggersCol: ['Triggers', 'المحفزات'],
  policyCol: ['Policy', 'السياسة'],
  confirmCancel: ['Cancel', 'إلغاء'],
  confirmContinue: ['Continue', 'متابعة'],
  shaderConfirmTitle: ['Open DirectX Shader Cache review', 'مراجعة DirectX Shader Cache'],
  shaderConfirmBody: [
    'Barq will open Windows Storage settings so you can review Temporary files > DirectX Shader Cache yourself. The first match after clearing shader cache may stutter while caches rebuild.',
    'سيفتح Barq إعدادات التخزين في Windows لتراجع Temporary files > DirectX Shader Cache بنفسك. أول مباراة بعد المسح قد تشهد تقطيعاً مؤقتاً حتى إعادة بناء الكاش.',
  ],
  scanDismTitle: ['Run DISM ScanHealth', 'تشغيل DISM ScanHealth'],
  scanDismBody: [
    'Opens an elevated Command Prompt from System32 and runs DISM /Online /Cleanup-Image /ScanHealth in read-only check mode.',
    'يفتح موجه أوامر بصلاحية المسؤول من System32 لتشغيل DISM /ScanHealth كفحص فقط بدون تعديل.',
  ],
  scanSfcTitle: ['Run SFC Verify Only', 'تشغيل SFC Verify Only'],
  scanSfcBody: [
    'Opens an elevated Command Prompt from System32 and runs sfc /verifyonly without modifying system files.',
    'يفتح موجه أوامر بصلاحية المسؤول من System32 لتشغيل sfc /verifyonly للتحقق بدون تعديل.',
  ],
  repairTitle: ['Repair Windows image & files', 'إصلاح صورة وملفات Windows'],
  repairBody: [
    'Opens an elevated Command Prompt from System32 to run DISM /RestoreHealth followed by sfc /scannow. Keep the window open until both finish.',
    'يفتح موجه أوامر بصلاحية المسؤول لتشغيل DISM /RestoreHealth ثم sfc /scannow. أبقِ النافذة مفتوحة حتى اكتمال الفحص والإصلاح.',
  ],
  statusExported: ['Cleanup helper ZIP exported.', 'تم تصدير حزمة أداة التنظيف بنجاح.'],
  statusHelperOpened: ['Opened the standalone Temp cleanup helper.', 'تم فتح أداة تنظيف Temp المستقلة.'],
  statusStarted: ['Opened the elevated console. Check its window for results.', 'تم فتح نافذة موجه الأوامر كمسؤول. تابع النتائج هناك.'],
  statusCancelled: ['Elevation was cancelled. No command ran.', 'تم إلغاء طلب الصلاحية ولم يتم تشغيل أي أمر.'],
  statusError: ['Could not complete the maintenance action.', 'تعذّر إكمال عملية الصيانة.'],
  working: ['Working…', 'جارٍ التنفيذ…'],
  showingTop: ['Showing first 25 entries in this section; full list is in the local report.', 'يتم عرض أول 25 عنصراً هنا؛ القائمة الكاملة محفوظة في التقرير المحلي.'],
} as const;

const sectionNames: Record<string, [string, string]> = {
  Logon: ['Logon entries', 'برامج تسجيل الدخول'],
  Services: ['Windows services', 'خدمات Windows'],
  ScheduledTasks: ['Scheduled tasks', 'المهام المجدولة'],
  StartupFolders: ['Startup folders', 'مجلدات Startup'],
  RunningProcesses: ['Running processes', 'العمليات النشطة'],
};

const tokenNames: Record<string, [string, string]> = {
  XboxSvcAccessories: ['Xbox Accessories', 'ملحقات Xbox'],
  XboxSvcAuth: ['Xbox Live Auth', 'تسجيل دخول Xbox'],
  XboxSvcSaves: ['Xbox Cloud Saves', 'حفظ سحابي Xbox'],
  XboxSvcNetwork: ['Xbox Networking', 'شبكة Xbox'],
  XboxSvcGaming: ['Gaming Services', 'خدمات الألعاب'],
  Running: ['Running', 'قيد التشغيل'],
  Stopped: ['Stopped', 'متوقفة'],
  Observed: ['Observed', 'مرصودة'],
  Missing: ['Missing', 'غير موجودة'],
  Partial: ['Partial', 'جزئي'],
  Automatic: ['Automatic', 'تلقائي'],
  Manual: ['Manual', 'يدوي'],
  Disabled: ['Disabled', 'معطّل'],
  NotObserved: ['None', 'لا توجد'],
  NotApplicable: ['N/A', 'غير منطبق'],
  Yes: ['Delayed', 'مؤجّل'],
  No: ['Immediate', 'فوري'],
  Unknown: ['Unknown', 'غير معروف'],
};

function formatBytes(bytes: number, locale: 'en' | 'ar') {
  if (bytes < 1024) return `${bytes.toLocaleString(locale)} B`;
  const units = ['KB', 'MB', 'GB', 'TB'];
  let value = bytes / 1024;
  let idx = 0;
  while (value >= 1024 && idx < units.length - 1) {
    value /= 1024;
    idx++;
  }
  return `${value.toLocaleString(locale, { maximumFractionDigits: 1 })} ${units[idx]}`;
}

export function Maintenance({ locale }: { locale: 'en' | 'ar'; active: boolean }) {
  const rtl = locale === 'ar';
  const say = (key: keyof typeof copy) => copy[key][rtl ? 1 : 0];
  const tok = (value: string) => tokenNames[value]?.[rtl ? 1 : 0] ?? value;

  const [age, setAge] = useState<AgeDays>(14);
  const [scanning,setScanning] = useState(false);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<keyof typeof copy | ''>('');
  const [cleanup, setCleanup] = useState<CleanupPreview>();
  const [startup, setStartup] = useState<StartupReview>();
  const [xbox, setXbox] = useState<XboxService[]>();
  const [confirmKind, setConfirmKind] = useState<ConfirmKind>();
  const confirmOrigin = useRef<HTMLElement | null>(null);

  async function runAction<T>(fn: () => Promise<T>, onSuccess: (data: T) => void) {
    setBusy(true);
    setNotice('');
    try {
      const result = await fn();
      onSuccess(result);
    } catch {
      setNotice('statusError');
    } finally {
      setBusy(false);
    }
  }

  async function scan() {
    setScanning(true);
    setCleanup(undefined);
    await runAction(async()=>{
      const result=await native<CleanupPreview>('maintCleanupPreview',String(age));
      if(result.minimumAgeDays!==age) throw new Error('Unexpected cleanup age');
      return result;
    },setCleanup);
    setScanning(false);
  }

  function askConfirm(kind: ConfirmKind) {
    confirmOrigin.current = document.activeElement instanceof HTMLElement ? document.activeElement : null;
    setConfirmKind(kind);
  }

  async function executeConfirmed() {
    const kind = confirmKind;
    setConfirmKind(undefined);
    if (!kind) return;
    if (kind === 'ShaderCache') {
      await runAction(
        () => native('maintOpenSettings', 'ShaderCache'),
        () => setNotice('')
      );
      return;
    }
    await runAction(
      () => native<{ status: string }>('maintRepair', kind),
      result => setNotice(result.status.endsWith('Cancelled') ? 'statusCancelled' : 'statusStarted')
    );
  }

  const confirmMeta: Record<ConfirmKind, { title: string; body: string }> = {
    ShaderCache: { title: say('shaderConfirmTitle'), body: say('shaderConfirmBody') },
    ScanWindowsImage: { title: say('scanDismTitle'), body: say('scanDismBody') },
    WindowsIntegrity: { title: say('scanSfcTitle'), body: say('scanSfcBody') },
    RepairWindows: { title: say('repairTitle'), body: say('repairBody') },
  };

  return (
    <div className="maint-scroll"><div className="apps-workspace maint-workspace">
      <div className="work-heading">
        <div>
          <h1>{say('title')}</h1>
          <p>{say('intro')}</p>
        </div>
        {((busy && !scanning) || notice) && (
          <p role="status" className="operation-status">
            {busy ? say('working') : notice && say(notice)}
          </p>
        )}
      </div>

      <section className="maint-card maint-clean" aria-label={say('tempTitle')}>
        <div className="maint-hero">
          <button type="button" className="scan-orb" disabled={busy} onClick={()=>void scan()}
            aria-busy={scanning} aria-live="polite">
            {cleanup?<><strong dir="ltr">{formatBytes(cleanup.logicalBytes,locale)}</strong>
              <span><RefreshCw size={13} aria-hidden/>{say('rescan')}</span></>:
              <>{scanning?<RefreshCw size={28} aria-hidden/>:<BrushCleaning size={30} aria-hidden/>}
              {say(scanning?'scanning':'previewBtn')}</>}
          </button>
          <div className="maint-scope">
          <h2>{say('tempTitle')}</h2>
          <p>{say('tempDesc')}</p>
          <div className="maint-age-group" role="group" aria-label={say('ageLabel')}>
            <span className="text-xs text-muted-foreground">{say('ageLabel')}:</span>
            {ages.map(days => (
              <button
                key={days}
                type="button"
                className="filter-pill"
                data-active={age === days}
                aria-pressed={age === days}
                disabled={busy}
                onClick={() => { if(days!==age){setAge(days);setCleanup(undefined);setNotice('');} }}
              >
                <bdi>{days}</bdi> {say('days')}
              </button>
            ))}
          </div>
          </div>
        </div>
        <div className="actions">
          <button
            type="button"
            className="secondary"
            disabled={busy}
            onClick={() =>
              void runAction(
                () => native('maintOpenHelper',String(age)),
                () => setNotice('statusHelperOpened')
              )
            }
          >
            <ExternalLink className="size-4" aria-hidden="true" />
            {say('openHelper')}
          </button>
          <button
            type="button"
            className="secondary"
            disabled={busy}
            onClick={() =>
              void runAction(
                () => native<{ status: string } | null>('maintExportHelper'),
                res => {
                  if (res?.status === 'CleanupHelperExported') setNotice('statusExported');
                }
              )
            }
          >
            <Download className="size-4" aria-hidden="true" />
            {say('exportHelper')}
          </button>
          {cleanup?.planPath && (
            <button
              type="button"
              className="quiet"
              disabled={busy}
              onClick={() => void runAction(() => native('maintShowReport', cleanup.planPath!), () => {})}
            >
              <FolderOpen className="size-4" aria-hidden="true" />
              {say('showReport')}
            </button>
          )}
        </div>

        <p className="maint-note">{say('reviewNote')}</p>
        {cleanup && (
          <div className="maint-preview-body" role="status">
            <div className="maint-metrics">
              <div className="maint-metric">
                <span>{say('eligibleFiles')}</span>
                <strong><bdi>{cleanup.count.toLocaleString(locale)}</bdi></strong>
              </div>
              <div className="maint-metric">
                <span>{say('totalSize')}</span>
                <strong><bdi>{formatBytes(cleanup.logicalBytes, locale)}</bdi></strong>
              </div>
              <div className="maint-metric">
                <span>{say('scannedItems')}</span>
                <strong><bdi>{cleanup.scannedEntries.toLocaleString(locale)}</bdi></strong>
              </div>
            </div>
            {(cleanup.scanLimitReached || cleanup.skippedEntries > 0) && (
              <p className="readiness-warning">
                <strong>{say('partial')} · </strong>{cleanup.scanLimitReached ? say('scanLimitNote') : ''}{' '}
                {cleanup.skippedEntries > 0
                  ? `(${cleanup.skippedEntries.toLocaleString(locale)} ${say('skippedNote')})`
                  : ''}
              </p>
            )}
            {cleanup.sample.length === 0 ? (
              <p className="text-xs text-muted-foreground">{say('noCandidates')}</p>
            ) : (
              <div className="maint-sample-wrap">
                <h3>{say('largestCandidates')}</h3>
                <ul className="maint-sample-list">
                  {cleanup.sample.map(item => (
                    <li key={item.relativePath}>
                      <code dir="ltr" title={item.relativePath}>{item.relativePath}</code>
                      <span><bdi>{formatBytes(item.logicalBytes, locale)}</bdi></span>
                    </li>
                  ))}
                </ul>
              </div>
            )}
          </div>
        )}
      </section>

      {/* 2-Column Storage & System Repair Grid */}
      <div className="maint-grid">
        <section className="maint-card" aria-label={say('storageTitle')}>
          <div className="maint-card-title">
            <HardDrive className="size-4 text-foreground" aria-hidden="true" />
            <div>
              <h2>{say('storageTitle')}</h2>
              <p>{say('storageDesc')}</p>
            </div>
          </div>
          <div className="maint-tool-list">
            <button
              type="button"
              className="maint-tool-row"
              disabled={busy}
              onClick={() => void runAction(() => native('maintOpenSettings', 'StorageSense'), () => {})}
            >
              <div>
                <strong>{say('storageSense')}</strong>
                <small>{say('storageSenseHint')}</small>
              </div>
              <ExternalLink className="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
            </button>
            <button
              type="button"
              className="maint-tool-row"
              disabled={busy}
              onClick={() => void runAction(() => native('maintOpenSettings', 'CleanupRecommendations'), () => {})}
            >
              <div>
                <strong>{say('cleanupRecs')}</strong>
                <small>{say('cleanupRecsHint')}</small>
              </div>
              <ExternalLink className="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
            </button>
            <button
              type="button"
              className="maint-tool-row"
              disabled={busy}
              onClick={() => askConfirm('ShaderCache')}
            >
              <div>
                <strong>{say('shaderCache')}</strong>
                <small>{say('shaderCacheHint')}</small>
              </div>
              <Flame className="size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
            </button>
          </div>
        </section>

        <section className="maint-card" aria-label={say('integrityTitle')}>
          <div className="maint-card-title">
            <ShieldCheck className="size-4 text-foreground" aria-hidden="true" />
            <div>
              <h2>{say('integrityTitle')}</h2>
              <p>{say('integrityDesc')}</p>
            </div>
          </div>
          <div className="maint-tool-list">
            <button
              type="button"
              className="maint-tool-row"
              disabled={busy}
              onClick={() => askConfirm('ScanWindowsImage')}
            >
              <div>
                <strong>{say('dismScan')}</strong>
                <small>{say('dismScanHint')}</small>
              </div>
              <span className="tweak-badge tweak-badge-guided">{say('repairBadge')}</span>
            </button>
            <button
              type="button"
              className="maint-tool-row"
              disabled={busy}
              onClick={() => askConfirm('WindowsIntegrity')}
            >
              <div>
                <strong>{say('sfcVerify')}</strong>
                <small>{say('sfcVerifyHint')}</small>
              </div>
              <span className="tweak-badge tweak-badge-guided">{say('repairBadge')}</span>
            </button>
            <button
              type="button"
              className="maint-tool-row"
              disabled={busy}
              onClick={() => askConfirm('RepairWindows')}
            >
              <div>
                <strong>{say('repairAll')}</strong>
                <small>{say('repairAllHint')}</small>
              </div>
              <span className="tweak-badge tweak-badge-experimental">
                <Wrench className="me-1 size-3" aria-hidden="true" />
                {say('repairBadge')}
              </span>
            </button>
          </div>
        </section>
      </div>

      {/* System Inspectors */}
      <div className="maint-grid">
        <section className="maint-card" aria-label={say('startupTitle')}>
          <div className="maint-card-head">
            <div className="maint-card-title">
              <Cpu className="size-4 text-foreground" aria-hidden="true" />
              <div>
                <h2>{say('startupTitle')}</h2>
                <p>{say('startupDesc')}</p>
              </div>
            </div>
            <div className="actions">
              <button
                type="button"
                className="secondary"
                disabled={busy}
                onClick={() =>
                  void runAction(() => native<StartupReview>('maintStartupReview'), data => setStartup(data))
                }
              >
                {say('runStartup')}
              </button>
              {startup?.reportPath && (
                <button
                  type="button"
                  className="quiet"
                  disabled={busy}
                  onClick={() => void runAction(() => native('maintShowReport', startup.reportPath!), () => {})}
                >
                  <FolderOpen className="size-4" aria-hidden="true" />
                  {say('showReport')}
                </button>
              )}
            </div>
          </div>

          {startup && (
            <div className="maint-inspector-list">
              {startup.sections.map(sec => (
                <Collapsible key={sec.key} className="maint-collapsible">
                  <CollapsibleTrigger className="maint-collapsible-trigger">
                    <span>{sectionNames[sec.key]?.[rtl ? 1 : 0] ?? sec.key}</span>
                    <span className="flex items-center gap-2">
                      <span className="tweak-group-count"><bdi>{sec.count}</bdi></span>
                      <ChevronDown className="size-4 text-muted-foreground" aria-hidden="true" />
                    </span>
                  </CollapsibleTrigger>
                  <CollapsibleContent className="maint-collapsible-body">
                    {sec.count > sec.entries.length && <p className="mb-2 text-xs">{say('showingTop')}</p>}
                    <ul className="maint-entry-list">
                      {sec.entries.map((entry, idx) => (
                        <li key={`${entry.name}-${idx}`}>
                          <div className="min-w-0 flex-1">
                            <strong className="block truncate text-xs text-foreground">{entry.name}</strong>
                            <small className="block truncate text-[11px]">
                              {entry.state}
                              {entry.publisher ? ` · ${entry.publisher}` : ''}
                              {entry.workingSetMiB !== null ? ` · ${entry.workingSetMiB} MiB` : ''}
                              {entry.meanCpuPct !== null ? ` · ${entry.meanCpuPct}% CPU` : ''}
                            </small>
                          </div>
                          {entry.protection && entry.protection !== 'None' && (
                            <span className="tweak-badge tweak-badge-guided">{entry.protection}</span>
                          )}
                        </li>
                      ))}
                    </ul>
                  </CollapsibleContent>
                </Collapsible>
              ))}
            </div>
          )}
        </section>

        <section className="maint-card" aria-label={say('xboxTitle')}>
          <div className="maint-card-head">
            <div className="maint-card-title">
              <Gamepad2 className="size-4 text-foreground" aria-hidden="true" />
              <div>
                <h2>{say('xboxTitle')}</h2>
                <p>{say('xboxDesc')}</p>
              </div>
            </div>
            <button
              type="button"
              className="secondary"
              disabled={busy}
              onClick={() =>
                void runAction(
                  () => native<{ services: XboxService[] }>('maintXboxServices'),
                  data => setXbox(data.services)
                )
              }
            >
              {say('runXbox')}
            </button>
          </div>

          {xbox && (
            <div className="maint-service-list">
              {xbox.map(svc => (
                <div key={svc.name} className="maint-service-row">
                  <div className="min-w-0 flex-1">
                    <div className="flex flex-wrap items-center gap-2">
                      <code dir="ltr" className="font-semibold text-foreground">{svc.name}</code>
                      <span className="text-xs text-muted-foreground">{tok(svc.feature)}</span>
                    </div>
                    <small className="block text-[11px]">
                      {say('modeCol')}: {tok(svc.startMode)} · {tok(svc.delayed)}
                      {svc.startTriggers !== null ? ` · ${say('triggersCol')}: ${svc.startTriggers}/${svc.stopTriggers ?? 0}` : ''}
                      {svc.groupPolicy !== 'NotObserved' ? ` · ${say('policyCol')}: ${tok(svc.policyMode)}` : ''}
                    </small>
                  </div>
                  <span
                    className={`tweak-badge ${
                      svc.runtime === 'Running'
                        ? 'tweak-badge-direct'
                        : svc.presence === 'Missing'
                          ? 'tweak-badge-experimental'
                          : 'tweak-badge-guided'
                    }`}
                  >
                    {svc.presence === 'Missing' ? tok('Missing') : tok(svc.runtime)}
                  </span>
                </div>
              ))}
            </div>
          )}
        </section>
      </div>

      <AlertDialog open={!!confirmKind} onOpenChange={open => { if (!open) setConfirmKind(undefined); }}>
        {confirmKind && (
          <AlertDialogContent className="maint-dialog" dir={rtl?'rtl':'ltr'}
            onCloseAutoFocus={event => {
              event.preventDefault();
              confirmOrigin.current?.focus();
            }}
          >
            <AlertDialogHeader>
              <AlertDialogTitle>{confirmMeta[confirmKind].title}</AlertDialogTitle>
              <AlertDialogDescription>{confirmMeta[confirmKind].body}</AlertDialogDescription>
            </AlertDialogHeader>
            <AlertDialogFooter>
              <AlertDialogCancel>{say('confirmCancel')}</AlertDialogCancel>
              <AlertDialogAction onClick={() => void executeConfirmed()}>{say('confirmContinue')}</AlertDialogAction>
            </AlertDialogFooter>
          </AlertDialogContent>
        )}
      </AlertDialog>
    </div></div>
  );
}

import { createRoot } from 'react-dom/client';
import { lazy, Suspense, useEffect, useLayoutEffect, useState } from 'react';
import { Activity, HeartPulse, Bookmark, Cpu, Settings, Languages, Package, RefreshCw, SlidersHorizontal, Sparkles, Settings2 } from 'lucide-react';
import { Tabs, TabsContent, TabsList, TabsTrigger } from './components/tabs';
import { Apps, type Catalog, type Translate } from './apps';
import { Overview } from './overview';
import { Links } from './handoff';
import { FileText } from 'lucide-react';
import { ClientReport } from './report';
import { MotionConfig, motion } from 'motion/react';
import { native } from './bridge';
import './styles.css';
import './barq.css';
// Apps shares the search field and filter counts, so these load with the shell.
import './tweaks.css';
import './apps.css';
import './life.css';
import { PanelLeft, Layers, LayoutGrid } from 'lucide-react';
import { BootScreen, beginLoading } from './boot';
import { Preferences, usePreferences } from './preferences';
import { RestorePoint } from './restore-point';
import { SidebarSocial } from './social';
import { LimitedMotion, useProximity } from './display';

type Language = 'en' | 'ar';
type Resources = Record<string, string>;
const tabs = ['AppsTab', 'HealthTab', 'OverviewTab', 'TweaksTab', 'ConfigTab', 'MaintenanceTab', 'TestsTab', 'ObsTab', 'UpdatesTab', 'LinksTab'] as const;
type TabKey = typeof tabs[number];

const tabIcons: Record<TabKey, typeof Package> = {
  AppsTab: LayoutGrid,
  HealthTab: HeartPulse,
  OverviewTab: Cpu,
  TweaksTab: SlidersHorizontal,
  ConfigTab: Settings2,
  MaintenanceTab: Sparkles,
  TestsTab: Activity,
  ObsTab: Layers,
  UpdatesTab: RefreshCw,
  LinksTab: Bookmark,
};

const Tweaks = lazy(() => import('./tweaks').then(module => ({ default: module.Tweaks })));
const Health = lazy(() => import('./health').then(module => ({ default: module.Health })));
const Maintenance = lazy(() => import('./maintenance').then(module => ({ default: module.Maintenance })));
const Updates = lazy(() => import('./updates'));
const Config = lazy(() => import('./config'));
const Tests = lazy(() => import('./tests'));
const ObsTools = lazy(() => import('./obs-tools'));
const desktopStrings = {
  TweakCategoryCompetitive: ['Competitive', 'الألعاب التنافسية'],
  TweakCategoryAdvanced: ['Advanced', 'متقدمة'],
  TweakCategoryExperimental: ['Experimental', 'تجريبية'],
  TweakCategoryTroubleshooting: ['Troubleshooting', 'حل المشكلات'],
  ObsTab: ['Presets', 'الإعدادات الجاهزة'],
  PresetSpaceNeeded: ['Estimated space needed', 'المساحة المطلوبة تقديريًا'],
  PresetSpaceAvailable: ['Free space at destination', 'المساحة المتاحة في وجهة النسخ'],
  AppsHint: ['Select apps to queue, or open their names for details.', 'حدّد البرامج لإضافتها للقائمة، أو اضغط على الاسم للتفاصيل.'],
  CardsView: ['Cards', 'بطاقات'],
  ListView: ['List', 'قائمة'],
  CollapseMenu: ['Collapse sidebar', 'طي القائمة'],
  ExpandMenu: ['Expand sidebar', 'فتح القائمة'],
  HealthTab: ['PC Check', 'فحص الأخطاء'],
  ConfigTab: ['Config', 'إعداد النظام'],
  OverviewTab: ['Device Overview', 'نظرة على الجهاز'],
  MaintenanceTab: ['Cleanup & Maintenance', 'التنظيف والصيانة'],
  UpdatesTab: ['Windows Update', 'تحديث Windows'],
  LegacyAccess: ['Open classic Barq', 'افتح واجهة Barq السابقة'],
  LoadingCatalog: ['Loading app catalog…', 'جارٍ تحميل قائمة التطبيقات…'],
  DesktopError: ['Barq could not complete the action. Try again.', 'تعذّر إكمال العملية. جرّب مرة أخرى.'],
  DesktopStartError: ['Could not load the local catalog or language file. Check that the package is fully extracted.', 'تعذّر تحميل قائمة البرامج أو ملف اللغة. تأكد من فك ضغط الحزمة بالكامل.'],
  DesktopRetryCatalog: ['Retry loading', 'إعادة التحميل'],
  DesktopNavigation: ['Barq sections', 'أقسام Barq'],
  InstallerStatus: ['WinGet status', 'حالة WinGet'],
  DesktopReview: ['Review install list', 'راجع قائمة التثبيت'],
  DesktopConfirm: ['Continue', 'متابعة'],
  DesktopRemove: ['Remove', 'إزالة'],
  DesktopLauncher: ['Open Barq.exe to load the local catalog.', 'افتح Barq.exe لتحميل قائمة التطبيقات المحلية.'],
  DesktopVerifyTool: ['Verify bundled copy', 'تحقّق من النسخة المرفقة'],
  PortableVerified: ['The bundled tool matches the reviewed copy.', 'الأداة المرفقة تطابق النسخة التي تمت مراجعتها.'],
  DesktopNoRun: ['No WinGet results yet.', 'لا توجد نتائج WinGet بعد.'],
  DesktopWorking: ['Working…', 'جارٍ التنفيذ…'],
  DesktopRetrySelection: ['Choose the incomplete items to retry.', 'اختر العناصر غير المكتملة التي تريد إعادة محاولتها.']
} as const;

async function loadResources(language: Language): Promise<Resources> {
  const response = await fetch(`/locale/${language}.json`, {cache:'no-store'});
  if (!response.ok) throw new Error('Missing language resources');
  const dictionary: Resources = await response.json();
  if (!dictionary?.AppsTab || !dictionary.TweaksTab) throw new Error('Incomplete language resources');
  return dictionary;
}

function App() {
  const prefs=usePreferences();
  const folded=prefs.folded;
  const limited=prefs.motion!=='full';
  const [changing,setChanging]=useState(false);
  const [language, setLanguage] = useState<Language>('en');
  const [resources, setResources] = useState<Resources>({});
  const [catalog, setCatalog] = useState<Catalog>();
  const [tab, setTab] = useState<string>(tabs[0]);
  useProximity(limited,tab);
  const [visitedTweaks, setVisitedTweaks] = useState(false);
  const [selected, setSelected] = useState<string[]>([]);
  const [visitedMaintenance, setVisitedMaintenance] = useState(false);
  useEffect(() => {
    if (tab === 'TweaksTab') setVisitedTweaks(true);
    if (tab === 'MaintenanceTab') setVisitedMaintenance(true);
  }, [tab]);
  const [error, setError] = useState('');
  const [about, setAbout] = useState({ version: '', contact: '' });
  const [startup, restart] = useState(0);
  const rtl = language === 'ar';
  const t: Translate = (key) => desktopStrings[key as keyof typeof desktopStrings]?.[rtl ? 1 : 0] ?? resources[key] ?? key;

  useEffect(() => {
    let stopped = false;
    let timer: number;
    async function start(attempt = 0) {
      try {
        const data = await native<{ language: Language; catalog: Catalog; version?: string; contact?: string }>('bootstrap');
        if (stopped) return;
        if (!data.catalog?.apps?.length || !Array.isArray(data.catalog.tools)) throw new Error('Incomplete catalog');
        setLanguage(data.language);
        setAbout({ version: data.version ?? '', contact: data.contact ?? '' });
        const dictionary = await loadResources(data.language);
        if (stopped) return;
        setResources(dictionary);
        // Before the pages render, so each of them finds its first read already on the way.
        beginLoading();
        setCatalog(data.catalog);
      } catch (failure) {
        if (stopped) return;
        if (failure instanceof Error && failure.message === 'Open Barq.exe') setError('DesktopLauncher');
        else if (attempt < 2) timer = window.setTimeout(() => void start(attempt+1), attempt ? 3000 : 1000);
        else setError('DesktopStartError');
      }
    }
    void start();
    return () => { stopped = true; window.clearTimeout(timer); };
  }, [startup]);

  useLayoutEffect(() => {
    document.documentElement.lang = language;
    document.documentElement.dir = rtl ? 'rtl' : 'ltr';
  }, [language, rtl]);

  async function switchLanguage() {
    if(changing)return;
    setChanging(true);
    const next = rtl ? 'en' : 'ar';
    try {
      const dictionary = await loadResources(next);
      await native('language', next);
      setResources(dictionary);
      setLanguage(next); setError('');
    } catch { setError('DesktopError'); }
    finally {setChanging(false);}
  }

  return (
    <LimitedMotion.Provider value={limited}>
    <MotionConfig reducedMotion={limited ? 'always' : 'never'} {...(limited && { transition: { duration: 0 } })}>
    <BootScreen intro={prefs.intro} limited={limited} close={prefs.closeIntro} rtl={rtl} failed={!!error}/>
    <Tabs orientation="vertical" value={tab} onValueChange={setTab} dir={rtl ? 'rtl' : 'ltr'} activationMode="manual" className={'app-shell' + (folded ? ' folded' : '')}>
      <div className="aurora" aria-hidden="true"><i /><i /></div>
      <aside className="app-sidebar">
        <div className="sidebar-top">
          <div className="brand-row">
            <button className="brand" dir="ltr" aria-label="Barq" onClick={() => setTab('AppsTab')}>
              <img src="/Barq.svg" alt="" width="34" height="34" />
              <strong className="brand-text">Barq</strong>
            </button>
            <button className="collapse-menu" title={t(folded ? 'ExpandMenu' : 'CollapseMenu')}
              aria-label={t(folded ? 'ExpandMenu' : 'CollapseMenu')} aria-expanded={!folded} onClick={() => prefs.save({...prefs.settings,side:folded?(prefs.narrow?'open':'auto'):'folded'})}>
              <PanelLeft size={18} />
            </button>
          </div>
          <TabsList variant="line" className="app-nav" aria-label={t('DesktopNavigation')}>
            {tabs.map(key => {
              const Icon = tabIcons[key];
              const labelText = resources.AppsTab || key in desktopStrings ? t(key) : key.replace('Tab', '');
              return (
                <TabsTrigger key={key} value={key} title={labelText} aria-label={labelText}>
                  {tab === key && <motion.span layoutId="nav-glide" className="nav-glide" aria-hidden="true" transition={limited ? { duration: 0 } : { type: 'spring', stiffness: 420, damping: 36 }} />}
                  <Icon className="size-4 shrink-0" aria-hidden="true" />
                  <span className="nav-label">{labelText}</span>
                </TabsTrigger>
              );
            })}
          </TabsList>
        </div>
        <div className="sidebar-footer">
          {catalog && <RestorePoint rtl={rtl} />}
          {catalog && <button className="lang-toggle report-trigger" aria-pressed={tab==='Report'} onClick={()=>setTab('Report')}
            title={rtl?'تقرير العميل':'Client report'} aria-label={rtl?'تقرير العميل':'Client report'}>
            <FileText className="size-4 shrink-0"/><span className="lang-label">{rtl?'تقرير العميل':'Client report'}</span>
          </button>}
          <button className="lang-toggle pref-trigger" aria-pressed={tab==='Preferences'} title={rtl?'التفضيلات':'Preferences'} aria-label={rtl?'التفضيلات':'Preferences'} onClick={()=>setTab('Preferences')}>
            <Settings className="size-4 shrink-0"/><span className="lang-label">{rtl?'التفضيلات':'Preferences'}</span>
          </button>
          <button className="lang-toggle" lang={rtl ? 'en' : 'ar'} title={rtl ? 'English' : 'العربية'} aria-label={rtl ? 'English' : 'العربية'} disabled={!catalog||changing} onClick={() => void switchLanguage()}>
            <Languages className="size-4 shrink-0" aria-hidden="true" />
            <span className="lang-label">{rtl ? 'English' : 'العربية'}</span>
          </button>
          <SidebarSocial rtl={rtl} />
        </div>
      </aside>
      <main className="app-main">
        {tab==='Preferences' && <Preferences prefs={prefs} rtl={rtl} language={switchLanguage} busy={changing} about={about} onContact={contact => setAbout(current => ({ ...current, contact }))}
          legacyLabel={t('LegacyAccess')} legacy={()=>void native('legacy').catch(()=>setError('DesktopError'))}/>}
        {tab==='Report' && <ClientReport key={language} t={t} selected={selected} rtl={rtl}/>}
        {error && <div role="alert" className="app-error">{t(error)}
          {error==='DesktopStartError' && <button className="secondary mx-2" onClick={()=>{
            setError(''); setTab('AppsTab'); restart(n=>n+1);
          }}><RefreshCw size={16}/>{t('DesktopRetryCatalog')}</button>}
        </div>}
        <TabsContent value="AppsTab" forceMount className="app-content">
          {catalog ? <Apps catalog={catalog} t={t} active={tab === 'AppsTab'} rtl={rtl} /> : !error && <p className="app-content-message" role="status">{t('LoadingCatalog')}</p>}
        </TabsContent>
        <TabsContent value="HealthTab" forceMount className="app-content">
          <Suspense fallback={null}><Health active={tab === 'HealthTab' && !!catalog} rtl={rtl} t={t} go={setTab} /></Suspense>
        </TabsContent>
        <TabsContent value="OverviewTab" forceMount className="app-content">
          <Overview active={tab === 'OverviewTab'} language={language} ready={!!catalog} />
        </TabsContent>
        <TabsContent value="TweaksTab" forceMount className="app-content">
          {visitedTweaks && <Suspense fallback={null}><Tweaks t={t} locale={language} active={tab === 'TweaksTab' && !!catalog} onSelection={setSelected} go={setTab} /></Suspense>}
        </TabsContent>
        <TabsContent value="MaintenanceTab" forceMount className="app-content">
          {visitedMaintenance && <Suspense fallback={null}><Maintenance locale={language} active={tab === 'MaintenanceTab' && !!catalog} go={setTab} /></Suspense>}
        </TabsContent>
        <TabsContent value="ConfigTab" forceMount className="app-content">
          <Suspense fallback={null}><Config active={tab === 'ConfigTab' && !!catalog} t={t} ar={rtl} /></Suspense>
        </TabsContent>
        <TabsContent value="UpdatesTab" forceMount className="app-content">
          <Suspense fallback={null}><Updates active={tab === 'UpdatesTab'} t={t} ar={rtl} /></Suspense>
        </TabsContent>
        <TabsContent value="TestsTab" forceMount className="app-content">
          {catalog && <Suspense fallback={null}><Tests t={t} ar={rtl} /></Suspense>}
        </TabsContent>
        <TabsContent value="ObsTab" forceMount className="app-content">
          {catalog && <Suspense fallback={null}><ObsTools t={t} /></Suspense>}
        </TabsContent>
        <TabsContent value="LinksTab" forceMount className="app-content">
          {catalog && <Links rtl={rtl} t={t} />}
        </TabsContent>
      </main>
    </Tabs>
    </MotionConfig>
    </LimitedMotion.Provider>
  );
}

createRoot(document.getElementById('root')!).render(<App />);

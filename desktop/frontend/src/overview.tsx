import './overview.css';
import { useEffect, useState } from 'react';
import {
  Activity,
  BookmarkCheck,
  ChevronLeft,
  ChevronRight,
  Search,
} from 'lucide-react';
import { AnimatedList } from './components/animated-list';
import { Collapsible, CollapsibleContent, CollapsibleTrigger } from './components/collapsible';
import { Input } from './components/input';
import { ResourceCards } from './resource-cards';
import { native } from './bridge';

const sections = ['hardware', 'windows', 'registry', 'firmware'] as const;
type Section = typeof sections[number];
type SectionFilter = 'all' | Section | 'changed';
type Finding = { id: string; status: string; source: string; value: unknown; type: string; scope: string; unit: string; at: string };
type Reading = { findings: Finding[]; status: 'complete' | 'failed' };
type Comparison = { at: string; status: string; value: unknown; changed: boolean };
type Reference = { canSave: boolean; at?: string; comparisons: Record<string, Comparison> };

const text = {
  title: ['Device Overview', 'نظرة على الجهاز'],
  intro: ['Barq reads these settings without changing Windows or the firmware.', 'يقرأ Barq هذه المعلومات بدون تعديل Windows أو إعدادات BIOS.'],
  hardware: ['Hardware', 'قطع الجهاز'], windows: ['Windows', 'Windows'], registry: ['Registry settings', 'إعدادات Registry'], firmware: ['BIOS / UEFI', 'BIOS / UEFI'],
  allSections: ['All', 'الكل'], onlyChanged: ['Changed', 'متغيّر'],
  search: ['Search settings or evidence', 'ابحث عن إعداد أو مصدر القراءة'], activity: ['Scan activity', 'نشاط الفحص'], checking: ['Checking…', 'جارٍ الفحص…'],
  scanned: ['Readings received', 'وصلت القراءات'], failed: ['Read failed', 'تعذّرت القراءة'], unavailable: ['Not exposed', 'غير متاح للقراءة'], denied: ['Access denied', 'الصلاحيات لا تسمح بالقراءة'],
  absent: ['Value is absent', 'القيمة غير موجودة'], noMatch: ['No readings match your search.', 'ما فيه نتائج تطابق بحثك.'], source: ['Source', 'المصدر'], type: ['Value type', 'نوع القيمة'], raw: ['Raw value', 'القيمة الأصلية'],
  scope: ['Scope', 'النطاق'], device: ['Device', 'الجهاز'], account: ['Current Windows user', 'مستخدم Windows الحالي'], observed: ['Read at', 'وقت القراءة'],
  comparison: ['Reference scan', 'الفحص المرجعي'], defaults: ['Documented default', 'القيمة الافتراضية الموثّقة'], defaultUnknown: ['No applicable default documented in Barq', 'ما فيه قيمة افتراضية موثّقة لهذا الجهاز أو الإصدار في Barq'],
  noReference: ['No comparable reference reading', 'ما فيه قراءة مرجعية قابلة للمقارنة'], referenceHelp: ['Save a local reference to compare the next time you open Barq on this PC.', 'احفظ مرجعًا على هذا الجهاز للمقارنة في المرة الجاية اللي تفتح فيها Barq.'],
  save: ['Save reference scan', 'احفظ الفحص كمرجع'], replace: ['Replace reference scan', 'استبدل الفحص المرجعي'], saved: ['Reference saved.', 'تم حفظ الفحص المرجعي.'], saveFailed: ['Could not save the reference.', 'تعذّر حفظ الفحص المرجعي.'],
  referenceUnavailable: ['A reference needs an identifiable device and at least one reading.', 'حفظ المرجع يحتاج التعرّف على الجهاز وقراءة واحدة على الأقل.'],
  changed: ['Changed since reference', 'تغيّر من الفحص المرجعي'], same: ['Same as reference', 'مطابق للفحص المرجعي'], enabled: ['Enabled', 'مفعّل'], disabled: ['Disabled', 'غير مفعّل'],
  shown: ['Extensions are shown', 'امتدادات الملفات تظهر'], hidden: ['Known extensions are hidden', 'امتدادات الملفات المعروفة مخفية'],
  model: ['PC model', 'موديل الجهاز'], cpu: ['Processor', 'المعالج'], memoryBytes: ['Installed memory', 'حجم الرام المثبّتة'], memorySpeed: ['Configured memory speed', 'سرعة الرام المضبوطة'],
  build: ['Windows build', 'رقم بناء Windows'], architecture: ['Architecture', 'نوع المعمارية'], powerPlan: ['Active power plan', 'خطة الطاقة النشطة'],
  extensions: ['File name extensions', 'امتدادات أسماء الملفات'], gameMode: ['Game Mode preference', 'تفضيل Game Mode'], gpuScheduling: ['GPU scheduling override', 'تفضيل جدولة كرت الشاشة'],
  biosVersion: ['BIOS version', 'إصدار BIOS'], secureBoot: ['Secure Boot', 'Secure Boot'], memoryProfile: ['XMP / EXPO profile', 'ملف XMP / EXPO'],
  memoryProfileHelp: ['Memory speed alone does not report which profile is active.', 'سرعة الرام وحدها ما تحدد أي ملف أداء مفعّل.'],
  storedSetting: ['This is the stored override. Windows can apply other rules.', 'هذه القيمة المحفوظة في Registry، وقد يطبّق Windows قواعد أخرى.'],
  extensionsHelp: ['For example, a PDF may appear as “invoice” when known extensions are hidden.', 'مثلًا، قد يظهر ملف PDF باسم «فاتورة» فقط إذا كانت الامتدادات المعروفة مخفية.'],
  powerPlanHelp: ['Windows uses the policy settings in this plan for power management.', 'يدير Windows الطاقة حسب إعدادات هذه الخطة.'],
} as const;

type Label = keyof typeof text;

export function Overview({ language, ready, active }: { active: boolean; language: 'en' | 'ar'; ready: boolean }) {
  const rtl = language === 'ar';
  const Chevron = rtl ? ChevronLeft : ChevronRight;
  const tr = (key: string) => text[key as Label]?.[rtl ? 1 : 0] ?? key;
  const [results, setResults] = useState<Partial<Record<Section, Reading>>>({});
  const [events, setEvents] = useState<Section[]>([]);
  const [reference, setReference] = useState<Reference>();
  const [query, setQuery] = useState('');
  const [selectedSection, setSelectedSection] = useState<SectionFilter>('all');
  const [notice, setNotice] = useState('');
  const [saving, setSaving] = useState(false);
  const [referenceFailed, setReferenceFailed] = useState(false);

  useEffect(() => {
    if (!ready) return;
    let mounted = true;
    const scans = sections.map(async section => {
      const reading = await native<Reading>('overviewRead', section)
        .catch(() => ({ findings: [], status: 'failed' as const }));
      if (!mounted) return;
      setResults(previous => ({ ...previous, [section]: reading }));
      setEvents(previous => [section, ...previous]);
    });
    void Promise.all(scans).then(async () => {
      const saved = await native<Reference>('overviewReference').catch(() => null);
      if (mounted && saved) setReference(saved);
      if (mounted && !saved) setReferenceFailed(true);
    });
    return () => { mounted = false; };
  }, [ready]);

  const formatTime = (at: string) => new Date(at).toLocaleString(language);
  const filter = query.trim().toLowerCase();
  const observed = [...events].reverse().flatMap(section => results[section]?.findings ?? []);
  const byId = (id: string) => observed.find(finding => finding.id === id);

  function sectionStatus(section: Section) {
    const reading = results[section];
    if (!reading) return 'checking';
    if (reading.status === 'failed') return 'failed';
    if (reading.findings.some(finding => finding.status === 'read' || finding.status === 'absent')) return 'scanned';
    if (reading.findings.some(finding => finding.status === 'denied')) return 'denied';
    if (reading.findings.some(finding => finding.status === 'failed')) return 'failed';
    return 'unavailable';
  }

  function current(finding: Finding) {
    if (finding.status !== 'read') return tr(finding.status);
    if (finding.id === 'extensions' && finding.type === 'DWord') {
      if (finding.value === 0 || finding.value === 1) return tr(finding.value === 0 ? 'shown' : 'hidden');
    }
    if (finding.id === 'memoryBytes' && typeof finding.value === 'number') return `${(finding.value / 2 ** 30).toLocaleString(language, { maximumFractionDigits: 1 })} GiB`;
    if (typeof finding.value === 'boolean') return tr(finding.value ? 'enabled' : 'disabled');
    return `${String(finding.value)}${finding.unit ? ` ${finding.unit}` : ''}`;
  }

  function meaning(id: string) {
    if (id === 'extensions') return tr('extensionsHelp');
    if (id === 'memoryProfile') return tr('memoryProfileHelp');
    if (id === 'powerPlan') return tr('powerPlanHelp');
    if (id === 'gameMode' || id === 'gpuScheduling') return tr('storedSetting');
    return '';
  }

  async function saveReference() {
    setSaving(true);
    try { setReference(await native<Reference>('overviewSave')); setNotice('saved'); if (selectedSection === 'changed') setSelectedSection('all'); }
    catch { setNotice('saveFailed'); }
    finally { setSaving(false); }
  }

  const changedFindings = observed.filter(row => reference?.comparisons[row.id]?.changed);
  const sectionPool = selectedSection === 'all'
    ? observed
    : selectedSection === 'changed'
      ? changedFindings
      : results[selectedSection]?.findings ?? [];
  const visible = sectionPool.filter(row => [tr(row.id), current(row), row.source, row.id].some(item => item.toLowerCase().includes(filter)));

  function snapshot(id: string, section: Section) {
    const finding = byId(id);
    return finding ? current(finding) : tr(results[section]?.status === 'complete' ? 'unavailable' : sectionStatus(section));
  }

  return <div className="apps-workspace overview-workspace">
    <ResourceCards active={active && ready} rtl={rtl} title={tr('title')} intro={tr('intro')}
      processor={snapshot('cpu','hardware')} memory={snapshot('memoryBytes','hardware')}
      speed={snapshot('memorySpeed','hardware')} build={snapshot('build','windows')}
      arch={snapshot('architecture','windows')} boot={snapshot('secureBoot','firmware')} bootOn={typeof byId('secureBoot')?.value === 'boolean' ? byId('secureBoot')!.value as boolean : null} />

    <div className="overview-layout">
      <section className="catalog-panel overview-findings" aria-label={tr('title')}>
        <div className="catalog-toolbar overview-toolbar">
          <div className="tweaks-search-wrap flex-1 min-w-44">
            <Search className="tweaks-search-icon" aria-hidden="true" />
            <Input className="tweaks-search-input" value={query} onChange={event => setQuery(event.target.value)} placeholder={tr('search')} aria-label={tr('search')} />
          </div>
          <div className="tweaks-filter-pills" role="group" aria-label={tr('title')}>
            <button type="button" className="filter-pill" data-active={selectedSection === 'all'} aria-pressed={selectedSection === 'all'} onClick={() => setSelectedSection('all')}>
              <span>{tr('allSections')}</span>
              <span className="filter-pill-count"><bdi>{observed.length}</bdi></span>
            </button>
            {sections.map(section => (
              <button key={section} type="button" className="filter-pill" data-active={selectedSection === section} aria-pressed={selectedSection === section} onClick={() => setSelectedSection(section)}>
                <span>{tr(section)}</span>
                {results[section] && <span className="filter-pill-count"><bdi>{results[section]!.findings.length}</bdi></span>}
              </button>
            ))}
            {changedFindings.length > 0 && (
              <button type="button" className="filter-pill" data-active={selectedSection === 'changed'} aria-pressed={selectedSection === 'changed'} onClick={() => setSelectedSection('changed')}>
                <span>{tr('onlyChanged')}</span>
                <span className="filter-pill-count"><bdi>{changedFindings.length}</bdi></span>
              </button>
            )}
          </div>
        </div>
        {!observed.length && events.length < sections.length && <p className="p-3" role="status">{tr('checking')}</p>}
        {!visible.length && (!!filter || events.length === sections.length) && <p className="p-3">{tr('noMatch')}</p>}
        {visible.map(finding => {
          const earlier = reference?.comparisons[finding.id];
          const isWarn = finding.status === 'denied' || finding.status === 'failed';
          const isMuted = finding.status === 'unavailable' || finding.status === 'absent';
          return <Collapsible key={finding.id} className="finding">
            <CollapsibleTrigger className="finding-trigger">
              <Chevron className="finding-chevron-icon size-4 shrink-0 text-muted-foreground" aria-hidden="true" />
              <span className="finding-label"><strong>{tr(finding.id)}</strong>{meaning(finding.id) && <small>{meaning(finding.id)}</small>}</span>
              <span className="flex flex-col items-end gap-1 text-end">
                <bdi className="text-foreground">{current(finding)}</bdi>
                {earlier?.changed && <span className="tweak-badge tweak-badge-direct">{tr('changed')}</span>}
                {!earlier?.changed && isWarn && <span className="tweak-badge tweak-badge-experimental">{tr(finding.status)}</span>}
                {!earlier?.changed && isMuted && <span className="tweak-badge tweak-badge-guided">{tr(finding.status)}</span>}
              </span>
            </CollapsibleTrigger>
            <CollapsibleContent className="finding-evidence">
              <dl>
                <dt>{tr('source')}</dt><dd><code dir="ltr">{finding.source}</code></dd>
                <dt>{tr('raw')}</dt><dd><code dir="ltr">{finding.status === 'read' ? JSON.stringify(finding.value) : '—'}</code></dd>
                <dt>{tr('type')}</dt><dd><bdi>{finding.type || '—'}</bdi></dd>
                <dt>{tr('scope')}</dt><dd>{tr(finding.scope)}</dd>
                <dt>{tr('observed')}</dt><dd><bdi>{formatTime(finding.at)}</bdi></dd>
                <dt>{tr('defaults')}</dt><dd>{tr('defaultUnknown')}</dd>
                <dt>{tr('comparison')}</dt><dd>{earlier ? <>{tr(earlier.changed ? 'changed' : 'same')} · <bdi>{formatTime(earlier.at)}</bdi> · {earlier.status === 'absent' ? tr('absent') : <code dir="ltr">{JSON.stringify(earlier.value)}</code>}</> : tr('noReference')}</dd>
              </dl>
            </CollapsibleContent>
          </Collapsible>;
        })}
      </section>
      <aside className="overview-side">
        <section className="support-panel">
          <h2 className="flex items-center gap-2"><Activity className="size-4 text-muted-foreground" aria-hidden="true" />{tr('activity')}</h2>
          <AnimatedList className="overview-events" aria-live="polite">
            {events.map(section => <div key={section} className="overview-event"><strong>{tr(section)}</strong><span>{tr(sectionStatus(section))}</span></div>)}
          </AnimatedList>
          {sections.some(section => !results[section]) && <p>{sections.filter(section => !results[section]).map(tr).join(' · ')} · {tr('checking')}</p>}
        </section>
        <section className="support-panel">
          <h2 className="flex items-center gap-2"><BookmarkCheck className="size-4 text-muted-foreground" aria-hidden="true" />{tr('comparison')}</h2>
          <p>{reference?.at ? formatTime(reference.at) : tr('referenceHelp')}</p>
          <button type="button" className="secondary" disabled={!reference?.canSave || saving} onClick={() => void saveReference()}>{tr(reference?.at ? 'replace' : 'save')}</button>
          {referenceFailed && <p role="status">{tr('failed')}</p>}
          {reference && !reference.canSave && <p>{tr('referenceUnavailable')}</p>}
          {notice && <p role="status">{tr(notice)}</p>}
        </section>
      </aside>
    </div>
  </div>;
}

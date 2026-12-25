import { useEffect, useRef, useState } from 'react';
import { TriangleAlert, ExternalLink, LoaderCircle, RefreshCw, Trash2 } from 'lucide-react';
import { AdapterDns } from './adapter-dns';
import type { Translate } from './apps';
import { native } from './bridge';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';
import { Checkbox } from './components/checkbox';
import { Input } from './components/input';
import { Impact } from './tweak-impact';
import { oneClick } from './tweak-plan';
import { guide } from './tweak-guide';
import type { Entry, Preview } from './tweaks';

const reviews = ['PreferenceReview', 'EssentialReview', 'AdvancedReview', 'PackageReview', 'PrivacyReview', 'CloudReview'];
const copy = {
  scope: ['Applies to', 'ينطبق على'], restart: ['To take effect', 'عشان يشتغل'], recovery: ['Undo file', 'ملف التراجع'],
  recoveryNote: ['It keeps working after you delete Barq.', 'يشتغل حتى لو حذفت Barq.'], recoveryLater: ['Created before the change.', 'ينحفظ قبل التغيير.'],
  changes: ['Exact change', 'التغيير بالضبط'], absent: ['not set', 'غير موجودة'], why: ['Why it is unavailable', 'ليش غير متاح'], status: ['Status', 'الحالة'],
  target: ['Target', 'الهدف'], refresh: ['Read again', 'اقرأ من جديد'], reading: ['Reading…', 'جارٍ القراءة…'],
  classic: ['Open in classic Barq', 'افتحه في واجهة Barq السابقة'], classicNote: ['This one has its own steps in classic Barq.', 'هذا الخيار له خطوات خاصة في واجهة Barq السابقة.'],
  bundled: ['Bundled Windows apps you can remove', 'تطبيقات Windows المرفقة اللي تقدر تحذفها'], pickAll: ['Select all', 'حدّد الكل'], none: ['Select none', 'شيل التحديد'],
  removeCount: ['Remove', 'احذف'], removeNote: ['Removes them from this account only. You can reinstall them from Microsoft Store.', 'تنحذف من هذا الحساب بس. تقدر ترجّعها من Microsoft Store.'],
  removed: ['Removed', 'انحذف'], notRemoved: ['Not removed', 'ما انحذف'], everything: ['All installed packages', 'كل الحزم المثبتة'], working: ['Removing…', 'جارٍ الحذف…'], empty: ['No removable bundled apps found.', 'ما فيه تطبيقات مرفقة للحذف.'],
} as const;

const friendly = (name: string) => name.replace(/^[^.]+\./, '').replace(/([a-z])([A-Z])/g, '$1 $2');

export function TweakDetails({ entry, state, locale, t, label }: {
  entry: Entry; state: Preview | null | undefined; locale: 'en' | 'ar'; t: Translate; label: (value: string) => string;
}) {
  const rtl = locale === 'ar';
  const say = (key: keyof typeof copy) => copy[key][rtl ? 1 : 0];
  const care = guide[entry.Id]?.care;
  const caution = care && <p className="tweak-care"><TriangleAlert className="size-4" aria-hidden="true" />{care[rtl ? 1 : 0]}</p>;
  const value = (text: string) => text === 'absent' ? say('absent') : text.replace(/^(DWord|QWord|String|ExpandString|Binary):/, '') || '""';
  if (oneClick(entry)) return <>
    {caution}
    <Impact id={entry.Id} rtl={rtl} />
    <dl className="tweak-facts">
      <dt>{say('scope')}</dt><dd>{t(entry.Scope)}</dd>
      <dt>{say('restart')}</dt><dd>{t(entry.Restart ?? 'TweakRestartNone')}</dd>
      {state?.reason && <><dt>{say(state.reason === 'TweakAlreadyApplied' ? 'status' : 'why')}</dt><dd>{t(state.reason)}</dd></>}
      {state?.context && <><dt>{say('target')}</dt><dd><code dir="ltr">{state.context}</code></dd></>}
      {state?.recovery && (state.hasRecovery || state.options.length > 0) && <><dt>{say('recovery')}</dt>
        <dd>{say(state.hasRecovery ? 'recoveryNote' : 'recoveryLater')}<code dir="ltr">{state.recovery}</code></dd></>}
    </dl>
    {!!state?.changes?.length && <details className="tweak-changes"><summary>{say('changes')} (<bdi>{state.changes.length}</bdi>)</summary>
      <ul dir="ltr">{state.changes.map(change => <li key={change.path + change.name}><code>{change.path}\{change.name || '(Default)'}</code>
        <span>{value(change.before)} → <strong>{value(change.after)}</strong></span></li>)}</ul></details>}
  </>;
  return <>{caution}<Guide {...{ entry, rtl, locale, t, label, say }} /></>;
}

function Guide({ entry, rtl, locale, t, label, say }: {
  entry: Entry; rtl: boolean; locale: 'en' | 'ar'; t: Translate; label: (value: string) => string; say: (key: keyof typeof copy) => string;
}) {
  const [preview, setPreview] = useState<Preview>();
  const [notice, setNotice] = useState('');
  const [busy, setBusy] = useState(false);
  const [query, setQuery] = useState('');
  const [picked, setPicked] = useState<string[]>([]);
  const [removed, setRemoved] = useState<Record<string, string>>({});
  const [confirm, setConfirm] = useState<'package' | 'app'>();
  const version = useRef(0);
  const { Id: id, Page: page } = entry;
  const review = reviews.includes(page ?? '');
  const readable = id !== 'AdapterDns' && !!page && page !== 'ShutUpPublisher';
  const removal = entry.Category === 'Removal';
  const windowsOnly = preview?.current === 'TweakAppWindowsOnly';
  const reviewReady = preview?.current === 'TweakAppReady' || windowsOnly;

  async function read() {
    const current = ++version.current;
    setPreview(undefined);
    try { const result = await native<Preview>('tweakInspect', id); if (version.current === current) setPreview(result); }
    catch { if (version.current === current) setNotice('TweakError'); }
  }
  useEffect(() => { if (readable) void read(); return () => { ++version.current; }; }, [id]);

  async function attempt(work: () => Promise<string>, fallback = 'TweakError') {
    setBusy(true);
    setNotice('');
    try { setNotice(await work()); } catch { setNotice(fallback); } finally { setBusy(false); }
  }
  const openPage = (destination: string) => void attempt(async () => { await native('tweakOpenSettings', destination, [id]); return ''; },
    destination === 'ShutUpPublisher' ? 'TweakPublisherError' : 'TweakPersonalOpenError');
  const confirmApp = () => void attempt(async () => {
    const result = await native<{ status: string }>('appReviewConfirm', id, [preview!.token!]);
    await read();
    return result.status;
  });
  const removePackages = () => void attempt(async () => {
    const result = await native<Record<string, string>>('appsRemove', undefined, picked);
    setRemoved(previous => ({ ...previous, ...result }));
    setPicked([]);
    return '';
  });

  const removable = preview?.removable ?? [];
  const waiting = removable.filter(name => removed[name] !== 'removed');
  const packages = preview?.packages?.filter(name => name.toLowerCase().includes(query.trim().toLowerCase())) ?? [];
  const refresh = readable && <button type="button" className="quiet" disabled={busy || (!preview && !notice)} onClick={() => { setNotice(''); void read(); }}><RefreshCw className="size-4" aria-hidden="true" />{say('refresh')}</button>;
  const readings = !!preview?.readings?.length && <dl className="tweak-facts">
    {preview.readings.map(reading => <div key={reading.label} className="contents"><dt>{t(reading.label)}</dt><dd><bdi>{label(reading.value)}</bdi></dd></div>)}
  </dl>;

  return <>
    <p>{t(entry.Warning)}</p>
    <Impact id={id} rtl={rtl} />
    {id === 'AdapterDns' ? <AdapterDns locale={locale} busy={busy} setBusy={setBusy} /> : <>
      {readable && !preview && !notice && <p role="status" className="tweak-reading"><LoaderCircle className="size-4 animate-spin" aria-hidden="true" />{say('reading')}</p>}
      {page === 'AppReview' && preview && <p role="status">{t(preview.current)}</p>}
      {page === 'AppReview' && readings && <p>{t('TweakBrowserPolicyNote')}</p>}
      {review && page !== 'PackageReview' && <p>{t('TweakReviewNote')}</p>}
      {page === 'ShutUpPublisher' && <code dir="ltr">www.oo-software.com/en/shutup10</code>}
      {readings}
      {removal && page === 'AppReview' && <p>{t(entry.Label + 'Recovery')}</p>}
      {id === 'AppxRemoval' && preview && <section className="app-removal">
        <header><h3>{say('bundled')}</h3>
          {waiting.length > 0 && <button type="button" className="quiet" disabled={busy} onClick={() => setPicked(picked.length === waiting.length ? [] : waiting)}>{say(picked.length === waiting.length ? 'none' : 'pickAll')}</button>}</header>
        {removable.length ? <ul>{removable.map(name => <li key={name} data-result={removed[name]}><label>
          <Checkbox checked={picked.includes(name)} disabled={busy || removed[name] === 'removed'} aria-label={friendly(name)}
            onCheckedChange={() => setPicked(previous => previous.includes(name) ? previous.filter(item => item !== name) : [...previous, name])} />
          <span><strong dir="ltr">{friendly(name)}</strong><code dir="ltr">{name}</code></span>
          {removed[name] && <em role="status">{say(removed[name] === 'removed' ? 'removed' : 'notRemoved')}</em>}</label></li>)}</ul> : <p>{say('empty')}</p>}
        <p>{say('removeNote')}</p>
        <button type="button" className="danger" disabled={busy || !picked.length} onClick={() => setConfirm('package')}>
          {busy ? <LoaderCircle className="size-4 animate-spin" aria-hidden="true" /> : <Trash2 className="size-4" aria-hidden="true" />}{busy ? say('working') : <>{say('removeCount')} (<bdi>{picked.length}</bdi>)</>}</button>
      </section>}
      {!!preview?.packages?.length && <details className="tweak-changes"><summary>{say('everything')} (<bdi>{preview.packages.length}</bdi>)</summary>
        <Input type="search" aria-label={t('TweakPackageSearch')} placeholder={t('TweakPackageSearch')} value={query} onChange={event => setQuery(event.target.value)} />
        <ul dir="ltr" tabIndex={0} aria-label={t('TweakPackageCount')}>{packages.map(name => <li key={name}><code>{name}</code></li>)}</ul></details>}
      {!page && <p>{say('classicNote')}</p>}
      <div className="actions">
        {review ? entry.Destination && <button type="button" className="secondary" disabled={busy} onClick={() => openPage(entry.Destination!)}><ExternalLink className="size-4" aria-hidden="true" />{t(page === 'PrivacyReview' ? 'TweakOpenSettings' : entry.Label + 'Open')}</button>
          : page === 'AppReview' ? <button type="button" className={removal ? 'danger' : 'secondary'} disabled={busy || !reviewReady || !preview?.token} onClick={() => removal ? setConfirm('app') : confirmApp()}>{t(windowsOnly ? 'TweakAppWindowsButton' : entry.Label + 'Open')}</button>
          : page ? <button type="button" className="secondary" disabled={busy} onClick={() => openPage(page)}><ExternalLink className="size-4" aria-hidden="true" />
            {entry.Category === 'Advanced' || page === 'FolderOptions' ? t(entry.Label + 'Open') : t(page === 'TempPreview' ? 'TweakOpenTempPreview' : page === 'Explorer' ? 'TweakPersonalOpenExplorer' : 'TweakOpenSettings')}</button>
          : <button type="button" className="secondary" disabled={busy} onClick={() => void attempt(async () => { await native('tweakClassic', id); return ''; })}>{say('classic')}</button>}
        {refresh}
      </div>
    </>}
    {notice && <p role="status">{t(notice)}</p>}
    <AlertDialog open={!!confirm} onOpenChange={open => { if (!open) setConfirm(undefined); }}>
      {confirm && <AlertDialogContent dir={rtl ? 'rtl' : 'ltr'}>
        <AlertDialogHeader><AlertDialogTitle>{confirm === 'package' ? <>{say('removeCount')} (<bdi>{picked.length}</bdi>)</> : t(entry.Label)}</AlertDialogTitle>
          <AlertDialogDescription>{confirm === 'package' ? say('removeNote') : t(entry.Label + 'Confirm')}</AlertDialogDescription></AlertDialogHeader>
        {confirm === 'package' && <ul className="max-h-52 overflow-y-auto text-sm" dir="ltr">{picked.map(name => <li key={name}>{friendly(name)}</li>)}</ul>}
        <AlertDialogFooter>
          <AlertDialogCancel onClick={() => void native('tweakCancelled', undefined, [id]).catch(() => { /* The receipt is optional */ })}>{t('DesktopCancel')}</AlertDialogCancel>
          <AlertDialogAction onClick={() => confirm === 'package' ? removePackages() : confirmApp()}>{t(confirm === 'app' && windowsOnly ? 'TweakAppWindowsButton' : 'TweakAppConfirm')}</AlertDialogAction>
        </AlertDialogFooter>
      </AlertDialogContent>}
    </AlertDialog>
  </>;
}

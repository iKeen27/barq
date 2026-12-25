import { useRef, useState } from 'react';
import { native } from './bridge';
import type { Translate } from './apps';
import { AlertDialog, AlertDialogAction, AlertDialogCancel, AlertDialogContent, AlertDialogDescription, AlertDialogFooter, AlertDialogHeader, AlertDialogTitle } from './components/alert-dialog';

export const features = ['Net35', 'Play', 'Media', 'Net4', 'Sandbox', 'HyperV', 'Wsl', 'VmPlatform', 'Nfs'];
type Review = { ids: string[]; token: string };

// Shared by Windows setup and Updates: review first, then one elevated console that asks for YES.
export function useSystemChange({ ar, updates, t, after }: { ar: boolean; updates: boolean; t: Translate; after?: (ids: string[], result: string) => Promise<void> | void }) {
  const [review, setReview] = useState<Review>();
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState('');
  const trigger = useRef<HTMLElement | null>(null);
  const lock = useRef(false);
  const say = (en: string, arabic: string) => ar ? arabic : en;
  const label = (id: string) => t('Sys' + id).replace(/ ↗$/, '');
  const hint = (id: string) => t('Sys' + id + 'Hint');
  const statuses: Record<string, string> = {
    GuideSaved: t('SysGuideSaved'), GuideExists: t('SysGuideExists'), GuideError: t('SysGuideError'),
    SshReview: t('SysSshReview'), ServiceReview: t('SysServiceReview'), CachePartial: t('SysCachePartial'),
    Verified: say('Change verified.', 'تم التحقق من التغيير.'),
    Cancelled: say('Cancelled.', 'أُلغيت العملية.'),
    Unchanged: say('Nothing to change.', 'ما فيه تغيير مطلوب.'),
    Restart: say('Restart Windows and check the result. If restoring pending features, run Restore again after restart.', 'أعد تشغيل Windows وتحقق من النتيجة. إذا كنت تسترجع ميزات معلّقة، أعد الاسترجاع بعد التشغيل.'),
    Unsupported: say('Requires a standard PowerShell 7 installation.', 'يتطلب تثبيت PowerShell 7 في المسار القياسي.'),
    Conflict: say('Profile exists, has changed, or is not owned by Barq.', 'الملف موجود مسبقًا أو تغيّر أو ما أنشأه Barq.'),
    Failed: say('Could not verify completion. Check for partial changes before retrying.', 'تعذّر التحقق من اكتمال العملية. راجع التغييرات الجزئية قبل المحاولة مجددًا.'),
    Opened: say('Opened in Windows.', 'انفتحت في Windows.'),
  };
  async function perform(work: () => Promise<void>) {
    if (lock.current) return;
    lock.current = true; setBusy(true); setNotice('');
    try { await work(); } catch { setNotice('Failed'); }
    finally { lock.current = false; setBusy(false); }
  }
  const open = (id: string) => void perform(async () => { await native('systemPanel', id); setNotice('Opened'); });
  function prepare(ids: string[]) {
    if (!ids.length) return;
    trigger.current = document.activeElement as HTMLElement | null;
    void perform(async () => setReview({ ids, token: (await native<{ token: string }>('systemInspect', undefined, ids)).token }));
  }
  const saveGuide = () => void perform(async () => {
    try { setNotice(await native<string>('systemGuide', updates ? 'Updates' : 'Config')); } catch { setNotice('GuideError'); }
  });
  function run({ ids, token }: Review) {
    void perform(async () => {
      let result = 'Failed';
      try { result = await native<string>('systemRun', token, ids); } finally { await after?.(ids, result); }
      setNotice(result);
    });
  }
  const mode = review?.ids[0] ?? '';
  const installing = features.includes(mode);
  const dialog = <AlertDialog open={!!review} onOpenChange={next => { if (!next) setReview(undefined); }}>
    <AlertDialogContent onCloseAutoFocus={event => {
      if (trigger.current?.isConnected && !trigger.current.matches(':disabled')) { event.preventDefault(); trigger.current.focus(); }
    }} dir={ar ? 'rtl' : 'ltr'} className={'max-h-[88vh] overflow-auto config-review' + (updates && ['Cache', 'Disable'].includes(mode) ? ' update-risk' : '')}>
      <AlertDialogHeader><AlertDialogTitle>{installing ? say('Turn on Windows features', 'تشغيل ميزات Windows') : label(mode)}</AlertDialogTitle>
        <AlertDialogDescription>{mode.startsWith('Profile') ? say('Current account only', 'الحساب الحالي فقط') : updates && ['Defer', 'Default', 'Disable'].includes(mode)
          ? say('Applies to the whole device. After administrator approval, review the console and type YES to continue. Restart Windows after the change.', 'يشمل الجهاز بالكامل. بعد موافقة المسؤول راجع التفاصيل في النافذة واكتب YES للمتابعة. أعد تشغيل Windows بعد التغيير.')
          : say('Device-wide. After administrator approval, review the console and type YES to proceed. A restart may be required.', 'يشمل الجهاز بالكامل. بعد موافقة المسؤول راجع التفاصيل في النافذة واكتب YES للتنفيذ. قد يلزم إعادة التشغيل.')}</AlertDialogDescription></AlertDialogHeader>
      {review?.ids.map(id => <p key={id} className="text-sm">{installing && <strong>{label(id)} · </strong>}{hint(id)}</p>)}
      <AlertDialogFooter><AlertDialogCancel>{t('DesktopCancel')}</AlertDialogCancel>
        <AlertDialogAction onClick={() => review && run(review)}>{t('DesktopConfirm')}</AlertDialogAction></AlertDialogFooter>
    </AlertDialogContent>
  </AlertDialog>;
  return { busy, notice, message: notice && (statuses[notice] ?? t(notice)), say, label, hint, perform, open, prepare, saveGuide, dialog };
}

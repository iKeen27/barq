import { useEffect, useState } from 'react';
import { native } from './bridge';

type Adapter = { id: string; name: string };
type State = { config: string; effective: string[]; original: string | null; conflict: boolean; token: string };
type Locale = 'en' | 'ar';

type BusyProps = { busy: boolean; setBusy: (value: boolean) => void };

export function AdapterDns({ locale, busy, setBusy }: { locale: Locale } & BusyProps) {
  const ar = locale === 'ar';
  const [adapters, setAdapters] = useState<Adapter[]>();
  const [id, select] = useState('');
  const [family, setFamily] = useState('IPv4');
  const [failed, fail] = useState(false);
  useEffect(() => {
    let alive = true;
    native<{ adapters: Adapter[] }>('dnsList').then(result => {
      if (alive) setAdapters(result.adapters);
    }).catch(() => { if (alive) fail(true); });
    return () => { alive = false; };
  }, []);
  return <section>
    <label>{ar ? 'كرت الشبكة' : 'Network adapter'} <select disabled={busy} value={id} onChange={e => select(e.target.value)}>
      <option value="">{ar ? 'اختر الكرت' : 'Select adapter'}</option>
      {adapters?.map(a => <option key={a.id} value={a.id}>{a.name}</option>)}
    </select></label>{' '}
    <label>{ar ? 'البروتوكول' : 'Protocol'} <select disabled={busy} value={family} onChange={e => setFamily(e.target.value)}>
      <option>IPv4</option><option>IPv6</option>
    </select></label>
    {failed && <p role="alert">{ar ? 'تعذرت قراءة الكروت.' : 'Could not read network adapters.'}</p>}
    {id && <DnsSettings key={id + family} {...{id, family, locale, busy, setBusy}} />}
  </section>;
}

function DnsSettings({ id, family, locale, busy, setBusy }: {
  id: string; family: string; locale: Locale; busy: boolean; setBusy: (value: boolean) => void;
}) {
  const ar = locale === 'ar';
  const [state, setState] = useState<State>();
  const [addresses, edit] = useState('');
  const [automatic, setAutomatic] = useState(false);
  const [revision, refresh] = useState(0);
  const [notice, report] = useState('');
  const [decision, confirm] = useState<'Apply' | 'Restore'>();
  const auto = ar ? 'تلقائي' : 'Automatic';
  const format = (v: string) => v === 'auto' ? auto : v;
  const target = automatic ? 'auto' : addresses.trim().split(/[\s,،]+/).join(',');
  useEffect(() => {
    let alive = true;
    native<State>('dnsInspect', id, [family]).then(value => {
      if (!alive) return;
      setState(value); edit(value.config === 'auto' ? '' : value.config);
      setAutomatic(value.config === 'auto');
    }).catch(() => { if (alive) report(ar ? 'تعذرت قراءة إعداد موثوق لهذا الكرت.' : 'Could not establish the DNS configuration.'); });
    return () => { alive = false; };
  }, [id, family, revision, ar]);
  async function execute() {
    if (!state || !decision) return;
    setBusy(true);
    try {
      const args = [family, state.token];
      if (decision === 'Apply') args.push(target);
      await native('dns' + decision, id, args);
      report(ar ? 'تحقق Barq من إعداد DNS بعد التغيير.' : 'Barq verified the resulting DNS setting.');
    } catch { report(ar ? 'تعذّر إكمال العملية. راجع القيمة بعد إعادة قراءتها.' : 'Operation did not complete. Review the refreshed setting.'); }
    finally { setState(undefined); confirm(undefined); refresh(n => n + 1); setBusy(false); }
  }
  return <>
    {state && <>
      <p>{ar ? 'الإعداد الحالي' : 'Current configuration'} · <bdi>{format(state.config)}</bdi></p>
      {state.effective.length > 0 && <p>{ar ? 'الخوادم الحالية' : 'Current servers'} · <bdi>{state.effective.join(', ')}</bdi></p>}
      {state.original && <p>{ar ? 'الإعداد الأصلي المحفوظ' : 'Saved original'} · <bdi>{format(state.original)}</bdi></p>}
      {state.original && <details><summary>{ar ? 'الاسترجاع بعد نقل Barq' : 'Recovery after moving Barq'}</summary>
        <p>{ar ? 'افتح PowerShell وشغّل الأمر التالي لمراجعة الاسترجاع وتأكيده.' : 'Run this in PowerShell to review and confirm recovery.'}</p>
        <code dir="ltr">{`powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:LOCALAPPDATA\\Barq\\DnsRecovery\\DesktopDns.ps1" -Action Restore -Adapter ${id} -Family ${family}`}</code>
      </details>}
      {state.conflict && <p role="alert">{ar ? 'تغيّر DNS خارج Barq. أوقفنا الكتابة لحماية إعدادك.' : 'DNS changed outside Barq. Writes are blocked.'}</p>}
      <fieldset disabled={busy || state.conflict || !!decision}>
        <legend>{ar ? 'الإعداد المطلوب' : 'New configuration'}</legend>
        <select aria-label={ar ? 'طريقة DNS' : 'DNS mode'} value={automatic ? 'auto' : 'manual'} onChange={e => setAutomatic(e.target.value === 'auto')}>
          <option value="auto">{auto}</option><option value="manual">{ar ? 'يدوي' : 'Manual'}</option>
        </select>
        {!automatic && <label>{ar ? 'عناوين الخوادم بالترتيب، مفصولة بفاصلة' : 'Servers in order, separated by commas'}
          <input dir="ltr" value={addresses} maxLength={512} onChange={e => edit(e.target.value)} />
        </label>}
        <div className="actions"><button className="primary" disabled={!target || target === state.config} onClick={() => confirm('Apply')}>{ar ? 'مراجعة التغيير' : 'Review change'}</button>
        {state.original && <button className="secondary" onClick={() => confirm('Restore')}>{ar ? 'استرجاع الأصل' : 'Restore original'}</button>}</div>
      </fieldset>
      {decision && <div><p><bdi>{format(state.config)}</bdi> → <bdi>{format(decision === 'Restore' ? state.original! : target)}</bdi></p>
        <button disabled={busy} className="primary" onClick={() => void execute()}>{ar ? 'تأكيد' : 'Confirm'}</button>{' '}
        <button disabled={busy} className="quiet" onClick={() => {
          confirm(undefined);
          void native('tweakCancelled', 'AdapterDns').catch(() => report(ar ? 'تعذّر تسجيل الإلغاء في التقرير.' : 'Could not record cancellation in the report.'));
        }}>{ar ? 'إلغاء' : 'Cancel'}</button></div>}
    </>}
    <p role="status">{notice}</p>
  </>;
}

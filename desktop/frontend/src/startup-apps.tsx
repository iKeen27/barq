import { useEffect, useState } from 'react';
import { motion } from 'motion/react';
import { ArrowUpRight, LoaderCircle, Rocket, RefreshCw, ShieldCheck, Undo2 } from 'lucide-react';
import { native } from './bridge';
import type { Say } from './maintenance';
import { NumberTicker } from './components/number-ticker';

type Entry = { id: string; name: string; title: string; publisher?: string | null; program?: string | null; source: string; scope: 'Account' | 'Machine'; on: boolean; value: string; changed: boolean; missing: boolean; locked: boolean; picture?: string | null };
type Advice = { kind: 'off' | 'keep' | 'lock'; text: [string, string] };
// First match wins. An unknown program gets no advice instead of a guess.
const advice: [RegExp, Advice][] = [
  [/securityhealth|defender|malwarebytes|kaspersky|bitdefender|eset|avast|avg |norton|mcafee|vanguard|faceit/i, { kind: 'lock', text: ['Protection or anti-cheat. Leave it on.', 'حماية أو مانع غش. خله شغّال.'] }],
  [/onedrive|google drive|googledrivefs|dropbox|icloud|nextcloud/i, { kind: 'keep', text: ['Files stop syncing until you open it.', 'ملفاتك ما تتزامن إلين تفتحه.'] }],
  [/realtek|rtkaud|synaptics|elan|nahimic|dolby|waves/i, { kind: 'keep', text: ['Sound or touchpad helper. Leave it on.', 'يخدم الصوت أو لوحة اللمس. خله شغّال.'] }],
  [/steelseries|logi|razer|corsair|icue|hyperx|roccat|wooting|glorious|armoury|nzxt|signalrgb/i, { kind: 'keep', text: ['Turning it off can stop macros, lighting or fan profiles.', 'إطفاؤه ممكن يوقف الماكرو والإضاءة أو إعدادات المراوح.'] }],
  [/everything|sharex|powertoys|eartrumpet|quicklook|autohotkey|flow.?launcher|ditto|f\.lux|lightshot/i, { kind: 'keep', text: ['A small helper that only works while it runs.', 'أداة صغيرة ما تشتغل إلا وهي مفتوحة.'] }],
  [/update/i, { kind: 'off', text: ['Checks for updates. The program updates when you open it too.', 'يدوّر تحديثات. البرنامج يحدّث نفسه لما تفتحه بعد.'] }],
  [/steam|epic|riot|battle\.net|ubisoft|ea desktop|eadm|gog|rockstar|xbox|roblox|discord|spotify|teams|skype|slack|zoom|telegram|whatsapp|adobe|creative cloud|edge|chrome|brave|opera|itunes|gemini|claude|codex|copilot|obs|torrent|overwolf|pcmanager/i, { kind: 'off', text: ['Not needed at startup. It works normally when you open it.', 'ما له داعي مع التشغيل. يشتغل عادي لما تفتحه.'] }],
];
const advise = (entry: Entry): Advice | undefined => entry.locked ? { kind: 'lock', text: ['Managed by Windows or your organization.', 'يتحكم فيه Windows أو جهة العمل.'] }
  : advice.find(([pattern]) => pattern.test(`${entry.name} ${entry.title} ${entry.publisher ?? ''}`))?.[1];

export function StartupApps({ rtl, say, busy, setBusy, active }: { rtl: boolean; say: Say; busy: boolean; setBusy: (busy: boolean) => void; active: boolean }) {
  const [entries, setEntries] = useState<Entry[]>();
  const [failed, setFailed] = useState(false);
  const [working, setWorking] = useState<string>();
  const [notice, setNotice] = useState<{ id: string; text: [string, string] }>();
  async function read() {
    setFailed(false);
    try { setEntries((await native<{ items: Entry[] }>('startupList')).items); } catch { setFailed(true); }
  }
  useEffect(() => { if (active && !entries) void read(); }, [active]);
  async function change(entry: Entry) {
    setBusy(true); setWorking(entry.id); setNotice(undefined);
    let status = 'Failed';
    try { status = (await native<{ status: string }>('startupSet', entry.value, [entry.scope, entry.id, entry.on ? 'Off' : 'On'])).status; } catch { /* the fresh list below shows the real state */ }
    if (status === 'Cancelled') setNotice({ id: entry.id, text: ['Permission refused. Nothing changed.', 'رفضت الصلاحية. ما تغيّر شي.'] });
    if (status === 'Failed') setNotice({ id: entry.id, text: ['Not changed. Something else may have changed it first.', 'ما تغيّر. ممكن شي ثاني غيّره قبلنا.'] });
    await read();
    setWorking(undefined); setBusy(false);
  }
  const running = entries?.filter(entry => entry.on) ?? [];
  const spare = running.filter(entry => advise(entry)?.kind === 'off');
  const list = [...(entries ?? [])].sort((a, b) => Number(b.on) - Number(a.on) || Number(advise(b)?.kind === 'off') - Number(advise(a)?.kind === 'off') || a.title.localeCompare(b.title));
  const group = (on: boolean) => { const rows = list.filter(entry => entry.on === on); return rows.length > 0 && <section key={String(on)} className="space-group" data-group={on ? 'on' : 'off'}>
    <header><h2>{on ? say('Starts with Windows', 'يشتغل مع Windows') : say('Off at startup', 'مطفي مع التشغيل')}</h2><bdi>{rows.length}</bdi></header>
    <ul className="stagger">{rows.map(entry => {
      const tip = advise(entry);
      return <li key={entry.id} data-entry={entry.name} data-on={entry.on}><motion.div layout="position" className="startup-row">
        <span className="space-icon">{entry.picture ? <img src={`data:image/png;base64,${entry.picture}`} alt="" /> : <Rocket className="size-5" aria-hidden="true" />}</span>
        <div className="space-text"><strong title={entry.program ?? undefined}><bdi>{entry.title}</bdi>{tip?.kind === 'off' && entry.on && <em>{say('Can be off', 'تقدر تطفيه')}</em>}{tip?.kind === 'lock' && <em data-kind="lock"><ShieldCheck className="size-3" aria-hidden="true" />{say('Keep on', 'خله')}</em>}</strong>
          <p>{entry.missing ? say('The program is gone. This entry is a leftover.', 'البرنامج مو موجود. هذا أثر باقي منه.') : tip && (entry.on || tip.kind !== 'off') ? tip.text[rtl ? 1 : 0] : entry.publisher ? <bdi>{entry.publisher}</bdi> : say('Unknown publisher. Check it before you decide.', 'الناشر غير معروف. تأكد منه قبل ما تقرر.')}</p>
          {notice?.id === entry.id && <p role="alert">{notice.text[rtl ? 1 : 0]}</p>}</div>
        {entry.changed && <button type="button" className="startup-undo" disabled={busy} onClick={() => void change(entry)}><Undo2 className="size-3.5" aria-hidden="true" />{say('Undo Barq’s change', 'تراجع عن تغيير برق')}</button>}
        {working === entry.id ? <LoaderCircle className="size-5 animate-spin row-state" aria-hidden="true" />
          : <button type="button" role="switch" className="switch" aria-checked={entry.on} aria-label={entry.title} disabled={busy || entry.locked || tip?.kind === 'lock' && entry.on} onClick={() => void change(entry)}><motion.i layout transition={{ type: 'spring', stiffness: 600, damping: 34 }} /></button>}
      </motion.div></li>;
    })}</ul></section>; };
  return <div className="startup-page">
    <div className="drive-hero">
      <div className="drive-icon"><Rocket className="size-6" aria-hidden="true" /></div>
      <div className="drive-body" role="status"><h2>{failed ? say('Could not read the list', 'تعذّرت قراءة القائمة') : !entries ? say('Reading…', 'جارٍ القراءة…') : <><NumberTicker value={running.length} /> <small>{say('programs start with Windows', 'برنامج يشتغل مع Windows')}</small></>}</h2>
        <p>{entries && spare.length > 0 ? say(`${spare.length} of them can wait until you open them.`, `${spare.length} منها تقدر تستنى إلين تفتحها بنفسك.`) : say('Turning one off never removes the program. You can turn it back on any time.', 'الإطفاء ما يحذف البرنامج، وتقدر ترجّعه أي وقت.')}</p></div>
      <button type="button" className="secondary" disabled={busy} onClick={() => void read()}><RefreshCw className="size-4" aria-hidden="true" />{say('Refresh', 'حدّث')}</button>
    </div>
    {!entries && !failed && <ul className="space-skeletons">{[0, 1, 2, 3].map(key => <li key={key} className="health-skeleton" />)}</ul>}
    {group(true)}{group(false)}
    {entries && !entries.length && <p className="space-empty">{say('Nothing starts with Windows.', 'ما فيه شي يشتغل مع Windows.')}</p>}
    <div className="space-links"><button type="button" onClick={() => void native('tweakOpenSettings', 'StartupApps')}>{say('Open the Windows list', 'افتح قائمة Windows')}<ArrowUpRight className="size-3.5" aria-hidden="true" /></button></div>
  </div>;
}

import { useState } from 'react';
import { ArrowUpRight, GitBranch, PanelsTopLeft } from 'lucide-react';
import type { Translate } from './apps';
import { native } from './bridge';
import { accounts, SocialCards } from './social';
import './links.css';

const shortcuts = [
  { id: 'winutil', name: 'WinUtil', host: 'github.com/ChrisTitusTech/winutil', Icon: GitBranch,
    ar: 'أداة Chris Titus لتخصيص Windows', en: 'Windows customization by Chris Titus' },
  { id: 'massgrave', name: 'Massgrave', host: 'massgrave.dev', Icon: PanelsTopLeft,
    ar: 'Microsoft Activation Scripts', en: 'Microsoft Activation Scripts' },
];

export function Links({ t, rtl }: { t: Translate; rtl: boolean }) {
  const [failed, setFailed] = useState('');
  async function launch(id: string) {
    setFailed('');
    try { await native('ownerLink', id); }
    catch { setFailed(id); }
  }
  return <section className="owner-links">
    <header className="work-heading"><div>
      <h1>{t('LinksTab')}</h1>
      <p>{rtl ? 'اختر موقعًا لفتحه في متصفحك الافتراضي.' : 'Select a site to open it in your default browser.'}</p>
    </div></header>
    <h2>{rtl ? 'تواصل معي' : 'Find me online'}</h2>
    <SocialCards rtl={rtl} launch={id => void launch(id)} />
    <h2>{rtl ? 'أدوات ومواقع' : 'Tools and sites'}</h2>
    {shortcuts.map(({ id, name, host, Icon, ar, en }) =>
      <button className="owner-link" key={id} type="button" onClick={() => void launch(id)}>
        <Icon aria-hidden="true" size={26} />
        <span><bdi dir="ltr">{name}</bdi><small><bdi>{rtl ? ar : en}</bdi></small></span>
        <code dir="ltr">{host}</code>
        <ArrowUpRight size={20} aria-hidden="true"/>
      </button>)}
    <p role="alert">{failed && <>{rtl ? 'تعذّر فتح الموقع في المتصفح' : 'Could not open site in browser'} · <bdi>{[...shortcuts, ...accounts].find(s => s.id === failed)?.name ?? 'GitHub'}</bdi></>}</p>
  </section>;
}

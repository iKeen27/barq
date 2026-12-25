import { useEffect, useState } from 'react';
import { Check, Lightbulb, UserRound } from 'lucide-react';

type Copy = { what: string; features: string[]; forWho: string; tip: string };
type Info = Record<string, { ar: Copy; en: Copy }>;
let cached: Info | undefined;

// The descriptions are large, so they load with the first opened app.
export function AppInfo({ id, rtl }: { id: string; rtl: boolean }) {
  const [info, setInfo] = useState(cached);
  useEffect(() => {
    if (cached) return;
    let live = true;
    void import('./app-info.json').then(module => {
      cached = module.default as Info;
      if (live) setInfo(cached);
    });
    return () => { live = false; };
  }, []);
  const copy = info?.[id]?.[rtl ? 'ar' : 'en'];
  if (!copy) return null;
  return <div className="app-info stagger" key={id}>
    <p className="app-info-what">{copy.what}</p>
    <ul>{copy.features.map(feature => <li key={feature}><Check size={15} aria-hidden="true" />{feature}</li>)}</ul>
    <div className="app-info-who"><UserRound size={16} aria-hidden="true" /><p><strong>{rtl ? 'لمين؟' : 'Who is it for?'}</strong>{copy.forWho}</p></div>
    {copy.tip && <div className="app-info-tip"><Lightbulb size={16} aria-hidden="true" /><p>{copy.tip}</p></div>}
  </div>;
}

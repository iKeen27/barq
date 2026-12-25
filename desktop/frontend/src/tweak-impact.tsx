type Evidence = {
  numbers: string[];
  source: string;
  ar: string;
  en: string;
};

export const gameSearch:Record<string,string>={HagsOn:'Fortnite CS2 فورت نايت فورتنايت',PowerPlans:'CS2',GameMode:'CS2',FortniteGraphics:'Fortnite فورت نايت فورتنايت'};
const published: Record<string,Evidence> = {
  GameMode: {
    numbers:['CS2 · OFF → ON','Avg FPS   894.4 → 900.1  (+0.6%)','1% Low    284.7 → 287.8  (+1.1%)'],
    source:'9Erza · CS2 Optimization Guide · 7800X3D',
    ar:'ثلاث جولات لكل حالة بدقة 1280×960. ما وجدنا مقارنة مماثلة موثّقة في Fortnite.',
    en:'Three runs per state at 1280×960. No comparable Fortnite test verified.'
  },
  PowerPlans: {
    numbers:['CS2                 FPS    1% Low','Balanced           894.8   285.1','High Performance   890.6   284.1','Ultimate           892.8   281.7'],
    source:'9Erza · CS2 Optimization Guide · 7800X3D',
    ar:'الفروق صغيرة على جهاز واحد. التجربة ما قاست استهلاك الكهرباء.',
    en:'Small differences on one PC. Power consumption was not measured.'
  },
  Hibernation: {
    numbers:['16 GiB RAM · 512 GiB SSD','≈ 6.4 GiB  (1.25%)'],
    source:'Microsoft · System Power States',
    ar:'مثال لمساحة القرص عند إلغاء ملف كامل بحجمه الافتراضي. الحجم الفعلي يختلف. يتوقف الإسبات وبدء التشغيل السريع.',
    en:'Example disk space freed for a default full file. Actual size varies. Hibernation and Fast Startup stop working.'
  },
  WidgetsPackage: {
    numbers:['Windows 11 25H2','WebView2 ≈ 134 MB · Native ≈ 51 MB'],
    source:'xakpc.dev · 2026',
    ar:'استهلاك الذاكرة أثناء تشغيل نسختين مختلفتين من اللوحة. لم يُقَس التوفير بعد الإزالة.',
    en:'Memory used by two board versions while running. Savings after removal were not measured.'
  }
};

export function Impact({id,rtl}:{id:string;rtl:boolean}) {
  const example=published[id];
  if(!example)return null;
  return <span className="impact">
    <strong>{id==='Hibernation'?(rtl?'مثال حسابي لمساحة القرص':'Illustrative disk estimate'):(rtl?'مثال منشور على جهاز آخر':'Published example · Other hardware')}</strong>
    {example.numbers.map(n=><bdi key={n} dir="ltr">{n}</bdi>)}
    <span>{example[rtl?'ar':'en']}</span>
    <small dir="ltr">{example.source}</small>
  </span>;
}

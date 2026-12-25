import { useEffect, useLayoutEffect, useState } from 'react';
import { Languages, Palette, Wind, Layers, PanelLeft, Scaling, Zap, RotateCcw, Play, History } from 'lucide-react';
import { native } from './bridge';
import { Input } from './components/input';
import './preferences.css';

const fields = [
  ['language',Languages,'اللغة','Language','ar|en','العربية|English','العربية|English'],
  ['theme',Palette,'المظهر','Appearance','dark|light|system','داكن|فاتح|النظام','Dark|Light|System'],
  ['motion',Wind,'الحركة','Motion','full|reduced|none','كاملة|مخفّفة|بدون','Full|Reduced|None'],
  ['glass',Layers,'الزجاج','Glass','clear|frosted|opaque','شفاف|ضبابي|معتم','Clear|Frosted|Opaque'],
  ['side',PanelLeft,'القائمة الجانبية','Sidebar','auto|open|folded','تلقائي|مفتوح|مطوي','Auto|Open|Folded'],
  ['scale',Scaling,'حجم الواجهة','Scale','small|normal|large','صغير|عادي|كبير','Small|Normal|Large'],
  ['splash',Zap,'شاشة البداية','Splash screen','show|skip','عرض|تخطّي','Show|Skip'],
] as const;
const defaults={theme:'dark',motion:'full',glass:'clear',side:'auto',scale:'normal',splash:'show'};
type Settings=typeof defaults;
const key='barq.display.preferences';
function read(){
  const settings={...defaults};
  try{
    const stored=JSON.parse(localStorage.getItem(key)??'{}');
    if(localStorage.getItem('barq.display.folded')==='1')settings.side='folded';
    for(const [id,,,,options] of fields){
      if(id!=='language' && options.split('|').includes(stored?.[id]))settings[id]=stored[id];
    }
  }catch{ /* Use validated defaults if storage is unavailable. */ }
  return settings;
}
function useMedia(rule:string){
  const [match,set]=useState(()=>matchMedia(rule).matches);
  useEffect(()=>{
    const query=matchMedia(rule);
    const sync=()=>set(query.matches);
    sync();query.addEventListener('change',sync);
    return ()=>query.removeEventListener('change',sync);
  },[rule]);
  return match;
}
export function usePreferences(){
  const [settings,set]=useState(read);
  const [temporary,warn]=useState(false);
  const [intro,show]=useState(()=>settings.splash==='show'?1:0);
  const light=useMedia('(prefers-color-scheme: light)');
  const reduce=useMedia('(prefers-reduced-motion: reduce)');
  const narrow=useMedia('(max-width:1120px)');
  const folded=settings.side==='folded'||(settings.side==='auto'&&narrow);
  const motion=reduce&&settings.motion==='full'?'reduced':settings.motion;
  const theme=settings.theme==='system'?(light?'light':'dark'):settings.theme;
  useLayoutEffect(()=>{
    Object.assign(document.documentElement.dataset,{...settings,theme,motion});
  },[settings,theme,motion]);
  // The Windows title bar follows the page theme.
  useEffect(()=>{void native('windowTheme',theme).catch(()=>{});},[theme]);
  useEffect(()=>{
    if(!intro)return;
    const close=()=>show(0);
    const timer=setTimeout(close,motion==='full'?1050:550);
    const dismiss=(event:KeyboardEvent)=>{event.preventDefault();event.stopPropagation();close()};
    window.addEventListener('keydown',dismiss,true);
    window.addEventListener('pointerdown',close);
    return ()=>{clearTimeout(timer);window.removeEventListener('keydown',dismiss,true);window.removeEventListener('pointerdown',close)};
  },[intro,motion]);
  function save(next:Settings){
    set(next);
    try{localStorage.setItem(key,JSON.stringify(next));warn(false)}catch{warn(true)}
  }
  return {settings,temporary,reduce,motion,intro,save,folded,narrow,replay:()=>show(n=>n+1)};
}
type Prefs=ReturnType<typeof usePreferences>;
export function Intro({intro}:{intro:number}){
  return intro?<div key={intro} className="barq-intro" aria-hidden="true" dir="ltr">
    <img src="/Barq.svg" width="70" height="70" alt=""/><strong>Barq</strong>
  </div>:null;
}
export function Preferences({prefs,rtl,language,legacy,legacyLabel,busy,about,onContact}:{
  prefs:Prefs;rtl:boolean;language:()=>void;legacy:()=>void;legacyLabel:string;busy:boolean;
  about:{version:string;contact:string};onContact:(value:string)=>void
}){
  const {settings,save,temporary,reduce}=prefs;
  const text=(ar:string,en:string)=>rtl?ar:en;
  const [contact,edit]=useState(about.contact);
  const [contactState,setContactState]=useState<''|'saved'|'failed'>('');
  async function saveContact(){
    if(contact.trim()===about.contact)return;
    try{await native('contact',contact.trim());onContact(contact.trim());setContactState('saved')}
    catch{setContactState('failed')}
  }
  return <section className="preferences">
    <header><h1>{text('التفضيلات','Preferences')}</h1>
      <button className="secondary" onClick={()=>save(defaults)}><RotateCcw size={16}/>{text('ضبط المظهر الافتراضي','Reset appearance')}</button>
    </header>
    <div className="pref-list">
      {fields.map(([id,Icon,ar,en,values,arabic,english])=>{
        const current=id==='language'?(rtl?'ar':'en'):settings[id];
        const title=text(ar,en);
        return <div className="pref-row" role="radiogroup" aria-label={title} key={id}>
          <span><Icon size={19}/>{title}</span>
          <div className="pref-choices">{values.split('|').map((value,i)=>
            <label key={value}><input type="radio" name={id} value={value} checked={value===current}
              disabled={id==='language'&&busy}
              onChange={()=>id==='language'?language():save({...settings,[id]:value})}/>
              <span>{text(arabic,english).split('|')[i]}</span></label>)}</div>
        </div>
      })}
    </div>
    <p role="status">{temporary?text('تعذّر الحفظ. تسري تغييرات المظهر حتى إغلاق Barq.','Storage unavailable. Appearance changes last only for this session.'):text('تُحفظ التفضيلات لهذا الحساب. تُطوى القائمة عند ضيق النافذة.','Preferences are saved for this account. Narrow windows collapse the sidebar.')}</p>
    {reduce&&<p>{text('تقليل الحركة مفعّل في Windows.','Windows has reduced motion enabled.')}</p>}
    <label className="pref-contact">{text('سطر التواصل في تقرير العميل (اختياري)','Contact line on the client report (optional)')}
      <Input value={contact} maxLength={80} dir="auto" onChange={e=>{edit(e.target.value);setContactState('')}} onBlur={()=>void saveContact()}/>
      <span role="status">{contactState==='saved'?text('تم الحفظ.','Saved.'):contactState==='failed'?text('تعذّر الحفظ.','Could not save.'):''}</span>
    </label>
    <footer><button className="secondary" onClick={prefs.replay}><Play size={16}/>{text('معاينة البداية','Replay intro')}</button>
    <button className="quiet" onClick={legacy}><History size={16}/>{legacyLabel}</button>
    <button className="quiet" onClick={()=>void native('ownerLink','barq').catch(()=>{})}><bdi dir="ltr">Barq {about.version} · GitHub</bdi></button></footer>
  </section>;
}

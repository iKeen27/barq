import {useEffect, useId, useState} from 'react';
import {Cpu, Gpu, HardDrive, MemoryStick, Monitor, Network, Pause, Play} from 'lucide-react';
import {native} from './bridge';

type Sample = Record<'cpu'|'gpu'|'ram'|'capacity'|'free'|'up'|'down',number|null>;
type Props = {
  active:boolean; rtl:boolean; title:string; intro:string; processor:string;
  memory:string; speed:string; build:string; arch:string; boot:string;
};
const valid = (n:unknown): n is number => typeof n === 'number' && Number.isFinite(n) && n >= 0;
const percent = (n:unknown) => valid(n) && n <= 100 ? Math.round(n)+'%' : '—';
const rate = (n:unknown) => valid(n) ? n.toFixed(2)+' Mbps' : '—';
const capacity = (n:number) => (n/2**30).toFixed(1)+' GiB';
const count = 30;

function Trend({values,network=false}:{values:(number|null)[];network?:boolean}) {
  const id=useId().replace(/[^a-zA-Z0-9]/g,'');
  const peak=network?Math.max(1,...values.filter(valid)):100;
  const points=values.map((v,i)=>valid(v)&&v<=peak ? {
    x: values.length===1?198:2+196*i/(values.length-1), y: 44-40*v/peak
  }:null);
  // Start a new path after a missed sample. Never draw an outage as zero use.
  const segments:string[][]=[];
  points.forEach((p,i)=>{
    if(!p)return;
    if(!points[i-1])segments.push([]);
    segments[segments.length-1].push(p.x+','+p.y);
  });
  const last=points.at(-1);
  return <svg viewBox="0 0 200 48" preserveAspectRatio="none" className="trend" aria-hidden="true">
    <defs><linearGradient id={id} x2="0" y2="1"><stop stopColor="currentColor" stopOpacity=".29"/><stop offset="1" stopColor="currentColor" stopOpacity="0"/></linearGradient></defs>
    <path d="M0 4H200 M0 24H200 M0 44H200" stroke="currentColor" opacity=".12" strokeDasharray="2 3"/>
    {segments.map((s,i)=><g key={i}>
      <polygon points={s[0].split(',')[0]+',48 '+s.join(' ')+' '+s.at(-1)!.split(',')[0]+',48'} fill={'url(#'+id+')'}/>
      <polyline points={s.join(' ')} stroke="currentColor" strokeWidth="2" vectorEffect="non-scaling-stroke" strokeLinejoin="round" fill="none"/>
    </g>)}
    {last&&<circle cx={last.x} cy={last.y} r="2" fill="currentColor"/>}
  </svg>;
}

export function ResourceCards({active,rtl,title,intro,processor,memory,speed,build,arch,boot}:Props){
  const t=(ar:string,en:string)=>rtl?ar:en;
  const [paused,pause]=useState(false);
  const [visible,show]=useState(!document.hidden);
  const [samples,update]=useState<(Sample|null)[]>([]);
  useEffect(()=>{
    const change=()=>show(!document.hidden);
    document.addEventListener('visibilitychange',change);
    return ()=>document.removeEventListener('visibilitychange',change);
  },[]);
  useEffect(()=>{
    if(!active||!visible||paused)return;
    let closed=false,timer:number;
    update([]);
    async function read(){
      const sample=await native<Sample>('resourceSample').catch(()=>null);
      if(closed)return;
      update(previous=>[...previous.slice(1-count),sample??null]);
      timer=window.setTimeout(read,1350);
    }
    void read();
    return ()=>{closed=true;window.clearTimeout(timer);};
  },[active,visible,paused]);
  const latest=samples.at(-1);
  const value=(s:string)=>s!=='—'?s:!samples.length&&!paused?'…':t('غير متاح','Unavailable');
  const total=latest?.capacity, free=latest?.free;
  const disk=valid(total)&&total>0&&valid(free)&&free<=total?(1-free/total)*100:null;
  const series=(name:'cpu'|'gpu'|'ram'|'down')=>samples.map(s=>s?.[name]??null);
  const resources=[
    {key:'cpu',icon:Cpu,name:t('المعالج','Processor'),detail:processor},
    {key:'gpu',icon:Gpu,name:t('معالج الرسوم','Graphics'),detail:t('أكثر محركات GPU انشغالًا','Busiest GPU engine')},
    {key:'ram',icon:MemoryStick,name:t('الذاكرة','Memory'),detail:memory+' · '+speed}
  ] as const;
  const running=active&&visible&&!paused;
  return <>
    <div className="work-heading"><div><h1>{title}</h1><p>{intro}</p></div>
      <button className="monitor-toggle secondary" onClick={()=>pause(!paused)}>
        {paused?<Play size={16}/>:<Pause size={16}/>}
        {paused?t('استئناف المراقبة','Resume monitoring'):t('إيقاف مؤقت','Pause monitoring')}
      </button>
    </div>
    <section className="meters" aria-label={t('موارد الجهاز','Device resources')}>
      {resources.map(({key,icon:Icon,name,detail})=><article key={key} className={'meter '+key}>
        <h2><Icon/><span>{name}</span><strong><bdi>{value(percent(latest?.[key]))}</bdi></strong></h2>
        <p><bdi>{detail}</bdi></p><Trend values={series(key)}/>
      </article>)}
      <article className="meter disk">
        <h2><HardDrive/><span>{t('قرص النظام','System drive')}</span><strong><bdi>{value(percent(disk))}</bdi></strong></h2>
        <p>{t('المساحة المستخدمة','Storage used')}</p>
        {valid(disk)&&valid(free)&&valid(total)&&<div className="disk-details">
          <meter min="0" max="100" value={disk} aria-label={t('المساحة المستخدمة','Storage used')}/>
          <span>{t('المتاح','Free')} <bdi>{capacity(free)} / {capacity(total)}</bdi></span>
        </div>}
      </article>
      <article className="meter traffic">
        <h2><Network/><span>{t('الشبكة','Network')}</span></h2>
        <p dir="ltr">{valid(latest?.down)&&valid(latest?.up)?'↓ '+rate(latest.down)+'　↑ '+rate(latest.up):value('—')}</p>
        <Trend values={series('down')} network/>
        <small>{t('تنزيل المحولات النشطة · مقياس متغيّر','Active adapters · Auto-scaled download')}</small>
      </article>
      <article className="meter system">
        <h2><Monitor/>Windows</h2>
        <p dir="ltr">{build} · {arch}</p>
        <div className="boot"><span>Secure Boot</span><bdi>{boot}</bdi></div>
      </article>
    </section>
    <div className="sample-note" role="status" data-live={running && !!latest}>
      {paused?t('المراقبة متوقفة مؤقتًا. القيم ثابتة.','Paused. Values are frozen.'):
       !samples.length?t('بانتظار أول قراءة…','Waiting for first sample…'):
       !latest?t('تعذّرت القراءة. سنعيد المحاولة تلقائيًا.','Sample failed. Retrying automatically.'):
       t('آخر 30 قراءة كحد أقصى · تتوقف المراقبة عند مغادرة الصفحة','Up to 30 recent samples · Monitoring stops when you leave this page')}
    </div>
  </>;
}

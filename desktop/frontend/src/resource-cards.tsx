import {useContext, useEffect, useId, useState, type CSSProperties} from 'react';
import {motion} from 'motion/react';
import {ArrowDown, ArrowUp, Cpu, Gpu, HardDrive, MemoryStick, Monitor, Network, Pause, Play} from 'lucide-react';
import {ShieldCheck, ShieldOff} from 'lucide-react';
import {native} from './bridge';
import {LimitedMotion} from './display';
import {NumberTicker} from './components/number-ticker';
import {ProgressRing} from './components/progress-ring';

type Sample = Record<'cpu'|'gpu'|'ram'|'capacity'|'free'|'up'|'down',number|null>&{gpuSource?:string};
type Props = {
  active:boolean; rtl:boolean; title:string; intro:string; processor:string;
  memory:string; speed:string; build:string; arch:string; boot:string; bootOn:boolean|null;
};
const valid = (n:unknown): n is number => typeof n === 'number' && Number.isFinite(n) && n >= 0;
const percent = (n:unknown) => valid(n) && n <= 100 ? Math.round(n)+'%' : '—';
const capacity = (n:number) => (n/2**30).toFixed(1)+' GiB';
const count = 20, interval = 1350, settle = .4, step = 200/(count-2);

// The newest sample sits on the right edge. The strip then slides left by one step until the next sample arrives,
// so the line keeps moving. Only a transform is animated, which costs almost nothing.
function Trend({values,tick,network=false}:{values:(number|null)[];tick:number;network?:boolean}) {
  const id=useId().replace(/[^a-zA-Z0-9]/g,'');
  const peak=network?Math.max(1,...values.filter(valid)):100;
  const points=values.map((v,i)=>valid(v)&&v<=peak ? {x:200+step-step*(values.length-1-i),y:44-40*v/peak}:null);
  // Start a new path after a missed sample. Never draw an outage as zero use.
  const segments:{x:number;y:number}[][]=[];
  points.forEach((p,i)=>{
    if(!p)return;
    if(!points[i-1])segments.push([]);
    segments[segments.length-1].push(p);
  });
  const curve=(s:{x:number;y:number}[])=>s.map((p,i)=>i?`C${(s[i-1].x+p.x)/2} ${s[i-1].y} ${(s[i-1].x+p.x)/2} ${p.y} ${p.x} ${p.y}`:`M${p.x} ${p.y}`).join('');
  const last=points.at(-1);
  return <div className="trend" aria-hidden="true">
    <svg viewBox="0 0 200 48" preserveAspectRatio="none" className="trend-grid"><path d="M0 4H200 M0 24H200 M0 44H200" stroke="currentColor" opacity=".12" strokeDasharray="2 3"/></svg>
    <div className="trend-window"><svg key={tick} viewBox="0 0 200 48" preserveAspectRatio="none" className="trend-slide">
      <defs><linearGradient id={id} x2="0" y2="1"><stop stopColor="currentColor" stopOpacity=".38"/><stop offset="1" stopColor="currentColor" stopOpacity="0"/></linearGradient></defs>
      {segments.map((s,i)=><g key={i}>
        <path d={curve(s)+`V48H${s[0].x}Z`} fill={'url(#'+id+')'}/>
        <path d={curve(s)} stroke="currentColor" strokeWidth="2" vectorEffect="non-scaling-stroke" strokeLinejoin="round" fill="none"/>
      </g>)}
    </svg></div>
    {last&&<i className="trend-dot" style={{'--y':last.y/48} as CSSProperties}/>}
  </div>;
}

export function ResourceCards({active,rtl,title,intro,processor,memory,speed,build,arch,boot,bootOn}:Props){
  const t=(ar:string,en:string)=>rtl?ar:en;
  const [paused,pause]=useState(false);
  const [visible,show]=useState(!document.hidden);
  const [samples,update]=useState<(Sample|null)[]>([]);
  const [tick,advance]=useState(0);
  const limited=useContext(LimitedMotion);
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
      advance(previous=>previous+1);
      timer=window.setTimeout(read,interval);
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
    {key:'gpu',icon:Gpu,name:t('معالج الرسوم','Graphics'),detail:latest?.gpuSource==='nvidia'?t('من تعريف NVIDIA مباشرة','Straight from the NVIDIA driver'):t('أكثر محركات GPU انشغالًا','Busiest GPU engine')},
    {key:'ram',icon:MemoryStick,name:t('الذاكرة','Memory'),detail:memory+' · '+speed}
  ] as const;
  const running=active&&visible&&!paused;
  const peak=Math.max(1,...samples.flatMap(s=>[s?.down,s?.up]).filter(valid));
  // A busier line moves its dots faster. No traffic means no movement.
  const flow=(n:unknown)=>valid(n)&&n>=.01?{'--pace':(2.6-1.9*Math.min(1,n/peak)).toFixed(2)+'s'} as CSSProperties:undefined;
  const enter=(i:number)=>limited?{}:{initial:{opacity:0,y:22,scale:.97},animate:{opacity:1,y:0,scale:1},transition:{type:'spring' as const,stiffness:210,damping:22,delay:i*.07}};
  const load=(n:unknown)=>({'--load':valid(n)?Math.min(1,n/100):0} as CSSProperties);
  return <>
    <div className="work-heading"><div><h1>{title}</h1><p>{intro}</p></div>
      <button className="monitor-toggle secondary" onClick={()=>pause(!paused)}>
        {paused?<Play size={16}/>:<Pause size={16}/>}
        {paused?t('استئناف المراقبة','Resume monitoring'):t('إيقاف مؤقت','Pause monitoring')}
      </button>
    </div>
    <section className="meters" data-live={running} aria-label={t('موارد الجهاز','Device resources')}>
      {resources.map(({key,icon:Icon,name,detail},i)=>{
        const now=latest?.[key], known=valid(now)&&now<=100;
        return <motion.article key={key} {...enter(i)} className={'meter '+key} style={load(now)} data-hot={known&&now>=90||undefined}>
          <h2><ProgressRing value={known?Math.round(now)/100:0} size={42} stroke={3.5} seconds={settle}><Icon/></ProgressRing><span>{name}</span>
            <strong>{known?<bdi dir="ltr"><NumberTicker value={Math.round(now)} seconds={settle}/>%</bdi>:<bdi>{value('—')}</bdi>}</strong></h2>
          <p><bdi>{detail}</bdi></p><Trend values={series(key)} tick={tick}/>
        </motion.article>;
      })}
      <motion.article {...enter(3)} className="meter disk" style={load(disk)} data-hot={valid(disk)&&disk>=90||undefined}>
        <h2><ProgressRing value={valid(disk)?Math.round(disk)/100:0} size={42} stroke={3.5}><HardDrive/></ProgressRing><span>{t('قرص النظام','System drive')}</span>
          <strong>{valid(disk)?<bdi dir="ltr"><NumberTicker value={Math.round(disk)}/>%</bdi>:<bdi>{value('—')}</bdi>}</strong></h2>
        <p>{t('المساحة المستخدمة','Storage used')}</p>
        {valid(disk)&&valid(free)&&valid(total)&&<div className="disk-details">
          <div className="disk-bar" role="meter" aria-valuemin={0} aria-valuemax={100} aria-valuenow={Math.round(disk)} aria-label={t('المساحة المستخدمة','Storage used')}>
            <motion.i initial={limited?false:{width:0}} animate={{width:disk+'%'}} transition={{duration:1.1,ease:[.2,.8,.2,1],delay:limited?0:.3}}/></div>
          <span>{t('المتاح','Free')} <bdi>{capacity(free)} / {capacity(total)}</bdi></span>
        </div>}
      </motion.article>
      <motion.article {...enter(4)} className="meter traffic">
        <h2><span className="meter-icon"><Network/></span><span>{t('الشبكة','Network')}</span></h2>
        {valid(latest?.down)&&valid(latest?.up)?<div className="flows">
          {([['down',ArrowDown,latest.down,t('تنزيل','Download')],['up',ArrowUp,latest.up,t('رفع','Upload')]] as const).map(([way,Icon,speed,name])=>
            <span key={way} data-way={way} data-moving={!!flow(speed)||undefined} style={flow(speed)}><Icon size={15} aria-hidden="true"/><small>{name}</small>
              <b dir="ltr"><NumberTicker value={speed} decimals={2} seconds={settle}/> Mbps</b><i aria-hidden="true"><i/><i/><i/></i></span>)}
        </div>:<p dir="ltr">{value('—')}</p>}
        <Trend values={series('down')} tick={tick} network/>
        <small>{t('تنزيل المحولات النشطة · مقياس متغيّر','Active adapters · Auto-scaled download')}</small>
      </motion.article>
      <motion.article {...enter(5)} className="meter system">
        <h2><span className="meter-icon"><Monitor/></span>Windows</h2>
        <p dir="ltr">{build} · {arch}</p>
        <div className="boot" data-on={bootOn}><span>Secure Boot</span><bdi>{bootOn!=null&&(bootOn?<ShieldCheck size={16} aria-hidden="true"/>:<ShieldOff size={16} aria-hidden="true"/>)}{boot}</bdi></div>
      </motion.article>
    </section>
    <div className="sample-note" role="status" data-live={running && !!latest}>
      {paused?t('المراقبة متوقفة مؤقتًا. القيم ثابتة.','Paused. Values are frozen.'):
       !samples.length?t('بانتظار أول قراءة…','Waiting for first sample…'):
       !latest?t('تعذّرت القراءة. سنعيد المحاولة تلقائيًا.','Sample failed. Retrying automatically.'):
       t('آخر 20 قراءة كحد أقصى · تتوقف المراقبة عند مغادرة الصفحة','Up to 20 recent samples · Monitoring stops when you leave this page')}
    </div>
  </>;
}

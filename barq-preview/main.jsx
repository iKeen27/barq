import {Competitive} from './competitive'
import {Cover,Evidence,initialTweaks} from './studio'
import {Lens} from './liquid'
import {useCardGlow} from './card-glow'
import React,{useState as state,useEffect as effect,useRef} from 'react'
import {createRoot} from 'react-dom/client'
import {BorderBeam} from './components/border-beam'
import {motion,MotionConfig,useReducedMotion} from 'motion/react'
import {Dialog,Tooltip} from 'radix-ui'
import {Button as B} from './components/button'
import {Input} from './components/input'
import {AnimatedList} from './components/animated-list'
import {SquaresFour,Desktop,SlidersHorizontal,GearSix,Broom,ChartLineUp,Stack,ArrowsClockwise,LinkSimple,FileText,Faders,SidebarSimple,Sun,Moon,Translate,MagnifyingGlass,List,Plus,Check,CheckCircle,X,Minus,Square,ClockCounterClockwise,Lightning,ArrowUpRight,ArrowRight,ArrowLeft,DownloadSimple,Cpu,GraphicsCard,Memory,HardDrive,WifiHigh,WindowsLogo,ShieldCheck,Warning,Folder,Globe,GameController,Eye,Mouse,Camera,Keyboard,LockKey,Play,Trash,MonitorPlay,Waveform,Package,Printer,ArrowCounterClockwise,GithubLogo,TerminalWindow,CircleNotch,CaretDown,Cloud,Heartbeat,Flask,FileArrowDown,Devices,Power,Timer,SpeakerHigh,Recycle,HardDrives} from '@phosphor-icons/react'
import {ChartContainer,ChartTooltip} from './components/chart'
import {NumberTicker} from './components/number-ticker'
import {AreaChart,Area} from 'recharts'
const pages=[
 [SquaresFour,'البرامج','Apps','اختر البرامج اللي تحتاجها وراجعها قبل التثبيت.','Choose your apps and review them before installing.'],
 [Desktop,'نظرة عامة','Overview','مواصفات الجهاز واستخدام الموارد الآن.','Hardware and current resource usage.'],
 [SlidersHorizontal,'التعديلات','Tweaks','مرّر المؤشر على التعديل لمعرفة تأثيره.','Hover or focus a setting to see its effect.'],
 [GearSix,'إعداد النظام','Config','ميزات Windows وأدوات الإصلاح ولوحات التحكم.','Windows features, repairs and control panels.'],
 [Broom,'التنظيف والصيانة','Maintenance','افحص الملفات وراجعها قبل التنظيف.','Scan and review files before cleaning.'],
 [ChartLineUp,'الاختبارات','Tests','قارن القياسات قبل التعديلات وبعدها.','Compare readings before and after your changes.'],
 [Stack,'الإعدادات الجاهزة','Presets','معاينة ملفات OBS ومجموعات المشاهد.','Preview OBS profiles and scene collections.'],
 [ArrowsClockwise,'تحديثات Windows','Windows Update','راجع طريقة وصول التحديثات للجهاز.','Review how this device receives updates.'],
 [LinkSimple,'الروابط','Links','اضغط على البطاقة لفتح الموقع في المتصفح.','Select a resource to open its website.'],
 [FileText,'تقرير العميل','Client report','ملخص الزيارة ونتائج العمليات التجريبية.','Visit summary and simulated results.'],
 [Faders,'التفضيلات','Preferences','خصّص مظهر Barq وطريقة تفاعله.','Personalize the look and behavior of Barq.']
]
const apps=[
 ['Google.Chrome','Google Chrome',1,'متصفح من Google','Web browser by Google'],
 ['Discord.Discord','Discord',2,'محادثات صوتية ونصية','Voice and text chat'],
 ['Valve.Steam','Steam',2,'متجر ومكتبة ألعاب','Game store and library'],
 ['VideoLAN.VLC','VLC Media Player',3,'مشغّل الصوت والفيديو','Audio and video player'],
 ['7zip.7zip','7-Zip',4,'ضغط الملفات وفكّها','File archiver'],
 ['Microsoft.VisualStudioCode','Visual Studio Code',4,'محرر الأكواد','Source code editor'],
 ['Mozilla.Firefox','Firefox',1,'متصفح من Mozilla','Browser by Mozilla'],
 ['EpicGames.EpicGamesLauncher','Epic Games',2,'منصّة تشغيل الألعاب','Games launcher'],
 ['Microsoft.PowerToys','PowerToys',4,'أدوات إضافية لـ Windows','Windows utilities'],
 ['Brave.Brave','Brave',1,'متصفح يركز على الخصوصية','Privacy-focused browser'],
 ['Notepad++.Notepad++','Notepad++',4,'محرر نصوص متقدم','Advanced text editor']
]
const icons=ICONS
const defaults={ar:true,theme:0,motion:0,glass:0,side:0,scale:1,splash:0}
const toggle=(a,i)=>a.includes(i)?a.filter(x=>x!==i):[...a,i]
function Mark({hero=false}){
 return <svg className="mark" viewBox="0 0 48 48" aria-hidden="true" fillRule="evenodd">
  <path className="metal" fill="currentColor" d={BARQ_PATH}/>
  {hero&&<>
    <defs><linearGradient id="gloss" x1="0" x2="1" y1="0" y2=".25">
      <stop stopColor="#fff" stopOpacity="0"/><stop offset=".48" stopColor="#fff"/>
      <stop offset="1" stopColor="#fff" stopOpacity="0"/>
    </linearGradient><clipPath id="silhouette"><path d={BARQ_PATH} clipRule="evenodd"/></clipPath></defs>
    <path className="trace" pathLength="1" fill="none" stroke="currentColor" strokeWidth=".75" d={BARQ_PATH}/>
    <g clipPath="url(#silhouette)"><rect className="gloss" width="20" height="48" fill="url(#gloss)"/></g>
  </>}
 </svg>
}
function Intro({skip,label}){
 return <button className="intro launch" onClick={skip} aria-label={label} autoFocus>
   <span dir="ltr" className="lockup"><Mark hero/><strong>Barq</strong></span>
   <span className="skip-label">{label}<kbd>Esc</kbd></span>
 </button>
}
function Icon({icon:I,label,active,...props}){return <button className={'icon '+(active?'active':'')} aria-label={label} title={label} {...props}><I weight={active?'fill':'regular'}/></button>}
function Seg({items,value,set}){return <div className="seg">{items.map((x,i)=><button key={i} aria-pressed={value===i} onClick={()=>set(i)}>{x}</button>)}</div>}
function Pair({x,y}){return <div className="pair"><span dir="auto">{x}</span><bdi>{y}</bdi></div>}
function Flip({on,set,name,pending}){return <button type="button" className={'flip '+(pending?'pending':'')} role="switch" aria-checked={on} aria-label={name} onClick={set}><i/></button>}
// The portal mounts after the main page, so bind its glow inside the portal.
function ReviewPanel({enabled,children}){
 const modal=useRef(null)
 useCardGlow(modal, 'review', enabled)
 return <Dialog.Content ref={modal} className="modal glass"><Lens/>{children}</Dialog.Content>
}
function App(){
 const [p,save]=state(()=>{try{return {...defaults,...JSON.parse(localStorage.barqDemo)}}catch{return defaults}})
 const {ar}=p,t=(a,b)=>ar?a:b, title=i=>pages[i][ar?1:2],pref=(key,n)=>save({...p,[key]:n})
 const reduce=useReducedMotion()
 const [failLast,simulateFailure]=state(false),[retry,setRetry]=state(null)
 const noticeTimer=useRef(null)
 const [page,go]=state(0),[q,query]=state(''),[cat,filter]=state(0),[list,view]=state(false),[selected,pick]=state([]),[installed,install]=state([0,4]),[dialog,show]=state(null),[logs,log]=state([]),[job,run]=state(null),[notice,notify]=state(''),[size,resize]=state(innerWidth),[splash,start]=state(!p.splash&&!p.motion&&!matchMedia('(prefers-reduced-motion: reduce)').matches),[mini,min]=state(false),[wide,max]=state(false)
 const [group,tab]=state(0),[find,seek]=state(''),[changed,change]=state([]),[enabled,enable]=state(initialTweaks),[features,feature]=state([0]),[cleanup,clean]=state(0),[files,selectFiles]=state([0,1,2,3]),[before,first]=state(false),[after,last]=state(false),[metrics,choose]=state([0,1,2]),[profile,setProfile]=state(1),[adv,setAdv]=state([365,4]),[preset,setPreset]=state([]),[tick,time]=state(0)
 const collapsed=size<760||p.side===2||(!p.side&&size<1100)
 const [sys,system]=state(matchMedia('(prefers-color-scheme: light)').matches)
 const light=p.theme===1||p.theme===2&&sys
 const scroll=useRef(null),positions=useRef({}),search=useRef(null)
 const sidebar=useRef(null)
 const glowEnabled=!mini && !splash && !p.motion
 useCardGlow(scroll, page, glowEnabled && !dialog)
 useCardGlow(sidebar, collapsed, glowEnabled && !dialog)
 const navigate=i=>{positions.current[page]=scroll.current?.scrollTop||0;go(i);show(null)}
 React.useLayoutEffect(()=>{if(scroll.current)scroll.current.scrollTop=positions.current[page]||0},[page])
 effect(()=>{const on=()=>resize(innerWidth),m=matchMedia('(prefers-color-scheme: light)'),onTheme=()=>system(m.matches);window.addEventListener('resize',on);m.addEventListener('change',onTheme);return()=>{window.removeEventListener('resize',on);m.removeEventListener('change',onTheme)}},[])
 effect(()=>{document.documentElement.dir=ar?'rtl':'ltr';document.documentElement.lang=t('ar','en');document.body.className=(light?'light ':'')+['','frost','solid'][p.glass]+' motion'+p.motion;document.documentElement.style.fontSize=[14,16,18][p.scale]+'px';try{localStorage.barqDemo=JSON.stringify(p)}catch{}},[p,light])
 effect(()=>{
  if(!splash)return
  function dismiss(e){
    if(e.key==='Escape'||((e.metaKey||e.ctrlKey)&&e.key.toLowerCase()==='k')){
      start(false)
      if(e.key!=='Escape') requestAnimationFrame(()=>search.current?.focus())
    }
  }
  const timer=setTimeout(()=>start(false),reduce||p.motion?650:1450)
  window.addEventListener('keydown',dismiss)
  return ()=>{clearTimeout(timer);window.removeEventListener('keydown',dismiss)}
 },[splash,reduce,p.motion])
 effect(()=>{if(page===1&&!mini){const h=setInterval(()=>time(x=>x+1),1900);return()=>clearInterval(h)}},[page,mini])
 effect(()=>{function key(e){if((e.ctrlKey||e.metaKey)&&e.key.toLowerCase()==='k'&&!dialog&&search.current){e.preventDefault();search.current.focus()}}document.addEventListener('keydown',key);return()=>document.removeEventListener('keydown',key)},[dialog])
 const demo=t('وضع المعاينة','Preview mode'),sim=t('محاكاة فقط. لن يتغير شيء على جهازك.','Simulation only. Your device will stay unchanged.')
 const btn=(label,fn,I=Check,style='primary',disabled=false)=><B disabled={disabled} className={'btn '+style} onClick={fn}><I weight="bold"/>{label}</B>
 const opt=(a,b)=>t(a,b).split('|')
 const close=()=>show(null)
 const execute=(name,done,detail='',queue=[],failed=null)=>{
  const size=Math.max(1,queue.length)
  const steps=20*size
  function update(step){
    const index=Math.floor(step/20)
    run({name,type:page,n:Math.floor(step*100/steps),queue,index,current:queue[index],percent:(step%20)*5})
  }
  if(job)return
  clearTimeout(noticeTimer.current)
  show(null);notify('');update(0)
  let n=0
  const h=setInterval(()=>{
    if(++n<steps){update(n);return}
    clearInterval(h)
    run(null)
    done?.()
    log(l=>[{id:Date.now(),name,detail,failed:failed!==null},...l])
    notify(failed===null?'ok':'danger')
    noticeTimer.current=setTimeout(()=>notify(''),3000)
  },size===1?105:65)
 }
 const confirm=(name,detail,done,warn=false)=>show({name,detail,done,warn})
 const review=t('مراجعة','Review'),apply=t('تطبيق تجريبي','Simulate'),cancel=t('إلغاء','Cancel'),back=t('استرجاع','Restore'),onOff=b=>b?t('مفعّل','On'):t('متوقف','Off')
 const activity=job?.queue.length?apps[job.current][1]:job?.name
 const overall=job?.queue.length>1?t('إجمالي التقدم','Overall progress'):activity
 const island=job?overall:notice==='danger'?t('تعذّر تنفيذ عنصر','One item failed'):notice?t('اكتملت المحاكاة','Simulation complete'):demo
 function Nav(i){let I=pages[i][0];return <button aria-current={i===page?'page':undefined} key={i} aria-label={title(i)} title={collapsed?title(i):''} onClick={()=>navigate(i)}>{page===i&&<motion.span className="glint" layoutId={p.motion||reduce?undefined:'nav'} transition={{type:'spring',stiffness:485,damping:38}}/>}<I weight={page===i?'fill':'regular'}/>{!collapsed&&<span>{title(i)}</span>}{i===2&&changed.length>0&&<small>{changed.length}</small>}</button>}
 function Search(value,set,placeholder){return <label className="search glass"><Lens/><MagnifyingGlass/><Input ref={search} type="search" value={value} onChange={e=>set(e.target.value)} placeholder={placeholder} aria-label={placeholder}/>{!value&&<kbd>Ctrl K</kbd>}</label>}
 function dock(items,clear,fn,label){return items.length>0&&<motion.div className="dock glass" initial={reduce||p.motion?false:{y:18,opacity:0}} animate={{y:0,opacity:1}} transition={{type:'spring',stiffness:420,damping:30}}><Lens/><b>{t('المحدد','Selected')} · {items.length}</b><Icon label={t('مسح التحديد','Clear selection')} icon={X} disabled={!!job} onClick={clear}/>{btn(label,fn,ar?ArrowLeft:ArrowRight,'primary',!!job)}</motion.div>}
 const cats=opt('الكل|المتصفحات|الألعاب والتواصل|الوسائط|الأدوات','All|Browsers|Games & chat|Media|Utilities')
 const results=apps.map((a,i)=>i).filter(i=>(!cat||cat===apps[i][2])&&apps[i].join(' ').toLowerCase().includes(q.toLowerCase().trim()))
 const empty=<div className="empty">{t('ما لقينا نتائج. جرّب كلمة ثانية.','No results. Try another search.')}</div>
 const toggleApp=i=>pick(toggle(selected,i))
 const appAction=i=>installed.includes(i)?t('إزالة','Remove'):t('تثبيت','Install')
 const appReview=()=>{simulateFailure(false);show('apps')}
 function simulateApps(){
  const failed=failLast?selected.at(-1):null
  const passed=selected.filter(i=>i!==failed)
  const summary=selected.map(i=>[appAction(i),apps[i][1],i===failed?t('تعذّر التنفيذ في المحاكاة','Simulated failure'):t('نجح','Succeeded')].join(' · ')).join('\n')
  execute(title(0),()=>{
    install(passed.reduce(toggle,installed))
    pick(failed===null?[]:[failed])
    setRetry(failed)
  },summary,selected,failed)
 }
 function Apps(){return <>
 <div className="tools"><Seg items={cats.map((x,i)=>i?x:<>{x} <small>{apps.length}</small></>)} value={cat} set={filter}/><div className="views glass"><Lens/><Icon label={t('بطاقات','Grid')} active={!list} icon={SquaresFour} onClick={()=>view(false)}/><Icon label={t('قائمة','List')} active={list} icon={List} onClick={()=>view(true)}/></div></div>
 <div className={'catalog '+(list?'list':'')}>{results.map(i=>{
 const [id,name,c,desc,en]=apps[i],checked=selected.includes(i),has=installed.includes(i),running=job?.type===0&&checked
 const order=running?job.queue.indexOf(i):-1
 const percent=running?(order<job.index?100:order===job.index?job.percent:0):0
 const progressLabel=order<job?.index?t('اكتمل','Completed'):order>job?.index?t('في الانتظار','Queued'):<>{appAction(i)} · <bdi dir="ltr">{percent}%</bdi></>
 return <button className="appcard" key={id} aria-label={appAction(i)+" "+name} title={appAction(i)+" · "+name} aria-pressed={checked} disabled={job?.type===0} onClick={()=>toggleApp(i)}><img alt="" src={icons[id]}/><span className="identity"><bdi>{name}</bdi><small>{t(desc,en)}</small></span><span className={'status '+(has?'ok':'')}>{running&&order<job.index?<CheckCircle className="ok" weight="fill"/>:running&&order>job.index?<Timer/>:checked&&has?<Trash/>:has?<CheckCircle weight="fill"/>:<DownloadSimple/>}{running?progressLabel:checked?appAction(i):has?t('مثبّت','Installed'):t('متاح للتثبيت','Available')}</span><span className="plus">{checked?<Check weight="bold"/>:has?<Minus/>:<Plus/>}</span>{running&&<progress aria-label={name} value={percent} max="100"/>}</button>
 })}</div>{!results.length&&empty}
 {job?.type===0?<div className="dock glass queue"><Lens/><bdi>{activity}</bdi><span dir="ltr">{job.index+1} / {job.queue.length}</span>{btn(t('التقدم','Progress'),()=>show('logs'),ClockCounterClockwise,'quiet')}</div>:dock(selected,()=>pick([]),appReview,selected.length===1&&selected[0]===retry?t('إعادة المحاولة','Retry'):t('مراجعة البرامج','Review apps'))}</>}

 const groups=opt('التخصيص|الخصوصية|الأداء|الشبكة','Personalization|Privacy|Performance|Network')
 const hoverStart=useRef(0)
 const tweaks=[
 [0,Folder,'إظهار امتدادات الملفات','File extensions','يعرض نوع الملف بجانب اسمه في Explorer.','Show file types next to their names.'],
 [0,Eye,'إظهار الملفات المخفية','Hidden files','يعرض الملفات المخفية في Explorer.','Reveal hidden files in Explorer.'],
 [0,Mouse,'تسارع الماوس','Mouse acceleration','يربط مسافة المؤشر بسرعة حركة الماوس.','Adjust pointer distance to mouse speed.'],
 [0,Keyboard,'مفاتيح التثبيت','Sticky Keys','يتيح استخدام اختصارات لوحة المفاتيح بالتتابع.','Use keyboard shortcuts one key at a time.'],
 [0,SquaresFour,'توسيط شريط المهام','Centered taskbar icons','يوسّط أيقونات شريط المهام.','Center the taskbar icons.'],
 [2,GameController,'وضع الألعاب','Game Mode','يعطي الألعاب أولوية في Windows.','Prioritize games in Windows.'],
 [1,LockKey,'سجل النشاط','Activity history','يسمح بحفظ سجل النشاط محليًا.','Store activity history locally.'],
 [1,Globe,'خدمات الموقع','Location services','يسمح للتطبيقات باستخدام الموقع.','Allow apps to use location.'],
 [2,GraphicsCard,'جدولة GPU المسرّعة','Hardware GPU scheduling (HAGS)','يتطلب دعم التعريف وإعادة التشغيل.','Requires driver support and a restart.',1],
 [3,WifiHigh,'تفضيل IPv4','Prefer IPv4','يغيّر أولوية الاتصال وقد يؤثر على الشبكة.','Changes connection priority and may affect network access.',1],
 [3,Cloud,'تحسين التسليم','Delivery Optimization','يشارك تنزيل التحديثات مع أجهزة أخرى.','Share update downloads with peers.'],
 [0,SquaresFour,'لوحة الأدوات','Windows Widgets','تعرض الأدوات والأخبار.','Show widgets and news.'],
 [2,HardDrive,'الإسبات','Hibernation','يحفظ الجلسة على القرص قبل إيقاف الطاقة.','Save the session to disk before powering off.']]
 const describe=items=>items.map(i=>tweaks[i][ar?2:3]+' · '+onOff(enabled.includes(i))+t(' ← ',' → ')+onOff(!enabled.includes(i))+(tweaks[i][6]?t(' · إعادة تشغيل',' · Restart'):'')).join('\n')
 const diff=describe(changed)
 function Tweaks(){const ids=tweaks.map((_,i)=>i).filter(i=>find.trim()?tweaks[i].slice(2).join(' ').toLowerCase().includes(find.trim().toLowerCase()):tweaks[i][0]===group)
 return <><div className="tools"><Seg items={groups} value={group} set={i=>{tab(i);seek('')}}/>{btn(back,()=>confirm(back,describe(tweaks.map((_,i)=>i).filter(i=>enabled.includes(i)!==initialTweaks.includes(i))),()=>{enable(initialTweaks);change([])}),ArrowCounterClockwise,'quiet',!!job||!toggleSet())}</div>
 <div className="rows">{ids.map(i=>{let [,I,a,b,c,d,w]=tweaks[i],pending=changed.includes(i)
 return <Tooltip.Root disableHoverableContent key={i}><Tooltip.Trigger asChild><button className="row" onPointerEnter={()=>hoverStart.current=performance.now()} onFocus={()=>hoverStart.current=performance.now()} role="switch" aria-checked={enabled.includes(i)!==pending} disabled={!!job} onClick={()=>change(toggle(changed,i))}><I/><b>{t(a,b)}</b>{w&&<Warning className="yellow"/>}<span className="spacer"/>{pending&&<small className="yellow">{t('بانتظار التطبيق','Pending')}</small>}<span className={'flip '+(pending?'pending':'')} aria-checked={enabled.includes(i)!==pending}><i/></span></button></Tooltip.Trigger><Tooltip.Portal><Tooltip.Content className="tip resource" dir={ar?"rtl":"ltr"} collisionPadding={12} sideOffset={6}>{t(c,d)}<Evidence index={i} t={t} on={enabled.includes(i)} start={hoverStart}/></Tooltip.Content></Tooltip.Portal></Tooltip.Root>})}</div>{!ids.length&&empty}
 {dock(changed,()=>change([]),()=>confirm(title(2),diff,()=>{enable(changed.reduce(toggle,enabled));change([])},changed.some(i=>tweaks[i][6])),t('مراجعة التعديلات','Review changes'))}</>}
 function toggleSet(){return enabled.length!==initialTweaks.length||!initialTweaks.every(v=>enabled.includes(v))}
 function Overview(){let cards=[[Cpu,'CPU','AMD Ryzen 7 7800X3D',16,'48°C'],[GraphicsCard,'GPU','GeForce RTX 4070',22,'52°C'],[Memory,'RAM','32 GB DDR5 · 6000 MT/s',38,'2 × 16 GB'],[HardDrive,t('التخزين','Storage'),'NVMe SSD · 1 TB',65,'350 GB '+t('متاحة','free')],[WifiHigh,t('الشبكة','Network'),'Ethernet',null,'1 Gbps'],[WindowsLogo,'Windows','Windows 11 Pro',null,t('مفعّل','Activated')]]
 return <><div className="cards">{cards.map(([I,n,s,v,z],i)=>{const y=k=>v+(i<3?Math.round(Math.sin((k+i)*2)*4+Math.cos(k*.7)*6):0);return <article key={n}><h3><I/>{n}</h3><bdi>{s}</bdi><Pair x={z} y={v!=null?<>{p.motion||matchMedia('(prefers-reduced-motion: reduce)').matches?y(tick):<NumberTicker value={y(tick)}/ >}%</>:'✓'}/>{v!=null&&<ChartContainer className="spark" config={{reading:{label:n,color:'var(--yellow)'}}} dir="ltr"><AreaChart data={Array.from({length:25},(_,j)=>({reading:y(tick+j-24)}))} margin={{top:6,left:4,right:4,bottom:2}}><ChartTooltip cursor={{stroke:'var(--muted)'}} content={({payload})=>payload?.length?<span className="tip">{payload[0].value}%</span>:null}/><Area dataKey="reading" stroke="var(--yellow)" fill="var(--yellow)" fillOpacity={.09} strokeWidth={2} type="monotone" isAnimationActive={false}/></AreaChart></ChartContainer>}</article>})}</div>
 <h2>{t('تشخيص تجريبي','Sample findings')}</h2><AnimatedList><div className="line" key="1"><ShieldCheck/>{t('حالة القرص سليمة في بيانات المعاينة.','Sample disk health is normal.')}</div>{tick>0&&<div className="line" key="2"><Heartbeat/>{t('وصلت قراءات المعالج والذاكرة.','CPU and memory readings received.')}</div>}</AnimatedList>
 {btn(t('حفظ قياس مرجعي','Save reference scan'),()=>execute(t('قياس مرجعي','Reference scan'),null,'CPU '+(16+Math.round(Math.sin(tick*2)*4+Math.cos(tick*.7)*6))+'%'),DownloadSimple,'quiet',!!job)}</>}
 function Config(){
 const panels=opt('إدارة الكمبيوتر|لوحة التحكم|خصائص الماوس|اتصالات الشبكة|الطاقة|الطابعات|البرامج والميزات|المنطقة|الأمان والصيانة|الصوت|خصائص النظام|التاريخ والوقت|جدار الحماية|استعادة النظام','Computer Management|Control Panel|Mouse|Network Connections|Power|Printers|Programs and Features|Region|Security and Maintenance|Sound|System Properties|Date and time|Firewall|System Restore')
 const fixes=opt('إعادة ضبط الشبكة|فحص ملفات النظام|إصلاح Windows Update|إعادة تثبيت WinGet|تفعيل خادم الوقت|تسجيل الدخول التلقائي','Reset network|Scan system files|Reset Windows Update|Reinstall WinGet|Enable NTP server|AutoLogon')
 return <>{[opt('ميزات Windows|الإصلاحات|لوحات التحكم|ملف PowerShell|الوصول عن بُعد','Windows features|Repairs|Control panels|PowerShell profile|Remote access')].map(h=><React.Fragment key="config"><h2>{h[0]}</h2><div className="rows">{['.NET Framework','Hyper-V','Windows Sandbox','WSL','Legacy F8','NFS','DirectPlay / WMP',t('نسخ السجل يوميًا','Daily registry backup')].map((x,i)=><div className="row" key={x}><Package/>{x}<span className="spacer"/><Flip name={x} on={features.includes(i)} set={()=>confirm(x,onOff(!features.includes(i))+t(' · قد يلزم إعادة التشغيل',' · May require restart'),()=>feature(toggle(features,i)))}/></div>)}</div>
 {[fixes,panels,opt('تثبيت الملف|إزالة الملف','Install profile|Remove profile'),['OpenSSH Server']].map((a,i)=><React.Fragment key={i}><h2>{h[i+1]}</h2><div className="cards compact">{a.map(x=><button key={x} className="tile" onClick={()=>confirm(x,h[i+1],null,i!==1)}>{x}<ArrowUpRight/></button>)}</div></React.Fragment>)}</React.Fragment>)}</>}
 const trash=[[t('ملفات مؤقتة','Temporary files'),'Temp · cache.tmp',625],[t('ملفات مؤقتة','Temporary files'),'Temp · session.log',24],[t('ذاكرة المتصفح','Browser cache'),'Cache · data_1',315],[t('سلة المحذوفات','Recycle Bin'),'Archive.zip',410]]
 const mb=files.reduce((s,i)=>s+trash[i][2],0)+' MB'
 function Maintenance(){const scanning=job?.type===4&&cleanup!==1
 return <><div className="clean"><button className="orb" disabled={!!job||cleanup===1} style={{'--angle':(scanning?job.n:cleanup?100:0)*3.6+'deg'}} onClick={()=>execute(t('فحص الملفات','File scan'),()=>{clean(1);selectFiles([0,1,2,3])})}>{scanning?<>{job.n}%</>:cleanup===1?mb:cleanup===2?<><CheckCircle/>{mb}</>:<><Broom/>{t('ابدأ الفحص','Start scan')}</>}</button>
 <h3>{scanning?trash[Math.floor(job.n/25)][1]:cleanup===2?t('المساحة المحررة في المحاكاة','Simulated space freed'):cleanup===1?t('راجع الملفات المحددة','Review selected files'):t('فحص الملفات غير الضرورية','Find unnecessary files')}</h3>{cleanup===2&&btn(t('فحص جديد','New scan'),()=>clean(0),ArrowsClockwise,'quiet')}</div>
 {cleanup===1&&<><div className="rows">{trash.map(([a,b,n],i)=><label className="row" key={i}><input disabled={!!job} type="checkbox" checked={files.includes(i)} onChange={()=>selectFiles(toggle(files,i))}/>{a}<small dir="ltr">{b}</small><span className="spacer"/><bdi>{n} MB</bdi></label>)}</div>{dock(files,()=>selectFiles([]),()=>confirm(t('تنظيف الملفات','Cleanup'),files.map(i=>trash[i][1]).join('\n')+'\n'+mb,()=>{clean(2);recordSpace(mb)},true),t('مراجعة التنظيف','Review cleanup'))}</>}
 <h2>{t('أدوات الصيانة','Maintenance tools')}</h2>{btn(t('فتح أدوات الإصلاح','Open repair tools'),()=>navigate(3),GearSix,'quiet')}</>}
 const values=[['CPU',45,34,'%'],['RAM',38,38,'%'],[t('زمن الاستجابة','Latency'),21,24,'ms']]
 function Tests(){
 return <><div className="tools">{btn(t('قياس قبل','Before'),()=>execute(t('قياس قبل','Before'),()=>{first(true);last(false)}),Play,'primary',!metrics.length||!!job)}{btn(t('قياس بعد','After'),()=>execute(t('قياس بعد','After'),()=>last(true)),ChartLineUp,'quiet',!before||!!job)}</div>
 <div className="rows">{values.map(([x,a,b,u],i)=><section key={i}><label className="row"><input type="checkbox" disabled={!!job} checked={metrics.includes(i)} onChange={()=>{choose(toggle(metrics,i));last(false);first(false)}}/>{x}<span className="spacer"/>{after&&metrics.includes(i)&&<b className={a===b?'':a>b?'ok':'danger'}>{a===b?t('ثابت','Stable'):a>b?t('انخفاض','Lower'):t('ارتفاع','Higher')} {Math.abs(a-b)} {u}</b>}</label>
 {before&&metrics.includes(i)&&<div className="bars">{[a,...after?[b]:[]].map((n,j)=><div key={j}><small>{j?t('بعد','After'):t('قبل','Before')}</small><div><i style={{width:n*1.7+'%',background:!j?'var(--muted)':a>b?'var(--green)':a===b?'var(--muted)':'var(--red)'}}/></div><bdi>{n} {u}</bdi></div>)}</div>}</section>)}</div>
 <p>{t('قيم تجريبية لعرض المقارنة فقط. تغيير الاختبارات يعيد القياس من البداية.','Sample comparison only. Changing the selection resets both readings.')}</p><Competitive t={t}/></>}

 const presetNames=opt('ملف التسجيل|مجموعة المشاهد','Recording profile|Scene collection')
 function Presets(){return <><h2>OBS Studio</h2><div className="cards duo library">{presetNames.map((s,i)=>{
  const spec=i?'Gameplay + Camera · JSON':'MKV · x264 · Simple'
  const applied=preset.includes(i)
  return <article key={i}><Cover scene={i===1}/><h3>{s}</h3>
   <bdi dir="ltr">{spec}</bdi>
   <p>{i?t('مشهد للعب وآخر للكاميرا. راجع مصدر الالتقاط بعد الاستيراد.','Gameplay and camera scenes. Check capture sources after import.'):t('تسجيل محلي باستخدام المعالج مع الحفاظ على مشاهدك.','Local CPU recording that preserves your scenes.')}</p>
   <div>{btn(t('معاينة','Preview'),()=>confirm(s,spec+'\n'+t('يتطلب OBS Studio. نحاكي حفظ نسخة قبل التطبيق.','Requires OBS Studio. Simulates a backup before applying.'),()=>setPreset(v=>v.includes(i)?v:[...v,i])),Eye,'quiet',!!job)}
   {applied&&btn(back,()=>confirm(back,s,()=>setPreset(v=>v.filter(n=>n!==i))),ArrowCounterClockwise,'quiet',!!job)}</div>
  </article>})}</div></>}
 const modes=opt('موصى به|افتراضي Windows|تعطيل التحديثات','Recommended|Windows default|Disable updates')
 const info=[t('تأجيل تحديثات الميزات والجودة واستثناء التعريفات.','Defer feature and quality updates and exclude drivers.'),t('إعادة التحكم في التحديثات إلى Windows.','Return control of updates to Windows.'),t('لن تصل تحديثات الأمان أثناء التعطيل.','Security updates will not be installed while disabled.')]
 function Updates(){return <><h2>{t('الوضع الحالي','Active profile')} · {modes[profile]}</h2><div className="cards updates">{modes.map((x,i)=>{let I=[ShieldCheck,WindowsLogo,Warning][i];return <article key={i} className={(profile===i?'current ':'')+(i===2?'risk':'')}>{profile===i&&!p.motion&&!reduce&&<BorderBeam size={138} duration={6} colorFrom="#fff6ae" colorTo="#ffc827" borderWidth={2} style={{offsetPath:'rect(0 auto auto 0 round 1.35rem)'}}/>}<I/><h3>{x}</h3><p>{info[i]}</p>{i===0&&<bdi>{t('الميزات','Features')} {adv[0]} {t('يوم','days')} · {t('الجودة','Quality')} {adv[1]} {t('أيام','days')}</bdi>}{btn(review,()=>confirm(x,info[i]+(i===0?' '+t('الميزات ','Features ')+adv[0]+t(' يوم، الجودة ',' days, quality ')+adv[1]+t(' يوم',' days'):'')+t('\nيتطلب إعادة التشغيل.','\nRestart required.'),()=>setProfile(i),i===2),Eye,'quiet')}</article>})}</div>
 <details><summary>{t('خيارات التأجيل المتقدمة','Advanced deferral options')}</summary>{opt('الميزات|الجودة','Feature|Quality').map((v,i)=><label className="row" key={v}>{v}<input type="range" max={i?30:365} value={adv[i]} onChange={e=>setAdv(adv.map((a,j)=>i===j?+e.target.value:a))}/>{adv[i]} {t('يوم','days')}</label>)}</details></>}
 function Links(){return <div className="rows links">{[[GithubLogo,'WinUtil','https://github.com/ChrisTitusTech/winutil',t('أداة Chris Titus لتخصيص Windows','Chris Titus Windows utility')],[WindowsLogo,'Massgrave','https://massgrave.dev/','Microsoft Activation Scripts']].map(([I,n,url,s])=><a className="row" key={n} target="_blank" rel="noopener noreferrer" href={url}><I weight="fill"/><div><bdi>{n}</bdi><small>{s}</small></div><span className="spacer"/><ArrowUpRight/></a>)}</div>}
 function History(){return logs.length?<div className="rows">{logs.map(({name,detail,id,failed})=><div className="row" key={id}>{failed?<Warning className="danger"/>:<CheckCircle className="ok"/>}<div><b>{name}</b><small>{detail}</small></div><span className="spacer"/><time>{new Date(id).toLocaleTimeString('en-GB')}</time></div>)}</div>:<p>{t('ما فيه عمليات في هذه الجلسة.','No operations in this session.')}</p>}
 const report=useRef(),[privateReport,hideSpecs]=state(false),[freed,recordSpace]=state(null)
 function exportReport(){
 const snapshot=report.current.cloneNode(true)
 snapshot.querySelectorAll('details').forEach(d=>d.open=true)
 const html='<!doctype html><html lang="'+t('ar','en')+'" dir="'+t('rtl','ltr')+'"><meta charset="utf-8"><title>Barq</title><style>'+document.querySelector('style').textContent+'body{overflow:auto;padding:4%;height:auto}.receipt{max-width:900px;margin:auto}</style><body class="'+(light?'light':'')+'">'+snapshot.outerHTML+'</body></html>'
 const a=document.createElement('a');a.download='Barq-Demo.html';a.href=URL.createObjectURL(new Blob([html],{type:'text/html'}));a.click();setTimeout(()=>URL.revokeObjectURL(a.href),1000)
 }
 function Report(){
 const changes=tweaks.flatMap((r,i)=>initialTweaks.includes(i)===enabled.includes(i)?[]:[t(r[2],r[3])+' · '+onOff(enabled.includes(i))])
 const appsDelta=apps.flatMap((r,i)=>[0,4].includes(i)===installed.includes(i)?[]:[r[1]+' · '+(installed.includes(i)?t('تثبيت','Installed'):t('إزالة','Removed'))])
 return <><div className="tools">{btn(t('حفظ HTML','Save HTML'),exportReport,FileArrowDown,'primary',!!job)}{btn(t('طباعة أو حفظ PDF','Print or save PDF'),()=>window.print(),Printer,'quiet',!!job)}
 <label><input type="checkbox" checked={privateReport} onChange={()=>hideSpecs(!privateReport)}/> {t('إخفاء مواصفات الجهاز','Hide device specs')}</label></div>
 <article className="receipt" ref={report}>
 <div className="visit"><h2><Mark/><span>Barq</span></h2><b>{title(9)}</b><time>{new Date().toLocaleDateString('en-GB')}</time></div>
 <p className="sample">{t('تقرير تجريبي · جميع العمليات والقراءات محاكاة','Demo report · All actions and readings are simulated')}</p>
 {!privateReport&&<Pair x="Windows 11 Pro" y="Ryzen 7 7800X3D · RTX 4070 · 32 GB"/>}
 <div className="totals">{[[title(0),appsDelta.length],[title(2),changes.length],[t('آخر تنظيف','Last cleanup'),freed??'—']].map(([label,value])=><div key={label}>{label}<strong dir="ltr">{value}</strong></div>)}</div>
 <h3>{t('ملخص الزيارة','Visit summary')}</h3>
 {[[title(0),appsDelta],[title(2),changes],[title(6),preset.map(i=>presetNames[i])],[title(7),[modes[profile]]]].map(([label,items])=>items.length?<Pair key={label} x={label} y={items.join(' • ')}/>:null)}
 {before?<table><thead><tr><th>{title(5)}</th><th>{t('قبل','Before')}</th><th>{t('بعد','After')}</th><th>{t('الفرق','Change')}</th></tr></thead>
 <tbody>{values.map(([label,a,b,u],i)=>metrics.includes(i)&&<tr key={label}><th>{label}</th><td dir="ltr">{a} {u}</td><td dir="ltr">{after?b+' '+u:'—'}</td><td dir="ltr" className={after&&a!==b?a>b?'ok':'danger':''}>{after?(b>a?'+':'')+(b-a)+' '+(u==='%'?t('نقطة','pp'):u):'—'}</td></tr>)}</tbody></table>:<p>{t('ما تم تسجيل قياسات لهذه الزيارة.','No readings recorded for this visit.')}</p>}
 {after&&metrics.includes(2)&&<p className="danger">{t('ارتفع زمن الاستجابة 3 ms. أعد القياس على نفس الشبكة قبل الحكم على النتيجة.','Latency rose by 3 ms. Repeat on the same network before drawing conclusions.')}</p>}
 {profile===2&&<p className="danger">{t('التحديثات معطّلة. أعد تفعيلها لتلقّي تحديثات الأمان.','Updates disabled. Re-enable them to receive security updates.')}</p>}
 <details open><summary>{t('سجل العمليات التجريبية','Simulated activity')}</summary>{History()}</details>
 </article></>}
 function Preferences(){return <><div className="rows">{[
 [t('اللغة','Language'),'ar',['English','العربية']],
 [t('المظهر','Appearance'),'theme',opt('داكن|فاتح|النظام','Dark|Light|System')],
 [t('الحركة','Motion'),'motion',opt('كاملة|مخففة|بدون','Full|Reduced|None')],
 [t('الزجاج','Glass'),'glass',opt('شفاف|ضبابي|معتم','Clear|Frosted|Opaque')],
 [t('القائمة الجانبية','Sidebar'),'side',opt('تلقائي|مفتوح|مطوي','Auto|Open|Folded')],
 [t('حجم الواجهة','Scale'),'scale',opt('صغير|عادي|كبير','Small|Normal|Large')],
 [t('شاشة البداية','Splash screen'),'splash',opt('عرض|تخطي','Show|Skip')]
 ].map(([x,k,choices])=><div className="row" key={k}><b>{x}</b><div className="spacer"/><Seg items={choices} value={+p[k]} set={n=>pref(k,k==='ar'?!!n:n)}/></div>)}</div><div className="tools">{btn(t('إعادة ضبط التفضيلات','Reset preferences'),()=>save(defaults),ArrowsClockwise,'quiet')}{btn(t('معاينة البداية','Replay intro'),()=>start(true),Play,'quiet')}</div></>}
 const closeLabel=t('إغلاق','Close'),history=t('سجل العمليات','Activity history')
 function Modal(){
 const a=dialog==='apps',h=dialog==='logs',e=dialog==='end'
 return <Dialog.Root open={!!dialog} onOpenChange={v=>!v&&close()}><Dialog.Portal><Dialog.Overlay className="veil"/><ReviewPanel enabled={glowEnabled}>
 <div className="flex"><Dialog.Title>{a?t('مراجعة البرامج','Review apps'):h?history:e?t('إغلاق المعاينة؟','Close preview?'):dialog?.name}</Dialog.Title><span className="spacer"/><Icon icon={X} label={closeLabel} onClick={close}/></div>
 <Dialog.Description>{sim}</Dialog.Description>
 {h?<>{job&&<Pair x={overall} y={job.n+'%'}/>}{job?.queue.length>0&&<div className="rows">{job.queue.map((i,j)=><Pair key={i} x={apps[i][1]} y={j<job.index?t('اكتمل','Done'):j===job.index?job.percent+'%':t('في الانتظار','Queued')}/>)}</div>}{History()}</>:e?btn(closeLabel,()=>{close();min(true)},X):a?<><div className="rows">{selected.map(i=><div className="row" key={i}><img width="28" src={icons[apps[i][0]]} alt=""/><bdi>{apps[i][1]}</bdi><span className="spacer"/><b className={installed.includes(i)?'danger':''}>{appAction(i)}</b><Icon icon={X} label={cancel} onClick={()=>{toggleApp(i);if(selected.length===1)close()}}/></div>)}</div><label className="fail-demo"><input type="checkbox" checked={failLast} onChange={e=>simulateFailure(e.target.checked)}/>{t('محاكاة فشل آخر برنامج','Simulate failure of the last app')}</label>
 {btn(t('بدء المحاكاة','Run simulation'),simulateApps,Play,'primary',!!job)}</>:<><div className={'summary '+(dialog?.warn?'danger':'')}>{dialog?.warn&&<Warning/>}{dialog?.detail}</div><div className="flex">{btn(apply,()=>execute(dialog.name,dialog.done,dialog.detail),Check,dialog?.warn?'warn':'primary',!!job)}{btn(cancel,close,X,'quiet')}</div></>}
 </ReviewPanel></Dialog.Portal></Dialog.Root>}
 return <MotionConfig reducedMotion={p.motion?'always':'user'}><Tooltip.Provider delayDuration={300}>
 {mini?<div className="intro">{btn(t('العودة إلى Barq','Return to Barq'),()=>min(false),Lightning)}</div>:<div inert={splash} className={'frame '+(collapsed?'fold ':'')+(wide?'wide':'')}>
 <div className="aura"/><aside ref={sidebar} className="glass"><Lens/><div className="brand"><button onClick={()=>navigate(0)} aria-label="Barq"><Mark/>{!collapsed&&<span>Barq</span>}</button>{!collapsed&&<Icon label={t('طي القائمة','Collapse sidebar')} icon={SidebarSimple} onClick={()=>pref('side',2)}/>}</div>
 {collapsed&&size>=760&&<Icon label={t('فتح القائمة','Expand sidebar')} icon={SidebarSimple} onClick={()=>pref('side',1)}/>}
 <nav>{[0,1,2,3,4,5].map(Nav)}<hr/>{[6,7,8].map(Nav)}</nav>
 <footer>{Nav(9)}{Nav(10)}</footer></aside>
 <div className="stage"><header>
 <div className="flex"><Icon label={t('English','العربية')} onClick={()=>pref('ar',!ar)} icon={Translate}/><Icon label={t('تغيير المظهر','Toggle theme')} icon={light?Moon:Sun} onClick={()=>pref('theme',light?0:1)}/></div>
 <button className={'island glass '+(job?'busy':notice)} title={history} onClick={()=>show('logs')} aria-label={history}><Lens/>{job?<CircleNotch className="spinner"/>:notice==='danger'?<Warning weight="fill"/>:notice?<CheckCircle className="success" weight="fill"/>:<span className="dot"/>}<bdi aria-live="polite">{island}</bdi>{job&&<strong dir="ltr">{job.n}%</strong>}<ClockCounterClockwise/>{job&&<progress max="100" value={job.n}/>}</button>
 <div className="window flex"><Icon label={closeLabel} icon={X} onClick={()=>show('end')}/><Icon label={t('توسيع','Maximize')} icon={Square} onClick={()=>max(!wide)}/><Icon label={t('تصغير','Minimize')} icon={Minus} onClick={()=>min(true)}/></div>
 </header><main ref={scroll}><div className="content" key={page}><div className="heading"><div><h1>{title(page)}</h1><p>{pages[page][ar?3:4]}</p></div>
 {page===0&&Search(q,query,t('ابحث عن برنامج…','Search apps…'))}{page===2&&Search(find,seek,t('ابحث في التعديلات…','Search tweaks…'))}</div>
 {[Apps,Overview,Tweaks,Config,Maintenance,Tests,Presets,Updates,Links,Report,Preferences][page]()}</div></main></div></div>}
 {Modal()}
 {splash&&<Intro skip={()=>start(false)} label={t('تخطي','Skip')}/>} 
 </Tooltip.Provider></MotionConfig>
}
createRoot(document.getElementById('root')).render(<App/>)



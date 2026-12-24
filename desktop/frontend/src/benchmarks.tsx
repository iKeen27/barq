import {useState} from 'react';
import {ArrowUpRight,ChevronDown} from 'lucide-react';
import {native} from './bridge';

const tech='tech',cb='cb',epic='epic',cs='cs';
const results=[
 {game:'Fortnite',setting:'HAGS',source:'MyPCbottleneck · Asif',url:'asif',avg:[271.8,197.3],low:[131.3,79.3],limited:true},
 {game:'CS2',setting:'HAGS',source:'9Erza · GitHub',url:cs,avg:[900.1,893.6],low:[287.8,285.3]},
 {game:'CS2',setting:'Game Mode',source:'9Erza · GitHub',url:cs,avg:[900.1,894.4],low:[287.8,284.7]}
]
const delta=([on,off]:number[])=>((off-on)*100/on).toFixed(1)+'%'

export function Benchmarks({ar}:{ar:boolean}){
 const t=(arabic:string,en:string)=>ar?arabic:en
 const [game,pick]=useState('Fortnite')
 const [failed,setFailed]=useState('')
 const games=['Fortnite','CS2','Valorant','Apex Legends','Rainbow Six Siege']
 const latency=t('من النقرة إلى الشاشة بالمللي ثانية. الأقل أفضل.','Click to display in milliseconds. Lower is better.')
 const off=t('متوقف','Off'),on=t('مفعّل','On')

 const data:[string,string,string,string[],string[][],string,string,string][]=[
  ['Fortnite','Reflex',t('حدّ المعالج','CPU limit'),['RTX 2060',off,on],
   [['≈ 400 FPS','14 ms',t('لا تحسّن','No improvement')]],
   t('إعدادات منخفضة مع مسافة رؤية Epic وDLSS Performance على i9-10900K.','Low settings with Epic view distance and DLSS Performance on an i9-10900K.')+' '+latency,tech,'TechSpot · 2020'],
  ['Fortnite','Reflex',t('تأثير حمل الرسوم','GPU workload'),['1080p',off,on],
   [['GTX 1650','73.9 ms','44.3 ms'],['RTX 3080','32.4 ms','31.9 ms']],
   t('أعلى تفاصيل بدون تتبع الأشعة. كرت GTX 1650 حدّ الأداء في هذا المشهد.','Max details without ray tracing. The GTX 1650 limited performance here.')+' '+latency,cb,'ComputerBase · 2020'],
  ['Fortnite','Performance Mode',t('نسخة قديمة','Legacy build'),['720p','Low','Performance'],
   [['i5-8265U · UHD 620','24 FPS','61 FPS'],['A10-5745M · HD 8610G','18 FPS','45 FPS']],
   t('مباراة Squads على لابتوبين برسوميات مدمجة. أرقام تقريبية من نسخة Alpha ولا تتنبأ بأداء نسخة DX12 الحالية.','Typical Squads results on two integrated GPUs in the alpha release. Do not extrapolate to the current DX12 mode.'),epic,'Epic Games · 2021'],
  ['CS2',t('خطط الطاقة','Power plans'),'7800X3D',[t('الخطة','Plan'),'Avg FPS','1% Low'],
   [['Balanced','894.8','285.1'],['High Performance','890.6','284.1'],['Ultimate Performance','892.8','281.7']],
   t('اختبار RX 9070 XT بدقة 1280×960. الفروق صغيرة ولا تثبت أفضلية خطة لكل الأجهزة. لم تُقَس الطاقة المستهلكة.','RX 9070 XT at 1280×960. Small differences on one system. Power draw was not measured.'),cs,'9Erza · GitHub'],
  ['Valorant','Reflex',t('إعدادات منخفضة','Low settings'),['RTX 2060',off,on],
   [['600–1000 FPS','≈ 13 ms','≈ 13 ms']],
   t('استخدم الباحث i9-10900K وشاشة 360 Hz.','Tested with an i9-10900K and a 360 Hz display.')+' '+latency,tech,'TechSpot · 2020'],
  ['Rainbow Six Siege','Reflex + Boost','1080p',['GPU',off,'On + Boost'],
   [['RTX 3080','14.4 ms','14.1 ms'],['GTX 1660 Super','22.0 ms','18.8 ms']],
   t('اختبار LDAT مع i9-10900K وإعدادات Ultra. جُرّب Boost مع Reflex معًا.','LDAT with an i9-10900K at Ultra. Boost was tested together with Reflex.')+' '+latency,'gamestar','GameStar · 2021'],
  ['Apex Legends','Reflex','1080p',['GPU',off,on],[['GTX 1650','36.8 ms','34.3 ms']],
   t('أعلى تفاصيل. لم يثبت أن المعالج يحدّ الأداء هنا.','Max details. No confirmed CPU limit here.')+' '+latency,cb,'ComputerBase · 2020']
 ]

 for(const r of results){
   data.push([r.game,r.setting,r.limited?t('ثقة منخفضة جدًا','Very low confidence'):t('٣ جولات لكل حالة','3 runs per state'),
    [t('المقياس','Metric'),on,off,t('الفرق','Change')],
    [r.avg,r.low].map((pair,i)=>[i?'1% Low':'Avg FPS',...pair.map(n=>n.toFixed(1)),delta(pair)]),
    r.limited?t('يقول الباحث إن المعالج كان يحدّ الأداء وإنه كرّر المسار نفسه. لم يحدّد العتاد أو وضع العرض أو عدد الجولات. لا تعتمد على حجم الفرق لاختيار الإعداد.','The author reports a CPU limit and the same route. Hardware, rendering mode and run count are missing. Do not base a decision on the size of this gap.'):t('خريطة اختبار ثابتة بدقة 1280×960 مع Ryzen 7 7800X3D وRX 9070 XT على Windows 11 إصدار 26200. قد تختلف النتائج في مباراة فعلية.','Fixed benchmark map at 1280×960 with a Ryzen 7 7800X3D and RX 9070 XT on Windows 11 build 26200. Live matches may differ.'),
    r.url,r.source])
 }
 return <section className="studies">
  <p>{t('تجارب على أجهزة أخرى، لا تدخل في تقرير العميل. النسب تقيس تغيّر FPS عند التعطيل، وزمن الاستجابة يستبعد تأخير الشبكة.','These tests used other PCs and stay out of client reports. Percentages show FPS changes when disabling a setting. Latency excludes network delay.')}</p>
  <div className="study-filter">{['',...games].map(g=><button key={g} aria-pressed={g===game} onClick={()=>pick(g)}>{g||t('الكل','All')}</button>)}</div>
  {data.filter(([name])=>!game||game===name).map(([name,setting,context,columns,rows,note,id,source])=>
   <details key={name+setting+id} className="study" data-source={id}>
    <summary><bdi>{name} · {setting}</bdi><span>{context}</span><ChevronDown size={16} aria-hidden/></summary>
    <table><thead><tr>{columns.map(col=><th key={col}><bdi>{col}</bdi></th>)}</tr></thead>
    <tbody>{rows.map(([label,...values])=><tr key={label}><th scope="row"><bdi dir="ltr">{label}</bdi></th>{values.map((v,i)=><td key={i}><bdi>{v}</bdi></td>)}</tr>)}</tbody></table>
    <p>{note}</p>
    <button dir="ltr" className="source-link" onClick={()=>{setFailed('');void native('benchmarkSource',id).catch(()=>setFailed(name+setting+id))}}>{source}<ArrowUpRight size={14}/></button>
    {failed===name+setting+id&&<p role="alert">{t('تعذر فتح المصدر.','Could not open source.')}</p>}
   </details>)}
  {(!game||game==='Fortnite'||game==='CS2')&&<p>{t('يوضح 1% Low أداء أبطأ 1% من الإطارات، ويساعدك تلاحظ الهبوط اللي يخفيه المتوسط.','1% Low summarizes the slowest 1% of frames and highlights dips that the overall average can hide.')}</p>}
 </section>
}

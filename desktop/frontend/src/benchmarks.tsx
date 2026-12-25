import {useState,type CSSProperties} from 'react';
import {ArrowUpRight,Check,ChevronDown,Equal,Gauge} from 'lucide-react';
import {native} from './bridge';

type Pair=[string,string];
type Source='tech'|'cb'|'gamestar'|'epic'|'cs'|'asif';
type Row={label:Pair|string;off:number;on:number;source:Source;note?:Pair;approx?:boolean};
type Group={title?:Pair;columns:[Pair,Pair];unit:string;lower?:boolean;rows:Row[]};
type Study={id:string;question:Pair;verdict:'on'|'same'|'depends';answer:Pair;why:Pair;groups:Group[];limits:Pair};

const sources:Record<Source,string>={tech:'TechSpot · 2020',cb:'ComputerBase · 2020',gamestar:'GameStar · 2021',epic:'Epic Games · 2021',cs:'9Erza · GitHub',asif:'MyPCbottleneck · Asif'};
const states:[Pair,Pair]=[['Off','متوقف'],['On','مفعّل']];

// One card per decision. Every measurement for a setting sits under a single answer, so two sources cannot read as two verdicts.
const studies:Study[]=[
 {id:'reflex',question:['Should I turn on NVIDIA Reflex?','أفعّل NVIDIA Reflex؟'],verdict:'on',
  answer:['Yes, always','نعم، دائمًا'],
  why:['It shortens the time between your click and the screen. The gain is large when the graphics card is struggling, and close to zero when the card is already fast. No test here got slower.',
   'يقلّل الوقت بين ضغطتك وظهورها على الشاشة. الفرق كبير إذا كرت الشاشة هو اللي تعبان، وقريب من الصفر إذا الكرت أصلًا سريع. ما فيه ولا اختبار هنا صار أبطأ.'],
  groups:[
   {title:['The graphics card is the limit: clear gain','كرت الشاشة هو الحد: فرق واضح'],columns:states,unit:'ms',lower:true,rows:[
    {label:'Fortnite · GTX 1650',off:73.9,on:44.3,source:'cb'},
    {label:'Rainbow Six · GTX 1660 Super',off:22,on:18.8,source:'gamestar',note:['Reflex + Boost','Reflex + Boost']},
    {label:'Apex Legends · GTX 1650',off:36.8,on:34.3,source:'cb'}]},
   {title:['A fast card, or the processor is the limit: about the same','الكرت سريع أو المعالج هو الحد: نفس الشي تقريبًا'],columns:states,unit:'ms',lower:true,rows:[
    {label:'Fortnite · RTX 3080',off:32.4,on:31.9,source:'cb'},
    {label:'Rainbow Six · RTX 3080',off:14.4,on:14.1,source:'gamestar',note:['Reflex + Boost','Reflex + Boost']},
    {label:'Fortnite · RTX 2060 · 400 FPS',off:14,on:14,source:'tech'},
    {label:'Valorant · RTX 2060',off:13,on:13,source:'tech',approx:true}]}],
  limits:['Click to display in milliseconds, without network delay. ComputerBase and GameStar used high details, TechSpot used low competitive settings. All use an i9-10900K class PC from 2020 and 2021.',
   'الأرقام من الضغطة للشاشة بالمللي ثانية بدون تأخير النت. ComputerBase وGameStar استخدموا تفاصيل عالية، وTechSpot إعدادات تنافسية منخفضة. الأجهزة من 2020 و2021.']},
 {id:'performance',question:['Should I use Performance Mode in Fortnite?','أستخدم Performance Mode في Fortnite؟'],verdict:'depends',
  answer:['Yes on a weak PC','نعم إذا جهازك ضعيف'],
  why:['On two laptops without a real graphics card, frames went up about two and a half times. It lowers image quality, so a strong PC may not need it.',
   'على لابتوبين بدون كرت شاشة منفصل زادت الفريمات تقريبًا مرتين ونص. يقلّل جودة الصورة، فالجهاز القوي ممكن ما يحتاجه.'],
  groups:[{columns:[['Low','Low'],['Performance','Performance']],unit:'FPS',rows:[
    {label:'i5-8265U · UHD 620',off:24,on:61,source:'epic'},{label:'A10-5745M · HD 8610G',off:18,on:45,source:'epic'}]}],
  limits:['Approximate Epic numbers from the alpha release at 720p. The current version behaves differently, so expect the direction, not the size.',
   'أرقام تقريبية من Epic لنسخة Alpha بدقة 720p. النسخة الحالية تختلف، فخذ الاتجاه مو حجم الفرق.']},
 {id:'hags',question:['Should I turn off HAGS?','أطفّي HAGS؟'],verdict:'on',
  answer:['No, leave it on','لا، خلّه مفعّل'],
  why:['HAGS lets the graphics card schedule its own work. Turning it off did not raise frames in either test.',
   'HAGS يخلي كرت الشاشة ينظّم شغله بنفسه. تعطيله ما رفع الفريمات في أي اختبار من الاثنين.'],
  groups:[{title:['Trusted: three runs on a fixed map','موثوق: 3 جولات على خريطة ثابتة'],columns:states,unit:'FPS',rows:[
    {label:'CS2 · Avg',off:893.6,on:900.1,source:'cs'},{label:'CS2 · 1% Low',off:285.3,on:287.8,source:'cs'}]},
   {title:['Weak evidence: hardware and run count not stated','دليل ضعيف: ما ذكر العتاد ولا عدد الجولات'],columns:states,unit:'FPS',rows:[
    {label:'Fortnite · Avg',off:197.3,on:271.8,source:'asif'},{label:'Fortnite · 1% Low',off:79.3,on:131.3,source:'asif'}]}],
  limits:['CS2 ran on a Ryzen 7 7800X3D and RX 9070 XT at 1280×960. Ignore the size of the Fortnite gap. Frame Generation needs HAGS on.',
   'CS2 على Ryzen 7 7800X3D وRX 9070 XT بدقة 1280×960. تجاهل حجم فرق Fortnite. وميزة Frame Generation ما تشتغل بدون HAGS.']},
 {id:'gamemode',question:['Should I turn off Game Mode?','أطفّي Game Mode؟'],verdict:'same',
  answer:['No need, it changes nothing here','ما يحتاج، ما يفرق هنا'],
  why:['The difference is under one percent, which is normal variation between runs. Leave it on.',
   'الفرق أقل من 1%، وهذا تفاوت طبيعي بين جولة وجولة. خلّه مفعّل.'],
  groups:[{columns:states,unit:'FPS',rows:[{label:'CS2 · Avg',off:894.4,on:900.1,source:'cs'},{label:'CS2 · 1% Low',off:284.7,on:287.8,source:'cs'}]}],
  limits:['One strong PC with nothing running in the background. A busy PC may behave differently.','جهاز واحد قوي بدون برامج بالخلفية. الجهاز المزحوم ممكن يختلف.']},
 {id:'power',question:['Does a stronger power plan add frames?','خطة الطاقة الأقوى تزيد الفريمات؟'],verdict:'same',
  answer:['No, Balanced is enough','لا، Balanced تكفي'],
  why:['Balanced was equal to both stronger plans on this processor. The stronger plans only keep it hotter while idle.',
   'خطة Balanced طلعت مثل الخطتين الأقوى على هذا المعالج. الأقوى بس تخلي الجهاز أحرّ وهو فاضي.'],
  groups:[{title:['High Performance','High Performance'],columns:[['Balanced','Balanced'],['High','High']],unit:'FPS',rows:[{label:'CS2 · Avg',off:894.8,on:890.6,source:'cs'},{label:'CS2 · 1% Low',off:285.1,on:284.1,source:'cs'}]},
   {title:['Ultimate Performance','Ultimate Performance'],columns:[['Balanced','Balanced'],['Ultimate','Ultimate']],unit:'FPS',rows:[{label:'CS2 · Avg',off:894.8,on:892.8,source:'cs'},{label:'CS2 · 1% Low',off:285.1,on:281.7,source:'cs'}]}],
  limits:['Ryzen 7 7800X3D only. Older Intel processors and laptops were not tested. Power draw was not measured.','Ryzen 7 7800X3D فقط. معالجات Intel القديمة واللابتوبات ما انفحصت، واستهلاك الكهرباء ما انقاس.']},
];

export function Benchmarks({ar}:{ar:boolean}){
 const pick=(pair:Pair|string)=>typeof pair==='string'?pair:pair[ar?1:0];
 const [failed,setFailed]=useState('');
 const verdictIcon={on:Check,same:Equal,depends:Gauge};
 function open(source:Source,id:string){setFailed('');void native('benchmarkSource',source).catch(()=>setFailed(id));}
 function change({off,on}:Row,lower?:boolean){
  const percent=(on-off)*100/off,small=Math.abs(percent)<4;
  return {tone:small?'same':(lower?percent<0:percent>0)?'good':'bad',text:Math.abs(percent)<.05?(ar?'بدون فرق':'no change'):`${percent>0?'+':'−'}${Math.abs(percent).toFixed(small?1:0)}%`};
 }
 return <section className="studies">
  <p>{ar?'كل بطاقة تجاوب سؤال واحد من تجارب منشورة على أجهزة ثانية. اضغط عليها لو تبي الأرقام ومصدرها.':'Each card answers one question from published tests on other PCs. Open it for the numbers and their source.'}</p>
  <div className="study-list stagger">{studies.map((study,index)=>{
   const Icon=verdictIcon[study.verdict];
   return <details key={study.id} className="study" data-study={study.id} data-verdict={study.verdict} style={{'--i':index} as CSSProperties}>
    <summary><span className="study-verdict"><Icon size={18} aria-hidden/></span>
     <div><h2>{pick(study.question)}</h2><strong>{pick(study.answer)}</strong><p>{pick(study.why)}</p></div><ChevronDown size={17} aria-hidden/></summary>
    <div className="study-body">{study.groups.map((group,i)=>{
     const top=Math.max(...group.rows.flatMap(row=>[row.off,row.on]));
     return <div className="study-group" key={i}>{group.title&&<h3>{pick(group.title)}</h3>}
      <small>{group.lower?(ar?`${group.unit} · الأقل أفضل`:`${group.unit} · lower is better`):(ar?`${group.unit} · الأعلى أفضل`:`${group.unit} · higher is better`)}</small>
      {group.rows.map(row=>{const result=change(row,group.lower);return <div className="study-row" key={pick(row.label)}>
       <div className="study-label"><bdi dir="ltr">{pick(row.label)}</bdi>{row.note&&<em>{pick(row.note)}</em>}</div>
       <div className="study-bars">{([row.off,row.on]).map((value,n)=><div key={n} data-side={n?'on':'off'}><span>{pick(group.columns[n])}</span><i><b style={{width:`${value/top*100}%`}}/></i><bdi>{row.approx?'≈ ':''}{value}</bdi></div>)}</div>
       <strong data-tone={result.tone}><bdi dir={result.text.includes('%')?'ltr':undefined}>{result.text}</bdi></strong>
       <button dir="ltr" className="source-link" onClick={()=>open(row.source,study.id)}>{sources[row.source]}<ArrowUpRight size={13}/></button>
      </div>;})}</div>;})}
     <p className="study-limits">{pick(study.limits)}</p>
     {failed===study.id&&<p role="alert">{ar?'تعذر فتح المصدر.':'Could not open source.'}</p>}
    </div>
   </details>;})}</div>
  <p>{ar?'1% Low يعني أداء أبطأ 1% من الفريمات. هو اللي يبيّن التقطيع اللي ما يظهر في المتوسط.':'1% Low is the slowest 1% of frames. It shows stutter that the average hides.'}</p>
 </section>;
}

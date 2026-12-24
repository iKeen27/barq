import {useState} from 'react'
import {Benchmarks} from './benchmarks'
const cs='https://github.com/9Erza/CS2-Optimization-Guide'
const results=[
 {game:'Fortnite',setting:'HAGS',source:'MyPCbottleneck · Asif',url:'https://mypcbottleneck.com/hardware-accelerated-gpu-scheduling/',avg:[271.8,197.3],low:[131.3,79.3],limited:true},
 {game:'CS2',setting:'HAGS',source:'9Erza · GitHub',url:cs,avg:[900.1,893.6],low:[287.8,285.3]},
 {game:'CS2',setting:'Game Mode',source:'9Erza · GitHub',url:cs,avg:[900.1,894.4],low:[287.8,284.7]}
]
const delta=([on,off])=>((off-on)*100/on).toFixed(1)+'%'
const line=pair=>pair.join(' → ')+'  ('+delta(pair)+')'

export function GameTip({index,on,t}){
 const r=results[index===8?0:2]
 return <span className="evidence" aria-live="polite">
  <strong>{on?t('تجربة منشورة عند التعطيل','Published test when disabled'):t('متوقف حاليًا · مقارنة منشورة','Already off · Published comparison')}</strong>
  <small dir="ltr">{r.game} · {r.setting} · ON → OFF</small>
  <bdi dir="ltr">FPS {line(r.avg)}</bdi>
  <bdi dir="ltr">1% Low {line(r.low)}</bdi>
  {r.limited?t('ثقة منخفضة جدًا. العتاد وعدد الجولات غير مذكورين. في CS2 انخفض المتوسط 0.7% فقط.','Very low confidence. Hardware and run count missing. CS2 averaged only 0.7% lower.'):t('ثلاث جولات لكل حالة على 7800X3D. لا تتوفر مقارنة مماثلة موثّقة لدينا لـ Fortnite.','Three runs per state on a 7800X3D. No comparable Fortnite test verified.')}
  <small>{t('المصادر والتفاصيل في الاختبارات','Sources and details in Tests')}</small>
 </span>
}

export function Competitive({t}){
 const [game,pick]=useState('Fortnite')
 const games=['Fortnite','CS2','Valorant','Apex Legends','Rainbow Six Siege']
 return <section className="competitive">
  <h2>{t('تجارب منشورة للألعاب التنافسية','Published competitive benchmarks')}</h2>
  <p>{t('نتائج أجهزة أخرى. راجع ظروف التجربة قبل المقارنة. النسب في اختبارات Windows تحسب فرق FPS عند التعطيل، وزمن الاستجابة يقيس الجهاز دون الشبكة.','External results. Check the conditions before comparing. Windows percentages show FPS changes when disabling a setting. Latency excludes network delay.')}</p>
  <div className="gameFilter">{['',...games].map(g=><button key={g} aria-pressed={g===game} onClick={()=>pick(g)}>{g||t('الكل','All')}</button>)}</div>
  <div className="rows"><Benchmarks game={game} t={t}/>
  {results.filter(r=>!game||game===r.game).map(r=><details className={r.limited?'limited':''} key={r.game+r.setting}>
   <summary><bdi dir="ltr">{r.game} · {r.setting}</bdi><span>{r.limited?t('ثقة منخفضة جدًا','Very low confidence'):t('٣ جولات لكل حالة','3 runs per state')}</span></summary>
   <table>
    <thead><tr><th>{t('المقياس','Metric')}</th><th>{t('مفعّل','On')}</th><th>{t('متوقف','Off')}</th><th>{t('الفرق','Change')}</th></tr></thead>
    <tbody>{[['Avg FPS',r.avg],['1% Low',r.low]].map(([label,pair])=><tr key={label}><th dir="ltr">{label}</th>{pair.map((v,i)=><td key={i} dir="ltr">{v.toFixed(1)}</td>)}<td dir="ltr">{delta(pair)}</td></tr>)}</tbody>
   </table>
   <p>{r.limited?t('يقول الباحث إن المعالج كان يحدّ الأداء وإنه كرّر المسار نفسه. لم يحدّد العتاد أو وضع العرض أو عدد الجولات. لا تعتمد على حجم الفرق لاختيار الإعداد.','The author reports a CPU limit and the same route. Hardware, rendering mode and run count are missing. Do not base a decision on the size of this gap.'):t('خريطة اختبار ثابتة بدقة 1280×960 مع Ryzen 7 7800X3D وRX 9070 XT على Windows 11 إصدار 26200. قد تختلف النتائج في مباراة فعلية.','Fixed benchmark map at 1280×960 with a Ryzen 7 7800X3D and RX 9070 XT on Windows 11 build 26200. Live matches may differ.')}</p>
   <a dir="ltr" href={r.url} target="_blank" rel="noopener noreferrer">{r.source} ↗</a>
  </details>)}</div>
  {(!game||game==='Fortnite'||game==='CS2')&&<p>{t('1% Low هو متوسط أداء أبطأ 1% من الإطارات. يساعدك على ملاحظة الهبوط اللي يخفيه المتوسط العام.','1% Low summarizes the slowest 1% of frames and highlights dips that the overall average can hide.')}</p>}
 </section>
}

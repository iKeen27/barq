const tech='https://www.techspot.com/article/2123-nvidia-reflex-rtx/'
const cb='https://www.computerbase.de/artikel/grafikkarten/nvidia-reflex-analyzer-test.74007/seite-2'
const epic='https://store.epicgames.com/news/fortnite-performance-mode-boosts-pc-fps?lang=bg'
const cs='https://github.com/9Erza/CS2-Optimization-Guide'

export function Benchmarks({t,game}){
 const latency=t('من النقرة إلى الشاشة بالمللي ثانية. الأقل أفضل.','Click to display in milliseconds. Lower is better.')
 const off=t('متوقف','Off'),on=t('مفعّل','On')
 const data=[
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
   t('اختبار LDAT مع i9-10900K وإعدادات Ultra. جُرّب Boost مع Reflex معًا.','LDAT with an i9-10900K at Ultra. Boost was tested together with Reflex.')+' '+latency,'https://www.gamestar.de/artikel/nvidia-reflex-test%2C3369690.html','GameStar · 2021'],
  ['Apex Legends','Reflex','1080p',['GPU',off,on],[['GTX 1650','36.8 ms','34.3 ms']],
   t('أعلى تفاصيل. لم يثبت أن المعالج يحدّ الأداء هنا.','Max details. No confirmed CPU limit here.')+' '+latency,cb,'ComputerBase · 2020']
 ]
 return <>{data.filter(([name])=>!game||game===name).map(([name,setting,context,columns,rows,note,url,source])=>
  <details className="study" key={name+setting+source}>
   <summary><bdi dir="auto">{name} · {setting}</bdi><span>{context}</span></summary>
   <table><thead><tr>{columns.map(c=><th key={c}>{c}</th>)}</tr></thead>
   <tbody>{rows.map(([label,a,b])=><tr key={label}><th dir="ltr">{label}</th><td dir="auto">{a}</td><td dir="auto">{b}</td></tr>)}</tbody></table>
   <p>{note}</p><a dir="ltr" href={url} target="_blank" rel="noopener noreferrer">{source} ↗</a>
  </details>)}</>
}

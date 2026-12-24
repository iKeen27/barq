import React,{useEffect,useState} from 'react'

export function Cover({scene}){
 const id=scene?'mix':'tape'
 return <svg className="studioArt" viewBox="0 0 560 248" aria-hidden="true">
  <defs>
   <radialGradient id={id} cx="50%" cy="65%" r="70%">
    <stop stopColor={scene?'#217f95':'#bc5912'}/><stop offset="1" stopColor={scene?'#09172b':'#20130e'}/>
   </radialGradient>
   <linearGradient id={id+'edge'} x2="0" y2="1"><stop stopColor={scene?'#a6fff9':'#fffbd5'}/><stop offset="1" stopColor={scene?'#1787bd':'#ffab14'}/></linearGradient>
   <pattern id={id+'grid'} width="22" height="22" patternUnits="userSpaceOnUse"><circle cx="1" cy="1" r=".9" fill="#fff" opacity=".22"/></pattern>
  </defs>
  <rect width="560" height="248" fill={'url(#'+id+')'}/><rect width="560" height="248" fill={'url(#'+id+'grid)'}/>
  {scene?<g strokeLinejoin="round">
    {[2,1,0].map(n=><g key={n} transform={'translate(347 '+(66+n*27)+') scale(1 .62) rotate(30) skewX(-30)'} stroke="#9cf7ff" strokeWidth="2">
     <rect x="-99" y="-10" rx="10" width="222" height="174" fill={n?'#123654':'#122442'} fillOpacity=".86"/>
     {!n&&<><rect x="-87" y="3" width="198" height="148" rx="6" fill={'url(#mixedge)'}/>
      <path d="M-87 120L-40 51L-7 96L37 33L111 134V151H-87Z" fill="#075580"/>
      <path d="M-87 143L-19 86L32 130L87 71L111 105V151H-87Z" fill="#102541"/>
      <circle cx="-55" cy="29" r="13" fill="#fff"/>
      <rect x="38" y="84" width="84" height="75" rx="8" fill="#16384a" strokeWidth="4"/>
      <circle cx="80" cy="110" r="12" fill="#9cf7ff"/><path d="M59 147Q80 107 101 147Z" fill="#9cf7ff"/></>}
    </g>)}
  </g>:<>
   {[101,86,70].map(r=><circle key={r} cx="280" cy="124" r={r} stroke="#ffd997" opacity=".3" fill="none"/>)}
   {Array.from({length:103},(_,i)=>{
    let x=i*5.5,d=Math.abs(x-280),h=3+Math.pow(Math.sin(i*.77),2)*43*Math.pow(Math.cos(i*.13),2)+10*Math.abs(Math.cos(i*.28))
    return d>76&&<path key={i} d={'M'+x+' '+(124-h)+'v'+h*2} stroke="#ffda84" strokeWidth="2.3" strokeLinecap="round" opacity={1-d/340}/>
   })}
   <circle cx="280" cy="124" r="61" fill="#2d170c" stroke="#fff2c1" strokeWidth="2"/>
   <circle cx="280" cy="124" r="43" fill="url(#tapeedge)"/>
  </>}
  <g fill="none" stroke="#fff" strokeOpacity=".64" strokeWidth="2"><path d="M19 37V19H37M523 19H541V37M19 211V229H37M523 229H541V211"/></g>
  <text x="42" y="45" direction="ltr" fill="#fff" fontFamily="Mono" fontSize="13" letterSpacing="2">{scene?'SCN / 02':'REC / 01'}</text>
 </svg>
}

import {GameTip} from './competitive'
export const initialTweaks=[0,5,8,11,12]
export function Evidence({index,on,t,start}){
 const [visible,set]=useState(false)
 useEffect(()=>{
  const timer=setTimeout(()=>set(true),Math.max(0,900-(performance.now()-start.current)))
  return ()=>clearTimeout(timer)
 },[start])
 if(!visible)return null
 if(index===5||index===8)return <GameTip index={index} on={on} t={t}/>
 const entry={


  11:['Windows 11 25H2 · WebView2 / Native','134 / 51 MB RAM','xakpc.dev · 2026'],
  12:['32 GiB RAM · 512 GiB SSD','≈ 12.8 GiB (2.5%)','Microsoft · System Power States']
 }[index]
 const message=index===12?t('مثال لملف كامل بحجمه الافتراضي. تعطيله يحرّر مساحة من القرص ويلغي الإسبات وبدء التشغيل السريع.','Example with a default full file. Frees disk space and disables hibernation and Fast Startup.'):
 index===11?t('استهلاك لوحتين مختلفتين في تجربة واحدة. لم تُقَس الذاكرة المحرّرة بعد التعطيل.','Memory used by two board versions. Savings after disabling were not measured.'):

 index===10?t('راجع حجم الرفع للأجهزة الأخرى في مراقب النشاط. إيقاف المشاركة قد يزيد التنزيل المباشر. لا توجد نسبة ثابتة لتحسّن Ping.','Check peer uploads in Activity Monitor. Direct downloads may rise. No fixed ping benefit.'):
 index===6?t('يوقف تسجيل النشاط الجديد محليًا. ما وجدنا قياسًا يعزل أثره على FPS أو المساحة.','Stops new local activity records. No isolated FPS or disk measurement found.'):
 index===7?t('قد تتأثر الخرائط والتطبيقات التي تحتاج موقعك. لا يوجد تقدير موثّق لتوفير المعالج في الألعاب.','Maps and other location features may be affected. No verified CPU savings in games.'):
 index===9?t('يرجع ترتيب اختيار بروتوكول الاتصال إلى Windows. قارن Ping لنفس الخادم إذا كان يدعم البروتوكولين. لا توجد نسبة ثابتة.','Returns protocol priority to Windows. Compare ping to the same dual-stack server. No fixed saving.'):
 index===2?t('يغيّر حركة المؤشر. قد تتجاهله الألعاب التي تقرأ حركة الماوس مباشرة. لا يوجد مكسب FPS موثّق.','Changes cursor movement. Raw-input games may ignore it. No verified FPS gain.'):
 index===3?t('يوقف استخدام مفاتيح الاختصار بالتتابع. ما وجدنا أثرًا معزولًا على الإطارات.','Disables sequential shortcut entry. No isolated frame-rate result found.'):
 t('يغيّر العرض أو طريقة التحكم. ما فيه نسبة توفير تنطبق هنا.','Changes appearance or input. A savings percentage does not apply.')
 return <span className="evidence" aria-live="polite">
  <strong>{on&&index===11?t('استهلاك أثناء التشغيل','Usage while running'):on?t('عند التعطيل','When disabled'):t('متوقف حاليًا','Already off')}</strong>
  {entry&&<><bdi dir="ltr">{entry[1]}</bdi><small dir="ltr">{entry[0]}</small></>}
  {message}{entry&&<small dir="ltr">{entry[2]}</small>}
 </span>
}

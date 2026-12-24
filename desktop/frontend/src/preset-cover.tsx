export function Cover({scene}:{scene:boolean}){
 const id=scene?'mix':'tape'
 return <svg className="preset-art" viewBox="0 0 560 248" aria-hidden="true">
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
    const x=i*5.5,d=Math.abs(x-280),h=3+Math.pow(Math.sin(i*.77),2)*43*Math.pow(Math.cos(i*.13),2)+10*Math.abs(Math.cos(i*.28))
    return d>76&&<path key={i} d={'M'+x+' '+(124-h)+'v'+h*2} stroke="#ffda84" strokeWidth="2.3" strokeLinecap="round" opacity={1-d/340}/>
   })}
   <circle cx="280" cy="124" r="61" fill="#2d170c" stroke="#fff2c1" strokeWidth="2"/>
   <circle cx="280" cy="124" r="43" fill="url(#tapeedge)"/>
  </>}
  <g fill="none" stroke="#fff" strokeOpacity=".64" strokeWidth="2"><path d="M19 37V19H37M523 19H541V37M19 211V229H37M523 229H541V211"/></g>
  <text x="42" y="45" direction="ltr" fill="#fff" fontFamily="GeistMono, monospace" fontSize="13" letterSpacing="2">{scene?'SCN / 02':'REC / 01'}</text>
 </svg>
}

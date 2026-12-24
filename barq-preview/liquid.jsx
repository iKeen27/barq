import {useId,useLayoutEffect,useRef} from 'react'

// A neutral displacement map in the middle, with curved normals along the rim.
// The map is static between resizes. Only the CSS reflection follows the pointer.
function rimMap(w,h,r) {
  const canvas = document.createElement('canvas')
  const scale = Math.min(1,900/Math.max(w,h))
  const width = canvas.width = Math.ceil(w*scale)
  const height = canvas.height = Math.ceil(h*scale)
  const ctx = canvas.getContext('2d')
  const image = ctx.createImageData(width,height)
  const data = image.data
  r = Math.min(r,w/2,h/2)
  const rim = Math.min(16,r*.83)
  for(let y=0;y<height;y++) for(let x=0;x<width;x++){
    const px=(x+.5)*w/width,py=(y+.5)*h/height
    const dx=px-Math.min(w-r,Math.max(r,px))
    const dy=py-Math.min(h-r,Math.max(r,py))
    const d=Math.hypot(dx,dy)
    const u=Math.max(0,Math.min(1,(r-d)/rim))
    const bend=d? -125*Math.pow(1-u,2)/d:0
    const i=(y*width+x)*4
    data[i]=127.5+bend*dx
    data[i+1]=127.5+bend*dy
    data[i+3]=255
  }
  ctx.putImageData(image,0,0)
  return canvas.toDataURL()
}

export function Lens(){
  const id='rim'+useId().replace(/[^a-zA-Z0-9]/g,'')
  const image=useRef(null)
  useLayoutEffect(()=>{
    const map=image.current, el=map.closest('.glass')
    const reduced=matchMedia('(prefers-reduced-motion: reduce)')
    let frame=0,lastSize=''
    const resize=new ResizeObserver(()=>{
      const w=el.offsetWidth,h=el.offsetHeight,r=parseFloat(getComputedStyle(el).borderTopLeftRadius)
      const key=[w,h,r].join('/')
      if(!w||!h||key===lastSize)return
      lastSize=key
      map.setAttribute('href',rimMap(w,h,r))
      el.style.setProperty('--lens','url(#'+id+')')
    })
    resize.observe(el)
    const leave=()=>{
      cancelAnimationFrame(frame)
      el.style.removeProperty('--sx')
      el.style.removeProperty('--sy')
    }
    const move=e=>{
      if(reduced.matches||!document.body.classList.contains('motion0')||document.body.classList.contains('solid'))return
      cancelAnimationFrame(frame)
      frame=requestAnimationFrame(()=>{
        const box=el.getBoundingClientRect()
        el.style.setProperty('--sx',(e.clientX-box.left)+'px')
        el.style.setProperty('--sy',(e.clientY-box.top)+'px')
      })
    }
    el.addEventListener('pointermove',move)
    el.addEventListener('pointerleave',leave)
    return ()=>{
      resize.disconnect()
      el.removeEventListener('pointermove',move)
      el.removeEventListener('pointerleave',leave)
      el.style.removeProperty('--lens')
      leave()
    }
  },[id])
  return <svg aria-hidden="true" className="lens-map" focusable="false">
    <defs><filter id={id} x="0%" y="0%" width="100%" height="100%" colorInterpolationFilters="sRGB">
      <feImage ref={image} x="0%" y="0%" width="100%" height="100%" preserveAspectRatio="none" result="rim"/>
      <feDisplacementMap in="SourceGraphic" in2="rim" scale="31" xChannelSelector="R" yChannelSelector="G"/>
    </filter></defs>
  </svg>
}

const {chromium}=require('playwright-core')
const {pathToFileURL}=require('url')
const fs=require('fs'), path=require('path'), assert=require('node:assert/strict')
const sizes=[16,20,24,28,30,32,36,40,44,48,60,64,72,80,96,128,256]
function pack(frames){
 const header=Buffer.alloc(6+16*frames.length)
 header.writeUInt16LE(1,2)
 header.writeUInt16LE(frames.length,4)
 let offset=header.length
 frames.forEach((png,i)=>{
  const size=sizes[i],p=6+16*i
  assert.equal(png.readUInt32BE(16),size)
  assert.equal(png.readUInt32BE(20),size)
  header[p]=header[p+1]=size%256
  header.writeUInt16LE(1,p+4)
  header.writeUInt16LE(32,p+6)
  header.writeUInt32LE(png.length,p+8)
  header.writeUInt32LE(offset,p+12)
  offset+=png.length
 })
 return Buffer.concat([header,...frames])
}
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true})
 try{
 const page=await browser.newPage({offline:true,viewport:{width:1200,height:820},reducedMotion:'reduce'})
 await page.goto(pathToFileURL(path.resolve('Barq.html')).href)
 await page.evaluate(()=>document.fonts.ready)
 const frames=await page.evaluate(async sizes=>{
  const icon=new Image()
  icon.src=document.querySelector('link[rel=icon]').href
  await icon.decode()
  return sizes.map(size=>{
   const c=document.createElement('canvas')
   c.width=c.height=size
   c.getContext('2d').drawImage(icon,0,0,size,size)
   return c.toDataURL()
  })
 },sizes)
 const bytes=pack(frames.map(x=>Buffer.from(x.split(',')[1],'base64')))
 fs.writeFileSync('Barq-preview.ico',bytes)
 const signature=sel=>page.locator(sel).evaluate(el=>[el.querySelector('path').getAttribute('d'),...['direction','fontWeight','letterSpacing','gap'].map(k=>getComputedStyle(el)[k])])
 const brand=await signature('.brand button:first-child')
 await page.locator('footer button').first().click()
 assert.deepEqual(await signature('.receipt h2'),brand)
 await page.emulateMedia({media:'print'})
 assert.equal(await page.locator('.visit .mark').evaluate(e=>getComputedStyle(e).color),'rgb(118, 80, 0)')
 assert.equal(await page.locator('.visit h2').evaluate(e=>getComputedStyle(e).color),'rgb(0, 0, 0)')
 await page.emulateMedia({media:'screen'})
 const theme=page.locator('header .icon').nth(1)
 await theme.click()
 assert.equal(await page.locator('.visit h2').evaluate(e=>getComputedStyle(e).color),'rgb(28, 28, 34)')
 await theme.click()
 const ico='data:image/x-icon;base64,'+bytes.toString('base64')
 await page.evaluate(async({frames,sizes,ico})=>{
  const image=new Image()
  image.src=ico
  await image.decode()
  if(image.naturalWidth!==256)throw Error('ICO decode')
  const logo=document.querySelector('.visit h2').outerHTML
  const board=document.createElement('div')
  board.id='board'
  board.dir='ltr'
  board.innerHTML='<style>#board{position:fixed;inset:0;z-index:9999;background:#101113;display:grid;grid-template-columns:1fr 1fr;grid-template-rows:1fr 1fr 180px;font:16px Geist,Plex}#board section{display:grid;place-items:center;position:relative}#board small{position:absolute;right:28px;top:24px;font-size:17px;color:inherit;opacity:.8}#board .receipt{display:contents}#board .visit h2{font-size:68px;margin:0}#board .light,#board .paper{--fg:currentColor}#board .light{background:#f6f6f7;color:#191a1d}#board .paper{background:white;color:#141414}#board .paper .mark{color:#765000;filter:none}#board .hero{background:radial-gradient(ellipse at 39% 58%,#362c13,transparent 59%),#101113}#board .tileIcon{background:#242529}#board .scale{grid-column:span 2;display:flex;gap:50px;justify-content:center;align-items:center}#board figure{text-align:center;margin:0}#board figcaption{font:14px Mono;color:#bbb;margin-top:8px}</style>'
  for(const [cls,title] of [['hero','داكن'],['light','فاتح'],['tileIcon','أيقونة Windows'],['paper','الطباعة']]){
   const node=document.createElement('section')
   node.className=cls
   node.innerHTML='<small dir="rtl">'+title+'</small>'+(cls==='tileIcon'?'<img width="144" src="'+ico+'">':'<div class="receipt"><div class="visit">'+logo+'</div></div>')
   board.append(node)
  }
  const scale=document.createElement('section')
  scale.className='scale'
  for(const n of [16,20,24,32,40,48,64,96]){
   scale.innerHTML+='<figure><img src="'+frames[sizes.indexOf(n)]+'"><figcaption>'+n+' px</figcaption></figure>'
  }
  board.append(scale)
  document.body.append(board)
  await Promise.all([...board.querySelectorAll('img')].map(img=>img.decode()))
 },{frames,sizes,ico})
 await page.screenshot({path:'Identity.png'})
 console.log('Verified icon sizes, Chrome ICO decode, sidebar/report typography and print color')
 }finally{await browser.close()}
})()

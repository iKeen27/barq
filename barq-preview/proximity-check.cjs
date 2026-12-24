const {chromium}=require('playwright-core')
const {pathToFileURL}=require('url')
const assert=require('node:assert/strict')
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true,args:['--disable-background-networking','--disable-features=OverlayScrollbar'],ignoreDefaultArgs:['--hide-scrollbars']})
 try{
 const page=await browser.newPage({viewport:{width:1440,height:940},offline:true,reducedMotion:'no-preference'})
 const errors=[]
 page.on('pageerror',e=>errors.push(e.message))
 page.setDefaultTimeout(5000)
 await page.goto(pathToFileURL(require('path').resolve('Barq.html')).href)
 await page.locator('.intro').waitFor({state:'detached'})
 await page.waitForTimeout(380)
 const overflow=async()=>page.locator('aside').evaluate(a=>[a.scrollWidth-a.clientWidth,a.scrollHeight-a.clientHeight,getComputedStyle(a,'::before').inset])
 console.log('Sidebar overflow in pixels (x/y), rim inset',await overflow())
 if(process.argv.includes('--diagnose')){
   await page.addStyleTag({content:'body:not(.solid) aside.glass:before{inset:0}'})
   console.log('With inner rim',await overflow());return
 }
 const card=page.locator('.appcard').nth(1)
 const point=async(x,y)=>{await page.mouse.move(x,y);await page.waitForTimeout(300)}
 const opacity=async()=>card.evaluate(el=>{
   const glow=getComputedStyle(el,'::before')
   return glow.content==='none'?0:Number(glow.opacity)
 })
 const b=await card.boundingBox()
 await point(b.x-10,b.y+b.height*.5)
 assert(await opacity()>.3)
 assert(!await card.evaluate(el=>el.matches(':hover')))
 await point(b.x+26,b.y+36)
 assert(await opacity()>.95)
 await page.screenshot({path:'Card-glow.png'})
 await point(10,12)
 assert(await opacity()<.01)
 await page.locator('header .icon').first().click()
 await page.locator('header .icon').nth(1).click()
 await page.waitForTimeout(350)
 const c=await card.boundingBox()
 await point(c.x+10,c.y+c.height/2)
 assert(await opacity()>.9)
 await page.emulateMedia({reducedMotion:'reduce'})
 await point(c.x+100,c.y+36)
 assert(await opacity()<.01)
 for(const lang of [0,1]){
 for(const [width,height] of [[1440,940],[1920,1048],[1200,820],[720,500],[390,820],[720,340]]){
   await page.setViewportSize({width,height})
   await page.waitForTimeout(300)
   const [x,y]=await overflow()
   console.log({lang,width,height,x,y})
   assert.equal(x,0)
   if(height>400) assert.equal(y,0)
   await page.locator('footer button').last().focus()
   await page.locator('footer button').last().scrollIntoViewIfNeeded()
   assert(await page.locator('footer button').last().evaluate(el=>el.getBoundingClientRect().bottom<=innerHeight))
 }
 await page.locator('header .icon').first().click()
 }
 assert.deepEqual(errors,[])
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})

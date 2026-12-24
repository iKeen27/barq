const {chromium}=require('playwright-core')
const {pathToFileURL}=require('url')
const assert=require('node:assert/strict')
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true,args:['--disable-background-networking'],ignoreDefaultArgs:['--hide-scrollbars']})
 try {
  const p=await browser.newPage({viewport:{width:1440,height:940},offline:true,reducedMotion:'no-preference'})
  const errors=[]
  p.on('pageerror',e=>errors.push(e.message))
  p.setDefaultTimeout(3500)
  await p.goto(pathToFileURL(require('path').resolve('Barq.html')).href)
  await p.locator('.intro').waitFor({state:'detached'})
  const nav=p.locator('nav button,footer button')
  async function glow(el,name){
    await el.scrollIntoViewIfNeeded()
    await el.hover(name==='page 4'?{}:{position:{x:31,y:20}})
    await p.waitForTimeout(235)
    const value=await el.evaluate(a=>[a.hasAttribute('data-glow-surface'),getComputedStyle(a,'::before').opacity,getComputedStyle(a,'::after').opacity])
    assert.deepEqual(value,[true,'1','1'],name+' '+JSON.stringify(value))
  }
  const targets=['.appcard','.cards article','button.row','.row','.orb','section','.duo article','.updates article','.links a','.receipt','.row']
  for(let i=0;i<targets.length;i++){
    const b=nav.nth(i)
    await glow(b,'navigation '+i)
    if(i===2) await p.screenshot({path:'Sidebar-glow.png'})
    await b.click()
    await p.waitForTimeout(360)
    const target=p.locator('main '+targets[i]).first()
    await glow(target,'page '+i)
    if(i===1){
      await p.screenshot({path:'Overview-glow.png'})
      await glow(p.locator('.line').first(),'diagnostics')
    }
    if(i===3) await glow(p.locator('.tile').first(),'repair')
    if(i===7) await glow(p.locator('details'),'advanced')
    console.log('Verified navigation and content',i)
  }
  await nav.first().click()
  await p.locator('.appcard').first().click()
  await p.locator('.dock .btn').click()
  await glow(p.locator('.modal .row').first(),'review')
  await p.keyboard.press('Escape')
  await p.locator('header .icon').first().click()
  await p.locator('header .icon').nth(1).click()
  await p.setViewportSize({width:720,height:500})
  await glow(nav.nth(2),'folded light sidebar')
  assert.deepEqual(await p.locator('aside').evaluate(a=>[a.scrollWidth-a.clientWidth,a.scrollHeight-a.clientHeight]),[0,0])
  assert.deepEqual(errors,[])
  console.log('Verified review and folded navigation')
 } finally {await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})


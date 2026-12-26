const assert=require('node:assert/strict')
exports.check=async(p,out)=>{
 const problems=[]
 const tabs=p.locator('.app-nav button,.report-trigger,.pref-trigger')
 const shine=e=>e.style.getPropertyValue('--shine').includes('radial-gradient')
 const card=p.locator('.program-card').first()
 const active=p.locator('.app-content[data-state=active]')
 for(const [lang,theme,scale,width,height] of [['ar','light','normal',1200,800],['en','dark','large',720,500]]){
  await p.setViewportSize({width,height})
  await p.evaluate(({lang,theme,scale})=>{
   sessionStorage.setItem('fixtureLanguage',lang)
   localStorage.setItem('barq.display.preferences',JSON.stringify({theme,scale,splash:'skip',motion:'system'}))
  },{lang,theme,scale})
  await p.reload()
  await p.locator('.readiness-pill-ok').first().waitFor()
  const images=[]
  for(let i=0;i<12;i++){
   await tabs.nth(i).click()
   await p.mouse.move(0,0)
   await p.waitForTimeout(350)
   await p.evaluate(()=>document.fonts.ready)
   const clipped=await p.evaluate(()=>[...document.querySelectorAll('.app-nav,.app-main,.app-sidebar,.app-content,.app-content>* ,button,h1,h2,.client-report,.preferences')].filter(e=>e.clientWidth&&!e.matches('.shimmer')&&(e.scrollWidth>e.clientWidth+2||e.matches('.app-nav')&&e.scrollHeight>e.clientHeight+2)).map(e=>[e.className.slice(0,32),e.scrollWidth-e.clientWidth,e.scrollHeight-e.clientHeight]))
   if(clipped.length)problems.push([lang,i,clipped])
   images.push((await p.screenshot({path:out+'DesktopReview-'+lang+i+'.png'})).toString('base64'))
   if(i===0){
    // Scrolling clears the highlight, so bring the card into view before hovering.
    await card.scrollIntoViewIfNeeded()
    await p.waitForTimeout(150)
    await card.hover()
    await p.waitForFunction(shine,await card.elementHandle())
    await tabs.nth(1).hover()
    await p.waitForFunction(shine,await tabs.nth(1).elementHandle())
    if(theme==='light'){
     await p.locator('.program-card .catalog-app').first().click()
     const sheet=p.locator('.program-sheet')
     await sheet.waitFor()
     assert.match(await sheet.evaluate(e=>getComputedStyle(e).backgroundColor),/255, 255, 255/)
     await p.keyboard.press('Escape')
     await sheet.waitFor({state:'detached'})
    }
   }
   if(i===8 && theme==='light'){
    const risk=p.locator('article[data-profile=Off]')
    assert.equal(await risk.evaluate(e=>getComputedStyle(e).backgroundColor),'rgb(255, 241, 242)')
   }
  }
  const grid=await p.context().browser().newPage({offline:true})
  await grid.setViewportSize({width:1350,height:Math.ceil(450*height/width)*4})
  await grid.setContent('<body style="margin:0;background:#888;display:grid;grid-template-columns:repeat(3,450px)">'+images.map(img=>'<img width="450" src="data:image/png;base64,'+img+'">').join(''))
  await grid.screenshot({path:out+'DesktopReview-'+lang+'.png'})
  await grid.close()
  await tabs.first().click()
  assert.equal(await active.evaluate(e=>getComputedStyle(e).animationName),'barq-in')
  await p.emulateMedia({reducedMotion:'reduce'})
  await p.waitForSelector('html[data-motion=reduced]')
  await card.hover()
  await p.waitForTimeout(100)
  assert.equal(await card.evaluate(shine),false)
  assert.equal(await active.evaluate(e=>getComputedStyle(e).animationName),'none')
  await p.emulateMedia({reducedMotion:'no-preference'})
  await p.evaluate(()=>localStorage.setItem('barq.display.preferences',JSON.stringify({motion:'none',splash:'skip'})))
  await p.reload()
  await p.waitForSelector('html[data-motion=none]')
  await card.hover()
  await p.waitForTimeout(100)
  assert.equal(await card.evaluate(shine),false)
  assert.equal(await active.evaluate(e=>getComputedStyle(e).animationName),'none')
 }
 assert.deepEqual(problems,[])
 console.log('Visual review passed for twelve pages in Arabic and English.')
}

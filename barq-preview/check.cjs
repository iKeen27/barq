const {chromium}=require('playwright-core'),url=require('url'),path=require('path'),assert=require('assert')
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true,args:['--disable-background-networking']})
 try{
 const page=await browser.newPage({viewport:{width:1440,height:940},offline:true,reducedMotion:'reduce'})
 const errors=[]
 page.on('pageerror',e=>errors.push(e.message))
 page.on('console',m=>{if(m.type()==='error')errors.push(m.text())})
 page.setDefaultTimeout(3500)
 await page.goto(url.pathToFileURL(path.resolve('Barq.html')).href)
 const click=s=>page.locator(s).first().click()
 const shot=async name=>{await page.evaluate(()=>document.fonts.ready);await page.waitForTimeout(230);await page.screenshot({path:name+'.png'})}
 const nav=async i=>page.locator('nav button,footer button').nth(i).click()
 await shot('Apps')
 await click('.appcard:nth-child(2)');await click('.appcard:nth-child(3)');await shot('Selected')
 await click('.dock .btn');await click('.modal .btn');await page.waitForTimeout(2300)
 await nav(2);await click('.row');await shot('Tweaks');await click('.dock .btn');await shot('Review');await click('.modal .btn');await page.waitForTimeout(2350)
  await nav(1);await shot('Overview')
 assert.equal(await page.locator('[data-slot=chart]').count(),4)
 await nav(4);await click('.orb');await page.waitForTimeout(2350);await click('input[type=checkbox]');await click('.dock .btn');await click('.modal .btn');await page.waitForTimeout(2350);assert((await page.locator('.orb').textContent()).includes('749'))
 await nav(5);await click('.tools .primary');await page.waitForTimeout(2300);await click('.tools .quiet');await page.waitForTimeout(2300);assert.equal(await page.locator('.bars').count(),3)
 await nav(6);await click('article .btn');await page.keyboard.press('Escape')
 await nav(7);await click('.updates .btn');await click('.modal .btn');await page.waitForTimeout(2350);await shot('Updates')
 await nav(8);assert.equal(await page.locator('a[target=_blank]').count(),2)
 await nav(9);await shot('Report');let download=page.waitForEvent('download');await click('.tools .primary');assert.equal((await download).suggestedFilename(),'Barq-Demo.html')
 await nav(10);await click('.row:nth-child(3) .seg button:nth-child(3)')
 await click('header .icon');await click('header .icon:nth-child(2)');await nav(0);await shot('English')
 for(let w of [1200,720,390]){
 await page.setViewportSize({width:w,height:w===720?500:820})
 for(let l=0;l<2;l++){
 for(let i=0;i<=10;i++){
 await nav(i);await page.waitForTimeout(60)
 const info=await page.evaluate(()=>[...document.querySelectorAll('main,aside,.appcard,.row,.content')].filter(el=>el.scrollWidth>el.clientWidth+3).map(el=>el.className+' '+el.scrollWidth+'/'+el.clientWidth))
 if(info.length)console.log(w,l,i,info.slice(0,4))
 if(w===720&&l===1&&i===0)await shot('Compact')
 }
 await click('header .icon')
 }
 }
 console.log('errors',errors);assert(!errors.length)
 }finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})


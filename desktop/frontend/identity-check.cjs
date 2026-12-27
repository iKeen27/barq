// Desktop UI fixture. Fulfill all requests locally and never attach a native bridge.
const {chromium}=require('playwright-core')
const fs=require('node:fs'), assert=require('node:assert/strict'), path=require('node:path')
const packaged=process.argv.slice(2).find(a=>!a.startsWith('--'))
const entries=[...fs.readFileSync('../../WingetCatalog.ps1','utf8').matchAll(/name='([^']+)'; id='([^']+)'; source='winget'; category='([^']+)'(?:; note='([^']+)')?/g)]
const apps=entries.map(([,name,id,category,note])=>({name,id,category,note,source:'winget',
 hasIcon:fs.existsSync(path.join(packaged||'../../ui','app-icons',id+'.png'))}))
assert(apps.length>5)
const out=process.env.BARQ_FIXTURE_OUT||'../../.verification/'
;(async()=>{
 const browser=await chromium.launch({channel:'chrome',headless:true,args:['--disable-background-networking']})
 try{
 const p=await browser.newPage({viewport:{width:1200,height:820},offline:true,deviceScaleFactor:Number(process.env.BARQ_FIXTURE_SCALE)||1})
 // Hosted runners draw without a graphics card.
 p.setDefaultTimeout(process.env.GITHUB_ACTIONS?15000:4000)
 const errors=[]
 p.on('pageerror',e=>errors.push(e.message))
 p.on('console',m=>{if(m.type()==='error') errors.push(m.text())})
 await p.route('**/*',route=>{
  const url=new URL(route.request().url())
  if(url.host!=='fixture.invalid')return route.abort()
  const f=decodeURIComponent(url.pathname.slice(1))||'index.html'
  const file=packaged?path.join(packaged,f):/^locale\/(ar|en).json$/.test(f)?'../../ui/'+path.basename(f):f.startsWith('app-icons/')?'../../ui/app-icons/'+path.basename(f):'dist/'+f
  if(packaged)assert(path.resolve(file).startsWith(path.resolve(packaged)+path.sep))
  return route.fulfill({path:file})
 })
 const visual=process.argv.includes('--visual')
 const tweaks=visual||process.argv.includes('--tweaks')?require('./tweaks-check.cjs').catalog(packaged):[]
 const reports={}
 if(visual||process.argv.includes('--report')){
   const stage=process.env.BARQ_REPORT_SAMPLES
   for(const language of ['en','ar'])for(const mode of ['Barq','Frames'])
     reports[mode+language]=fs.readFileSync(path.join(stage,mode+'-'+language+'.html'),'utf8')
 }
 await p.addInitScript(({apps,tweaks,reports})=>{
  const calls=window.calls=[]
  window.pixel='iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg=='
  let receive
  window.chrome.webview={
   addEventListener:(_,handler)=>receive=handler,
   postMessage:({id,action,value,ids})=>{
    calls.push(action)
    if(action==='readiness' && window.probeResults?.length){
      const result=window.probeResults.shift()
      queueMicrotask(()=>receive({data:{id,result}}))
      return
    }
    if(action==='reportPreview'||action==='reportSave'){
      const key=(value==='frames'?'Frames':'Barq')+document.documentElement.lang
      const result=action==='reportPreview'?{token:key,html:window.invalid?'<script></script>':reports[key],available:true}:window.saved||'Cancelled'
      if(action==='reportSave')window.sent=value
      queueMicrotask(()=>receive({data:{id,result}}))
      return
    }
    if(action==='ownerLink'){
      ;(window.linkRequests??=[]).push([value,ids??null])
      queueMicrotask(()=>receive({data:{id,error:window.failOpen?'failed':undefined}}))
      return
    }
    if(action==='systemHistory'){
      const result={restartRequired:window.unavailable?null:true,defenderDays:window.unavailable?null:window.defenderDays??0,
       historyStatus:window.unavailable?'Unavailable':'Observed',history:[
        {title:'Windows 11 · Cumulative Update',dateUtc:'2026-12-10T08:00:00Z',result:2},
        {title:'Microsoft Defender Antivirus · Security Intelligence Update',dateUtc:'2026-12-09T08:00:00Z',result:4}]}
      queueMicrotask(()=>receive({data:{id,result}}))
      return
    }
    if(action==='updateState'||action==='updateSet'){
      const s=window.updateState??=({mode:'Ask',block:null,home:false,until:null,policy:false,pinned:null,barq:null,undo:'C:/Fixture/UpdateMode.reg'})
      const row=(name,before,after)=>({path:'SOFTWARE/Fixture',name,before,after})
      if(action==='updateSet'){
        (window.updateCalls??=[]).push([value,ids])
        if(!window.updateFail){
          const to=ids[0]==='Original'?'Ask':ids[0]
          Object.assign(s,{mode:to,barq:ids[0]==='Original'?null:to,policy:to==='Off',until:to==='Off'?'2126-12-25T00:00:00Z':null})
        }
      }
      const changes={On:s.mode==='On'?[]:[row('AUOptions','DWord:2','absent')],Safe:s.mode==='Safe'?[]:[row('DeferQualityUpdates','absent','DWord:1')],
       Off:[row('NoAutoUpdate','absent','DWord:1'),row('PauseUpdatesExpiryTime','absent','String:2126-12-25T00:00:00Z')],Original:s.barq?[row('AUOptions','absent','DWord:2')]:[]}
      const result=action==='updateSet'?{status:window.updateFail??'Changed'}:JSON.parse(JSON.stringify({...s,token:'B'.repeat(64),changes}))
      setTimeout(()=>receive({data:{id,...(window.updateBroken?{error:'failed'}:{result})}}),60)
      return
    }
    if(action.startsWith('obs')){
      const scene=value==='Scenes',prepared=action==='obsPrepare'
      const token=value+(prepared?'Prepared':'Preview')
      const file=scene?'Streaming.json':'basic.ini'
      const data=scene?{status:prepared?'ObsScenePrepared':'ObsScenePreviewed',sceneCount:4,assetCount:7,requiredBytes:83211718,availableBytes:18293711100}
        :{status:prepared?'ObsPrepared':'ObsPreviewed',format:'mkv',quality:'HQ',encoder:'nvenc'}
      if(prepared)Object.assign(data,{name:'Barq '+value,path:'C:/Fixture/OBS/'+value+(scene?'/set.json':'')})
      if(window.unsupported)Object.assign(data,scene?{status:'ObsSceneBlocked',issues:[{code:'ObsSceneMissing',detail:'clip.mp4'}]}:{status:'ObsUnsupported',format:null,quality:null,encoder:null})
      ;(window.obsCalls??=[]).push([action,value,ids?.[0]])
      queueMicrotask(()=>receive({data:{id,result:window.cancelPick?null:{token,file,data}}}))
      return
    }
    if(action==='benchmarkSource'||['visitCapture','visitOpen','visitCompare'].includes(action)){
      if(action==='benchmarkSource')window.sourceId=value
      const capture=(p99Ms)=>({conditions:{scenario:'PrivateCreative',durationSeconds:30,rendering:'Performance',displayMode:'Fullscreen',fpsCap:240,width:1920,height:1080,matchedSetup:!blocked},capturedUtc:'2026-12-10T12:00:00Z',
        frames:{status:'Observed',sampleCount:8000,p50Ms:4,p95Ms:6,p99Ms,maxMs:18,spikeCount:3,spikeThresholdMs:16}})
      const before=value==='Before',blocked=window.blocked
      const data={before:capture(11),after:before?undefined:capture(9),comparison:{status:before?'BeforeOnly':blocked?'Incompatible':'ObservedDifference',
        blockers:blocked?['MatchNotConfirmed']:[],gainStatus:'NotEstablished',frameDeltas:{p99Ms:-2,p50Ms:0,p95Ms:0,maxMs:0,spikeCount:0}}}
      queueMicrotask(()=>receive({data:{id,result:{token:'fixture',data}}}))
      return
    }
    if(/^(restorePoint|systemPanel|clean|memory|driveSpace|startup|repairRun|maintRepair|systemFeatures|explorerRestart)/.test(action)){
      ;(window.careCalls??=[]).push([action,value??null,ids??null])
      const GB=2**30,row=(id,files,bytes,more)=>({id,status:'Ready',running:false,roots:['C:\\Fixture\\'+id],files,bytes,kept:0,skipped:0,largest:[{path:'C:\\Fixture\\'+id+'\\'+'a'.repeat(90)+'.bin',bytes}],...more})
      const drive=window.drive??={name:'C:\\',free:41*GB,total:476*GB,old:true}
      const cache=window.cache??=Object.fromEntries([row('Temp',1204,.9*GB,{kept:312}),row('Edge',0,0),row('Chrome',5210,1.4*GB),row('Brave',900,.6*GB,{running:true}),row('Firefox',0,0),row('Discord',700,.3*GB),
       row('Teams',0,0),row('Spotify',0,0),row('Shaders',340,7.8*GB),row('CrashDumps',4,.2*GB),row('RecycleBin',31,2.2*GB)].map(r=>[r.id,r]))
      const startup=window.startup??=[['Steam','Valve Corporation','Account',true],['OneDrive','Microsoft Corporation','Account',true],['SecurityHealth','Microsoft Corporation','Machine',true],['LogiOptions','Logitech','Machine',true],
       ['MysteryTool',null,'Account',true],['Discord','Discord Inc.','Account',false]].map(([name,publisher,scope,on],i)=>({id:String(i).repeat(24),name,title:name,publisher,scope,on,program:'C:/Fixture/'+name+'.exe',source:'UserRun',value:'absent',changed:false,missing:false,locked:false,picture:name==='Steam'?window.pixel:null}))
      const programs=window.programs??=[['Brave Browser',2.6,35,true],['Rust compiler',1.4,1,false],['OBS Studio',.4,2,true],['Windows Explorer',.13,1,false]].map(([name,gb,count,closable],i)=>({path:'C:/Fixture/'+name+'.exe',name,bytes:gb*GB,count,closable,system:i===3,picture:i?null:window.pixel}))
      const wiped=id=>{const r=cache[id]??row(id,12,.4*GB);if(window.failClean===id)return{...r,status:'Failed',bytes:0};drive.free+=r.bytes;cache[id]={...r,files:0,bytes:0};return{...r,status:'Cleaned',skipped:id==='Temp'?3:0}}
      const make={
       restorePointState:()=>window.restorePoint??={on:false,blocked:false,made:null},systemPanel:()=>null,
       restorePointRun:()=>{const answer=window.restoreAnswer??'Created';if(answer==='Created')window.restorePoint={on:true,blocked:false,made:'2026-12-26T09:00:00Z'};return answer},
       driveSpace:()=>({...drive}),cleanScan:()=>({items:Object.values(cache)}),
       cleanRun:()=>({items:ids.map(wiped)}),
       cleanRunMachine:()=>window.refuse?{status:'Cancelled'}:{status:'Cleaned',items:ids.map(wiped).map(({roots,largest,...r})=>r)},
       startupList:()=>({items:structuredClone(startup)}),
       memoryRead:()=>({total:16*GB,available:16*GB-11.5*GB-programs.reduce((sum,p)=>sum+p.bytes,0)*.6,items:structuredClone(programs)}),
       memoryClose:()=>{if(window.stayOpen)return'StillOpen';programs.splice(programs.findIndex(p=>p.path===value),1);return'Closed'},
       startupSet:()=>{if(window.refuse)return{status:'Cancelled'};const e=startup.find(x=>x.id===ids[1]);e.on=ids[2]==='On';e.changed=!e.changed;e.value=e.changed?'03'+'0'.repeat(22):'absent';return{status:'Changed'}},
       repairRun:()=>window.repairResult??'Fixed',maintRepair:()=>({status:value+'Started'}),explorerRestart:()=>null,
       systemFeatures:()=>({restart:!!window.pendingRestart,build:26200,states:{NetFx3:1,DirectPlay:2,WindowsMediaPlayer:2,'NetFx4-AdvSrvs':1,'Microsoft-Windows-Subsystem-Linux':2,VirtualMachinePlatform:2,'ServicesForNFS-ClientOnly':2,'Microsoft-Hyper-V-All':2}}),
      }
      const result=make[action]()
      setTimeout(()=>receive({data:{id,result}}),action.startsWith('clean')?window.slow??160:20)
      return
    }
    if(action.startsWith('overview')||action==='resourceSample'){
     const values={
      hardware:{model:'Barq test PC',cpu:'AMD Ryzen 7 7800X3D',memoryBytes:34359738368,memorySpeed:'6000 MHz'},
      windows:{build:'26100.1234',architecture:'AMD64',powerPlan:'381b4222-f694-41f0-9685-ff5bb260df2e'},
      registry:{gameMode:1,extensions:0},firmware:{secureBoot:true,memoryProfile:null,biosVersion:'1.2'}
     }
     const findings=Object.entries(values[value]??{}).map(([key,v])=>({id:key,status:v===null?'unavailable':'read',source:'Fixture.'+key,value:v,type:'DWord',scope:'device',unit:'',at:new Date().toISOString()}))
     const n=calls.filter(c=>c==='resourceSample').length
     const result=action==='resourceSample'?(window.failSample?null:{cpu:[22,46,34,18,32,28,44][n%7],gpu:window.noGpu?null:[14,8,26,28][n%4],ram:37,down:n%3,up:.32,free:351*2**30,capacity:1024*2**30}):
      action==='overviewRead'?{status:'complete',findings}:
      {canSave:true,at:new Date().toISOString(),comparisons:action==='overviewSave'?{}:{gameMode:{changed:true,at:new Date().toISOString(),value:0,status:'read'}}}
     queueMicrotask(()=>receive({data:{id,result}}))
     return
    }
    if(action==='tweakStates'||action==='tweakGroup'||(action==='tweakApply'||action==='tweakRestore')){
      const direct=tweaks.filter(e=>['Direct','Setting'].includes(e.Tier))
      const states=window.tweakStates??=Object.fromEntries(direct.map((e,i)=>[e.Id,{token:'A'.repeat(64),
       current:e.Engine==='Registry'?'TweakStateOff':'Value:Other',original:null,hasRecovery:false,canRestore:false,context:null,
       reason:e.Id==='Hvci'?'TweakAntiCheat':null,recovery:'C:/Fixture/'+e.Id+'.reg',
       options:e.Id==='Hvci'?[]:e.Engine==='Registry'?[{value:'On',label:'TweakStateOn'}]:e.Id==='GameMode'?[{value:'On',label:'On'}]:['Off','On','0','HighPerformance','ExplorerShow'].map(v=>({value:v,label:'Value:'+v})),
       changes:e.Engine==='Registry'?[{path:'HKLM/Fixture/'+e.Id,name:'Value'+i,before:'absent',after:'DWord:1'}]:undefined}]))
      const change=(tweak,mode)=>{const s=states[tweak];if(mode==='Apply')Object.assign(s,{hasRecovery:true,canRestore:true,options:[],original:'TweakStateOriginal',current:s.changes?'TweakStateOn':'Value:On'})
       else Object.assign(s,{hasRecovery:false,canRestore:false,original:null,current:s.changes?'TweakStateOff':'Value:Other',options:[{value:'On',label:'TweakStateOn'}]})}
      let result=ids?Object.fromEntries(ids.map(x=>[x,states[x]])):states
      ;(window.tweakCalls??=[]).push([action,value??null,ids??null])
      if(action==='tweakGroup'){
        const mode=value.split(':')[1],names=ids.map(x=>x.split(':')[0]),cancelled=window.cancelTweaks&&value.startsWith('Machine')
        if(!cancelled)names.forEach(x=>change(x,mode))
        result={results:Object.fromEntries(names.map(x=>[x,cancelled?'TweakCancelled':mode==='Apply'?'ExplorerApplied':'ExplorerRestored'])),states:Object.fromEntries(names.map(x=>[x,states[x]]))}
      }else if(action!=='tweakStates'){
        const mode=action==='tweakApply'?'Apply':'Restore',fail=window.failTweak===value
        if(!fail)change(value,mode)
        result={status:fail?'TweakExternalChange':mode==='Apply'?'ExplorerApplied':'ExplorerRestored'}
      }
      result=JSON.parse(JSON.stringify(result))
      setTimeout(()=>receive({data:{id,result}}),120)
      return
    }
    if(action==='healthRead'){
      const checks=window.healthy?[{id:'refresh',level:'ok',data:{current:240,best:240,width:1920,height:1080}}]:[
       {id:'refresh',level:'problem',data:{current:60,best:165,width:2560,height:1440}},{id:'refresh',level:'ok',data:{current:60,best:60,width:1920,height:1080}},
       {id:'displayCable',level:'problem',data:{gpu:'NVIDIA GeForce RTX 4070'}},{id:'memorySpeed',level:'problem',data:{running:4800,rated:6000}},
       {id:'memoryChannel',level:'problem',data:{modules:1}},{id:'gpuDriver',level:'warn',data:{gpu:'NVIDIA GeForce RTX 4070',months:14}},
       {id:'devices',level:'problem',data:{count:2,names:['ACPI/MBID0001','ACPI/INTC1056']}},{id:'systemDisk',level:'problem',data:{type:'HDD',health:'Healthy'}},
       {id:'diskSpace',level:'warn',data:{free:12,percent:6}},{id:'crashes',level:'warn',data:{hardware:1,power:2,display:0,disk:0}},
       {id:'power',level:'warn',data:{limit:80,saver:false}},{id:'ethernet',level:'warn',data:{mbps:100}},{id:'rebar',level:'warn',data:{size:256}},
       {id:'microcode',level:'problem',data:{revision:'0x11D'}},{id:'secureBoot',level:'warn',data:{}},{id:'tpm',level:'warn',data:{}},
       {id:'bootOptions',level:'warn',data:{names:['NUMPROC']}},{id:'antivirus',level:'warn',data:{names:['Example AV','Other AV']}},
       {id:'restart',level:'warn',data:{pending:true,days:12}},{id:'activation',level:'unknown',data:null}]
      const result={checks,facts:{board:'ASUSTeK ROG STRIX B760-F',vendor:'asus',biosVersion:'1656',biosDate:'2024-04-19',cpu:'Intel Core i7-14700K',smt:true,portable:false,virtualization:true,iommu:null,integrity:false}}
      setTimeout(()=>receive({data:{id,...(window.failHealth?{error:'failed'}:{result})}}),window.slow??(sessionStorage.getItem('slowBoot')?2500:200))
      return
    }
    if(action==='appsRemove'){
      window.removedApps=ids
      queueMicrotask(()=>receive({data:{id,result:Object.fromEntries(ids.map((x,i)=>[x,i?'failed':'removed']))}}))
      return
    }
    if(action==='tweakInspect'&&value==='AppxRemoval'){
      queueMicrotask(()=>receive({data:{id,result:{options:[],readings:[{label:'TweakPackageCount',value:'Value:3'}],packages:['Clipchamp.Clipchamp','Example.Own','Microsoft.BingNews'],removable:['Clipchamp.Clipchamp','Microsoft.BingNews']}}}))
      return
    }
    if(action==='firmwareRestart'||action==='explorerRestart'){
      queueMicrotask(()=>receive({data:{id,result:action==='firmwareRestart'?'Cancelled':null}}))
      return
    }
    if(action==='language'&&(window.persistLang||sessionStorage.getItem('fixtureLanguage')))sessionStorage.setItem('fixtureLanguage',value)
    const result={systemRecords:window.records??[],systemInspect:{token:'fixture'},tweaksCatalog:tweaks,tweakRecoverySelection:['GameMode'],tweakInspect:{token:'A'.repeat(64),current:'Value:Off',options:[{value:'On',label:'Value:On'}],hasRecovery:false,canRestore:false,recovery:null,context:null},bootstrap:{language:sessionStorage.getItem('fixtureLanguage')||'ar',catalog:{apps,tools:[{id:'PresentMon',name:'PresentMon CLI',mode:'Bundled',version:'2.3.1 x64'},{id:'Autoruns',name:'Autoruns',mode:'Local',version:'14.3 x64'},{id:'WizTree',name:'WizTree Portable',mode:'Page',guide:'x'}]}},runStatus:window.fixtureRun?structuredClone(window.fixtureRun):{status:'',run:null,retryIds:[]},readiness:{client:'WingetClientResponded',source:'WingetSourceResponded'},language:true,openList:{apps:[apps[1]]}}[action]
    queueMicrotask(()=>receive({data:{id,result}}))
   }
  }
 },{apps,tweaks,reports})
 if(process.argv.includes('--readiness')){
  await p.clock.install()
  await p.goto('https://fixture.invalid/')
  await p.locator('.readiness-pill-ok').waitFor()
  await p.locator('.barq-intro').waitFor({state:'detached'})
  await p.locator('.pick-program [role=checkbox]').first().click()
  const review=p.locator('.queue-panel .primary')
  const count=()=>p.evaluate(()=>window.calls.filter(c=>c==='readiness').length)
  const client={client:'WingetClientUnavailable',source:'WingetSourceNotChecked'}
  const source={client:'WingetClientResponded',source:'WingetSourceUnavailable'}
  async function simulate(results){
    await p.evaluate(values=>{
      window.calls.length=0
      window.probeResults=values
      window.dispatchEvent(new Event('online'))
    },results)
    await p.clock.fastForward(2100)
    await p.waitForFunction(()=>window.calls.includes('readiness'))
    await p.locator('.readiness-pill-warn').waitFor()
    assert.equal(await count(),1)
  }
  await simulate([client,source])
  assert(await review.isDisabled())
  await p.clock.fastForward(2100)
  await p.waitForFunction(()=>window.probeResults.length===0)
  await p.clock.fastForward(5100)
  await p.locator('.readiness-pill-ok').waitFor()
  assert(await review.isEnabled())
  assert.equal(await count(),3)
  await simulate([source])
  await review.click()
  await p.locator('[role="alertdialog"]').waitFor()
  await p.clock.fastForward(30000)
  assert.equal(await count(),1)
  await p.keyboard.press('Escape')
  await p.clock.fastForward(500)
  await p.locator('.readiness-pill-ok').waitFor()
  assert.equal(await count(),2)
  await simulate(Array(4).fill(client))
  for(const [index,ms] of [2000,5000,10000].entries()){
    await p.clock.fastForward(ms-500)
    assert.equal(await count(),index+1,'no early retry')
    await p.clock.fastForward(600)
    assert.equal(await count(),index+2,'retry within expected window')
  }
  await p.clock.fastForward(90000)
  assert.equal(await count(),4)
  assert(await review.isDisabled())
  await simulate([{...source,source:'WingetSourceUnexpected'}])
  await p.clock.fastForward(90000)
  assert.equal(await count(),1)
  assert(await review.isDisabled())
  assert(!(await p.evaluate(()=>window.calls.includes('package'))))
  assert.deepEqual(errors,[])
  console.log('Readiness fixture passed: recovery, confirmation pause, bounded retries, unexpected source')
  return
 }
 await p.goto('https://fixture.invalid/')
 await p.locator('.readiness-pill-ok').first().waitFor()
 await p.locator('.barq-intro').waitFor({state:'detached'})
 const el=s=>p.locator(s).first(),click=s=>el(s).click()
 async function shot(name){
  await p.evaluate(()=>document.fonts.ready)
  await p.waitForTimeout(330)
  await p.screenshot({path:out+name+'.png'})
  // README pictures: BARQ_FIXTURE_SCALE=2 also draws each compact English page at full width.
  if(process.env.BARQ_FIXTURE_SCALE&&name.endsWith('-en')){
   const size=p.viewportSize()
   await p.setViewportSize({width:1200,height:820})
   await p.waitForTimeout(500)
   await p.screenshot({path:out+name+'-wide.png'})
   await p.setViewportSize(size)
   await p.waitForTimeout(200)
  }
  // A moving highlight can stick out for a moment on a slow machine; a real overflow is still there after three seconds.
  const measure=()=>p.evaluate(()=>[...document.querySelectorAll('.app-main,.apps-workspace,.program-card,.app-sidebar,.queue-panel,.app-nav')].filter(e=>e.scrollWidth>e.clientWidth+1||e.matches('.app-nav')&&e.scrollHeight>e.clientHeight+1).map(e=>[e.className,e.scrollWidth-e.clientWidth,e.scrollHeight-e.clientHeight]))
  let overflow=await measure()
  for(let i=0;overflow.length&&i<10;i++){await p.waitForTimeout(300);overflow=await measure()}
  assert.deepEqual(overflow,[],name+' overflow')
 }
 if(visual){
  await require('./visual-check.cjs').check(p,out)
  assert.deepEqual(errors,[])
  return
 }
 if(process.argv.includes('--preferences')){
  await el('.readiness-pill-ok').waitFor()
  await require('./preferences-check.cjs').check(p,shot)
  assert.deepEqual(errors,[])
  return
 }
 if(process.argv.includes('--report')){
  await el('.readiness-pill-ok').waitFor()
  await click('.report-trigger')
  const paper=el('.visit-paper'),save=p.locator('.report-tools button').filter({hasText:'HTML'})
  await paper.waitFor()
  assert.equal(await paper.locator('section b').count(),3)
  await shot('DesktopReport')
  await save.click()
  assert.equal(await p.evaluate(()=>window.sent),'Barqar')
  await p.evaluate(()=>window.saved='VisitReceiptSaved')
  await click('.client-report input')
  await paper.getByText('-3.25').waitFor()
  await save.click()
  assert.equal(await p.evaluate(()=>window.sent),'Framesar')
  await p.emulateMedia({media:'print'})
  assert.equal(await el('.app-sidebar').isVisible(),false)
  assert.equal(await save.isVisible(),false)
  await p.pdf({path:out+'DesktopReport.pdf',preferCSSPageSize:true,displayHeaderFooter:false})
  await p.emulateMedia({media:'screen'})
  await p.setViewportSize({width:720,height:500})
  for(const lang of ['ar','en']){
    if(lang==='en')await click('.sidebar-footer .lang-toggle[lang]')
    await paper.locator('h1').filter({hasText:lang==='ar'?'نموذج':'Sample'}).waitFor()
    await shot('DesktopReport-'+lang)
    assert(await paper.evaluate(e=>e.scrollWidth<=e.clientWidth+1))
  }
  await p.evaluate(()=>window.invalid=true)
  await click('.report-tools .secondary')
  await paper.waitFor({state:'detached'})
  assert(await save.isDisabled())
  await p.evaluate(()=>window.invalid=false)
  await click('.report-tools .secondary')
  await paper.waitFor()
  await click('.app-nav button')
  assert.deepEqual(errors,[])
  console.log('Client report passed: real generated samples, private and attached, print, save tokens, invalid preview, retry, AR/EN')
  return
 }
 if(process.argv.includes('--links')){
  await el('.readiness-pill-ok').waitFor()
  const nav=p.locator('.app-nav button'), page=p.locator('.owner-links'), rows=page.locator('.owner-link')
  await nav.nth(9).click()
  await page.waitFor()
  assert.equal(await rows.count(),2)
  assert.equal(await page.locator('input,textarea,a,[contenteditable]').count(),0)
  async function aligned(){
    assert(await rows.evaluateAll(els=>els.every(e=>{
      const [title,description]=[...e.querySelectorAll('bdi')].map(x=>x.getBoundingClientRect())
      const edge=document.documentElement.lang==='ar'?'right':'left'
      return Math.abs(title[edge]-description[edge])<2
    })))
  }
  await aligned()
  await shot('DesktopLinks')
  // The owner's accounts: the page cards, the star button and the sidebar icons send known IDs.
  const cards=page.locator('.social-card')
  assert.equal(await cards.count(),3)
  await p.evaluate(()=>window.failOpen=true)
  await cards.first().click()
  await page.locator('[role=alert]').filter({hasText:'Discord'}).waitFor()
  await p.evaluate(()=>window.failOpen=false)
  await cards.nth(1).click()
  await cards.nth(2).click()
  await page.locator('.social-support button').click()
  await p.setViewportSize({width:1400,height:1000})
  for(const b of await p.locator('.sidebar-social button').all())await b.click()
  await shot('DesktopLinks-tall')
  assert.deepEqual(await p.evaluate(()=>linkRequests.splice(0).map(x=>x[0])),['keenDiscord','keenTiktok','keenX','barq','keenDiscord','keenTiktok','keenX'])
  await rows.first().focus()
  await p.keyboard.press('Enter')
  await p.keyboard.press('Tab')
  assert(await rows.last().evaluate(e=>e===document.activeElement))
  await p.evaluate(()=>window.failOpen=true)
  await p.keyboard.press('Space')
  await page.locator('[role=alert]').filter({hasText:'Massgrave'}).waitFor()
  await p.evaluate(()=>window.failOpen=false)
  await rows.last().click()
  assert.equal(await page.locator('[role=alert]').innerText(),'')
  assert.deepEqual(await p.evaluate(()=>linkRequests),[['winutil',null],['massgrave',null],['massgrave',null]])
  await nav.first().click()
  await nav.nth(9).click()
  await p.setViewportSize({width:720,height:500})
  for(const lang of ['ar','en']){
    if(lang==='en')await p.locator('.lang-toggle').last().click()
    await shot('DesktopLinks-'+lang)
    await aligned()
    assert.equal(await p.evaluate(()=>document.documentElement.lang),lang)
    assert(await rows.evaluateAll(els=>els.every(e=>e.scrollWidth<=e.clientWidth+1)))
    assert(await cards.evaluateAll(els=>els.every(e=>e.scrollWidth<=e.clientWidth+1)))
  }
  assert.deepEqual(await p.evaluate(()=>calls.filter(a=>a.startsWith('links'))),[])
  assert.deepEqual(errors,[])
  console.log('Links passed: fixed shortcuts, keyboard, failed launch, retry, AR/EN, no legacy calls')
  return
 }
 if(process.argv.includes('--updates')){
  await el('.readiness-pill-ok').waitFor()
  await require('./updates-check.cjs').check(p,shot)
  assert.deepEqual(errors,[])
  return
 }
 if(process.argv.includes('--presets')){
  await el('.readiness-pill-ok').waitFor()
  await require('./presets-check.cjs').check(p,shot)
  assert.deepEqual(errors,[])
  return
 }
 if(process.argv.includes('--tests')){
  await el('.readiness-pill-ok').waitFor()
  await require('./tests-check.cjs').check(p,shot)
  assert.deepEqual(errors,[])
  return
 }
 if(process.argv.includes('--maintenance')){
  await el('.readiness-pill-ok').waitFor()
  await require('./maintenance-check.cjs').check(p,shot)
  assert.deepEqual(errors,[])
  return
 }
 if(process.argv.includes('--config')){
  await el('.readiness-pill-ok').waitFor()
  await require('./config-check.cjs').check(p,shot)
  assert.deepEqual(errors,[])
  return
 }
 if(tweaks.length){
  await el('.readiness-pill-ok').waitFor()
  await require('./tweaks-check.cjs').check(p,shot,tweaks)
  assert.deepEqual(errors,[])
  return
 }
 if(process.argv.includes('--apps')){
  await el('.readiness-pill-ok').waitFor()
  await require('./apps-check.cjs').check(p,shot,apps)
  assert.deepEqual(errors,[])
  return
 }
 if(process.argv.includes('--health')){
  await el('.readiness-pill-ok').waitFor()
  await require('./health-check.cjs').check(p,shot)
  assert.deepEqual(errors,[])
  return
 }
 if(process.argv.includes('--overview')){
  const {check}=require('./overview-check.cjs')
  await el('.readiness-pill-ok').waitFor()
  await check(p,shot)
  assert.deepEqual(errors,[])
  return
 }
 await el('.readiness-pill-ok').waitFor()
 await shot('DesktopApps')
 const filters=p.locator('.apps-frame .catalog-panel .filter-pill:visible')
 const groups=[...new Set(apps.map(app=>app.category))]
 assert.equal(await filters.count(),groups.length+1)
 assert.equal(await p.locator('.program-card').count(),apps.length)
 async function verifyArtwork(container){
  const images=p.locator(container+' .catalog-app img')
  assert.equal(await images.count(),apps.filter(app=>app.hasIcon).length)
  const files=await images.evaluateAll(async list=>Promise.all(list.map(async img=>{
   await img.decode()
   if(img.naturalWidth!==64 || img.naturalHeight!==64) throw Error(img.src)
   return decodeURIComponent(new URL(img.src).pathname)
  })))
  assert.deepEqual(files.sort(),apps.filter(app=>app.hasIcon).map(app=>'/app-icons/'+app.id+'.png').sort())
 }
 await verifyArtwork('.program-card')
 assert.equal(await p.locator('.program-group').count(),groups.length)
 const info=JSON.parse(fs.readFileSync('src/app-info.json','utf8'))
 assert.deepEqual(Object.keys(info).sort(),apps.map(app=>app.id).sort(),'every app has a description')
 const seen=new Set()
 for(let i=1;i<=groups.length;i++){
  await filters.nth(i).click()
  const ids=await p.locator('.program-card').evaluateAll(els=>els.map(e=>e.dataset.app))
  const group=apps.find(app=>app.id===ids[0])?.category
  assert(group && !seen.has(group))
  seen.add(group)
  assert.deepEqual(ids,apps.filter(app=>app.category===group).map(app=>app.id))
  if(group==='AppHardware')await shot('DesktopHardware')
  if(group==='AppGaming')await shot('DesktopGaming')
 }
 await filters.first().click()
 await click('.program-card .catalog-app')
 await el('.app-info-what').waitFor()
 assert.equal(await p.locator('.app-info li').count(),3)
 await shot('DesktopAppSheet')
 await click('.program-sheet .program-install')
 await el('[role=alertdialog]').waitFor()
 await p.waitForFunction(()=>document.activeElement.closest('[role=alertdialog]'))
 await p.keyboard.press('Escape')
 await el('.program-sheet').waitFor()
 await p.keyboard.press('Escape')
 await el('.program-sheet').waitFor({state:'detached'})
 await p.waitForFunction(()=>document.activeElement.matches('.catalog-app'))
 await p.keyboard.press('Control+k')
 const search=el('.catalog-controls input')
 assert(await search.evaluate(e=>document.activeElement===e))
 for(const q of ['Mozilla.Firefox','VLC']){
  await search.fill(q)
  await click('.pick-program button')
 }
 await search.fill('')
 await shot('DesktopQueue')
 await p.locator('.app-nav button').nth(2).click()
 await p.locator('.app-nav button').first().click()
 assert.equal(await p.locator('.program-card[data-queued=true]').count(),2)
 await el('.readiness-pill-ok').waitFor()
 await click('.queue-panel .primary')
 assert.equal(await p.locator('.confirmation-list li').count(),2)
 await p.keyboard.press('Escape')
 await click('.collapse-menu')
 await click('.view-switch button:last-child')
 await verifyArtwork('.catalog-scroll')
 assert.equal(await p.locator('.catalog-scroll [data-queued=true]').count(),2)
 await click('.sidebar-footer .lang-toggle[lang]')
 await p.locator('html[lang=en]').waitFor()
 await p.setViewportSize({width:720,height:500})
 await shot('DesktopList')
 await click('.view-switch button')
 await shot('DesktopCompact')
 await p.locator('.pick-program button').last().focus()
 await p.keyboard.press('Shift+Tab')
 await p.keyboard.press('Tab')
 assert(await p.evaluate(()=>document.activeElement.getBoundingClientRect().bottom<=document.querySelector('.queue-panel').getBoundingClientRect().top))
 await p.evaluate(()=>document.querySelector('.apps-body').scrollTop=0)
 await click('.sidebar-footer .lang-toggle[lang]')
 await p.locator('html[lang=ar]').waitFor()
 await shot('DesktopCompactArabic')
 await click('.catalog-controls .quiet')
 await click('.queue-toggle')
 assert.equal(await p.locator('.queue-list li').count(),3)
 assert(!(await p.evaluate(()=>window.calls.includes('package'))))
 await p.reload()
 await el('.folded .program-card').waitFor()
 await p.setViewportSize({width:1200,height:820})
 await click('.collapse-menu')
 await click('.sidebar-footer .lang-toggle[lang]')
 await p.locator('html[lang=en]').waitFor()
 assert.doesNotMatch(await p.locator('.app-bundles').innerText(),/[\u0600-\u06ff]/)
 await shot('DesktopEnglish')
 await p.evaluate(()=>localStorage.setItem('barq.display.preferences',JSON.stringify({theme:'light',scale:'normal',splash:'skip',motion:'system'})))
 await p.reload()
 await el('.readiness-pill-ok').waitFor()
 await verifyArtwork('.program-card')
 await shot('DesktopAppsLight')
 await p.evaluate(()=>window.dispatchEvent(new Event('online')))
 await p.locator('.program-card').first().hover()
 await p.waitForFunction(()=>document.querySelector('.program-card').style.getPropertyValue('--shine'))
 await p.emulateMedia({reducedMotion:'reduce'})
 await p.waitForFunction(()=>!document.querySelector('.program-card').style.getPropertyValue('--shine'))
 assert(!(await p.evaluate(()=>window.calls.includes('package'))))
 assert.deepEqual(errors,[])
 console.log('Desktop fixture passed')
 }finally{await browser.close()}
})()

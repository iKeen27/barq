import assert from 'node:assert/strict';
import {execFileSync} from 'node:child_process';
import {copyFileSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync} from 'node:fs';
import {resolve} from 'node:path';

const root = resolve(import.meta.dirname, '..');
process.env.PSModulePath = resolve(process.env.SystemRoot,'System32/WindowsPowerShell/v1.0/Modules');
mkdirSync(resolve(root,'.verification'),{recursive:true});
const stage = mkdtempSync(resolve(root,'.verification/handoff-'));
for (const dir of ['lib','ui','lab','data/ShellRecovery/TaskView'])
  mkdirSync(resolve(stage,dir),{recursive:true});
for (const file of ['lib/Barq.Common.psm1','lib/Barq.Links.psm1','lib/Barq.VisitReceipt.psm1','lib/Barq.WinGetRuns.psm1',
  'lib/Barq.Tweaks.psd1','ui/en.json','ui/ar.json','WingetCatalog.ps1','desktop/DesktopTweaks.ps1','lab/full-tweak-fixtures/Verify-VisitReceipt.ps1'])
  copyFileSync(resolve(root,file),resolve(stage,file.replace(/^desktop\//,'').replace('full-tweak-fixtures/','')));
const worker = readFileSync(resolve(root,'desktop/DesktopHandoff.ps1'),'utf8');
copyFileSync(resolve(root,'desktop/frontend/src/paper.css'),resolve(stage,'paper.css'));
assert.ok(worker.includes('$root = Get-BarqDataRoot'));
writeFileSync(resolve(stage,'DesktopHandoff.ps1'),worker.replace('$root = Get-BarqDataRoot',"$root = Join-Path $PSScriptRoot 'data'"));
writeFileSync(resolve(stage,'data/ShellRecovery/TaskView/Original.bin'),'private-fixture');
const ps = (file, args=[], input='') => execFileSync('powershell.exe',['-NoProfile','-ExecutionPolicy','Bypass','-File',resolve(stage,file),...args],{input,encoding:'utf8',timeout:30000});
const run = (action,data) => JSON.parse(ps('DesktopHandoff.ps1',['-Action',action],Buffer.from(JSON.stringify(data)).toString('base64')));
writeFileSync(resolve(stage,'Sample.ps1'),[
  "$ErrorActionPreference='Stop'",
  "Import-Module (Join-Path $PSScriptRoot 'lib/Barq.WinGetRuns.psm1')",
  "$ids=@('7zip.7zip','VideoLAN.VLC','Discord.Discord')",
  "$file=New-BarqWinGetRun (Join-Path $PSScriptRoot 'data') InstallBatch $ids $null",
  "$record=Read-BarqWinGetRun $file $ids",
  "foreach ($row in $record.rows[0..1]) { $row.outcome='Verified'; $row.installed='Installed' }",
  "Save-BarqWinGetRun $file $record",
  "@{file=[IO.Path]::GetFileName($file);action='InstallBatch';targets=$ids} | ConvertTo-Json -Compress"
].join('\n'));
const sample = JSON.parse(ps('Sample.ps1'));
assert.deepEqual(run('linksLoad',{}),{items:[],revision:''});
const save = (revision,index,url) => run('linksSave',{revision,fields:[index,'عينة',url]});
for(const invalid of ['file:///c:/test','javascript:void(0)','https://user@example.invalid/'])
  assert.equal(save('','-1',invalid).status,'LinkInvalid');
const old = save('','-1','https://example.invalid/private-fixture');
assert.equal(old.items[0].name,'عينة');
assert.deepEqual(run('linksLoad',{}),{items:old.items,revision:old.revision});
assert.equal(run('linksOpen',{revision:old.revision,fields:['0']}).url,old.items[0].url);
const edit = save(old.revision,'0','https://example.invalid/edited');
assert.equal(edit.items.length,1);
for(const action of ['linksOpen','linksRemove','linksSave'])
  assert.equal(run(action,{revision:old.revision,fields:['0']}).status,'LinkConflict');
for(const language of ['en','ar']) {
  const t=JSON.parse(readFileSync(resolve(stage,'ui',language+'.json'),'utf8').replace(/^\uFEFF/,''));
  const html=run('visitReceipt',{language,selected:['GameMode'],runs:[{file:'1'.repeat(21)+'-'+'a'.repeat(32)+'.json',action:'Install',targets:['7zip.7zip']}],
    outcomes:[{id:'TaskView',status:'ExplorerApplied'},{id:'TaskView',status:'TweakCancelled'},
      {id:'AdapterDns',status:'ReceiptDnsRestored'},{id:'FortniteGraphics',status:'private-fixture'}]});
  assert.ok(html.includes(language==='ar'?'dir="rtl"':'dir="ltr"'));
  for(const key of ['ExplorerApplied','TweakShellReload','TweakCancelled','VisitReceiptSkipped','ReceiptDnsRestored','WingetOutcomeIncomplete','VisitReceiptUnverified'])
    assert.ok(html.includes(t[key]),key);
  assert.ok(html.includes('ShellRecovery\\TaskView') && html.includes('7-Zip'));
  const activity=[
    {ids:['Net35','Wsl'],status:'Restart'},
    {ids:['Defer'],status:'Verified'},
    {ids:['Default'],status:'Cancelled'},
    {ids:['Cleanup'],status:'Cleaned',sample:'private-fixture'},
    {ids:['FixPrinter'],status:'Fixed'},
    {ids:['RepairWindows'],status:'RepairWindowsStarted'},
    {ids:['Profile'],status:'ObsPrepared',path:'private-fixture'},
    {ids:['Scenes'],status:'ObsScenePrepared'}
  ];
  const preview=run('visitReceipt',{language,contact:'فني <b>0500000000</b>',activity,selected:[],runs:[sample],outcomes:[
    {id:'FortniteGraphics',status:'GraphicsApplied'}, {id:'FortniteGraphics',status:'TweakCancelled'},
    {id:'TaskView',status:'ExplorerApplied'},{id:'GameMode',status:'GameModeApplied'}]});
  assert.ok(preview.includes('&lt;b&gt;0500000000') && !preview.includes('<b>0500000000'));
  assert.ok(preview.includes(t.WingetOutcomeVerified) && preview.includes(t.WingetOutcomeIncomplete));
  const label=language==='ar'?'نموذج توضيحي ببيانات وهمية':'Sample report with simulated data';
  const measurements={before:{frames:{status:'Observed',p99Ms:13.25,spikeCount:0},private:'private-fixture'},
    after:{frames:{status:'Observed',p99Ms:10}},comparison:{status:'ObservedDifference',frameDeltas:{p99Ms:-3.25}}};
  assert.ok(preview.includes(t.SysNet35+' + '+t.SysWsl));
  for (const key of ['ReceiptRestart','SysDefer','SysDefault','ReceiptCleaned','FixPrinter','ReceiptRepairRan','RepairWindowsStarted','ObsPrepared','ObsScenePrepared','TweakCancelled'])
    assert.ok(preview.includes(t[key]),key);
  assert.ok(!preview.includes('private-fixture') && !html.includes(t.ReceiptSetup));
  const invalid=run('visitReceipt',{language,selected:[],runs:[],outcomes:[],activity:[
    {ids:['private-fixture'],status:'Verified'}, {ids:['Scenes'],status:'Verified'},
    {ids:['Profile'],status:'private-fixture'}, {ids:['Cache','Disable'],status:'Verified'},
    {ids:['Cache'],status:'CachePartial'}, {ids:['SshRestore'],status:'SshReview'},
    {ids:['Startup'],status:'private-fixture'}, {ids:['FixUnknown'],status:'Fixed'}
  ]});
  for (const key of ['SysCachePartial','SysSshReview','StartupAppsTitle','VisitReceiptUnverified'])
    assert.ok(invalid.includes(t[key]),key);
  assert.ok(!invalid.includes('private-fixture') && !invalid.includes(t.SysDisable) && !invalid.includes(t.WingetOutcomeVerified));
  const attached=run('visitReceipt',{language,activity,selected:[],runs:[sample],outcomes:[
    {id:'FortniteGraphics',status:'GraphicsApplied'}, {id:'FortniteGraphics',status:'TweakCancelled'},
    {id:'TaskView',status:'ExplorerApplied'},{id:'GameMode',status:'GameModeApplied'}],measurements});
  assert.ok(attached.includes('-3.25') && attached.includes(t.TestTimingHelp) && !attached.includes('private-fixture'));
  measurements.comparison.status='Blocked';
  const blocked=run('visitReceipt',{language,selected:[],runs:[],outcomes:[],measurements});
  assert.ok(!blocked.includes('-3.25') && blocked.includes(t.ReportNoDelta));
  assert.ok(!preview.includes(t.TestTimingHelp) && preview.includes('visit-paper'));
  writeFileSync(resolve(stage,'Frames-'+language+'.html'),attached.replace('<h1>','<h1>'+label+' · '));
  writeFileSync(resolve(stage,'Barq-'+language+'.html'),preview.replace('<h1>','<h1>'+label+' · '));
  assert.doesNotMatch(html,/example\.invalid|private-fixture|<script|[A-Z]:\\/i);
}
assert.deepEqual(run('linksRemove',{revision:edit.revision,fields:['0']}).items,[]);
assert.match(ps('lab/Verify-VisitReceipt.ps1'),/Verified/);
console.log('Isolated links and bilingual receipt fixtures passed.');
console.log(stage);

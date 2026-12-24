// Node 24. Only Catalog runs in PowerShell. All previews and writes use fake bridge replies.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { advancedReview, inspectBatch, planBatch, presets, runBatch, supportsBatch } from '../desktop/frontend/src/tweak-batch.ts';
import { referenceNames, searchTerms, matchesTweak } from '../desktop/frontend/src/tweak-search.ts';

const root = resolve(import.meta.dirname, '..');
const local = path => resolve(root, path);
mkdirSync(local('.verification'), { recursive: true });
const stage = mkdtempSync(local('.verification/batch-'));
mkdirSync(resolve(stage, 'lib'));
copyFileSync(local('lib/Barq.Tweaks.psd1'), resolve(stage, 'lib/Barq.Tweaks.psd1'));
const script = resolve(stage, 'DesktopTweaks.ps1');
copyFileSync(local('desktop/DesktopTweaks.ps1'), script);
const env = { ...process.env };
// Let Windows PowerShell resolve its own inbox modules when Node inherits PowerShell 7 paths.
delete env.PSModulePath;
const catalog = JSON.parse(execFileSync('powershell.exe', ['-NoProfile','-ExecutionPolicy','Bypass','-File', script, '-Action','Catalog'], { encoding:'utf8', env }));
const entries = catalog.filter(supportsBatch);
const find = id => catalog.find(entry => entry.Id === id);
// Keep this inventory independent of search aliases so a deleted alias fails verification.
const groups = {
  Essential: 'ActivityHistory BitLocker ConsumerFeatures DeliveryOptimization CleanupRecommendations EndTask FolderDiscovery Hibernation LocationAccess StoreSearch CompanionApps RestorePoint ServiceStartup StartLayout OptionalDiagnostics TemporaryFiles WidgetsPackage Wpbt',
  Advanced: 'AdobeHosts BackgroundApps BraveBackground HardwareUtc ReservedStorage ExplorerHome+ExplorerGallery Ipv6Components PreferIpv4 LogitechAssistant EdgeFeed RemoveEdge RemoveOneDrive RazerInstaller RdpWarnings ClassicContextMenu StorageSense ServiceHostSplit NotificationCenter Teredo PerformanceEffects RemoveCopilot+RemoveRecall SearchIndexing',
  Preferences: 'BsodVerbose WindowsColors LongPaths ExplorerExtensions ExplorerHiddenItems GameMode LockScreen LogonBlur LogonVerbose NewOutlook PointerPrecision StartupNumLock S0Network S3Sleep AlwaysShowScrollbars SettingsHome StartBing StartRecommendations StickyKeys BatteryPercentage TaskbarAlignment TaskbarSearch TaskView WindowSnapping',
  Tools: 'Mpo PowerPlans ShutUp10 AdapterDns AppxRemoval',
};
assert.deepEqual(Object.values(groups).join(' ').split(/[ +]/).sort(),Object.keys(referenceNames).sort());
assert.equal(new Set(catalog.map(row => row.Id)).size,catalog.length);
const locales = ['ar','en'].map(language => JSON.parse(readFileSync(local('ui/' + language + '.json'),'utf8').replace(/^\uFEFF/,'')));
for (const locale of locales) {
  for (const row of catalog) {
    for (const key of [row.Label,'TweakHover' + row.Id]) assert.ok(locale[key]?.trim(),key);
  }
}
function route(row) {
  if (row.Tier === 'Dns') return 'Per-adapter DNS';
  if (['Direct','Setting'].includes(row.Tier)) return 'Direct';
  if (row.Page === 'AppReview' && row.Category === 'Removal') return 'Conditional removal';
  if (row.Page === 'ShutUpPublisher') return 'Publisher website';
  if (row.Page === 'TempPreview') return 'Cleanup preview';
  if (row.Page === 'AppReview') return 'Browser settings';
  if (row.Page === 'PackageReview') return 'Package review and Windows settings';
  if (row.Page === 'CleanupRecommendations') return 'Windows settings';
  assert.ok(row.Page?.endsWith('Review'),row.Id);
  return row.Destination ? 'Review and shortcut' : 'Read only';
}
const report = ['# Tweaks screenshot coverage', '',
  'Source audit only. Reference names describe the screenshots. The Barq column shows the actual scope. Direct entries still require a supported device and a valid preview. Removal depends on Windows support and separate confirmation.',
  '', 'Minimal and Standard propose values. Advanced queues reviews. Clear resets selection. Select backed-up tweaks finds Barq recovery files only. Group Apply and Restore cover ' + entries.length + ' eligible settings. DNS and removal remain separate.',
  '', 'Power plans are limited to available plans. The AI entry covers Copilot and Recall only. AppX and Widgets use Windows for removal. O&O opens the publisher site.'];
const totals = {};
for (const [group, ids] of Object.entries(groups)) {
  report.push('', '## ' + group, '', '| Reference | Barq | Route | Group |', '| --- | --- | --- | --- |');
  for (const item of ids.split(' ')) {
    const rows = item.split('+').map(find);
    const first = rows[0];
    const kind = route(first);
    totals[kind]=(totals[kind] ?? 0)+1;
    assert.ok(rows.every(row => referenceNames[row.Id] === referenceNames[first.Id] && route(row) === kind));
    report.push('| ' + [referenceNames[first.Id],rows.map(row=>locales[1][row.Label]).join(' / '),kind,rows.every(supportsBatch)?'Yes':'No'].join(' | ') + ' |');
  }
}
assert.equal(Object.values(totals).reduce((a,b)=>a+b,0),69);
console.log('Screenshot items by route',totals);
for (const [id, term] of Object.entries(referenceNames)) {
  assert.ok(find(id), id);
  assert.ok(matchesTweak(searchTerms(term), id, [find(id).Aliases]), term);
}
assert.ok(matchesTweak(searchTerms('Right Click Menu Previous Layout'), 'ClassicContextMenu', []));
assert.ok(matchesTweak(searchTerms('تسارع الماوس'), 'PointerPrecision', [find('PointerPrecision').Aliases]));
assert.ok(matchesTweak(searchTerms('الصفحة الرئيسية'), 'ExplorerHome', ['الصّفحة الرئيسية']));
assert.ok(!matchesTweak(searchTerms('BitLocker'), 'RemoveEdge', []));
assert.equal(entries.length, 17);
for (const id of advancedReview) assert.equal(find(id).Category, 'Advanced');
for (const name of ['Minimal','Standard','Competitive']) {
  for (const id of Object.keys(presets[name])) assert.ok(supportsBatch(find(id)));
}
const source = ['tweak-batch.ts','tweak-batch-sheet.tsx','tweaks.tsx'].map(file =>
  readFileSync(local('desktop/frontend/src/' + file), 'utf8')).join('\n');
for (const language of ['ar', 'en']) {
  const locale = JSON.parse(readFileSync(local('ui/' + language + '.json'), 'utf8').replace(/^\uFEFF/, ''));
  const keys = [...source.matchAll(/['"](TweakBatch[A-Za-z]+)['"]/g)].map(match => match[1]);
  for (const name of Object.keys(presets)) keys.push('TweakBatch' + name);
  for (const row of entries) keys.push(row.Label, row.Restart, row.Warning, 'TweakHover' + row.Id);
  for (const key of keys) assert.ok(locale[key], language + ' ' + key);
}
const token = 'A'.repeat(64);
const preview = { token, current:'On', options:[{value:'Off', label:'Off'}], hasRecovery:false, canRestore:false };
const saved = { ...preview, hasRecovery:true, canRestore:true, options:[] };
const personal = {
  WindowsColors: ['ColorsLight','TweakDarkWindows'],
  ExplorerExtensions: ['ExplorerHide','ExplorerShow'],
  ExplorerHiddenItems: ['ExplorerShow','ExplorerHide'],
  TaskbarAlignment: ['ExplorerLeft','ExplorerCenter'],
  TaskView: ['ExplorerShow','ExplorerHide'],
};
const selected = [], backups = [];
for (const [id, [current, value]] of Object.entries(personal)) {
  const entry = find(id);
  assert.ok(supportsBatch(entry));
  assert.ok(Object.values(presets).every(preset => !(id in preset)));
  const row = await inspectBatch(entry,'apply',undefined,async () =>
    ({ ...preview, current, options:[{value,label:value}] }));
  assert.deepEqual(planBatch([row],'apply'),[]);
  selected.push({...row, choice:value});
  const backup = await inspectBatch(entry,'restore',undefined,async () =>
    ({ ...saved,current:value,original:current }));
  backups.push(backup);
  const conflict = await inspectBatch(entry,'restore',undefined,async () =>
    ({ ...saved,canRestore:false,reason:'TweakExternalChange' }));
  assert.equal(conflict.skip,'TweakExternalChange');
  assert.deepEqual(planBatch([conflict],'restore'),[]);
}
for (const [mode, group] of [['apply',selected],['restore',backups]]) {
  const operations = planBatch(group,mode);
  assert.deepEqual(operations.map(op => op.id), Object.keys(personal));
  assert.ok(await runBatch(mode,operations,async (action,id,args) => {
    assert.equal(action,mode === 'apply' ? 'tweakApply' : 'tweakRestore');
    assert.deepEqual(args,mode === 'apply' ? [token,personal[id][1]] : [token]);
    return {status:mode === 'apply' ? 'ExplorerApplied' : 'ExplorerRestored'};
  }, () => {}));
}
const rows = [];
for (const entry of catalog.filter(row => !supportsBatch(row))) {
  let inspected = false;
  const row = await inspectBatch(entry,'apply','Off',async () => { inspected = true; return preview; });
  assert.equal(inspected, false);
  assert.deepEqual(planBatch([{...row, skip:undefined, preview, choice:'Off'}], 'apply'), []);
}
for (const [id, target] of Object.entries(presets.Standard)) {
  rows.push(await inspectBatch(find(id), 'apply', target, async () => preview));
}
const entry = rows[0].entry;
const manual = await inspectBatch(entry, 'apply', undefined, async () => preview);
const same = await inspectBatch(entry, 'apply', 'Off', async () => ({...preview, current:'Off'}));
const unreadable = await inspectBatch(entry, 'apply', 'Off', async () => { throw Error(); });
const blocked = await inspectBatch(entry,'restore',undefined,async () => ({ ...saved,canRestore:false }));
assert.equal(same.skip,'TweakBatchSame');
assert.equal(unreadable.skip,'TweakError');
assert.deepEqual(planBatch([manual, same, unreadable, {...manual,choice:'invalid'}],'apply'),[]);
assert.deepEqual(planBatch([blocked, manual],'restore'),[]);
const jobs = planBatch([...rows, rows[0]],'apply');
assert.equal(jobs.length,4);
const calls = [];
const statuses = {};
assert.equal(await runBatch('apply',jobs, async (action,id,args) => {
  assert.equal(action,'tweakApply');
  assert.deepEqual(args,[token,'Off']);
  calls.push(id);
  return { status:calls.length === 1 ? 'ExplorerApplied' : 'TweakExternalChange' };
}, (id,status) => { statuses[id]=status; }), false);
assert.equal(calls.length,2);
assert.deepEqual(Object.values(statuses),['ExplorerApplied','TweakExternalChange','TweakBatchNotRun','TweakBatchNotRun']);
const restore = await inspectBatch(entry,'restore',undefined,async () => saved);
assert.equal(await runBatch('restore',planBatch([restore],'restore'),async (action,id,args) => {
  assert.equal(action,'tweakRestore');
  assert.equal(id,entry.Id);
  assert.deepEqual(args,[token]);
  return {status:'ExplorerRestored'};
}, () => {}),true);
const games = [];
for (const [id, target] of Object.entries(presets.Competitive)) {
  games.push(await inspectBatch(find(id),'apply',target,async () =>
    ({ ...preview, current:'Unknown', options:[{value:target,label:target}] })));
}
const gameJobs = planBatch(games,'apply');
assert.equal(gameJobs.length,3);
const gameResults = {GameMode:'GameModeApplied',BackgroundRecording:'RecordingDisabled',FortniteGraphics:'GraphicsApplied'};
assert.equal(await runBatch('apply', gameJobs, async (_,id) => ({status:gameResults[id]}), () => {}), true);
assert.equal(await runBatch('apply', gameJobs, async () => ({status:'ExplorerApplied'}), () => {}), false);
let attempts = 0;
assert.equal(await runBatch('apply', jobs, async () => { attempts++; throw Error(); }, () => {}),false);
assert.equal(attempts,1);
if (process.argv.includes('--report')) writeFileSync(local('lab/TWEAK-COVERAGE.md'),report.join('\n')+'\n');
console.log('PASS: catalog, 17 eligible settings, presets, EN/AR, exclusions, manual choices, partial stop and restore with simulated bridge.');

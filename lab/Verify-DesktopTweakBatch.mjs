// Node 24. Only Catalog runs in PowerShell. All previews and writes use fake bridge replies.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { goals, goalProgress, matches, oneClick, plan, planned, run, standing } from '../desktop/frontend/src/tweak-plan.ts';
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
const entries = catalog.filter(oneClick);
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
  '', 'Goals propose a starting list that the user can edit. One review applies any mix of the ' + entries.length + ' eligible settings. DNS and removal remain separate.',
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
    report.push('| ' + [referenceNames[first.Id],rows.map(row=>locales[1][row.Label]).join(' / '),kind,rows.every(oneClick)?'Yes':'No'].join(' | ') + ' |');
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
assert.equal(entries.length, 113);

const T = 'A'.repeat(64);
const off = value => ({ token: T, current: 'Before', options: [{ value, label: value }], hasRecovery: false, canRestore: false });
const applied = { token: T, current: 'TweakStateOn', options: [], hasRecovery: true, canRestore: true };
for (const [name, goal] of Object.entries(goals)) {
  for (const [id, target] of Object.entries(goal)) {
    const entry = find(id);
    assert.ok(entry && oneClick(entry), `${name} ${id}`);
    if (entry.Engine === 'Registry') assert.equal(target, 'On', id);
    assert.notEqual(entry.Category, 'Experimental', `${id} must stay a separate choice`);
  }
  const states = Object.fromEntries(Object.entries(goal).map(([id, target]) => [id, off(target)]));
  assert.deepEqual(goalProgress(goal, catalog, states), { done: 0, missing: Object.keys(goal), total: Object.keys(goal).length });
  const work = plan('Apply', Object.keys(goal), catalog, states, goal);
  assert.deepEqual(work.skipped, {});
  assert.deepEqual(planned(work).sort(), Object.keys(goal).sort());
  for (const item of work.machine) assert.equal(find(item.split(':')[0]).Admin, true);
  for (const item of work.account) assert.equal(find(item.split(':')[0]).Admin, false);
}

// Every reason to leave an item alone is reported, and nothing unsafe reaches the bridge.
const skip = (mode, id, state, choices = {}) => {
  const work = plan(mode, [id], catalog, { [id]: state }, choices);
  assert.deepEqual(planned(work), [], id);
  return work.skipped[id];
};
for (const entry of catalog.filter(row => !oneClick(row))) assert.equal(skip('Apply', entry.Id, off('On')), 'TweakBatchIndividual');
assert.equal(skip('Apply', 'Unknown', off('On')), 'TweakBatchIndividual');
assert.equal(skip('Apply', 'LongPaths', null), 'TweakError');
assert.equal(skip('Apply', 'LongPaths', { ...off('On'), token: 'short' }), 'TweakError');
assert.equal(skip('Apply', 'LongPaths', applied), 'TweakRestoreBefore');
assert.equal(skip('Apply', 'LongPaths', { ...off('On'), current: 'TweakStateOn' }), 'TweakBatchSame');
assert.equal(skip('Apply', 'Hvci', { ...off('On'), options: [], reason: 'TweakAntiCheat' }), 'TweakAntiCheat');
assert.equal(skip('Apply', 'TaskbarSearch', { ...off('A'), options: [{ value: 'A' }, { value: 'B' }] }), 'TweakBatchPick');
assert.equal(skip('Apply', 'LongPaths', off('On'), { LongPaths: 'Invalid' }), 'TweakBatchPick');
assert.equal(skip('Restore', 'LongPaths', off('On')), 'TweakBatchNoBackup');
assert.equal(skip('Restore', 'LongPaths', { ...applied, canRestore: false, reason: 'TweakExternalChange' }), 'TweakExternalChange');
assert.deepEqual([undefined, null, applied, { ...off('On'), options: [], reason: 'TweakAlreadyApplied' }, off('On'), { ...off('On'), options: [] }].map(state => standing(find('LongPaths'), state)),
  ['reading', 'blocked', 'applied', 'already', 'ready', 'blocked']);
// Mouse acceleration that is already off counts as done, so Barq never offers to turn it on.
assert.equal(standing(find('PointerPrecision'), { ...off('1'), current: 'Off' }), 'already');
assert.ok(matches(find('PointerPrecision'), { ...off('0'), current: 'Off' }, '0'));

// Machine work asks first. One failure is reported on its own and the rest continues.
const ids = ['TelemetryService', 'LongPaths', 'MenuDelay', 'TaskView', 'EndTask'];
const states = Object.fromEntries(ids.map(id => [id, off(id === 'TaskView' ? 'ExplorerHide' : 'On')]));
for (const mode of ['Apply', 'Restore']) {
  const seen = [], reports = {};
  const work = plan(mode, [...ids, 'LongPaths'], catalog, mode === 'Apply' ? states : Object.fromEntries(ids.map(id => [id, applied])), {});
  await run(mode, work, async (action, value, items) => {
    seen.push([action, value, items]);
    if (action === 'tweakGroup' && value.startsWith('Machine')) return { results: { TelemetryService: mode === 'Apply' ? 'ExplorerApplied' : 'ExplorerRestored', LongPaths: 'TweakCancelled' }, states: {} };
    if (action === 'tweakGroup') throw Error();
    if (action === 'tweakStates') return { [items[0]]: applied };
    return { status: value === 'TaskView' ? 'TweakExternalChange' : mode === 'Apply' ? 'ExplorerApplied' : 'ExplorerRestored' };
  }, (id, status, done) => { reports[id] = [status, done]; });
  const good = mode === 'Apply' ? 'ExplorerApplied' : 'ExplorerRestored';
  assert.deepEqual(reports, { TelemetryService: [good, true], LongPaths: ['TweakCancelled', false], MenuDelay: ['TweakError', false],
    TaskView: ['TweakExternalChange', false], EndTask: [good, true] });
  assert.deepEqual(seen.map(call => call[1]), [`Machine:${mode}`, `Account:${mode}`, 'TaskView', undefined, 'EndTask', undefined]);
  assert.deepEqual(seen[0][2], ['TelemetryService:' + T, 'LongPaths:' + T]);
  assert.deepEqual(seen[2][2], mode === 'Apply' ? [T, 'ExplorerHide'] : [T]);
}
if (process.argv.includes('--report')) writeFileSync(local('lab/TWEAK-COVERAGE.md'),report.join('\n')+'\n');
console.log(`PASS: catalog, ${entries.length} eligible settings, goals, EN/AR, exclusions, skip reasons, independent failures and restore with simulated bridge.`);

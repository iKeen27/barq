// Server-render the actual React views without loading a WebView or a native bridge.
import {createRequire} from 'node:module';
import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import assert from 'node:assert/strict';
const root=resolve(import.meta.dirname,'..');
const frontend=resolve(root,'desktop/frontend');
const load=createRequire(resolve(frontend,'package.json'));
const ts=load('typescript');
const {createElement:h}=load('react');
const {renderToStaticMarkup:render}=load('react-dom/server');
function component(id) {
  const file=resolve(frontend,'src',id);
  const code=ts.transpileModule(readFileSync(file,'utf8'),{compilerOptions:{module:ts.ModuleKind.CommonJS,jsx:ts.JsxEmit.ReactJSX,target:ts.ScriptTarget.ES2022}}).outputText;
  const exports={};
  const require=key=>key==='./bridge'?{native(){throw Error('No bridge calls allowed')}}:
    key==='./test-model'?component('test-model.ts'):key==='./components/checkbox'?component('components/checkbox.tsx'):
    key==='./components/alert-dialog'?component('components/alert-dialog.tsx'):
    key==='./button'?component('components/button.tsx'):key==='../cn'?component('cn.ts'):
    key.endsWith('.css')?{}:/^\.\/(benchmarks|preset-cover|social)$/.test(key)?component(key.slice(2)+'.tsx'):load(key);
  Function('exports','require',code)(exports,require);
  return exports;
}
const {default:Tests,VisitReport}=component('tests.tsx');
const Obs=component('obs-tools.tsx').default;
const {Links}=component('handoff.tsx');
const {conditions,choices,ranges}=component('test-model.ts');
const form=conditions({scenario:'PrivateCreative',matchedSetup:true,warmedUp:true,fpsCap:0});
assert.equal(form.fpsCap,0);
assert.equal(form.matchedSetup,false);
assert.equal(form.warmedUp,false);
assert.equal(conditions({fpsCap:-1}).fpsCap,'');
const capture={conditions:form,frames:{status:'Observed',p99Ms:12,spikeCount:0,sampleCount:60,spikeThresholdMs:22},processes:[],summary:{causeStatus:'CauseUnconfirmed',priority:'FrameSpikes',nextTest:'RepeatCreativeRoute'}};
const visit={before:capture,after:{...capture,frames:{...capture.frames,p99Ms:10}},comparison:{status:'ObservedDifference',gainStatus:'NotEstablished',frameDeltas:{p99Ms:-2},blockers:[]}};
for(const lang of ['en','ar']){
  const locale=JSON.parse(readFileSync(resolve(root,'ui',lang+'.json'),'utf8').replace(/^\uFEFF/,''));
  const t=key=>{assert.ok(locale[key],lang+' missing '+key);return locale[key];};
  for(const key of [...Object.keys(choices),...Object.values(choices).flat(),...Object.keys(ranges)])t(key);
  const tests=render(h(Tests,{t}));
  const obs=render(h(Obs,{t}));
  const links=render(h(Links,{t,rtl:lang==='ar'}));
  assert.ok(links.includes('github.com/ChrisTitusTech/winutil') && links.includes('massgrave.dev') && links.includes('dir="ltr"'));
  assert.ok(tests.includes(t('Before'))&&!tests.includes(t('ObsScenes')));
  assert.ok(obs.includes(t('ObsScenes'))&&obs.includes(t('ObsProfiles'))&&!obs.includes(t('TestRunHeading')));
  assert.ok(render(h(VisitReport,{t,visit})).includes('>-2<'));
  const blocked=render(h(VisitReport,{t,visit:{...visit,comparison:{...visit.comparison,status:'Incompatible',blockers:['MatchNotConfirmed']}}}));
  assert.ok(blocked.includes(t('MatchNotConfirmed'))&&!blocked.includes('>-2<'));
}
console.log('PASS: EN/AR React markup, separate OBS and Tests, conditions, compatible and blocked deltas.');

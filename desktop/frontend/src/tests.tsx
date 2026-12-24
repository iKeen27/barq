import './tests.css';
import {Benchmarks} from './benchmarks';
import {ChartNoAxesCombined, Monitor, BookOpen, Check} from 'lucide-react';
import {useRef,useState} from 'react';
import {FolderOpen,Timer,LoaderCircle} from 'lucide-react';
import {native} from './bridge';
import type {Translate} from './apps';
import {Checkbox} from './components/checkbox';
import {choices,conditions,difference,frameRows,ranges,tweakLabels,type Visit,type Inspection,type Capture} from './test-model';
type Props={t:Translate};
type Result={token:string;data:Visit};
function SystemReading({info,t}:Props & {info:Inspection}) {
  return <div className="visit-system">
    <span>{t('Platform')} <bdi>{info.windowsBuild}.{info.windowsRevision} {info.architecture}</bdi></span>
    <span>{t('Power')} <bdi>{info.powerPlan||t(info.powerPlanStatus||'Unavailable')}</bdi></span>
  </div>;
}

function Findings({capture:c,t,side}:Props & {capture:Capture;side:string}) {
  const evidence=c.evidence, game=evidence?.gameNet, obs=evidence?.obs, response=evidence?.responsiveness;
  const saved=c.savedTweaks??{};
  const rows:[string,string][]=[];
  function row(key:string,value:string){rows.push([t(key),value]);}
  row('Frames',t(c.frames.status));
  if(c.frames.status==='Observed') row('Spikes',(c.frames.spikeCount??'—')+' / '+(c.frames.sampleCount??'—')+' (≥ '+(c.frames.spikeThresholdMs??'—')+' ms)');
  for(const [key,probe] of [['Gateway',c.gateway],['Epic',c.epic]] as const) {
    if(probe) row(key,t(probe.status)+(probe.sent!=null?' · '+probe.replies+'/'+probe.sent+' · '+t('TestLoss')+' '+(probe.lossPct??'—')+'% · P95 '+(probe.p95Ms??'—')+' ms':''));
  }
  if(c.boot) row('Boot',c.boot.totalMs!=null?c.boot.totalMs+' ms · '+c.boot.ageHours+' h':t(c.boot.status));
  for(const p of c.processes??[]) rows.push([p.role,'CPU '+p.meanCpuPct+'% · RAM '+p.peakWorkingSetMiB+' MiB']);
  if(!c.processes?.length) row('Processes',t('Missing'));
  if(game) row('GameNet',game.status==='OperatorReported'?(game.pingMs??'—')+' ms · ↑ '+(game.uploadLossPct??'—')+'% ↓ '+(game.downloadLossPct??'—')+'%':t(game.status));
  if(obs?.rendering?.totalFrames) row('ObsRender',obs.rendering.missedFrames+' / '+obs.rendering.totalFrames);
  if(obs?.encoding?.totalFrames) row('ObsEncode',obs.encoding.skippedFrames+' / '+obs.encoding.totalFrames);
  for(const [key,name] of Object.entries({controllerReportRateHz:'ReportRate',buttonToPcMs:'ButtonPc',instrumentedPcMs:'InstrumentedPc',physicalInputToScreenMs:'Physical'})){
    if(response?.[key]!=null) row(name,response[key]+(name==='ReportRate'?' Hz':' ms'));
  }
  if(evidence?.sensors?.gpuTemperatureC!=null) row('Sensor',evidence.sensors.gpuTemperatureC+' °C');
  for(const [key,name] of Object.entries(tweakLabels)) {
    const value=saved[key]; if(!value) continue;
    const code=key==='fortniteGpuPreference'?'Graphics'+value:key==='backgroundRecording'?'Recording'+value:key==='gameMode'&&value==='Default'?'GameModeDefault':value;
    row(name,t(code));
  }
  if(saved.xboxAppVersion) rows.push(['Microsoft.GamingApp',saved.xboxAppVersion]);
  return <section className="visit-finding">
    <h2>{t(side)}</h2><time dir="ltr">{c.capturedUtc?.replace('T',' ').slice(0,19)} UTC</time>
    {c.summary && <div className="my-3"><strong>{t(c.summary.priority)}</strong>
      <p>{t(c.summary.causeStatus)}</p><p>{t(c.summary.nextTest)}</p></div>}
    <dl>{rows.map(([label,value],i)=><div key={i}><dt>{label}</dt><dd><bdi>{value}</bdi></dd></div>)}</dl>
    {c.inspect && <SystemReading info={c.inspect} t={t}/>}
    <details><summary>{t('Conditions')}</summary><dl>
      {Object.entries(c.conditions).map(([key,v])=><div key={key}><dt>{t(key)}</dt>
        <dd>{typeof v==='boolean'?t(v?'On':'Off'):v===''||v===-1||v===0&&key!=='fpsCap'?t('Unknown'):typeof v==='string'?t(v):v}</dd></div>)}
    </dl></details>
  </section>;
}

export function VisitReport({visit,t}:Props & {visit:Visit}) {
  const {before,after,comparison}=visit;
  const comparable=after && comparison.status==='ObservedDifference' &&
    before.frames.status==='Observed' && after.frames.status==='Observed';
  const maxTime=Math.max(1,...[before,after].flatMap(c=>frameRows.map(k=>k==='spikeCount'?0:c?.frames[k]??0)));
  return <section className="visit-report">
    <h2>{t(comparison.status)}</h2>
    {after && <p>{t(comparison.gainStatus)}</p>}
    {!!comparison.blockers?.length && <ul className="my-2 list-disc ps-5 text-amber-200">{comparison.blockers.map((key,i)=><li key={i}>{t(key)}</li>)}</ul>}
    {!!comparison.tweakChanges?.length && <p>{t('ObservedTweakChanges')} · {comparison.tweakChanges.map(key=>t(tweakLabels[key]||key)).join(' / ')}</p>}
    <table><caption>{t('Frames')}</caption><thead><tr><th>{t('TestMetric')}</th><th>{t('TestBefore')}</th><th>{t('TestAfter')}</th><th>{t('TestDelta')}</th></tr></thead>
    <tbody>{frameRows.map(key=><tr key={key}>
      <th scope="row">{key==='spikeCount'?t('Spikes'):key.replace('Ms','').toUpperCase()+' (ms)'}</th>
      {[before,after].map((c,i)=>{
        const value=c?.frames?.status==='Observed'?c.frames[key]:undefined;
        return <td key={i}><bdi>{value??'—'}</bdi>
          {comparable&&value!=null&&key!=='spikeCount'&&<meter aria-hidden min={0} max={maxTime} value={value}/>}
        </td>;
      })}
      <td><bdi dir="ltr">{difference(visit,key)}</bdi></td></tr>)}</tbody></table>
    <p>{t('TestTimingHelp')}</p>
    <div className="visit-columns"><Findings capture={before} side="TestBefore" t={t}/>{after&&<Findings capture={after} side="TestAfter" t={t}/>}</div>
  </section>;
}

const visitArabic:Record<string,string>={
  Before:'سجّل القياس الأول',After:'سجّل القياس الثاني',Ready:'جاهز لتسجيل القياس الأول',
  matchedSetup:'استخدمت نفس الجهاز والمسار والإعدادات والشاشة والحمل، وغيّرت الإعداد المختبَر فقط.',
  BeforeOnly:'القياس الأول فقط',ObservedDifference:'الفرق بين القياسين (بعد − قبل)',
  intendedTweak:'الإعداد اللي بتغيّره بعد القياس الأول',
};
export default function Tests({t:translate,ar}:Props & {ar:boolean}){
  const t:Translate=key=>(ar?visitArabic[key]:undefined)??translate(key);
  const [published,setPublished]=useState(false);
  const say=(en:string,arabic:string)=>ar?arabic:en;
  const [form,setForm]=useState(()=>conditions());
  const [result,setResult]=useState<Result>();
  const [inspection,setInspection]=useState<Inspection>();
  const [evidence,setEvidence]=useState<{name:string;token:string}>();
  const [busy,setBusy]=useState('');
  const [notice,setNotice]=useState('');
  const lock=useRef(false);
  const visit=result?.data;
  const creative=form.scenario==='PrivateCreative';
  const done=!!visit?.after;
  const capture=visit?'After':'Before';
  const update=(key:string,value:string|boolean)=>setForm(prev=>({...prev,[key]:value}));
  function field(id:string){
    const range=ranges[id];
    return <label className="visit-field" key={id}><span>{t(id)}</span>
      {range?<input type="number" min={range[0]} max={range[1]} step={id==='refreshHz'?0.001:1} required={id==='durationSeconds'}
        placeholder={t('Unknown')} value={String(form[id])} onChange={e=>update(id,e.target.value)}/>:
      <select disabled={!!visit&&id==='intendedTweak'} value={String(form[id])} onChange={e=>update(id,e.target.value)}>
        {choices[id].map(value=><option value={value} key={value}>{t(value)}</option>)}</select>}
    </label>;
  }
  function check(id:string){return <label className="visit-check"><Checkbox checked={!!form[id]} disabled={!!busy} onCheckedChange={v=>update(id,v===true)}/>{t(id)}</label>;}
  async function act(action:string){
    if(lock.current)return;
    lock.current=true;setBusy(action);setNotice('');
    try {
      if(action==='visitInspect'){setInspection(await native<Inspection>(action));return;}
      if(action==='visitEvidence'){
        const picked=await native<{name:string;token:string}|null>(action);
        if(picked)setEvidence(picked);return;
      }
      if(action==='visitFolder'){await native(action,result?.token);return;}
      const next=action==='visitCapture'?
        await native<Result>(action,capture,[result?.token??'',JSON.stringify(form),evidence?.token??'']):
        await native<Result|null>(action,action==='visitCompare'?result?.token:undefined);
      if(!next)return;
      setResult(next);
      if(action!=='visitCompare'){
        setForm(conditions(next.data.before.conditions));setEvidence(undefined);setInspection(undefined);
      }
      setNotice(action==='visitCapture'?'Saved':'Loaded');
    }catch{setNotice(action==='visitCapture'?'TestCaptureError':action==='visitEvidence'?'TestEvidenceError':action==='visitInspect'?'DesktopError':'TestVisitError');}
    finally{lock.current=false;setBusy('');}
  }
  return <div className="visit-page tests-page">
    <header><div><h1>{t('TestsTab')}</h1><p>{published?say('Published competitive game benchmarks','تجارب منشورة للألعاب التنافسية'):t('TestsHint')}</p></div>
      {!published&&<div className="actions"><button className="secondary" disabled={!!busy} onClick={()=>void act('visitOpen')}><FolderOpen size={15}/>{t('Open')}</button>
      {visit&&<button className="quiet" disabled={!!busy} onClick={()=>{setResult(undefined);setForm(conditions());setNotice('');setEvidence(undefined);setInspection(undefined);}}>{t('TestNew')}</button>}</div>}
    </header>
    <div className="tests-switch">
      <button aria-pressed={!published} onClick={()=>setPublished(false)}><Monitor size={16}/>{say('This PC','هذا الجهاز')}</button>
      <button aria-pressed={published} disabled={!!busy} onClick={()=>setPublished(true)}><BookOpen size={16}/>{say('Published tests','تجارب منشورة')}</button>
    </div>
    <div hidden={!published}><Benchmarks ar={ar}/></div>
    <div hidden={published}>
    <div className="visit-workspace">
      <form onSubmit={event=>{event.preventDefault();if(!done&&(!creative||form.warmedUp)) void act('visitCapture');}}>
        <h2><Timer size={17}/>{t('TestRunHeading')}</h2>
        <fieldset disabled={!!busy||done}>
          <div className="visit-inputs">{field('scenario')}{field('durationSeconds')}</div>
          {field('intendedTweak')}
          <details key={String(creative)} open={creative}>
            <summary>{t('TestConditions')}</summary>
            <div className="visit-inputs">{['rendering','displayMode','fpsCap','refreshHz','width','height','vSync','workload','networkLink','inputDevice','epicEndpoint'].map(field)}</div>
            <p>{t('Numbers')}</p>
          </details>
          {creative&&!done&&<><p>{t('Hint')}</p>{check('warmedUp')}</>}
          {visit&&!done&&check('matchedSetup')}
          <div className="actions"><button type="button" className="secondary" onClick={()=>void act('visitEvidence')}>{t('Evidence')}</button>
            {evidence&&<button type="button" className="quiet" onClick={()=>setEvidence(undefined)}>{t('Clear')}</button>}</div>
          {evidence&&<code>{evidence.name}</code>}
          {!done&&<button className="primary w-full" type="submit" disabled={creative&&!form.warmedUp}>{t(capture)}</button>}
        </fieldset>
        <button className="secondary w-full" disabled={!!busy} type="button" onClick={()=>void act('visitInspect')}>{t('Inspect')}</button>
        {inspection&&<SystemReading t={t} info={inspection}/>}
      </form>
      <div className="visit-results">
        <header><h2>{t('Visit')}</h2>{visit&&<div className="actions">
          <button className="secondary" disabled={!!busy||!done} onClick={()=>void act('visitCompare')}>{t('Compare')}</button>
          <button className="quiet" disabled={!!busy} onClick={()=>void act('visitFolder')}>{t('Folder')}</button></div>}</header>
        <div role="status" className="visit-status">{busy?<><LoaderCircle size={16} className="animate-spin"/>{t(busy==='visitCapture'?'Busy':'DesktopWorking')}</>:notice?t(notice):null}</div>
        <ol className="visit-stages">{['TestBefore','TestAfter','Compare'].map((key,i)=>{
          const step=done?2:visit?1:0;
          return <li key={key} aria-current={i===step?'step':undefined}><span>{i<step?<Check size={14}/>:i+1}</span>{t(key)}</li>
        })}</ol>
        {visit?<VisitReport visit={visit} t={t}/>:<div className="visit-start"><ChartNoAxesCombined size={36} strokeWidth={1.5}/><strong>{t('Ready')}</strong><p>{t('TestStartHelp')}</p></div>}
      </div>
    </div>
    </div>
  </div>;
}

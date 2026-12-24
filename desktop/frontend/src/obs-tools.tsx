import {useRef,useState} from 'react';
import './presets.css';
import {Cover} from './preset-cover';
import {FileUp, FolderOpen, LoaderCircle, CheckCircle2, TriangleAlert, Files} from 'lucide-react';
import type {Translate} from './apps';
import {native} from './bridge';
type Kind='Profile'|'Scenes';
type Output={file:string;token:string;data:{
  status:string;path?:string;name?:string;format?:string;quality?:string;encoder?:string;
  sceneCount?:number;assetCount?:number;requiredBytes?:number;availableBytes?:number;
  issues?:{code:string;detail:string}[];
}};
export default function ObsTools({t}:{t:Translate}){
  function space(id:string,bytes?:number){
    if(bytes==null)return null;
    const unit=bytes>=1e9?3:bytes>=1e6?2:bytes>=1e3?1:0;
    const size=(bytes/1000**unit).toLocaleString('en',{maximumFractionDigits:2});
    return <div><dt>{t(id)}</dt><dd title={bytes.toLocaleString()+' B'}><bdi dir="ltr">{size} {['B','KB','MB','GB'][unit]}</bdi></dd></div>;
  }
  const [outputs,setOutputs]=useState<Partial<Record<Kind,Output>>>({});
  const [busy,setBusy]=useState<Kind>();
  const [error,setError]=useState<Kind>();
  const lock=useRef(false);
  async function act(kind:Kind,action:'obsPreview'|'obsPrepare'|'obsFolder'){
    if(lock.current)return;
    lock.current=true;setBusy(kind);setError(undefined);
    try{
      const token=outputs[kind]?.token;
      if(action==='obsFolder'){await native(action,kind,[token!]);return;}
      const result=await native<Output|null>(action,kind,action==='obsPreview'?undefined:[token!]);
      if(result)setOutputs(old=>({...old,[kind]:result}));
    }catch{
      if(action!=='obsFolder')setOutputs(old=>({...old,[kind]:undefined}));
      setError(kind);
    }finally{lock.current=false;setBusy(undefined);}
  }
  return <div className="visit-page presets-page">
    <header><div><h1>{t('ObsTab')}</h1><p>{t('ObsWorkspaceHint')}</p></div></header>
    <h2 className="preset-library" dir="ltr">OBS Studio</h2>
    <div className="preset-grid">
      {(['Profile','Scenes'] as const).map(kind=>{
        const scene=kind==='Scenes', output=outputs[kind], data=output?.data;
        const ready=data?.status===(scene?'ObsScenePreviewed':'ObsPreviewed');
        const prepared=data?.status===(scene?'ObsScenePrepared':'ObsPrepared');
        const row=(id:string,value?:string|number)=>value!=null&&<div><dt>{t(id)}</dt><dd><bdi>{typeof value==='number'?value.toLocaleString():value}</bdi></dd></div>;
        const blocked=!!data&&!ready&&!prepared;
        const stage=prepared?'prepared':ready?'review':error===kind||blocked?'blocked':'empty';
        return <section key={kind} className="preset-card" data-kind={kind} data-stage={stage} aria-busy={busy===kind}>
          <div className="preset-cover"><Cover scene={scene}/></div>
          <div className="preset-content">
            <div className="preset-heading">
              <h3>{t(scene?'ObsScenes':'ObsProfiles')}</h3>
              <code dir="ltr">{scene?'JSON':'basic.ini'}</code>
            </div>
            {!data&&<p>{t(scene?'ObsSceneInput':'ObsInputHint')}</p>}
            <button className="secondary preset-pick" disabled={!!busy} onClick={()=>void act(kind,'obsPreview')}>
              <FileUp size={16} aria-hidden/>{t(scene?'ObsSceneChoose':'ObsChoose')}
            </button>
            {output&&<bdi className="preset-file" dir="auto">{output.file}</bdi>}
            <div role="status" className="preset-status">{busy===kind?<><LoaderCircle className="animate-spin" size={16}/>{t('DesktopWorking')}</>:
              error===kind?<><TriangleAlert size={16}/>{t(scene?'ObsSceneError':'ObsProfileError')}</>:
              data&&<>{blocked?<TriangleAlert size={16}/>:prepared?<CheckCircle2 size={16}/>:<Files size={16}/>}{t(data.status)}</>}</div>
          {data&&<>
            {(scene||data.format)&&<dl>{scene?<>{row('ObsSceneCount',data.sceneCount)}{row('ObsSceneAssetCount',data.assetCount)}
              {space('PresetSpaceNeeded',data.requiredBytes)}{space('PresetSpaceAvailable',data.availableBytes)}</>:
              <>{data.format&&row('ObsOutputMode','Simple')}{row('ObsFormat',data.format)}
                {data.quality&&row('ObsQuality',t('ObsQuality'+data.quality))}{row('ObsEncoder',data.encoder)}</>}
              {row(scene?'ObsCollectionName':'ObsNewName',data.name)}</dl>}
            {data.encoder==='nvenc'&&<p>{t('ObsNvenc')}</p>}
            {scene&&ready&&<p>{t('ObsSceneExcluded')}</p>}
            {data.issues?.map((issue,i)=><p className="preset-issue" key={i}>{t(issue.code)} <bdi>{issue.detail}</bdi></p>)}
            {ready&&<button className="primary preset-prepare" disabled={!!busy} onClick={()=>void act(kind,'obsPrepare')}>{t(scene?'ObsScenePrepare':'ObsPrepare')}</button>}
            {prepared&&<><p>{t(scene?'ObsSceneImportHint':'ObsImportHint')}</p><code className="preset-path" dir="ltr">{data.path}</code>
              <button className="secondary" disabled={!!busy} onClick={()=>void act(kind,'obsFolder')}><FolderOpen size={15}/>{t('ObsOpenFolder')}</button></>}
          </>}
          </div>
        </section>;
      })}
    </div>
  </div>;
}

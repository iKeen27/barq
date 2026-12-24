export const choices:Record<string,string[]> = {
  scenario:['Diagnostics','PrivateCreative'],
  intendedTweak:['Unspecified','GameMode','FortniteGraphics','PowerPlans','BackgroundRecording','XboxStartup','Hags'],
  rendering:['Unknown','Performance','DirectX11','DirectX12'],
  displayMode:['Unknown','Fullscreen','WindowedFullscreen','Windowed'],
  vSync:['Unknown','Off','On'],workload:['Unknown','GameOnly','OBSRecording','OBSStreaming','OBSandLIVEStudio'],
  networkLink:['Unknown','Ethernet','WiFi'],inputDevice:['Unknown','MouseKeyboard','ControllerWired','ControllerWireless'],
  epicEndpoint:['Off','Bahrain','Mumbai','Virginia','Germany','Tokyo','Sydney','SaoPaulo']
};
export const ranges:Record<string,number[]> = {durationSeconds:[10,120],fpsCap:[0,1000],refreshHz:[0,1000],width:[0,16384],height:[0,16384]};
export type Conditions=Record<string,string|number|boolean>;
export function conditions(source:Conditions={}):Conditions {
  const values:Conditions={warmedUp:false,matchedSetup:false};
  for(const [key,options] of Object.entries(choices)) {
    const value=String(source[key]);
    values[key]=options.includes(value)?value:options[0];
  }
  for(const key of Object.keys(ranges)) {
    const n=source[key];
    values[key]=key==='durationSeconds' ? n||30 : n==null || n===(key==='fpsCap'?-1:0)?'':n;
  }
  return values;
}
export const frameRows=['p50Ms','p95Ms','p99Ms','maxMs','spikeCount'] as const;
export type Timing=Partial<Record<typeof frameRows[number],number>>;
export type Inspection={windowsBuild:number;windowsRevision:number;architecture:string;powerPlan?:string;powerPlanStatus:string};
type Probe={status:string;sent?:number;replies?:number;lossPct?:number;p95Ms?:number};
export type Capture={
  capturedUtc:string;conditions:Conditions;inspect:Inspection;
  frames:Timing & {status:string;sampleCount?:number;spikeThresholdMs?:number};
  gateway:Probe;epic:Probe;boot:{status:string;totalMs?:number;ageHours?:number};
  processes:{role:string;meanCpuPct:number;peakWorkingSetMiB:number}[];
  summary:{causeStatus:string;priority:string;nextTest:string};
  savedTweaks?:Record<string,string>;
  evidence?:{gameNet?:{status:string;pingMs?:number;uploadLossPct?:number;downloadLossPct?:number};
    obs?:{status:string;rendering?:{missedFrames:number;totalFrames:number};encoding?:{skippedFrames:number;totalFrames:number}};
    responsiveness?:Record<string,string|number>;sensors?:{gpuTemperatureC?:number}}
};
export type Visit={visitId:string;before:Capture;after?:Capture;
  comparison:{status:string;blockers:string[];frameDeltas?:Timing;gainStatus:string;tweakChanges?:string[]}};
export const tweakLabels:Record<string,string>={gameMode:'GameMode',fortniteGpuPreference:'GraphicsPreference',powerPlan:'ActivePowerPlan',backgroundRecording:'RecordingPreference',xboxStartupState:'XboxStartup',hagsState:'HagsEffective'};
export function difference(visit:Visit,key:typeof frameRows[number]){
  if(!visit.after || visit.comparison.status!=='ObservedDifference') return '—';
  const delta=visit.comparison.frameDeltas?.[key];
  return typeof delta==='number' ? (delta>0?'+':'')+delta : '—';
}

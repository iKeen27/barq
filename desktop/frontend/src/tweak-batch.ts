import type { Entry, Preview } from './tweaks';

const minimal = { StartRecommendations: 'Off', SettingsSuggestedContent: 'Off' };
export const presets = {
  Minimal: minimal,
  Standard: { ...minimal, PersonalizedOffers: 'Off', AppLaunchTracking: 'Off' },
  Competitive: { GameMode: 'On', BackgroundRecording: 'Off', FortniteGraphics: 'HighPerformance' },
};

export type BatchMode = 'apply' | 'restore';
export const advancedReview = ['BackgroundApps', 'ClassicContextMenu', 'PerformanceEffects', 'SearchIndexing', 'ExplorerStartup'];
export type BatchRow = { entry: Entry; preview?: Preview; skip?: string; choice?: string };
type Request = { id: string; args: string[] };
const eligible = new Set([
  ...Object.keys(presets.Standard), ...Object.keys(presets.Competitive),
  'EndTask', 'AlwaysShowScrollbars', 'TaskbarSearch', 'WindowSnapping', 'ExplorerStartup',
  'WindowsColors', 'ExplorerExtensions', 'ExplorerHiddenItems', 'TaskbarAlignment', 'TaskView',
]);
export function supportsBatch(entry: Entry) {
  return eligible.has(entry.Id) && entry.Tier === 'Direct' && entry.Scope === 'TweakAccount';
}

export async function inspectBatch(entry: Entry, mode: BatchMode, target: string | undefined,
  inspect: (id: string) => Promise<Preview>): Promise<BatchRow> {
  if (!supportsBatch(entry)) return { entry, skip: 'TweakBatchIndividual' };
  try {
    const preview = await inspect(entry.Id);
    const row: BatchRow = { entry, preview };
    if (!preview.token || !/^[A-F0-9]{64}$/.test(preview.token)) return { entry, skip: 'TweakError' };
    if (mode === 'restore') {
      if (!preview.hasRecovery) row.skip = 'TweakBatchNoBackup';
      else if (!preview.canRestore) row.skip = preview.reason || 'TweakBatchBlocked';
      else row.choice = 'restore';
    } else if (preview.hasRecovery) row.skip = preview.reason || 'ExplorerRestoreFirst';
    else if (preview.reason) row.skip = preview.reason;
    else if (target === preview.current || (target && entry.Id === 'GameMode' && preview.current === 'GameModeOn') ||
      (target && entry.Id === 'FortniteGraphics' && preview.current === 'GraphicsHighPerformance')) row.skip = 'TweakBatchSame';
    else if (!preview.options.length) row.skip = 'TweakBatchNoChoice';
    else if (target && preview.options.some(option => option.value === target)) row.choice = target;
    return row;
  } catch { return { entry, skip: 'TweakError' }; }
}

export function planBatch(rows: BatchRow[], mode: BatchMode): Request[] {
  const result = new Map<string, Request>();
  for (const { entry, preview, choice, skip } of rows) {
    if (!supportsBatch(entry) || skip || !choice || !preview?.token) continue;
    const args = [preview.token];
    if (mode === 'restore') {
      if (choice !== 'restore' || !preview.hasRecovery || !preview.canRestore) continue;
    } else {
      if (preview.hasRecovery || !preview.options.some(option => option.value === choice)) continue;
      args.push(choice);
    }
    result.set(entry.Id, { id: entry.Id, args });
  }
  return [...result.values()];
}

const competitiveResults: Record<string, Record<BatchMode, string>> = {
  GameMode: { apply: 'GameModeApplied', restore: 'GameModeRestored' },
  BackgroundRecording: { apply: 'RecordingDisabled', restore: 'RecordingRestored' },
  FortniteGraphics: { apply: 'GraphicsApplied', restore: 'GraphicsRestored' },
};
export async function runBatch(mode: BatchMode, requests: Request[],
  invoke: (action: string, id: string, args: string[]) => Promise<{ status: string }>,
  report: (id: string, status: string) => void) {
  let stopped = false;
  for (const { id, args } of requests) {
    if (stopped || !eligible.has(id)) { report(id, 'TweakBatchNotRun'); stopped = true; continue; }
    report(id, 'TweakBatchRunning');
    let status: string;
    try {
      const result = await invoke(mode === 'apply' ? 'tweakApply' : 'tweakRestore', id, args);
      status = result.status || 'TweakError';
    } catch { status = 'TweakError'; }
    if (status === 'TweakUnavailable') status = 'TweakBatchBlocked';
    report(id, status);
    const expected = competitiveResults[id]?.[mode] ?? (mode === 'apply' ? 'ExplorerApplied' : 'ExplorerRestored');
    stopped = status !== expected;
  }
  return !stopped;
}

import type { Entry, Preview } from './tweaks';
import { guide } from './tweak-guide.ts';

export type Mode = 'Apply' | 'Restore';
export type States = Record<string, Preview | null | undefined>;
export type Choices = Record<string, string>;
export type Plan = {
  machine: string[];
  account: string[];
  single: { id: string; args: string[] }[];
  skipped: Record<string, string>;
};

const wanted = (ids: string): Choices => Object.fromEntries(ids.split(' ').map(id => [id, guide[id].best!]));
// Each goal is a starting list of recommended states. The user can remove any item before applying it.
export const goals: Record<'Gaming' | 'NewPc' | 'Clean' | 'Privacy', Choices> = {
  Gaming: wanted('PointerPrecision KeyboardPopups GameBarController GameMode BackgroundRecording FortniteGraphics WindowedFlip HagsOn XboxStartup EdgeStartupBoost EdgeBackgroundApps DeliveryOptimization'),
  NewPc: wanted('ConsumerFeatures WindowsSuggestions StartBing StartRecommendations AutoReboot DeliveryOptimization ExplorerExtensions StorageSense EndTask'),
  Clean: wanted('WindowsSuggestions ConsumerFeatures StartBing StartRecommendations SettingsSuggestedContent PersonalizedOffers WidgetsButton EdgeDebloat EdgeFeed EdgeStartupBoost EdgeBackgroundApps CompanionApps'),
  Privacy: wanted('TelemetryService OptionalDiagnostics ActivityHistory AdvertisingId InputPrivacy PersonalizedOffers RecallSnapshots'),
};

export const oneClick = (entry: Entry) => entry.Tier === 'Direct' || entry.Tier === 'Setting';
const token = /^[A-F0-9]{64}$/;
// Some engines report a wanted value under a different name than the choice that sets it.
const reported: Record<string, string> = {
  'GameMode:On': 'GameModeOn', 'FortniteGraphics:HighPerformance': 'GraphicsHighPerformance', 'PointerPrecision:0': 'Off',
  'XboxStartup:Off': 'XboxStartupOff',
};

export function matches(entry: Entry, state: Preview | null | undefined, target: string) {
  if (!state) return false;
  if (entry.Engine === 'Registry') return state.current === 'TweakStateOn';
  return state.current === target || !!guide[entry.Id]?.fine?.includes(state.current) || state.current === reported[`${entry.Id}:${target}`];
}

// The recommended choice, when this PC offers it.
export const preferred = (id: string, state: Preview | null | undefined) => state?.options.find(option => option.value === guide[id]?.best)?.value;

// Reasons that mean the result is already there, whoever set it.
const settled = ['TweakAlreadyApplied', 'TweakTemplateAlreadySet', 'TweakPolicyOff'];

export type Standing = 'reading' | 'applied' | 'already' | 'ready' | 'blocked';
export function standing(entry: Entry, state: Preview | null | undefined): Standing {
  if (state === undefined) return 'reading';
  if (!state) return 'blocked';
  if (state.hasRecovery) return 'applied';
  const best = guide[entry.Id]?.best;
  // The recommended state counts as done. Barq must not offer the way back as if it were an improvement.
  if (settled.includes(state.reason ?? '') || best && matches(entry, state, best)) return 'already';
  return state.options.length ? 'ready' : 'blocked';
}

export function goalProgress(goal: Choices, entries: Entry[], states: States) {
  const missing: string[] = [];
  let done = 0;
  for (const [id, target] of Object.entries(goal)) {
    const entry = entries.find(row => row.Id === id);
    const state = states[id];
    if (!entry || !state) continue;
    if (matches(entry, state, target)) done++;
    else if (!state.hasRecovery && state.options.some(option => option.value === target)) missing.push(id);
  }
  return { done, missing, total: done + missing.length };
}

export function plan(mode: Mode, ids: string[], entries: Entry[], states: States, choices: Choices): Plan {
  const result: Plan = { machine: [], account: [], single: [], skipped: {} };
  for (const id of new Set(ids)) {
    const entry = entries.find(row => row.Id === id);
    const state = states[id];
    if (!entry || !oneClick(entry)) { result.skipped[id] = 'TweakBatchIndividual'; continue; }
    if (!state?.token || !token.test(state.token)) { result.skipped[id] = 'TweakError'; continue; }
    const args = [state.token];
    if (mode === 'Restore') {
      if (!state.hasRecovery) { result.skipped[id] = 'TweakBatchNoBackup'; continue; }
      if (!state.canRestore) { result.skipped[id] = state.reason || 'TweakBatchBlocked'; continue; }
    } else {
      if (state.hasRecovery) { result.skipped[id] = state.reason || 'TweakRestoreBefore'; continue; }
      const choice = choices[id] ?? preferred(id, state) ?? (state.options.length === 1 ? state.options[0].value : undefined);
      if (choice && matches(entry, state, choice)) { result.skipped[id] = 'TweakBatchSame'; continue; }
      if (!state.options.length) { result.skipped[id] = state.reason || 'TweakBatchNoChoice'; continue; }
      if (!choice || !state.options.some(option => option.value === choice)) { result.skipped[id] = 'TweakBatchPick'; continue; }
      args.push(choice);
    }
    if (entry.Engine === 'Registry') result[entry.Admin ? 'machine' : 'account'].push(`${id}:${state.token}`);
    else result.single.push({ id, args });
  }
  return result;
}

export const planned = (value: Plan) =>
  [...value.machine, ...value.account].map(item => item.split(':')[0]).concat(value.single.map(item => item.id));

// Engines name their own results. Every verified write ends with one of these words.
const succeeded = (status: string) => /(Applied|Restored|Disabled|Stored|Stopped)$/.test(status);
type Group = { results: Record<string, string>; states: States };
export type Bridge = <T>(action: string, value?: string, ids?: string[]) => Promise<T>;

// The administrator prompt comes first, while the user is still looking at the window. Every item reports its own result,
// and one failure does not hide or undo the others.
export async function run(mode: Mode, work: Plan, bridge: Bridge,
  report: (id: string, status: string, done: boolean, state?: Preview | null) => void) {
  for (const [scope, items] of [['Machine', work.machine], ['Account', work.account]] as const) {
    if (!items.length) continue;
    try {
      const reply = await bridge<Group>('tweakGroup', `${scope}:${mode}`, items);
      for (const item of items) {
        const id = item.split(':')[0];
        const status = reply.results[id] ?? 'TweakError';
        report(id, status, succeeded(status), reply.states[id]);
      }
    } catch { for (const item of items) report(item.split(':')[0], 'TweakError', false); }
  }
  for (const { id, args } of work.single) {
    let status = 'TweakError';
    try { status = (await bridge<{ status: string }>(mode === 'Apply' ? 'tweakApply' : 'tweakRestore', id, args)).status || status; }
    catch { /* Reported below */ }
    let state: Preview | null | undefined;
    try { state = (await bridge<States>('tweakStates', undefined, [id]))[id]; } catch { state = undefined; }
    report(id, status, succeeded(status), state);
  }
}

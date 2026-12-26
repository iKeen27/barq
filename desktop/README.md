# Barq desktop candidate

## Offline startup

Build-Desktop.ps1 embeds a display snapshot from WingetCatalog.ps1 and PortableTools.ps1 into Barq.dll. Rebuild the desktop package when changing those definitions. Keep the complete extracted folder together. Standalone developer builds without the snapshot use the original Catalog worker. Installation, list validation and tool execution always use the existing PowerShell paths.

After a startup failure, Barq retries after one second and then three seconds. If the error persists, verify that the language files under frontend/locale are intact and choose Retry loading. A successful catalog load does not establish WinGet readiness.

## Interface review, 2026-12-15

From desktop/frontend set BARQ_REPORT_SAMPLES to the sample folder printed by lab/Verify-DesktopHandoff.mjs and run `node identity-check.cjs <staged-frontend-folder> --visual`. The offline fixture uses mock native responses, the packaged tweak catalog and sample reports. It captures both navigation directions, checks clipping, sheet and risk card colors, and verifies motion preferences. The contact sheets are local evidence only. Proximity calculations run for the current page and sidebar, with layout reads before style changes. The page transition runs only with full motion.

## Preferences migration, 2026-12-15

The footer opens Preferences. Classic access moved there. Language uses the existing native account setting. Other appearance choices use validated values in barq.display.preferences under the existing WebView2 profile. Read barq.display.folded as a fallback. Reset appearance does not reset language, list mode, customer records or Windows settings. Auto folds at 1120 CSS pixels. All modes use compact navigation at 940 or below. System reduced motion takes precedence over full animation. The startup mark can be skipped or replayed.

From desktop/frontend run `node identity-check.cjs <staged-frontend-folder> --preferences`. The isolated browser checks keyboard selection, reload, simulated language persistence, blocked writes, legacy fallback, system appearance and reduced motion, size, glass modes and intro dismissal. Recheck real WebView2 persistence and native DPI scaling in the guest.

## Client report migration, 2026-12-15

The report footer previews a native snapshot of WinGet attempts, recorded or selected tweaks, restart notes and available recovery. Counts describe entries, including incomplete work. The desktop receipt worker embeds paper.css in the offline HTML. The classic PowerShell receipt keeps its default styling. The preview accepts only receipt markup. Saving passes the snapshot token to the host, which writes the original HTML and checks the bytes before moving the file. Refresh after operations finish.

Frame timings are opt-in for the last opened or measured Tests visit. The host checks its digest again before including it. Only numeric timing rows appear. Differences require paired observed frames and an ObservedDifference result. The report excludes device identifiers, general hardware details, process lists, links and raw evidence.

Batch 12 adds session-only activity for system setup, Windows Update, maintenance and OBS. The host passes operation IDs and status codes only. DesktopHandoff maps allowed pairs to bilingual resources. Each feature selection shares one worker result. Unknown results are unverified. Restart, cancellation, partial cleanup scans, console launches and prepared OBS exports remain distinct. There is no claim of recovered space, completed external repairs or actual OBS import. Recovery commands still cover the existing tweak records. The activity tables describe past attempts, not the current machine state.

Run `node lab/Verify-DesktopHandoff.mjs` at the repository root. Set BARQ_REPORT_SAMPLES to the printed absolute fixture folder. From desktop/frontend run `node identity-check.cjs <staged-frontend-folder> --report`. It uses local HTML from the PowerShell fixtures and generates .verification/DesktopReport.pdf through headless Chromium. Verify native save dialogs, WebView2 print UI, actual visit selection and recovery in the isolated guest.

## Links migration, 2026-12-15

The desktop Links tab shows the owner's accounts, a GitHub star button and two owner-selected shortcuts. Addresses are in host/Links.cs. Labels are in frontend/src/social.tsx and frontend/src/handoff.tsx. Change them together. Tall windows repeat the account icons under the sidebar. The WebView sends a short ID only. The native switch rejects unknown IDs. Legacy PowerShell link actions and saved account data remain available to the classic workflow. Desktop receipt export still uses DesktopHandoff.ps1.

From desktop/frontend run `node identity-check.cjs <staged-frontend-folder> --links`. This offline fixture checks keyboard access, two ID requests, simulated failure and retry, tab changes and Arabic and English alignment. Verify browser dispatch in an isolated guest during final qualification.

## Windows Update, 2026-12-25

`UpdateMode.ps1` holds the whole page. `Inspect` reads the state and the exact values each choice would change. The host embeds the same file and runs `Set` elevated with one of `On`, `Safe`, `Off` or `Original` and the token from the preview.

- **On** clears pauses, deferrals and blocks, including those left by other tools, and enables the two update services again.
- **Safe** delays feature updates 365 days and quality updates 4 days and excludes drivers. Windows Home ignores these policies, so the choice is not offered there.
- **Off** sets `NoAutoUpdate=1` and a pause that ends 100 years from now. Two layers are used because a far pause date alone is community practice that Microsoft does not document.
- **Original** returns the values from before the first switch. A value that something else changed later is left alone. The record is in `HKLM\SOFTWARE\Barq\SystemRecovery` and `%ProgramFiles%\Barq Recovery\UpdateMode.reg` undoes it without Barq.

Company-managed devices are refused. `lab/Verify-UpdateMode.ps1` performs real switches on the disposable CI runner only. It proves the registry state, not that Windows skips updates over months. Whether Defender definitions keep arriving while updates are off is not confirmed, so the page shows their real age.

## Loading screen, readings and memory, 2026-12-25

`boot.tsx` starts every slow first read through `warm()` in `bridge.ts`, three at a time. The first page that needs a read takes the stored answer. Any action that changes Windows drops the stored answers. The screen closes when all reads end, after 15 seconds, or on a click or key.

`ResourceMonitor.cs` takes graphics load from the NVIDIA driver library in System32 when it exists, because the Windows engine counter also counts waiting time. AMD and Intel cards use the Windows counter. Processor load follows the formula Task Manager uses on the installed Windows revision.

`MemoryUse.cs` lists private working sets by program and sends the normal close message. It never ends a process or empties memory. `lab/host-probe` tests both files on the CI runner.

## Services, tasks, restore point and one approval, 2026-12-26

Service tweaks (`Svc*`) set the start type and take effect after a restart. Task tweaks (`Task*`) disable a scheduled task at once. Both live in `RegistryTweaks.ps1` and use the same capture, verify and undo path as the other tweaks. A service or task that Windows does not have reads as `TweakComponentMissing`. Task undo files are `.cmd` because a task is not a registry value. The selection follows Microsoft's [Windows IoT Enterprise service list](https://learn.microsoft.com/en-us/windows/iot/iot-enterprise/optimize/services). Entries that Microsoft advises against carry a warning. None of them is claimed to raise frame rates.

`RestorePoint.ps1` turns System Protection on for the Windows drive when it is off, creates one point and confirms it in the list Windows keeps. Windows Server has no System Restore, so CI cannot test a real point.

When two or more queued programs need administrator rights, `WingetCatalog.ps1` starts one elevated run that calls the Microsoft-signed WinGet from its protected folder. Programs known to install per user stay in the ordinary run. An installer that refuses elevation is retried the ordinary way. `lab/Verify-AdminBatch.ps1` runs a real batch on the CI runner only.

Barq shows its own motion even when Windows animations are off. Preferences can follow Windows, reduce motion or stop it.

## Settings the user already made

`RegistryTweaks.ps1` treats a tweak as done when its essential values match, or when `$otherWays` finds the same result through another policy or setting. Rows in `$extras` only polish the result. An app that is not installed reads as `TweakNotInstalled`. These answers come from Inspect. Applying still captures and verifies each exact value.

## Presets migration, 2026-12-15

Presets currently groups the two OBS Studio import workflows. The offline artwork in preset-cover.tsx is adapted from the approved studio.jsx preview. Neither cover supplies defaults. Only a host preview can authorize preparation. Keep the recording and collection tokens separate and preserve the local import folders after removing the portable package.

Run `node identity-check.cjs <staged-frontend-folder> --presets` from desktop/frontend. The fixture simulates both workflows, including cancellation, blocked exports, independent folder requests and navigation in Arabic and English. Qualify native dialogs, changed sources, OBS import and media survival after package removal separately in the disposable guest.

## Tests migration, 2026-12-15

Run `node identity-check.cjs <staged-frontend-folder> --tests` from desktop/frontend for the offline fixture. Capture and file dialogs are simulated. Keep the existing host visit tokens and comparison status authoritative. Bars share a millisecond scale and exclude spike counts. Published examples use the references in docs/history/PLAN.md and never enter the visit or receipt. Only six fixed source IDs are mapped to external destinations by the host. Check native navigation and existing visit reopening separately inside the guest. Skip live Fortnite testing per owner request.

## Cleanup and maintenance

The page has three parts: `clean-space.tsx`, `startup-apps.tsx` and `fix-problem.tsx`. Opening it reads the free space only.

`CleanupEngine.ps1` holds every folder that can be cleaned. It scans first, never follows links, never enters a folder outside its list, and keeps temporary files newer than seven days by both creation and write time. An open program blocks its own row. The host runs the Account scope one item at a time, so Stop takes effect between items. It embeds the same file and runs the Machine scope once, elevated. That run enters only folders owned by Windows or an administrator and returns its numbers through `HKLM\SOFTWARE\Barq\LastCleanup` with a one-time ticket. Cookies, history, passwords, site storage, Prefetch, event logs, `WinSxS` by hand and `/ResetBase` stay out on purpose. File removal has no undo, and the page says so.

`StartupEngine.ps1` writes the same `StartupApproved` value as Task Manager and leaves the entry itself alone. The original bytes, or their absence, are saved in `SOFTWARE\Barq\Startup` before the first change, and switching back restores them exactly. A request built from an old reading is refused. Microsoft does not document this format. Services and scheduled tasks are not listed.

`host/RepairActions.ps1` is embedded and receives a compiled operation name only. It reports a service that someone turned off instead of turning it on. DISM, SFC and CHKDSK open in their own console.

Run `lab/Verify-Maintenance.ps1` for the engines. Outside GitHub Actions it works on a synthetic folder only. The `--maintenance` fixture covers the page.

## System setup

`config.tsx` has three parts: Windows features with their current state from `Win32_OptionalFeature`, shortcuts to the classic panels, and expert tools. An expert tool with a saved record shows Undo in place of its actions. `system-change.tsx` holds the review dialog shared with `updates.tsx`. Repairs live in Cleanup and maintenance. Run the `--config` fixture after a change.

## Tweaks and PC check, 2026-12-25

`DesktopTweaks.ps1` owns the catalog. `src/tweak-plan.ts` turns a selection into work and `src/tweaks.tsx` shows the confirmation, the result and the undo inside each row. The four goals are starting lists that the user can edit. Most entries use `RegistryTweaks.ps1`. The host embeds that file, runs account changes as the signed-in user and sends all machine changes through one administrator request that carries the reviewed state hashes. The elevated command never loads a file from the package folder, so the script must stay free of double quotes and below the command-line limit.

Each registry record stores the exact original types, absent values and the keys Barq created. Records live in `SOFTWARE\Barq\TweakRecovery` under HKLM or HKCU. A matching `.reg` undo file is kept in `%ProgramFiles%\Barq Recovery` or `%LOCALAPPDATA%\Barq\TweakRecovery` and works without Barq. Restore refuses a value that something else changed later. `lab/Verify-RegistryTweaks.ps1` applies and undoes every entry on a disposable CI runner. Do not run it on a personal PC.

`DesktopHealth.ps1` only reads. A check that cannot be read reports unknown. `DesktopAppRemoval.ps1` removes packages from a fixed list for the current account only. Barq cannot restore a removed app, which can be installed again from Microsoft Store.

Run `node identity-check.cjs <staged-frontend-folder>` with `--tweaks`, `--health` or `--apps` from desktop/frontend. These use simulated replies and do not validate a Windows write.

## Overview migration, 2026-12-15

The initial four-part inspection still runs independently of navigation. Volatile telemetry is separate from reference data. The Overview tab requests one bounded sample at a time when visible and unpaused. A pending read can finish after leaving the tab. The UI discards that response. The last 30 samples are held in memory only. Missing data creates a gap. A fresh session starts on resume.

The sampler estimates CPU busy time over a 650 ms window using [GetSystemTimes](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-getsystemtimes) and declines multi-group CPUs. RAM is the share of usable physical memory currently unavailable. System disk is occupied capacity. Network values are summed non-loopback, non-tunnel adapter counters and may include virtual interfaces or double-count bridged traffic. They are not an ISP speed test. The graph shows download with an adaptive scale. GPU reports the busiest engine across adapters from the local PDH GPU Engine counter, following the [Windows aggregation concept](https://devblogs.microsoft.com/directx/gpus-in-the-task-manager/). Unsupported counters return no reading. CPU and GPU percentages can differ from Task Manager.

From desktop/frontend run `node identity-check.cjs --overview` after a build. Pass the staged frontend directory before the flag to verify staged assets. This uses a fixture, including a simulated visibility event, missing GPU and failed samples. Check native sampling, Arabic counter availability, idle overhead and minimized-window behavior inside a Windows guest before release. Never save a real reference scan as part of this check without a user request.

## Identity and Apps migration, 2026-12-15

The approved preview now supplies the sidebar mark, Windows icon and local typefaces for the first desktop redesign batch. Keep the OFL license files with the fonts in frontend/public/fonts. The WebView policy permits local fonts only. Navigation stays on the existing Radix tabs. The default card view and alternate table share one queue, search and details sheet. Ctrl+K focuses search. The queue has its own space below the scrolling catalog. Display choices are local to the WebView profile. No package commands or recovery formats were changed.

From desktop/frontend run `npm.cmd run build`, then `node identity-check.cjs` after `npm.cmd ci`. It drives the installed Google Chrome. An optional first argument names a staged frontend folder with locales and icons. All web requests are fulfilled from local files. This test substitutes the Windows bridge and does not run the desktop executable or installers. Keep native Windows checks in the designated guest. Review startup, icon rendering, WinGet status, dialogs, portable lists, result history and recovery there before qualification.

This candidate moves Apps and Tweaks into the React desktop experience and adds Device Overview. Classic Barq remains available for guided settings, Ethernet operations and other workflows during migration. The classic package remains the release and recovery reference.

## Build on Windows 11 x64

Use the .NET 10 SDK, Node.js 24 and PowerShell. Choose a new output directory.

```powershell
.\desktop\Build-Desktop.ps1 -OutputDirectory .\.verification\desktop-candidate
```

This package uses the WebView2 runtime that ships with Windows 11. If it is missing, Barq offers Microsoft's download page. For PCs without it or without internet, such as LTSC editions, download the pinned x64 [WebView2 Fixed Version](https://developer.microsoft.com/en-us/microsoft-edge/webview2/) CAB and add `-RuntimeCab <path>`. The build checks its SHA-256 and bundles it, which makes the ZIP far larger.

Extract `Barq-Desktop-candidate.zip` to a local folder and open `Barq.exe` as a standard user. The .NET runtime is included. WinGet/App Installer and a reachable source may still be needed for package operations. Catalog browsing and saved list import use local files.

The build reuses the standard package allowlist and verifies PresentMon. It does not replace `dist/Barq-Measure.zip` or include lab controls. WinGet list and receipt formats are shared with classic Barq. To service WebView2, acquire the new CAB from Microsoft, verify the signer and SHA-256, update the version and hash in `Build-Desktop.ps1`, and repeat offline package verification.

The Apps screen uses source from the official shadcn/ui `new-york-v4` registry for Tabs, Input, Checkbox, Table, Alert Dialog and Button. The source uses the local class helper. The app theme styles each surface with Barq's petrol and seafoam palette.

Device Overview uses shadcn/ui [Collapsible](https://ui.shadcn.com/docs/components/radix/collapsible) for read evidence and the [Magic UI Animated List](https://magicui.design/docs/components/animated-list) for live scan results. The scan reuses Barq Inspect and queries Windows CIM, Registry values and [Secure Boot state](https://learn.microsoft.com/en-us/powershell/module/secureboot/confirm-securebootuefi). It does not request elevation. Configured memory speed uses the unit reported by the [Windows WMI documentation](https://learn.microsoft.com/en-us/windows/win32/cimwin32prov/win32-physicalmemory). No XMP or EXPO state is inferred.

Save Reference writes one local comparison snapshot under `%LOCALAPPDATA%\Barq` only when requested. Comparison requires a matching device, Windows installation, account, source and scope. Access-denied and failed readings cannot establish a change. OEM-specific firmware settings and defaults remain pending model qualification.

Tweaks reads the existing Barq catalog and uses the official [Sheet](https://ui.shadcn.com/docs/components/radix/sheet) and [Alert Dialog](https://ui.shadcn.com/docs/components/radix/alert-dialog) for individual decisions. The PowerShell bridge compares the reviewed state and recovery records before dispatch. The original engine still gates the write, captures the original and verifies the result. The Competitive preset selects entries for review. It does not apply them in bulk.

## Qualification before customer use

Check the extracted archive in a standard Windows 11 x64 user session with networking disabled. Check the offline package without a system WebView2 too. Check bilingual keyboard workflows and verify WinGet installation and recovery on a disposable guest. Keep fixture results separate from real installation results. Qualify the exact archive before promotion.

# Barq technical audit

## Scope and evidence

Read-only discovery covered the repository tree, Git configuration and index, launch/build/test scripts, feature entry points, WPF and translation resources, shared modules, lab tools, prototype, bundled binary, local verification records and release archive. Generated copies were inventoried separately from source. This was a static review with selected non-mutating checks. It did not exercise customer installs, system changes, service transitions or real gameplay.

| Check | Observed result |
| --- | --- |
| Git | `master` has no first commit, no tracked files and no configured remote. Local Git cannot reconstruct this snapshot. |
| Source validation before these documents | Windows PowerShell 5.1 parsed all 67 scripts/modules without syntax errors. Three XAML files parsed as XML and six JSON files parsed. English and Arabic desktop locale key sets matched. |
| Non-mutating entry points | The catalog returned 11 entries, a saved one-app list reopened as Mozilla Firefox, and bundled PresentMon verification returned `PortableVerified`. |
| Customer ZIP | All 49 entries in `dist/Barq-Measure.zip` matched workspace bytes. SHA-256 `6004827107648499ADBA7470A4F1613BBB829B114EF3167EC90AA3F0AF30C9B4`. The archive in `.verification/official-icons-verified-1795594628497/` has this same hash and that directory has 24 WPF images. None of the four saved `Qualification.json` records under `.verification/` identifies this hash. |
| Secrets | A pattern scan of source text found no matching common API token, literal credential or private-key header. No dotenv or private-key filename surfaced in the checked tree. The application has no observed requirement for a dotenv file. The scan does not certify arbitrary text or binary attachments. |

## P0 Critical

No confirmed critical incident, exposed credential or destructive customer default was identified in this review.

## P1 High

- [ ] **H1. Establish a recoverable baseline.** The Git index is empty. Review the explicit source inventory and vendor provenance before the initial local commit. Preserve existing files. Verify that a fresh checkout can produce the standard ZIP. See `.gitignore` and the allowlist in `Build-Barq.ps1`.
- [ ] **H2. Close the PresentMon verification gap.** `lib/Barq.Collect.psm1:170` hashes the executable by path. Line 183 starts it after the hash read has closed. In a writable extracted folder the bytes checked and those launched can differ, with the privileges of the running Barq process. No tampering was observed. Reuse the held read handle already demonstrated in `PortableTools.ps1:51`. Cover normal capture startup, digest rejection and handle release with harmless fixtures.
- [ ] **H3. Attach full qualification to the shipped bytes.** `Verify-FullTweakRelease.ps1:26` builds its own candidate. Its summary records that candidate's digest. `Build-Barq.ps1` can replace the standard ZIP independently. Require a digest-matched promotion, retain the previous qualified ZIP and reject a different candidate. A matching source tree or old passing report covers a different question.
- [ ] **H4. Return WinGet outcomes to the technician.** `WingetCatalog.ps1:78` records native exit codes, then runs a list query and continues the batch. `Start-Barq.ps1:1133` opens a separate persistent shell and reports that it opened. The UI cannot distinguish a completed, partially completed, cancelled or interrupted batch. On a fresh profile, missing App Installer also fails in the child console (`WingetCatalog.ps1:63`). Surface prerequisite status, individual results and bounded retries that recheck installed state. Preserve the community source check.

## P2 Polish and maintainability

- [ ] **M1. Prevent accidental staging of sensitive files.** `.gitignore:1` covers build output, verification and temporary files. Git does not ignore `.env`, `.env.local` or `keys.pfx` in this checkout. Add scoped patterns for local secrets/exports and check them with `git check-ignore`. No new dotenv dependency is needed.
- [ ] **M2. Align Restore interaction.** Game Mode and power-plan restore buttons dispatch directly at `Start-Barq.ps1:1337` and `Start-Barq.ps1:1508`. Their handlers suppress the engine's confirmation. Graphics and Xbox use the shared confirmation at `Start-Barq.ps1:1417`. Use the same explicit customer-facing confirmation for these two live changes and test cancellation.
- [ ] **M3. Clarify source versus customer behavior.** `GameMode.ps1:34` and `PowerPlan.ps1:50` select lab behavior by the presence of a qualification script. Those files are present in the source tree and omitted from the standard ZIP. Document this in operator instructions. Correct the historical “first build” description in `README.md` under “Capture a visit” so operators can identify actual Apply actions.
- [ ] **M4. Reduce maintenance cost incrementally.** `Start-Barq.ps1` has 2,145 lines, covering navigation, feature dispatch, results and in-window test logic starting at line 1743. Game Mode and power-plan engines repeat protected backup, independent recovery copy and lock handling. Extract only along a tested change boundary and retain older standalone recovery copies. The prototype has a separate purpose and is excluded by the build allowlist. No file was established as safe to delete.
- [ ] **M5. Bound OBS import disk usage.** `ObsSceneCollection.ps1:51` caps sources and the export has a JSON size bound. The media copy loop at line 145 copies each reference without an aggregate byte budget or available-space check. Show total required space before preparation. Cover repeated assets, a large selection and storage exhaustion while preserving staged cleanup. This is a resource risk, with no observed data loss.

## Product gaps

| Operator need | Current customer behavior and source | Next acceptance condition |
| --- | --- | --- |
| Optional Xbox services | `XboxStartup.ps1:10` targets one app startup task. `StartupInspect.ps1:101` inventories services. | Show which feature a named service supports, its current state, triggers and dependents. Qualify one service and its independent restore before offering a write. |
| Tools left with the customer | Recovery copies already exist, e.g. `GameMode.ps1`. `SmartCleanup.ps1:19` guards destructive cleanup in the standard build. There is no customer maintenance-kit exporter in `Build-Barq.ps1` or the desktop handlers. | Export a self-contained current-user cleanup helper and separately selected service controls. Verify operation after removing Barq. Scheduling is a separate opt-in decision. |
| Setup choices after formatting | `ExplorerOptions.ps1:38` gates direct file-extension and related preferences on a lab guard. `GameMode.ps1:50` requires an explicit On/Off before direct changes. `PowerPlan.ps1` offers a switch to an installed Balanced scheme. | First qualify file extensions including an absent original. Then consider per-scheme display timeout with separate plugged-in/battery choices. Preserve unsupported, policy-controlled and unknown states. |
| Customer handoff | `Measure.ps1` saves performance visits. `lib/Barq.Common.psm1:8` discovers selected recovery records. Neither is an end-of-visit list of apps, selected operations, outcomes and follow-up. | Provide a local technician receipt with customer-approved scope, verified changes, partial results, pending restarts and independent recovery instructions. |

## Prior art used for the plan

- Application and tweak catalogs as separate operator workflows. [WinUtil project specification](https://github.com/ChrisTitusTech/winutil/blob/main/SPEC.md)
- Interpret native outcomes and keep the Microsoft source identity check. [Microsoft WinGet return codes](https://github.com/microsoft/winget-cli/blob/master/doc/windows/package-manager/winget/returnCodes.md)
- Service runtime state can depend on trigger events. [Microsoft service trigger documentation](https://learn.microsoft.com/en-us/windows/win32/services/service-trigger-events)
- Use native Storage Sense for automatic housekeeping and expose its selected file scopes. [Microsoft Storage Sense guide](https://support.microsoft.com/en-us/windows/experience/storage-filemanagement/manage-drive-space-with-storage-sense)
- Windows supports scheme-specific AC and DC values. [Microsoft powercfg reference](https://learn.microsoft.com/en-us/windows-hardware/design/device-experiences/powercfg-command-line-options)

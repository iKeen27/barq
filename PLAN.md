# Barq delivery plan

**Status: gaming-tweaks release approved by the owner on 2026-11-30.** Apps remains the first tab. The target matrix is Windows 11 24H2 and 25H2 x64. Preserve the existing archive and current recovery formats.

| Milestone | Release scope | Acceptance |
| --- | --- | --- |
| 1 | Fixed tweak IDs and handlers, explicit Game Mode intent, replacement preset, consistent restore consent | Repeated Apply, absent original, stale state and independent restore fixtures |
| 2 | Competitive preferences, installed power plans, AC/DC PCIe, physical Ethernet, pointer precision and graphics guidance | Each option has its own eligibility, preview, effect, restart and recovery. Ethernet writes require verified local execution routing. |
| 3 | Scheduling, timer requests and SysMain experiments, display and USB troubleshooting | Use primary documentation, withhold writes for unknown targets, and distinguish stored settings from effective behavior. |
| 4 | English and Arabic packaged UI, held-handle PresentMon startup and digest-matched qualification | Run packaged regression and full qualification. Keep previous ZIP and document real-device evidence separately. |

The earlier phases below are backlog, including WinGet, cleanup, Xbox services and OBS. The approved gaming release takes precedence over their ordering.

The Ethernet follow-up adds local Apply and Restore for the four driver properties. It requires the operator at the PC, an authorized console, a verified wired route and an exact recoverable value. Remote and ambiguous routes retain manual handoff.

The Experimental follow-up adds SysMain runtime Stop and Restore without changing its startup configuration. Scheduling opens the native Performance Options panel. The scheduling DWORD presets and global timer override remain review-only pending evidence for the target Windows builds.

The Troubleshooting follow-up adds NVIDIA MPO disable and exact absent-value recovery for an identified compatible adapter. USB Selective Suspend remains guided per Microsoft's enablement recommendation.

The follow-up archive passed packaged regression, bilingual WPF checks and isolated recovery qualification on Windows 11 24H2 x64. The promoted ZIP matches the qualification digest and the prior ZIP is retained.

Follow-up device evidence used the promoted archive. A disposable Windows Sandbox guest on 24H2 verified the actual SysMain stop and running-state recovery after moving the application folder. The service startup configuration was preserved. A physical NIC preview and local handoff were verified with the output redirected to local evidence and the observed driver value unchanged. A physical NIC write and reload, a live remote-support session, effective MPO behavior after restart and Windows 11 25H2 remain unverified.

## Phase 1 — Establish a trustworthy release

| Commit | Change | Acceptance |
| --- | --- | --- |
| 01 · `chore: record reviewed source baseline` | Record the existing source and control documents. Add narrowly scoped secret/export exclusions before staging an explicit file list. | Review the staged names, preserve the existing customer ZIP and local evidence, and build successfully from a clean checkout. Verify dotenv/private keys and generated outputs stay outside Git. |
| 02 · `fix: hold verified capture binary through startup` | Bring the PresentMon capture launch in line with the verified tool launcher. | A valid fixture follows the launch path, a mismatched digest prevents launch, and all success/failure paths release handles. Exercise the packaged capture entry point separately on a supported PC before claiming gameplay validation. |
| 03 · `build: promote the qualified customer archive` | Promote the exact ZIP identified by a passing full-qualification record. Keep the previous release on promotion failure. Clarify standard and lab launch behavior in the release instructions. | An altered candidate and a mismatched record are rejected. The promoted digest equals the qualified digest and the extracted standard build opens Apps in both languages. |
| 04 · `fix: confirm game mode and power plan restoration` | Reuse the existing confirmation UI for the two direct Restore handlers. | Cancel makes no engine call and leaves recovery available. Confirm invokes exactly the selected restore in the fixture. Exercise English and Arabic. |

## Phase 2 — Make a post-format visit accountable

| Commit | Change | Acceptance |
| --- | --- | --- |
| 05 · `feat: show app installer readiness` | Show WinGet availability and source readiness from Apps, and provide Microsoft's App Installer guidance when needed. | Cover unregistered account, offline/unavailable source, unexpected source and ready state. Catalog browsing and saved-list import remain available offline. |
| 06 · `feat: record package outcomes` | Have the WinGet child write a bounded per-run result with exact package ID, action, exit codes and verified postcondition. Bind the receipt to the initiating run. | Fixtures cover success, already present, cancelled, failure, restart needed and closed console. A missing terminal result is incomplete. Mixed batches retain completed rows. |
| 07 · `feat: show and retry incomplete app operations` | Consume that receipt in Apps. Recheck installed state before an operator-selected retry. | A partially completed batch shows each result. Retry skips already satisfied operations. Closing and reopening Barq preserves access to the last receipt. |

## Phase 3 — Deliver the customer's own maintenance controls

| Commit | Change | Acceptance |
| --- | --- | --- |
| 08 · `feat: export standalone cleanup preview` | Export a current-user helper using the existing Temp inspection engine and its required files. Include a path to Windows Storage Sense for native periodic cleanup and show its file-scope choices. | Move the original Barq folder away. The helper still previews eligible Temp items and opens Storage Sense. Preview never deletes files. No unattended task is registered. |
| 09 · `feat: qualify scoped customer cleanup` | If the owner selects direct cleanup, introduce a customer-specific Apply path for explicitly selected preview items. Retain existing lab guards and protected file-identity checks. | In a disposable Windows profile, handle stale previews, changed or locked files, links, partial success and cancellation. Verify that Downloads, cloud folders and unselected items are outside scope. Recheck through the exported helper. |
| 10 · `feat: review optional xbox services` | Add a read-only view of a reviewed list of exact service names and the affected Xbox features. Display running state, startup mode, delayed start, triggers, dependencies and unknown/policy states independently. | Missing services and incomplete inspection stay unavailable for writes. A stopped trigger-start service is described accurately. Review remains available without admin privileges. |
| 11 · `feat: control one qualified xbox service` | For one owner-approved service, add separate start/stop actions with narrow elevation and recovery. Authenticate the target by fixed service identity. Show effects on the affected feature. | Test consent, denied elevation, dependents, interruption and conflicting changes. Verify the specific Xbox function before and after restore on supported Windows. A service whose behavior is unverified stays review-only. |
| 12 · `feat: export selected service controls` | Export explicit Start, Stop and Restore helpers for the qualified service. Use fixed operations and a protected elevation boundary. | Launch helpers after moving the portable app. Reject unlisted targets, changed configuration and unexpected arguments. Never run mutable per-user script content as administrator. Verify failure feedback and independent recovery. |
| 13 · `feat: support approved service startup policy` | Only if persistent behavior is selected, add a separate startup-mode choice for the qualified service. Save and verify the exact original mode, including delayed automatic when applicable. | Test restart, sign-in, policy refusal and recovery. Validate trigger configuration and dependencies are preserved, and recheck the customer feature after reboot. |

## Phase 4 — Expand system tweaks in useful increments

| Commit | Change | Acceptance |
| --- | --- | --- |
| 14 · `feat: qualify file extension visibility for customers` | Promote only the existing Explorer extension-visibility control after testing it for the agreed Windows versions. | Cover absent and explicit originals, denied access, external edits and restore after moving the app. Confirm actual Explorer behavior. Other shell options retain their existing qualification. |
| 15 · `feat: configure display timeout per power source` | Offer independent plugged-in and battery display timeouts for a supported installed plan. Show exact original values, scope and policy restrictions. | Changing AC preserves DC and vice versa. A changed active plan, unknown original or policy restriction blocks the write. Restore both selection types independently on relevant hardware. |
| 16 · `feat: export technician visit receipt` | Combine app outcomes with verified tweaks, skipped items, pending restarts and recovery entry points in a local handoff. Keep it separate from performance measurements. | A mixed visit produces an accurate receipt in either language. Check it for secrets and private device identifiers. The customer can find standalone recovery after removing the package. |

## Follow-up maintenance

| Commit | Change | Acceptance |
| --- | --- | --- |
| 17 · `fix: budget disk space for obs media imports` | Expose required bytes before import and handle insufficient space in the existing staged copy workflow. | Large and repeated references are accounted for. Simulated exhaustion preserves existing imports and leaves no published partial collection. |
| 18 · `refactor: separate packaged window smoke checks` | Move the in-window smoke harness behind its existing test entry point after the related workflows stabilize. Update the test packaging boundary as needed. | The same regression entry point validates the extracted standard ZIP, all six tabs and both languages. Normal startup has no dependency on a test-only file. |

Use the regression suite and focused tests for the affected scope per commit. At each customer release, run full qualification and promote the resulting bytes. An installed-state check, a guest test and a real customer feature check answer different questions. Track outstanding real-device checks explicitly.

## Owner decisions

1. Which Windows versions should get customer Apply actions first? Proposed target: Windows 11 Home and Pro on x64, tested on the builds actually supported.
2. Should the Xbox helpers control the current session or also persist across restarts? Proposed first scope: explicit session controls for one confirmed service, with Game Pass/Xbox functionality checked before adding persistence.
3. Should customers run cleanup themselves or have it scheduled? Proposed first scope: a manual standalone helper and opt-in native Storage Sense. An unattended Barq task would need its own approved milestone and removal path.
4. After the release and installer fixes, which customer outcome should ship first? Proposed first delivery: the standalone maintenance kit, then the next independently reversible Windows preferences.

No database or heavy runtime dependency is proposed. File deletion, publication, a new dependency or a change to an existing persistent schema requires a separate owner decision.

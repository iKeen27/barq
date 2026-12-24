# Barq repository guide

Barq is a portable Windows utility for technicians setting up a customer's PC. Apps opens first. Keep customer-selected system changes, recovery and follow-up usable after the technician removes the portable folder. Speak to the owner in plain Arabic. Write code, comments and technical documents in English. User-facing resources support English and Arabic.

## Runtime and layout

- Use Windows PowerShell 5.1, WPF and the Windows APIs already in use. The x64 launcher selects native Windows PowerShell. WinGet/App Installer is an optional account-level dependency for package operations. PresentMon 2.3.1 x64 is bundled with its license. The cleanup module loads its small native interop helper from C#.
- `Start-Barq.cmd` launches `Start-Barq.ps1`. The latter binds controls, dispatches actions and runs WPF smoke checks. `ui/Measure.xaml` defines the desktop window. Edit `ui/en.json` and `ui/ar.json` together. Preserve keyboard navigation, compact layout and RTL. Use publisher artwork documented in `ui/app-icons/SOURCES.md`.
- Root feature scripts expose the user operations. Shared collection, validation and recovery logic lives in `lib/`. `lab/` contains qualification tools and fixtures. `desktop/` holds the React and WebView2 application. Its notes are in `desktop/README.md`. Older plans and audits are in `docs/history/`.
- `Build-Barq.ps1` explicitly selects customer and lab ZIP contents. `dist/` is build output. `.verification/` is local evidence. Per-user state normally lives in `%LOCALAPPDATA%\Barq`. Recovery and local inspection files can contain device-specific information.

## Commands

Run from the repository root on Windows. The launcher opens a GUI. The two verification commands write artifacts. Full qualification also exercises isolated temporary settings. Use the extracted standard ZIP when checking customer behavior because the source tree contains lab guards.

| Purpose | Command |
| --- | --- |
| Inspect worktree | `git status --short --branch` |
| Run desktop from source | `.\Start-Barq.cmd` |
| Check app catalog without installing | `powershell.exe -NoProfile -File .\WingetCatalog.ps1 -Action Catalog` |
| Verify bundled tool without launch | `powershell.exe -NoProfile -File .\PortableTools.ps1 -Action Verify -Id PresentMon` |
| Build standard ZIP into a candidate folder | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Build-Barq.ps1 -OutputDirectory .\.verification\manual-candidate` |
| Run regression and packaged WPF checks | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Verify-Barq.ps1` |
| Qualify a candidate and generate its hash/evidence | `powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Verify-FullTweakRelease.ps1` |

Full qualification builds its own ZIP. Use the exact archive named in its passing `Qualification.json` for promotion. Rebuilding afterward produces a separate artifact. For audit-only requests, use read-only inspection and report limits. See `lab/README.md` before selecting a guest test.

## Change rules

1. Inspect Git status, the actual caller, feature entry point, recovery path and package membership before editing. Preserve local work. Implement one approved milestone per commit. Wait for explicit approval of the current plan before editing application code.
2. Preserve existing public script actions and recovery formats. Test recovery from the independent copy after moving the portable package. A change must preview the observed value, capture the original before writing, verify its result, and refuse a conflicting external change. Preserve absent values and types.
3. Keep optional changes independent. Show scope, expected effect, restart requirements and recovery. Keep elevation operation-specific. Never elevate a helper sourced from a user-writable directory. Respect service dependencies, policy, and the difference between runtime state and startup mode.
4. Keep lab-only actions inside their existing guards. Obtain explicit approval for customer deletion, machine changes during testing, file deletion, publication, external messages, spending, schema changes and heavy dependencies. Do not commit customer logs, recovery records, credentials, private keys or test media.
5. Verify package IDs, publisher provenance and binary hashes. Preserve the explicit build allowlist. Report which layer passed: static inspection, fixture, packaged UI, real Windows behavior or gameplay. Distinguish a verified setting from a measured performance improvement.

# Barq · برق

[العربية](README.ar.md)

Free, open-source Windows 11 setup and maintenance in Arabic and English. Barq is portable: extract it, use it, delete it.

**Status:** pre-release (0.9). Nothing here is signed yet, so Windows may show a warning.

## Download

[Download Barq 0.9](https://github.com/iKeen27/barq/releases/download/v0.9.0/Barq-0.9.0.zip), extract all of it to a new folder, then run `Barq.exe`. Windows 11 x64. Other versions are on the [releases page](https://github.com/iKeen27/barq/releases).

## What it does

- **Apps**: 189 programs through WinGet, starting lists per type of user, and one button that updates everything installed. Apps with personal-use or paid licenses are marked.
- **PC check**: read-only look for common setup mistakes, such as a 165 Hz monitor running at 60 Hz, memory below its rated speed, missing drivers or a monitor plugged into the motherboard. It includes a BIOS guide with the setting name per board maker.
- **Tweaks**: 107 settings that Barq applies and undoes itself, each with a preview, a saved original and its result in the same row. Entries that only open a Windows page are listed separately. It can also remove bundled Windows apps for the current account.
- **Maintenance**: see what can be removed before removing it, choose what starts with Windows, and fix common problems step by step.
- **Tests**: compare frame times before and after a change with Intel PresentMon.
- **Client report**: print or save what was done, with undo instructions.

Barq does not promise higher FPS. It shows what changed and lets you measure it.

## Before you change anything

Barq changes Windows settings only after you confirm. Some changes need administrator approval or a restart. Create a restore point first on a PC you cannot afford to reinstall. Barq sends no telemetry.

## Build

```powershell
.\desktop\Build-Desktop.ps1 -OutputDirectory .\.verification\desktop-candidate
```

You need Windows 11 x64, the .NET 10 SDK and Node.js 24. See [desktop/README.md](desktop/README.md) for the offline package.

## Remove Barq

Undo the changes you no longer want from inside Barq, then delete its folder. `%LOCALAPPDATA%\Barq` holds preferences, reports and the saved originals. Delete it only when you no longer need to undo anything.

## Community

[Discord](https://discord.gg/sZvmJPQEXq) · [TikTok](https://www.tiktok.com/@ikeen0x) · [X](https://x.com/ikeen__)

## More

[Full guide](docs/GUIDE.md) · [Roadmap](PLAN.md) · [License: MIT](LICENSE.txt) · [Third-party notices](THIRD-PARTY-NOTICES.md)

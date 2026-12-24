# Barq · برق

[العربية](README.ar.md)

Free, open-source Windows 11 setup and maintenance in Arabic and English. Barq is portable: extract it, use it, delete it.

**Status:** pre-release (0.9). Nothing here is signed yet, so Windows may show a warning.

## What it does

- **Apps**: install a list of programs through WinGet, one after another without installer windows.
- **Tweaks**: Windows settings with a preview, a saved original and an undo. Entries that only open a Windows page are listed separately.
- **Maintenance**: review and delete old temporary files, inspect startup items, run Windows repair tools.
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

## More

[Full guide](docs/GUIDE.md) · [Roadmap](PLAN.md) · [License: MIT](LICENSE.txt) · [Third-party notices](THIRD-PARTY-NOTICES.md)

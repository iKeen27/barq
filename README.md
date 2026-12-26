<p align="center">
  <a href="https://github.com/iKeen27/barq/releases/download/v0.9.1/Barq-0.9.1.zip"><img src="docs/images/banner.webp" alt="Barq: set up, tune and maintain Windows 11, and undo what you change" width="100%"></a>
</p>

<p align="center">
  <a href="https://github.com/iKeen27/barq/releases"><img src="https://img.shields.io/github/v/release/iKeen27/barq?include_prereleases&style=flat-square&label=release&color=FFD43B&labelColor=17181b" alt="Latest release"></a>
  <a href="https://github.com/iKeen27/barq/actions/workflows/ci.yml"><img src="https://img.shields.io/github/actions/workflow/status/iKeen27/barq/ci.yml?branch=master&style=flat-square&label=checks&labelColor=17181b" alt="Automated checks"></a>
  <img src="https://img.shields.io/badge/Windows%2011-x64-FFD43B?style=flat-square&labelColor=17181b" alt="Windows 11 x64">
  <a href="LICENSE.txt"><img src="https://img.shields.io/github/license/iKeen27/barq?style=flat-square&color=FFD43B&labelColor=17181b" alt="MIT license"></a>
  <a href="https://discord.gg/sZvmJPQEXq"><img src="https://img.shields.io/badge/Discord-The%20Hive-5865F2?style=flat-square&logo=discord&logoColor=white&labelColor=17181b" alt="Discord"></a>
</p>

<h3 align="center">
  <a href="https://github.com/iKeen27/barq/releases/download/v0.9.1/Barq-0.9.1.zip">Download Barq 0.9.1</a> ·
  <a href="#features">Features</a> ·
  <a href="#how-a-tweak-works">Safety</a> ·
  <a href="#questions">Questions</a> ·
  <a href="README.ar.md">العربية</a>
</h3>

Barq is a free Windows 11 tool that installs your apps, finds setup mistakes, applies tweaks and cleans up. It works in English and Arabic and needs no installation.

## Get started

1. [Download the ZIP](https://github.com/iKeen27/barq/releases/download/v0.9.1/Barq-0.9.1.zip) and extract all of it to a new folder.
2. Run `Barq.exe`.
3. Press **Restore point** in the sidebar before you change anything.

> [!NOTE]
> This is an early version and is not signed yet, so Windows may show a warning on first launch. Each [release](https://github.com/iKeen27/barq/releases) lists the SHA-256 of its ZIP so you can check your copy.

## Features

| Section | What it does |
|---|---|
| **Apps** | 189 programs through WinGet, starting lists per type of user, and one button that updates everything. Paid and personal-use licenses are marked. |
| **PC check** | Finds mistakes such as a 165 Hz monitor running at 60 Hz, memory below its rated speed or missing drivers. Read-only, with a BIOS guide per board maker. |
| **Tweaks** | 107 settings for games, privacy, services and scheduled tasks. Barq applies each one and can undo it. |
| **Cleanup and maintenance** | See what can go before you delete it, choose what starts with Windows, and fix common problems step by step. |
| **Windows Update** | Leave it on, delay it or turn it off, then go back when you want. |
| **Tests** | Compare frame times before and after a change with Intel PresentMon. |
| **Client report** | Print or save what was done, with undo instructions. |

## Screenshots

<table>
  <tr>
    <td width="50%"><img src="docs/images/check-en.webp" alt="PC check listing a wrong refresh rate, slow memory and missing drivers"><br><b>PC check</b>: what is wrong, and where to fix it</td>
    <td width="50%"><img src="docs/images/tweaks-en.webp" alt="Tweaks page with goals and an Apply button in every row"><br><b>Tweaks</b>: start from a goal, apply one by one or together</td>
  </tr>
  <tr>
    <td><img src="docs/images/apps-en.webp" alt="App catalog with categories and starting lists"><br><b>Apps</b>: pick a list and install it in one go</td>
    <td><img src="docs/images/fix-en.webp" alt="Step-by-step fixes for a slow PC"><br><b>Fix a problem</b>: start with the easiest step</td>
  </tr>
</table>

<sub>Screenshots use sample data.</sub>

## How a tweak works

```mermaid
flowchart LR
  A[Show the<br>current value] --> B[You<br>confirm] --> C[Save the<br>original] --> D[Apply] --> E[Read it back<br>and verify]
  E -. any time .-> F[Undo]
```

- Nothing changes until you confirm.
- If something else changed the setting later, Barq refuses to overwrite it.
- Administrator approval is asked for the action that needs it, not for the whole app.
- Barq sends no telemetry.

## Questions

<details>
<summary><b>Will it raise my FPS?</b></summary><br>

Barq does not promise that. The biggest gains usually come from the monitor refresh rate, the memory profile (XMP) and drivers, which PC check looks for. Use Tests to measure the rest on your own PC.
</details>

<details>
<summary><b>Why does Windows warn me?</b></summary><br>

The build is not digitally signed. Download it only from this repository and compare the SHA-256 on the release page.
</details>

<details>
<summary><b>How do I remove Barq?</b></summary><br>

Undo the changes you no longer want from inside Barq, then delete its folder. `%LOCALAPPDATA%\Barq` holds preferences, reports and the saved originals. Delete it only when you no longer need to undo anything.
</details>

<details>
<summary><b>Does it work on Windows 10?</b></summary><br>

Barq is built and tested for Windows 11 x64 only.
</details>

## Build from source

You need Windows 11 x64, the .NET 10 SDK and Node.js 24.

```powershell
.\desktop\Build-Desktop.ps1 -OutputDirectory .\.verification\desktop-candidate
```

See [desktop/README.md](desktop/README.md) for the offline package, the [full guide](docs/GUIDE.md) and the [roadmap](PLAN.md).

## Community

Questions and ideas: [Discord](https://discord.gg/sZvmJPQEXq). Bugs: [open an issue](https://github.com/iKeen27/barq/issues/new/choose). Follow [TikTok](https://www.tiktok.com/@ikeen0x) and [X](https://x.com/ikeen__). If Barq helped you, a star helps others find it.

## License

[MIT](LICENSE.txt). Bundled components are listed in [third-party notices](THIRD-PARTY-NOTICES.md).

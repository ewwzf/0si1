<div align="center">

<img src="docs/assets/banner.svg" alt="0SI1 · Installer Studio" width="100%" />

# 0SI1 · Installer Studio

**Put your software into a single `.exe`.** — A visual Windows installer builder for indie developers

[![CI](https://github.com/ewwzf/0si1/actions/workflows/ci.yml/badge.svg)](https://github.com/ewwzf/0si1/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/ewwzf/0si1?sort=semver&color=3B82F6)](https://github.com/ewwzf/0si1/releases)
[![License: AGPL-3.0](https://img.shields.io/badge/License-AGPL--3.0-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-Windows%2010%20%2F%2011-0078D6.svg)](#)
[![Electron](https://img.shields.io/badge/Electron-33-47848F.svg?logo=electron&logoColor=white)](#)
[![.NET Framework](https://img.shields.io/badge/.NET%20Framework-4.x-512BD4.svg)](#)

[简体中文](README.md) · **English**

</div>

---

## Overview

0SI1 (Installer Studio) is a visual packaging tool for Windows installers. In a desktop app you configure product identity, artwork and install steps, preview the installer UI in real time, and generate a **real, runnable** `.exe` setup.

No NSIS, Inno Setup or WiX required: the build pipeline invokes the .NET Framework compiler (`csc.exe`) that ships with Windows and embeds your program folder, cover art, logo, uninstaller and optional updater into a single setup executable. The generated installer is a custom-drawn WinForms app with HiDPI support, rounded window corners, silent install, ZIP64 large files, external payload parts, Authenticode code signing and auto-update.

> Built for indie developers and small teams who want a Windows installer that does not look like the default wizard — without writing a single script.

## Screenshots

<table>
  <tr>
    <td width="50%"><img src="docs/screenshots/appearance.png" alt="Appearance panel with live preview" /></td>
    <td width="50%"><img src="docs/screenshots/appearance-ice.png" alt="Ice theme with wide 110% scaling" /></td>
  </tr>
  <tr>
    <td width="50%"><img src="docs/screenshots/flow.png" alt="Install flow settings" /></td>
    <td width="50%"><img src="docs/screenshots/build.png" alt="Build & release settings" /></td>
  </tr>
</table>

## Features

- **Visual configuration & live preview** — four sections (Basics, Appearance, Flow, Build); preview welcome page, license dialog, progress and finish states, or walk through a simulated install. Saved as `.installer.json` with an auto-saved local draft.
- **Appearance customization** — 4 theme presets (Gold, Ice, Jade, Sand); window size presets (Compact 972×621, Standard 1080×690, Wide 1188×759) plus 80%–120% custom scaling; window corner radius, button radius, logo size and install panel background colour; full-bleed cover, transparent logo, font and copy.
- **Install flow** — license agreement, changeable install directory, custom options panel (desktop / quick launch / Start menu / auto-start), per-user (no UAC) or per-machine (`requireAdministrator`) scope, generated `uninstall.exe` registered in Windows *Apps & features*.
- **Real build pipeline** — streaming ZIP64 writer with zero third-party dependencies (> 4 GB single file, > 65535 entries); payload modes `auto` / `embedded` / `external` with configurable part size; SHA-256 Authenticode signing via `signtool.exe` or PowerShell fallback; optional auto-updater with `latest.json` and file-level incremental patch.
- **Silent & automatable** — `setup.exe /S /D=C:\Apps\MyApp`, `uninstall.exe /S`, `updater.exe /S`; the pipeline can be driven from CLI (`node scripts/test-build.js` + env vars) for CI.

## How it works

```mermaid
flowchart LR
  subgraph Client["0SI1 client (Electron)"]
    UI["Visual config + live preview"] --> CFG["project model"]
  end
  CFG --> PIPE["lib/build.js pipeline"]
  PIPE --> ZIP["ZIP64 streaming payload.zip"]
  ZIP --> MODE{"Payload mode"}
  MODE -->|"Embed"| CSC["csc.exe compiles setup.exe"]
  MODE -->|"External parts"| PARTS["*.payload.001 …"]
  PARTS --> CSC
  CSC --> SIGN["Authenticode SHA-256 signing"]
  SIGN --> OUT["setup.exe + latest.json + patch"]
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for module responsibilities, security model, runtime flows and the update protocol (Chinese).

## Quick start

Requirements: Windows 10 / 11 x64, Node.js 18+ (for the client). Building an installer needs only the .NET Framework 4.x that ships with Windows.

```powershell
git clone https://github.com/ewwzf/0si1.git
cd 0si1
npm install
npm start          # launch the client (a demo project is preloaded)
npm test           # CLI build of the demo installer → build/demo/
npm run check      # node --check on all JS files
npm run dist       # package the 0SI1 client itself with electron-builder
```

Silent install example:

```powershell
"2026_12_16_yunque_1.9.70_nova_studio_setup.exe" /S /D=C:\Apps\Yunque
```

## Documentation

| Document | Content |
| --- | --- |
| [User Guide](docs/USER-GUIDE.md) | End-to-end walkthrough, signing, auto-update, silent flags, troubleshooting (Chinese) |
| [Architecture](docs/ARCHITECTURE.md) | Processes, modules, security model, build pipeline, installer runtime, update protocol (Chinese) |
| [Project File Reference](docs/PROJECT-FILE.md) | Every field of `.installer.json` with defaults and ranges (Chinese) |
| [Development Guide](docs/DEVELOPMENT.md) | Local setup, scripts, tests, template debugging, release process (Chinese) |
| [Roadmap](docs/ROADMAP.md) · [FAQ](docs/FAQ.md) · [Changelog](CHANGELOG.md) | Plans, common questions, version history (Chinese) |
| [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) | How to contribute and report vulnerabilities (Chinese) |

## Known limitations

- SmartScreen reputation cannot be guaranteed by code; a self-signed certificate only validates the chain.
- Incremental updates are file-level diffs, not binary deltas.
- External payload parts are byte-split ZIP volumes and must be distributed together with the generated setup executable.
- Project files store asset **paths**; moving or deleting source images requires reselecting them.
- File associations, Windows services and localized installer UIs are not built in yet.
- The build requires the Windows .NET Framework compiler; on Linux/macOS you can read the source but cannot produce installers.

## License

Licensed under the [GNU Affero General Public License v3.0](LICENSE), © ElvinWang.

You are free to use, modify and distribute this project under the terms of AGPL-3.0: if you distribute a modified version or offer it as a network service, you must release the corresponding source under the same license; keep the original copyright and license notices; the software is provided "as is", without warranty of any kind.
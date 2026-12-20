<h1 align="center">🐦‍⬛ Magpie</h1>

<p align="center">
  <strong>Copy freely. Everything is saved.</strong>
</p>

<p align="center">
  A fast, searchable clipboard manager for macOS.<br>
  Never lose a copy again.
</p>

<p align="center">
  <a href="https://github.com/Good-Feels/magpie/releases/latest">
    <img src="https://img.shields.io/github/v/release/Good-Feels/magpie?style=flat-square" alt="Latest Release">
  </a>
  <img src="https://img.shields.io/badge/macOS-13%2B-blue?style=flat-square" alt="macOS 13+">
  <img src="https://img.shields.io/badge/Swift-5.9-orange?style=flat-square" alt="Swift 5.9">
  <a href="LICENSE">
    <img src="https://img.shields.io/github/license/Good-Feels/magpie?style=flat-square" alt="License">
  </a>
</p>

---

## The Problem

You have something important on your clipboard. Now you need to copy something else. Do you paste first? Open a scratch file? Panic?

**Magpie fixes this.** It silently saves everything you copy, so you can always go back and find it. Like a magpie collecting shiny things — nothing is ever lost.

## Screenshots

[Clipboard history](docs/assets/screenshots/history.png) · [Search](docs/assets/screenshots/search.png) · [Settings](docs/assets/screenshots/settings.png)

<!-- Uncomment when screenshots are added:
<p align="center">
  <img src="assets/screenshots/clipboard-history.png" alt="Clipboard History" width="360">
  &nbsp;&nbsp;
  <img src="assets/screenshots/search.png" alt="Search" width="360">
</p>

<p align="center">
  <img src="assets/screenshots/settings.png" alt="Settings" width="420">
</p>
-->

## Features

- **Instant search** — Find any clip you've ever copied. No more "I know I copied that..."
- **Rich content** — Text, images, rich text, and file paths are all captured
- **Source app tracking** — See which app each clip came from, with its icon
- **Named pins** — Give a favorite a searchable name without changing what gets copied
- **Smart links** — See the domain and search saved page titles. A manual title request contacts the site.
- **App exclusions** — Exclude password managers and other sensitive apps
- **Local storage** — Search the SQLite history from the menu bar
- **Auto-updates** — Direct downloads update automatically via Sparkle
- **Private** — Clipboard history is stored on your Mac. Optional anonymous usage metrics, no Magpie account
- **MCP clipboard history** — Let Claude Desktop, ChatGPT, and other MCP clients search and read your clipboard history

## Install

### Mac App Store

We submitted Magpie – Clipboard History 1.0.23 to Apple for review. The [direct download](https://github.com/Good-Feels/magpie/releases/latest) is available now. If you already use that edition, choose **Settings → General → Check for Updates Now**.

### Download (Direct)

1. Download `Magpie.dmg` from the [latest release](https://github.com/Good-Feels/magpie/releases/latest)
2. Open the DMG and drag **Magpie** to your Applications folder
3. Launch Magpie — it appears in your menu bar (no Dock icon)
4. The direct download version includes automatic updates via Sparkle

### Build from Source

```bash
git clone https://github.com/Good-Feels/magpie.git
cd magpie
./run.sh
```

Requires Xcode 15+ and macOS 13+.

## Usage

[Open the user guide and interactive example](https://good-feels.github.io/magpie/guide.html). Starting with 1.0.23, Control–Command–V opens history. You can change it in Settings → Shortcuts.

| Action | How |
|--------|-----|
| Open history | Press **⌃⌘V** (Control–Command–V) or click the menu bar icon. Customize it under Settings → Shortcuts. |
| Search | Just start typing — the search bar auto-focuses |
| Select a result | Use ↑ and ↓. Esc closes history. |
| Copy a clip | Click any item or press ⌘Return |
| Paste into the previous app | Press Return with direct paste allowed in Settings → Shortcuts. Otherwise Return copies. |
| Name a favorite | Right-click → Name Pin. Rename Pin also lets you remove the name. |
| Find a link | Search by address or title. Right-click an eligible HTTPS link → Fetch Page Title to contact that site. |
| Pin a clip | Right-click → Pin |
| Delete a clip | Right-click → Delete |
| Settings | Click the ⚙ gear icon in the popover footer |
| Quit | Click "Quit" in the popover footer |

Choose **Settings → General → History → Unlimited** to keep more than 1,000 clips. Older clips load as you scroll, and search covers all saved history.

## Connect an AI Client

Turn on **Allow access to clipboard history** in **Magpie → Settings → MCP**. Connected assistants can then search and read clips across your history, including new clips. See the [MCP setup guide](docs/MCP.md) for Claude Desktop, ChatGPT via OpenAI Secure MCP Tunnel, Claude Code, and Codex.

## Tech Stack

- **Swift + SwiftUI** — Native macOS, no Electron
- **SQLite via [GRDB](https://github.com/groue/GRDB.swift)** — Fast, reliable local storage
- **NSStatusItem + NSPopover** — Proper menu bar integration
- **[Sparkle](https://sparkle-project.org)** — Auto-updates for direct distribution
- **SMAppService + launchd** — Launch at login and recovery after forced system termination
- **App Sandbox** — Mac App Store compatible

## Project Structure

```
├── Package.swift                    # Root package (app + keeper executables)
├── ClipboardEngine/                 # Core logic (local Swift package)
│   └── Sources/ClipboardEngine/
│       ├── Models/ClipItem.swift    # Data model
│       ├── Monitoring/              # Clipboard polling + app resolver
│       └── Storage/                 # SQLite via GRDB
├── Magpie/                          # App target
│   ├── App/                         # AppDelegate, AppState, entry point
│   ├── Views/                       # SwiftUI views
│   ├── Services/                    # Launch at login, exclusions, updater
│   └── Magpie.entitlements          # App Sandbox for MAS compatibility
├── MagpieKeeper/                    # launchd recovery agent executable
├── MagpieKeeperCore/                # Testable recovery state and rules
├── Support/                         # Embedded launch-agent property list
├── run.sh                           # Build & run for development
└── scripts/build-release.sh         # Build signed DMG for distribution
```

## Roadmap

- [x] Global keyboard shortcut to toggle history
- [x] First-launch onboarding and clipboard permission guidance
- [x] Signed/notarized direct release pipeline (DMG + appcast)
- [x] Keyboard navigation and direct paste into the previous app
- [x] Named pins and searchable link titles
- [x] Sparkle auto-updates (direct download)
- [x] [Mac App Store submission](docs/app-store.md)
- [ ] CLI (`magpie list`, `magpie search`, `magpie copy`)
- [ ] Fill-in templates

## License

MIT License. See [LICENSE](LICENSE) for details.

---

<p align="center">
  Made with ❤️ by <a href="https://github.com/Good-Feels">Good Feels</a>
  <br>
  Built with OpenAI Codex
</p>

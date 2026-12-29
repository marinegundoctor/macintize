# macintize

[![Latest Release](https://img.shields.io/github/v/release/marinegundoctor/macintize?style=flat-square)](https://github.com/marinegundoctor/macintize/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)
[![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black?style=flat-square&logo=apple)](https://github.com/marinegundoctor/macintize)
[![Apple Silicon](https://img.shields.io/badge/arch-arm64-informational?style=flat-square)](https://github.com/marinegundoctor/macintize)
[![Zero Dependencies](https://img.shields.io/badge/dependencies-0-brightgreen?style=flat-square)](Package.swift)

A fast, open-source macOS app cleaner, uninstaller, and system maintenance utility built from scratch in **Swift 6** for **Apple Silicon (`arm64`)** and **macOS 26+**.

Created as a modern, actively maintained alternative to older cleaners (like Pearcleaner and AppCleaner), **macintize** focuses on speed, safety, and auditability using **100% original code, no third-party dependencies, and no Apple private frameworks**. MIT license.

<p align="center">
  <img src="docs/images/disk-sunburst.png" alt="macintize Disk Space Visualizer Sunburst scanning 2.1M+ files in under 20 seconds" width="880">
</p>

## Install

### Homebrew (Recommended)

```zsh
brew install --cask marinegundoctor/tap/macintize
```

This installs both `macintize.app` and the `macintize` CLI tool on your `PATH`.

### Direct Download

Download `macintize-<version>-arm64.dmg` (or `.zip` and `SHA256SUMS.txt`) from the [Latest Release](https://github.com/marinegundoctor/macintize/releases/latest), then drag `macintize.app` into `/Applications`.

### First-Launch Note (Gatekeeper)

Builds are currently **ad-hoc signed** while Apple Developer Program verification is pending, so macOS Gatekeeper will quarantine downloaded copies. After installing, clear the quarantine attribute once in Terminal:

```zsh
xattr -cr /Applications/macintize.app
```

*(Alternatively, try opening `macintize` once, then click **Open Anyway** in **System Settings → Privacy & Security**.)*

Notarized Developer ID builds with `SMAppService` LaunchDaemon XPC support will follow once Apple Developer verification completes.

**If the dot fails to turn green after an update (Ad-Hoc Builds):** Because ad-hoc builds have no Developer ID Team certificate, macOS ties Full Disk Access to each build's individual code hash. If macintize still shows **Limited Access** even though it is toggled ON in **System Settings → Privacy & Security → Full Disk Access**, select the existing `macintize` row, click **`−`** to remove it, click **`+`** to re-add `/Applications/macintize.app`, and accept **Quit & Reopen**. *(Developer ID builds will preserve permissions automatically across updates.)*

## Features

- **Summary Dashboard (Home):** Landing page tracking disk space reclaimed across Today, 7 Days, 30 Days, and All Time, with category breakdowns and recent activity from local action logs (`⌘1`).
- **Applications & Related-File Inspector:** Concurrent app inventory with filters (Direct, App Store, Homebrew, running state, architecture, allocated disk size), drag-and-drop `.app` inspection, and three matching modes (`Strict`, `Balanced`, `Deep`) using delimiter-aware bundle ID matching, `Security.framework` entitlement extraction, and O(1) sandbox container metadata indexing (`⌘2`).
- **Graphical Disk Space Visualizer:** Fast concurrent POSIX scanner (hardlink-deduplicated, symlink/mount safe) with interactive **Sunburst** rings, **Squarified Treemap**, **Top 50 Largest Files**, breadcrumb drill-down, Quick Look preview, Reveal in Finder, drag-and-drop folder scanning, **built-in compression** (right-click any file/folder for ZIP via `ditto`/`zip`, Apple Archive `LZFSE`/`LZMA`/`LZ4` via `aa`, or `tar.xz`/`tar.gz` — keep or safely trash original with optional default settings), and full `PathSafetyPolicy` / Trash / Undo History / Summary integration (`⌘4`).
- **Safe Trash & Undo History:** Moves user-writable items directly as the current user (never creating root-owned folders in `~/.Trash`), groups removals into `~/.Trash/macintize-<App>-<Timestamp>/`, and records every batch in `~/Library/Application Support/com.margun.macintize/undo-ledger.json` for one-click restoration.
- **Orphaned Library Scanner:** Awaits the complete installed app inventory (including system apps and embedded helpers/login items) before evaluating reverse-DNS entries (including modern TLDs like `company.*` and `ai.*`) in user `Library` folders, plus an opt-in **Deep scan (named folders)** toggle for plain app-named leftovers, **Select All** / **Select None** controls, and live selected-size totals.
- **Universal Binary Thinner:** Pure-Swift `FAT_MAGIC` / `FAT_MAGIC_64` parser with overflow-safe bounds checks, **dry-run multi-select batch thinning** (single administrator prompt for all protected apps in a batch + live progress & stop support), 1 MB streamed slice extraction, atomic replacement preserving POSIX permissions, and optional ad-hoc re-signing.
- **Opt-In Update Notifier & Reminder:** Zero-dependency GitHub Releases update checker (off by default; opt-in during setup, via the dismissible 30-day reminder / **"Stop Bugging Me"** prompt, or in Settings, plus manual **macintize → Check for Updates…**) with 1-click Homebrew upgrade command copy and direct DMG download. Never auto-downloads or auto-installs.
- **Developer Caches Impact & Subfolder Inspector:** Scans Xcode (`DerivedData`, `Archives`, `iOS DeviceSupport`, Simulator caches), SwiftPM, CocoaPods, npm, pnpm, Yarn, Bun, Cargo, Go, pip, uv, Gradle, and Homebrew downloads—with re-download impact badges, detailed `ⓘ` popovers, explicit **Caution** warnings for non-rebuildable `Xcode — Archives`, and a **Subfolders** sheet featuring modified ages, **"Select > 90 Days Old"**, and selective trashing.
- **On-Device & BYOK AI Storage Advisor (Opt-In):** Strictly on-demand, read-only, metadata-only analysis powered by **Apple Intelligence (On-Device `FoundationModels`)** with zero API key or network call—or your own Keychain-stored API key across **12 providers** (**Google Gemini**, **OpenAI GPT-6**, **Anthropic Claude 5.x**, **Perplexity Orchestrator API**, **OpenRouter**, **Groq**, **Together AI**, **Mistral AI**, **DeepInfra**, **Local Server (Ollama / LM Studio / MLX)**, and **Custom OpenAI-Compatible** HTTPS endpoints). Includes live **Fetch Models**, clickable API-key portal links, automatic `/Users/<username>` redaction, and payload preview.
- **Built-In Help Center, Light Mode Contrast & Diagnostic Logs:** Searchable in-app Help (`⌘?`) linked to the illustrated [User Guide](docs/USER_GUIDE.md), darkened Light Mode text/card contrast with a bounded **Text Size** slider, and a PII-aware rotating **Activity & Diagnostic Log** (`⌥⌘L`) with `Off` / `Brief` / `Verbose` modes and unclean-exit tracking.
- **What's New & Customizable Sidebar Brand Card:** Shows a crisp **"What's New"** summary after each upgrade (and from the app/`Help` menus), plus a customizable macintize brand card in the sidebar footer (click action configurable via right-click or Settings → General).
- **Launch Services Manager (Background Services):** Split-pane inspector showing friendly app/vendor names, real `.app` icons, plain-English role summaries, scope badges (`My Account`, `All Users`, `System-Wide`), Pause/Resume for user agents, broken-target filtering, Ask AI, and collapsible Technical Details (`⌘8`).
- **Grooper — Chromium Tab Groups & Bookmarks (`⌥⌘G`):** Toggleable tab that bulk-manages Chromium Saved Tab Groups directly via `Sync Data/LevelDB` (Chrome, Brave, Edge, Arc, Comet, Vivaldi, Chromium) with proper Chrome Sync tombstones, duplicate group/tab detection (intra-group & optional scoped cross-group dedupe), live browser-state tracking with one-click Quit alerts, enhanced Bookmarks editing/moving/deduping with MD5 checksum recalculation, and automatic timestamped Backup & 1-Click Restore. Hides uninstalled browser leftovers by default (optional toggle when leftovers exist).
- **Third-Party Installer Receipts:** Uses documented `/usr/sbin/pkgutil` to inspect installed file lists and forget receipts.
- **Homebrew Apps:** Lists formulae/casks and outdated versions, runs upgrade/uninstall/cleanup, and manages an optional daily auto-update LaunchAgent (`com.margun.macintize.brew-autoupdate`) logging to `~/Library/Logs/macintize/brew-autoupdate.log` (`⌘3`).
- **Trash Watcher (Sentinel) & Finder Extension:** Optional `FSEvents` agent watching `~/.Trash` for removed `.app` bundles and a sandboxed Finder Sync context menu extension (`Uninstall with macintize`) using percent-encoded `macintize://inspect?path=...` deep links.
- **Full CLI (`macintize`):** Scriptable command-line interface with `--dry-run`, `--yes`, and `--json` support.

## Screenshots

| Applications (1-Line Descriptions & Ask AI) | Homebrew Apps Inspector, Dependencies & Zap |
| :---: | :---: |
| ![Applications](docs/images/applications.png) | ![Homebrew Apps Inspector](docs/images/homebrew-manager.png) |
| **Cushion-Shaded Treemap** | **Top 50 Largest Files & File Inspector** |
| ![Disk Space Treemap](docs/images/disk-treemap.png) | ![Top 50 Files and File Inspector](docs/images/disk-largest-files.png) |
| **Universal Binary Thinner (Batch Dry-Run)** | **Developer & Build Caches** |
| ![Universal Thinner](docs/images/universal-thinner.png) | ![Developer Caches](docs/images/developer-caches.png) |
| **Orphaned Library Files (Deep Scan)** | **Grooper (Tab Groups & Bookmarks)** |
| ![Orphaned Library Files](docs/images/orphaned-files.png) | ![Grooper Tab Groups Manager](docs/images/grooper-tab-groups.png) |
| **Safe Trash & Undo History** | **Launch Services Manager** |
| ![Undo History](docs/images/undo-history.png) | ![Launch Services](docs/images/launch-services.png) |

### AI Storage Advisor: On-Device vs. Cloud Comparison
Same folder (`~/Library/Caches/org.swift.swiftpm`), analyzed with **Apple Intelligence (On-Device, free & 100% local)** versus a cloud model (**DeepInfra · Llama-4-Scout**):

| On-Device Apple Intelligence (Free · Local) | Cloud Model (DeepInfra · Llama-4-Scout) |
| :---: | :---: |
| ![AI Advisor On-Device Apple Intelligence](docs/images/ai-advisor-apple-intelligence.png) | ![AI Advisor Cloud Model](docs/images/ai-advisor-cloud.png) |

<details>
<summary>More Screenshots (Safety Guardrail, AI Settings, Receipts, CLI & Guided Tour)</summary>

| Shared-Folder Safety Guardrail | AI Advisor Settings |
| :---: | :---: |
| ![AI Advisor Shared-Folder Safety Guardrail](docs/images/ai-advisor-safety.png) | ![AI Advisor Settings](docs/images/settings-ai-advisor.png) |

![Third-Party Installer Receipts](docs/images/installer-receipts.png)

![macintize CLI](docs/images/cli-usage.png)

![Guided Tour](docs/images/guided-tour.png)

</details>

## Security Architecture

- **No Shell Command Strings:** All subprocess calls execute binaries directly via argument arrays (`SubprocessRunner`), draining stdout and stderr concurrently before waiting for exit to avoid 64 KB pipe-buffer deadlocks.
- **Structured Privileged Operations:** Both the `SMAppService` XPC daemon (`com.margun.macintize.helper`) and local authorized runner (`com.margun.macintize.privileged-runner`) accept only typed JSON `PrivilegedOperationRequest` values — never arbitrary shell commands.
- **No Request/Response Temp-File Races:** The local authorized runner receives payloads inline via `--request-base64` (or a SHA-256-verified `0600` manifest for oversized batches), validates caller UID/GID against `getuid()`/`getgid()` and `getpwuid`, and returns JSON directly over `stdout`.
- **Kernel `audit_token_t` XPC Verification:** XPC connections are verified using `audit_token_t` and a strict designated requirement (`anchor apple generic`, bundle ID, and Team ID automatically derived from the running binary's own Apple-anchored code signature via `SecCodeCopySelf`). Ad-hoc/unsigned builds fail closed.
- **Blocked Privileged Restores:** Privileged Trash restores cannot write into system autostart or privileged binary directories (`/Library/LaunchDaemons/`, `/Library/LaunchAgents/`, `/Library/PrivilegedHelperTools/`, `/usr/local/bin/`).
- **No Plaintext Password Caching or Broadcasts:** Zero Keychain sudo password storage and zero `DistributedNotificationCenter` password IPC.
- **Hardened Path Safety Policy:** Checks `lstat`, canonical parent `realpath`, SIP `UF_RESTRICTED` flags, OS/root trees, and personal user directories (`~/Desktop`, `~/Documents`, `~/Downloads`, `~/.ssh`, Keychains, Mail, Messages, Photos). `MachOThinner` refuses symlinks and validates every candidate binary stays within the `.app` bundle.

## Requirements

- macOS 26.0 or newer
- Apple Silicon (`arm64`)
- Xcode 26+ (Swift 6.0+)

## Building & Testing

### Swift Package & Unit Tests
```zsh
swift test
swift build -c release
```

### Full macOS App Bundle (Local Ad-Hoc Signing)
By default, `macintize.xcodeproj` uses `Config/Local.xcconfig` so it builds and ad-hoc signs all targets cleanly without requiring a paid Apple Developer account:

```zsh
xcodebuild -project macintize.xcodeproj -scheme macintize -configuration Release -xcconfig Config/Local.xcconfig build
```

### Switching to Developer ID Signing
Once your Apple Developer account is active:
1. Set `DEVELOPMENT_TEAM = YOUR_TEAM_ID` in `Config/LocalOverrides.xcconfig` (git-ignored) or `Config/DeveloperID.xcconfig`.
2. Switch the project's base configuration reference from `Config/Local.xcconfig` to `Config/DeveloperID.xcconfig`.

Both `macintize.app` and `com.margun.macintize.helper` automatically derive the expected Team ID from their Apple-anchored code signatures via `SecCodeCopySelf` — no manual `Info.plist` Team ID key is required.

## CLI Usage

```zsh
macintize apps [--json]
macintize inspect <app-path-or-name> [--sensitivity strict|balanced|deep] [--json]
macintize uninstall <app-path-or-name> [--app-only] [--dry-run] [--yes] [--json]
macintize orphans [--remove] [--dry-run] [--yes] [--json]
macintize thin <app-path> [--dry-run] [--resign] [--yes] [--json]
macintize caches [--clean <tool|all>] [--dry-run] [--yes] [--json]
macintize services [--broken-only] [--json]
macintize receipts [--inspect <package-id>] [--json]
macintize undo [--list | --restore <batch-id>] [--json]
macintize space [path] [--top <n>] [--json]
macintize doctor [--json]
```

## Documentation & Roadmap

- Illustrated [User Guide](docs/USER_GUIDE.md) (also built into the app via **`Help → macintize Help`**, `⌘?`)
- [ROADMAP.md](ROADMAP.md) for planned features and notarized Developer ID releases

## Contributing

Contributions, bug reports, and feature requests are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) to get started.

## License

MIT License — `Copyright (c) 2026 Margun`. See [LICENSE](LICENSE).

## Bundle Identifiers

| Component | Identifier |
| :--- | :--- |
| Main App | `com.margun.macintize` |
| Finder Extension | `com.margun.macintize.finder-extension` |
| Privileged XPC Helper | `com.margun.macintize.helper` |
| Local Privileged Runner | `com.margun.macintize.privileged-runner` |
| Trash Watcher Agent | `com.margun.macintize.sentinel` |
| Homebrew Auto-Update Agent | `com.margun.macintize.brew-autoupdate` |
| URL Scheme | `macintize://` |
| CLI Symlink | `/usr/local/bin/macintize` |

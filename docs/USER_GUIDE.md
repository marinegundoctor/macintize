# macintize User Guide

Welcome to the illustrated **macintize** user guide for **Apple Silicon (`arm64`)** and **macOS 26+**.

You can also open the searchable built-in Help Center anytime inside the app via **`Help → macintize Help`** (`⌘?`).

---

## Table of Contents

1. [Installation & Permissions](#installation--permissions)
2. [Summary Dashboard](#summary-dashboard)
3. [Applications & Match Modes](#applications--match-modes)
4. [Disk Space Visualizer](#disk-space-visualizer)
5. [Developer Caches, Impact Badges & Subfolders](#developer-caches-impact-badges--subfolders)
6. [Universal Binary Thinner](#universal-binary-thinner)
7. [Orphaned Files, Launch Services, Receipts & Homebrew](#orphaned-files-launch-services-receipts--homebrew)
8. [Safe Trash & Undo History](#safe-trash--undo-history)
9. [AI Storage Advisor (Opt-In)](#ai-storage-advisor-opt-in)
10. [Appearance, Text Size & Sidebar Icon](#appearance-text-size--sidebar-icon)
11. [Activity & Diagnostic Log](#activity--diagnostic-log)
12. [Keyboard Shortcuts & CLI Reference](#keyboard-shortcuts--cli-reference)

---

## Installation & Permissions

Install via Homebrew (recommended):

```zsh
brew install --cask marinegundoctor/tap/macintize
```

To upgrade later:

```zsh
brew upgrade --cask macintize
```

### Gatekeeper (Ad-Hoc Signed Builds)
While Developer ID verification is pending, clear the macOS quarantine attribute once after installing:

```zsh
xattr -cr /Applications/macintize.app
```

### Granting Full Disk Access
Click the bottom-left status dot (**Limited Access** / **Full Disk Access**) or open **`Help → Permissions Setup Wizard…`**.

1. Open **System Settings → Privacy & Security → Full Disk Access**.
2. Toggle **macintize** **ON**.
3. Accept macOS's **Quit & Reopen** prompt—the status dot should turn **green**.

> **If the dot fails to turn green after an update:** Because ad-hoc builds have no Team ID certificate, macOS ties Full Disk Access to each build's hash. Select `macintize`, click **`−`** to remove the old entry, click **`+`** to re-add `/Applications/macintize.app`, then reopen.

![macintize Interactive Guided Tour](images/guided-tour.png)

---

## Summary Dashboard

**Summary (`⌘1`)** is your Home dashboard, showing space reclaimed across **Today**, **Last 7 Days**, **Last 30 Days**, and **All Time**, broken down by category and recent actions. Everything is stored locally in `~/Library/Application Support/com.margun.macintize/savings-history.json`.

---

## Applications & Match Modes

**Applications (`⌘2`)** scans `/Applications`, `/Applications/Setapp`, and `~/Applications`. You can filter by architecture, install source (App Store, Homebrew, Direct), or running state—or drag any `.app` bundle onto the window.

- **Strict** — Exact bundle ID, sandbox container metadata, and App Group entitlements only.
- **Balanced** — Also checks exact app names (4+ chars) in standard `Library` folders.
- **Deep** — Adds vendor/product prefix heuristics (unchecked by default for safety).

![Applications and Match Modes](images/applications.png)

### Finder Context Menu & Trash Watcher (Sentinel)
Open **Settings (`⌘,`) → General → Integrations** to toggle:
- **Finder Context Menu Extension:** Adds **"Uninstall with macintize"** to Finder's right-click menu for any `.app` bundle, jumping straight to its related-file inspector.
- **Watch Trash for Removed Apps (Sentinel):** Runs a lightweight background agent watching `~/.Trash` to offer leftover cleanup whenever you drag an app to the Trash manually.

---

## Disk Space Visualizer

**Disk Space (`⌘4`)** uses a concurrent multi-core POSIX scanner (deduplicating hardlinks and skipping symlinks, mount boundaries, and remote `CloudStorage` mounts).

| Interactive Sunburst | Cushion-Shaded Treemap |
| :---: | :---: |
| ![Disk Space Sunburst](images/disk-sunburst.png) | ![Disk Space Treemap](images/disk-treemap.png) |

### Top 50 Largest Files & File Inspector
Switch to **Top 50 Files** for a dedicated inspector with native file icons, full paths, modified dates, **Show in Treemap / Sunburst** jump buttons, Quick Look, Reveal in Finder, **Ask AI Advisor**, **Compress…**, and clickable **Storage by File Type** filter chips.

### Cloud-Only Files (iCloud, OneDrive, Google Drive, Dropbox)
Files that live only in the cloud (shown by macOS as "dataless" placeholders) use no local space, so macintize **never downloads them**. They are badged **Cloud Only** in the file list, folders show an **N cloud-only** note, and file counts are split (for example `1,231 local · 12 cloud-only`). Quick Look and **Compress** are disabled/refused for cloud-only items because they would force macOS to download the file first. Remote `~/Library/CloudStorage` providers are skipped entirely during scans.

### Built-In Compression Context Menu
Right-click any file or folder in **Disk Space** (or click **Compress…** in the Top 50 Inspector) to create an archive using exclusively Apple's built-in tools:
- **ZIP (macOS Native)** via `/usr/bin/ditto` (preserves macOS metadata and resource forks)
- **ZIP (Custom Level 1–9)** via `/usr/bin/zip`
- **Apple Archive (LZFSE / LZMA / LZ4)** via multi-threaded `/usr/bin/aa`
- **Tar + XZ / Tar + Gzip** via `/usr/bin/tar`

Choose **Keep Original** or **Move Original to Trash** (only runs after the archive finishes and is verified non-empty, and logs net space reclaimed to Summary & Undo History). Check **"Always use these settings"** to skip the options popup on future runs, or adjust defaults anytime in **Settings (`⌘,`) → General → File Compression**.

![Top 50 Largest Files and File Inspector](images/disk-largest-files.png)

---

## Developer Caches, Impact Badges & Subfolders

**Developer Caches (`⌘7`)** inspects 16 well-known locations including Xcode, SwiftPM, CocoaPods, npm, pnpm, Yarn, Bun, Cargo, Go, pip, uv, Gradle, and Homebrew.

- **Low Impact (Green):** Local compile cache or already-installed downloads; minimal rebuild cost.
- **Rebuilds / Re-fetches (Blue):** Safe to trash; next build or install re-compiles or re-downloads packages.
- **Large Re-download (Orange):** Multi-GB re-extraction or download (e.g., `iOS DeviceSupport`, `Simulator Caches`, `pnpm Store`).
- **Caution — Not Rebuildable (Red):** `Xcode — Archives` stores signed `.xcarchive` bundles and crash-symbolication `dSYM`s that cannot be regenerated once deleted.

Click **`ⓘ`** on any row for details, or click **`Subfolders`** to inspect entry sizes and ages, use **`Select > 90 Days Old`**, and selectively move stale folders to Trash.

![Developer and Build Caches](images/developer-caches.png)

---

## Universal Binary Thinner

**Universal Thinner (`⌘6`)** strips unused Intel `x86_64` slices from Universal `.app` bundles on Apple Silicon.

1. Click **Dry Run** (or **Dry Run All**) first to unlock multi-select checkboxes and preview savings.
2. Uncheck any apps you want to skip, then click **Thin Selected**.
3. User-writable apps thin with **zero prompts**, while all protected/root-owned apps run in a **single** administrator prompt (with live progress and a **Stop** button).

![Universal Binary Thinner](images/universal-thinner.png)

---

## Orphaned Files, Launch Services, Receipts & Homebrew

- **Orphaned Files (`⌘5`):** Checks user `Library` folders against your complete installed app inventory (including modern TLDs like `company.*` and `ai.*`). Toggle **Deep scan (named folders)** to also surface plain app-named folders left behind by apps dragged to Trash (marked **Named Folder · Verify**). Includes **Select All** / **Select None** and **Ask AI**.
- **Launch Services (`⌘8`):** Split-pane **Background Services** inspector with friendly app/vendor names, real app icons, plain-English role summaries, scope badges (`My Account`, `All Users`, `System-Wide`), **Pause / Resume** for user agents, broken-target filtering, **Ask AI**, and collapsible **Technical Details**.
- **Grooper (`⌥⌘G`):** Toggleable Chromium browser manager (disable anytime in **Settings → General → Grooper**):
  - **Saved Tab Groups (LevelDB):** Reads `Sync Data/LevelDB` safely even while the browser is running; tracks browser launch/quit state in real time, re-checks before every action with a friendly **Quit** prompt if open, and creates a timestamped backup before every edit. Supports bulk group/tab deletion, duplicate group clustering, within-group dedupe, and optional scoped cross-group dedupe (`Keep in Newest / Oldest / Largest Group`), writing proper Chrome Sync tombstones. Hides leftover folders from uninstalled browsers by default (toggleable when present).
  - **Bookmarks:** Browse folders, detect duplicate URLs and empty folders, edit titles/URLs, move bookmarks across folders, and bulk-delete with automatic Chromium MD5 checksum updates.
  - **Backups & Restore:** Restore **Tab Groups Only**, **Bookmarks Only**, or **Both** anytime (a pre-restore safety snapshot is always created first).

![Grooper Saved Tab Groups Manager](images/grooper-tab-groups.png)
- **Installer Receipts (`⌘9`):** Uses documented `/usr/sbin/pkgutil` to inspect `.pkg` file lists and forget stale receipts.
- **Homebrew Apps (`⌘3`):** Split-pane inspector for formulae and casks with dependencies, caveats, Unused Deps (`brew autoremove`), detailed Cleanup feedback, Cask Zap uninstall, and an optional daily auto-update LaunchAgent.

| Homebrew Apps Inspector | Orphaned Library Files |
| :---: | :---: |
| ![Homebrew Apps Inspector](images/homebrew-manager.png) | ![Orphaned Library Files](images/orphaned-files.png) |
| **Launch Services Manager** | **Installer Receipts** |
| ![Launch Services](images/launch-services.png) | ![Installer Receipts](images/installer-receipts.png) |

---

## Safe Trash & Undo History

Every removal moves files into `~/.Trash/macintize-<Name>-<Timestamp>/` and logs the batch in `undo-ledger.json`. Open **Undo History (`⌘0`)** to restore any batch in one click as long as Trash has not been emptied.

> **Security Note:** Privileged restores cannot write back into system autostart directories like `/Library/LaunchDaemons/`, `/Library/LaunchAgents/`, `/Library/PrivilegedHelperTools/`, or `/usr/local/bin/`.

![Undo History](images/undo-history.png)

---

## AI Storage Advisor (Opt-In)

**AI Storage Advisor** is strictly **opt-in**, **on-demand**, **read-only**, and **metadata-only**:

- **Never** reads file contents.
- Automatically redacts `/Users/<username>` to `~` and sanitizes opaque build hashes.
- Stores API keys exclusively in your local **macOS Keychain**.
- Lets you expand **Inspect exact metadata sent** before analyzing.

### Supported Providers
- **Apple Intelligence (On-Device)** — Uses Apple's `FoundationModels` framework (`guardrails: .permissiveContentTransformations`) with zero API key or internet connection.
- **Google Gemini**, **OpenAI (GPT-6)**, **Anthropic (Claude 5.x)**, **Perplexity (Orchestrator API)**, **OpenRouter**, **Groq**, **Together AI**, **Mistral AI**, and **DeepInfra**.
- **Local Server (Ollama / LM Studio / MLX)** (loopback HTTP only, no API key needed) and **Custom OpenAI-Compatible** HTTPS endpoints.

Open **Settings (`⌘,`) → AI Advisor** to save a key (using the clickable portal link or **Copy URL** button), then click **Fetch Models** to load the latest models directly from your provider's live `/models` endpoint.

### On-Device vs. Cloud Model Comparison
Different models provide different levels of detail on the exact same folder (`~/Library/Caches/org.swift.swiftpm`):

| On-Device Apple Intelligence | Cloud Model (DeepInfra · Llama-4-Scout) |
| :---: | :---: |
| ![AI Advisor On-Device Apple Intelligence](images/ai-advisor-apple-intelligence.png) | ![AI Advisor Cloud Model](images/ai-advisor-cloud.png) |

| Shared-Folder Safety Guardrail | AI Advisor Settings |
| :---: | :---: |
| ![Shared-Folder Safety Guardrail](images/ai-advisor-safety.png) | ![AI Advisor Settings](images/settings-ai-advisor.png) |

---

## Appearance, Text Size & Sidebar Icon

- **Light & Dark Mode:** Light Mode automatically darkens subtle secondary text and adds crisp card borders while keeping Dark Mode unchanged.
- **Text Size Slider:** Adjust font scaling safely in **Settings → General → Appearance** (`Compact`, `Default`, `Comfortable`, `Large`, `Extra Large`) without crowding disk charts.
- **Sidebar Brand Card:** Right-click the macintize icon card near the bottom-left corner (or open **Settings → General**) to choose what clicking it does.

---

## Activity & Diagnostic Log

Open **`Help → Activity & Diagnostic Log…`** (`⌥⌘L`) to inspect lifecycle events, file/folder actions, warnings, errors, and unclean-exit stability notices written to `~/Library/Logs/macintize/macintize.log` (automatically rotated at 2 MB).

- **Verbosity:** `Off`, `Brief (Default)`, or `Verbose (Troubleshooting)`.
- **Copy Redacted Log:** Automatically strips `/Users/<username>` and your name before copying for GitHub issues.
- **Crash Reports:** Quick-open button for `~/Library/Logs/DiagnosticReports`.

---

## Keyboard Shortcuts & CLI Reference

| Shortcut | Action |
| :--- | :--- |
| `⌘1` – `⌘0` | Switch sidebar sections (Summary through Undo History) |
| `⌘R` | Refresh Applications |
| `⌘,` | Settings |
| `⌘?` | macintize Help Center |
| `⌥⌘L` | Activity & Diagnostic Log |

### CLI Usage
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

![macintize CLI](images/cli-usage.png)

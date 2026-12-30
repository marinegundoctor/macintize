# macintize

[![Latest Release](https://img.shields.io/github/v/release/marinegundoctor/macintize?style=flat-square)](https://github.com/marinegundoctor/macintize/releases/latest)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)
[![macOS 26+](https://img.shields.io/badge/macOS-26%2B-black?style=flat-square&logo=apple)](https://github.com/marinegundoctor/macintize)
[![Apple Silicon](https://img.shields.io/badge/Apple_Silicon-M1%E2%80%93M4-informational?style=flat-square)](https://github.com/marinegundoctor/macintize)

**macintize** is a free, open-source Mac cleaner and storage organizer that removes apps along with their hidden leftover files, finds what is taking up your disk space, and clears out old caches and clutter. **Nothing is permanently deleted.** Every file you remove goes safely to your Mac's Trash. If you ever change your mind, you can **undo any cleanup in one click** from Undo History.

<p align="center">
  <img src="docs/images/disk-sunburst.png" alt="macintize Disk Space Visualizer showing storage breakdown" width="880">
</p>

## Requirements

- **macOS 26.0** or newer
- **Apple Silicon Mac** (M1, M2, M3, M4, or newer)

*(Free forever, open source, no account or subscription required.)*

## Download & Install

### Option 1: Direct Download (Easiest)

1. Go to the [**Latest Release**](https://github.com/marinegundoctor/macintize/releases/latest) page.
2. Download the **`.dmg`** file (`macintize-<version>-arm64.dmg`).
3. Open the downloaded file and drag **macintize** into your **Applications** folder.

### Option 2: Homebrew

```zsh
brew install --cask marinegundoctor/tap/macintize
```

### Opening macintize for the First Time

Because our official Apple Developer notarization is still pending review, macOS will show a security warning the first time you open macintize. To open it safely:

1. Try opening **macintize** from your Applications folder (macOS will say it can't verify the developer; click **Done**).
2. Open **System Settings → Privacy & Security**, scroll down to the **Security** section, and click **Open Anyway** next to macintize.
3. Click **Open** when prompted. You only need to do this once.

<details>
<summary>Prefer Terminal, or updating from an older version?</summary>

**Terminal one-liner (alternative to System Settings):**

```zsh
xattr -cr /Applications/macintize.app
```

**If the Full Disk Access dot stays orange after an update:** Until official Apple notarization is active, macOS ties Full Disk Access to each individual app build. If macintize still shows **Limited Access** even though it is toggled ON in **System Settings → Privacy & Security → Full Disk Access**, select **macintize** in the list, click **`−`** to remove it, click **`+`** to add it back from `/Applications`, and click **Quit & Reopen**.

</details>

## What macintize Can Do

- **Complete App Uninstaller (`⌘2`):** Dragging an app to the Trash leaves behind preferences, caches, and support folders. macintize finds all related files (with **Strict**, **Balanced**, and **Deep** search options) so you can review and remove them cleanly in one step.
- **Visual Disk Space Explorer (`⌘4`):** See exactly what is filling up your Mac using interactive **Sunburst** rings, a color-coded **Treemap**, or a **Top 50 Largest Files** list. Preview files with Quick Look, right-click any big file or folder to **compress** it (with one-click Undo), and see **Cloud Only** badges for iCloud/OneDrive files so macintize never accidentally downloads cloud files to your Mac.
- **One-Click Undo History (`⌘10`):** Every cleanup is grouped neatly inside your Mac's Trash and logged locally. If an app needs a file back, open **Undo History** and restore the entire batch with one click.
- **Space Saved Dashboard (`⌘1`):** Your home screen tracks how much storage you've freed Today, over the last 7 Days, 30 Days, and All Time.
- **Ask AI Before You Delete (Optional, Built-In):** Not sure what a weird folder or background service does? Click the sparkle button to get a plain-English explanation of what it is and whether it's safe to remove. Uses **Apple Intelligence** on your Mac by default (free, private, no account needed), or connect your own API key from 12 AI providers (Gemini, OpenAI, Claude, Perplexity, Ollama, and more).
- **Leftover & Orphaned Files Finder (`⌘5`):** Scans your Library folders for remnants left behind by apps you uninstalled long ago, with an optional **Deep scan** for plain-named app folders.
- **Shrink Oversized Apps (`⌘6`):** Many Mac apps ship with both Apple Silicon and old Intel code bundled together. Preview how much space you'll save first, pick which apps to slim down, and strip the unused Intel code in one batch.
- **Developer & Build Caches (`⌘7`):** Safely inspect and clear Xcode, Simulator, npm, Cargo, Homebrew, and other build caches, with clear warnings about which ones take a long time to re-download and a **Subfolders** view to clean only items older than 90 days.
- **Background Services (`⌘8`):** View the apps running in the background at login in plain English, with real app icons, clear descriptions, and easy Pause/Resume controls.
- **Homebrew Apps Manager (`⌘3`):** Browse your installed Homebrew apps and tools, see their disk sizes and descriptions, update or completely uninstall them, and optionally schedule automatic daily updates.
- **Grooper: Browser Tab Groups & Bookmarks (`⌥⌘G`):** Clean up messy Saved Tab Groups and Bookmarks in Chrome, Brave, Edge, Vivaldi, Comet, and other Chromium browsers. Find and remove duplicate groups or duplicate tabs in bulk, with automatic backups and one-click restore.
- **Trash Watcher & Finder Right-Click Menu:** Optionally get a gentle prompt whenever you drag an app to the Trash so you can clean up its leftover files right away, or right-click any app in Finder and choose **Uninstall with macintize**.
- **Built-In Guide & Customization:** Includes a first-launch setup wizard, an interactive guided tour, a searchable Help menu (`⌘?`), adjustable text sizes, crisp Light and Dark Mode support, and optional update notifications (off by default, and never downloads without asking).

## Screenshots

| Applications (1-Line Descriptions & Ask AI) | Homebrew Apps Inspector & Cleanup |
| :---: | :---: |
| ![Applications](docs/images/applications.png) | ![Homebrew Apps Inspector](docs/images/homebrew-manager.png) |
| **Disk Space Treemap** | **Top 50 Largest Files & File Inspector** |
| ![Disk Space Treemap](docs/images/disk-treemap.png) | ![Top 50 Files and File Inspector](docs/images/disk-largest-files.png) |
| **Shrink Universal Apps (Dry-Run Preview)** | **Developer & Build Caches** |
| ![Universal Thinner](docs/images/universal-thinner.png) | ![Developer Caches](docs/images/developer-caches.png) |
| **Orphaned Leftover Files** | **Grooper (Tab Groups & Bookmarks)** |
| ![Orphaned Library Files](docs/images/orphaned-files.png) | ![Grooper Tab Groups Manager](docs/images/grooper-tab-groups.png) |
| **Safe Trash & Undo History** | **Background Services (Launch Services)** |
| ![Undo History](docs/images/undo-history.png) | ![Launch Services](docs/images/launch-services.png) |

### AI Storage Advisor: On-Device vs. Cloud
Not sure if a folder is safe to remove? Here's the same folder analyzed with built-in **Apple Intelligence** (free and 100% private on your Mac) compared to a cloud model:

| On-Device Apple Intelligence (Free · Private) | Cloud Model (Optional API Key) |
| :---: | :---: |
| ![AI Advisor On-Device Apple Intelligence](docs/images/ai-advisor-apple-intelligence.png) | ![AI Advisor Cloud Model](docs/images/ai-advisor-cloud.png) |

<details>
<summary>More Screenshots (Safety Warnings, AI Settings, Receipts, CLI & Guided Tour)</summary>

| Shared-Folder Safety Warning | AI Advisor Settings |
| :---: | :---: |
| ![AI Advisor Shared-Folder Safety Warning](docs/images/ai-advisor-safety.png) | ![AI Advisor Settings](docs/images/settings-ai-advisor.png) |

![Third-Party Installer Receipts](docs/images/installer-receipts.png)

![macintize CLI](docs/images/cli-usage.png)

![Guided Tour](docs/images/guided-tour.png)

</details>

## Privacy & Safety

- **Nothing is permanently deleted:** Removed items go into neatly labeled folders inside your Mac's Trash so you can always get them back.
- **Built-in guardrails:** Essential macOS system files and sensitive personal folders (Photos, Mail, Messages, Keychains, and `.ssh`) are strictly protected and cannot be deleted by macintize.
- **100% local & private:** Your cleanup history, backups, and settings never leave your Mac. There is no telemetry, no tracking, and no account required.
- **Private AI Advisor:** Uses on-device Apple Intelligence by default. Even if you opt in to a cloud AI provider, macintize only sends folder names and sizes (never your file contents) and automatically hides your macOS username.
- **No stored passwords:** When an action requires your Mac's administrator password, macOS handles the prompt directly. macintize never saves or caches your password.

## Help & Documentation

- [**User Guide**](docs/USER_GUIDE.md): walkthroughs of every feature (also available inside the app via **`Help → macintize Help`**, `⌘?`)
- [**Roadmap**](ROADMAP.md): upcoming features, including official Apple notarization

<details>
<summary>Command-Line (CLI) Usage (for Terminal users)</summary>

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

</details>

## For Developers & Contributors

macintize is written from scratch in Swift 6 with zero third-party dependencies and no private Apple frameworks.

- [**Development & Build Guide**](docs/DEVELOPMENT.md): building from source, running tests, release packaging, security architecture, and bundle identifiers
- [**Contributing Guide**](CONTRIBUTING.md): how to report bugs, suggest features, or open a pull request

## License

MIT License. `Copyright (c) 2026 Margun`. See [LICENSE](LICENSE).

# Roadmap

This roadmap tracks planned features and polish for **macintize**. Priorities may shift based on community feedback—feel free to open a [GitHub Issue](https://github.com/marinegundoctor/macintize/issues) or review [CONTRIBUTING.md](CONTRIBUTING.md) if you'd like to help build any of these!

## Planned Features

- [ ] **Local AI Model Manager & APFS Deduplicator**  
  Discover, inspect, and safely clean up local AI model weights across recognized sources (Hugging Face Hub, Ollama, oMLX / MLX, LM Studio, Jan, GPT4All, Draw Things, `llama.cpp`, and more) plus user-added custom folders. Flag duplicate models (exact duplicates and multi-format copies like GGUF vs. MLX) and reclaim space safely using macOS **APFS copy-on-write file cloning (`clonefile`)** so multiple apps share the same physical blocks on disk without symlink or sandbox breakage.

Have an idea for what should come next? Open a [GitHub Issue](https://github.com/marinegundoctor/macintize/issues) or start a PR!

## Distribution & Signing (Pending Apple Developer Program)

- [ ] **Developer ID Signing & Notarization**  
  Ship notarized builds so macOS Gatekeeper opens `macintize.app` without requiring `xattr -cr`.
- [ ] **`SMAppService` XPC LaunchDaemon Activation**  
  Enable the signed privileged XPC helper daemon (`com.margun.macintize.helper`) by default once Developer ID signing is active (retaining the hardened on-demand runner as fallback).
- [ ] **Official Homebrew Cask Submission**  
  Submit `macintize` to `homebrew/homebrew-cask` once the project meets Homebrew's notoriety criteria (in addition to the current `marinegundoctor/tap/macintize` tap).

## Completed Highlights

- [x] Clean-room Swift 6 rewrite for Apple Silicon (`arm64`) & macOS 26+ with zero third-party dependencies
- [x] Complete native **`View` menu navigation** (`⌘1`–`⌘9` across all 9 sidebar sections) and **`Help` menu** actions for the setup wizard & guided tour
- [x] **Onboarding & Permissions Setup Wizard** guiding users through optional Full Disk Access (clickable `Limited Access` / `Full Disk Access` status dot, System Settings deep link, macOS Quit & Reopen restart prompt, and automatic post-restart detection)
- [x] **Interactive Guided Tour** with floating popover-style callout cards, sidebar highlighting, keyboard shortcut hints, and replay access from `Help` and Settings
- [x] Repeatable release packaging script (`Scripts/release.sh`) using modern `diskutil image create from` (replacing deprecated `hdiutil create`), strict signature verification, ZIP/DMG packaging, `SHA256SUMS.txt`, and Homebrew cask metadata output
- [x] Hardened privilege boundary (`XPC` fail-closed on ad-hoc, autostart restore protection, inline Base64 / SHA-256 runner payloads, caller UID/GID validation, symlink hardening)
- [x] Automatic Team ID derivation from Apple-anchored code signature (`SecCodeCopySelf`)
- [x] Universal Binary Thinner dry-run multi-select batch workflow with confirmation summary and **single-prompt batched elevation** for protected apps
- [x] **Opt-in In-App Update Notifier** (GitHub Releases API, opt-in during setup & Settings, 30-day reminder with "Stop Bugging Me", manual **Check for Updates…** in app menu, zero telemetry)
- [x] **Developer Caches Impact Badges & Subfolder Inspector** (`ⓘ` impact popovers, `Xcode — Archives` caution protection, modified-age display, `"Select > 90 Days Old"`, selective Trash)
- [x] **On-Device (`FoundationModels`) & BYOK AI Storage Advisor** (strictly opt-in, Keychain-backed, PII-redacted, 12 providers including Gemini 3.5/3.8/4, GPT-6, Claude 5.x, Perplexity Orchestrator, OpenRouter, Groq, Together AI, Mistral AI, DeepInfra, Local Ollama/LM Studio/MLX, live **Fetch Models**, clickable portal URLs)
- [x] **Built-In Searchable Help Center (`⌘?`) & Illustrated GitHub User Guide** (`docs/USER_GUIDE.md`)
- [x] **Activity & Diagnostic Log (`⌥⌘L`)** (Off / Brief / Verbose modes, 2 MB rotation, unclean-exit detection, PII-redacted clipboard copy)
- [x] **Light Mode Contrast Polish & Bounded Text Size Slider**
- [x] **"What's New" Upgrade Sheet & Customizable Sidebar Brand Card**
- [x] Orphaned Files **Select All** / **Select None** controls
- [x] **Summary** Home/Landing dashboard (`⌘1`) with local savings history and sidebar daily-savings readout
- [x] **Graphical Disk Space Visualizer (`⌘3`)** with concurrent POSIX scanning, hardlink deduplication, interactive **Sunburst** & **Squarified Treemap** charts, **Top 50 Files**, breadcrumb drill-down, Quick Look, Reveal in Finder, CLI (`macintize space`), and full `PathSafetyPolicy` / Undo History / Summary integration
- [x] Public Homebrew tap (`marinegundoctor/homebrew-tap`) and downloadable GitHub releases

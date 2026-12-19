# macintize

A clean-room, native **Swift 6** macOS app cleaner, uninstaller, and system maintenance utility built specifically for **Apple Silicon** and **macOS 26+**.

**License:** MIT License (`Copyright (c) 2026 Margun`) — 100% original code, zero third-party dependencies, and zero Apple private frameworks.

## Features

- **Applications & Related-File Inspector:** Concurrent app inventory (Direct, App Store, Homebrew, running state, architecture, allocated disk size), drag-and-drop `.app` inspection, and three matching modes (`Strict`, `Balanced`, `Deep`) using delimiter-aware bundle ID matching, `Security.framework` entitlement extraction, and O(1) sandbox container metadata indexing.
- **Safe Trash & Undo History:** Moves user-writable items directly as the current user (never creating root-owned folders in `~/.Trash`), groups removals into `~/.Trash/macintize-<App>-<Timestamp>/`, and records every batch in `~/Library/Application Support/com.margun.macintize/undo-ledger.json` for one-click restoration.
- **Orphaned Library Scanner:** Awaits the complete installed app inventory (including system apps and embedded helpers/login items) before evaluating reverse-DNS entries in user `Library` folders.
- **Universal Binary Thinner:** Pure-Swift `FAT_MAGIC` / `FAT_MAGIC_64` parser with overflow-safe bounds checks, dry-run byte estimation, 1 MB streamed slice extraction, atomic replacement preserving POSIX permissions, and optional ad-hoc re-signing.
- **Developer Caches Cleaner:** Scans Xcode (`DerivedData`, `Archives`, `iOS DeviceSupport`, Simulator caches), SwiftPM, CocoaPods, npm, pnpm, Yarn, Bun, Cargo, Go, pip, uv, Gradle, and Homebrew downloads.
- **Launch Services Manager:** Inspects User Agents, Global Agents, and Global Daemons, highlights entries whose target binary is missing, and unloads/trashes stale plists.
- **Third-Party Installer Receipts:** Uses documented `/usr/sbin/pkgutil` to inspect installed file lists and forget receipts.
- **Homebrew Manager:** Lists formulae/casks and outdated versions, runs upgrade/uninstall/cleanup, and manages an optional daily auto-update LaunchAgent (`com.margun.macintize.brew-autoupdate`) logging to `~/Library/Logs/macintize/brew-autoupdate.log`.
- **Trash Watcher (Sentinel) & Finder Extension:** Optional `FSEvents` agent watching `~/.Trash` for removed `.app` bundles and a sandboxed Finder Sync context menu extension (`Uninstall with macintize`) using percent-encoded `macintize://inspect?path=...` deep links.
- **Full CLI (`macintize`):** Scriptable command-line interface with `--dry-run`, `--yes`, and `--json` support.

## Security Architecture

- **No Shell Command Strings:** All subprocess calls execute binaries directly via argument arrays (`SubprocessRunner`), draining stdout and stderr concurrently before waiting for exit to avoid 64 KB pipe-buffer deadlocks.
- **Structured Privileged Operations:** Both the `SMAppService` XPC daemon (`com.margun.macintize.helper`) and local authorized runner (`com.margun.macintize.privileged-runner`) accept only typed JSON `PrivilegedOperationRequest` values — never arbitrary shell commands.
- **Kernel `audit_token_t` XPC Verification:** XPC connections are verified using `audit_token_t` and a strict designated requirement (`anchor apple generic`, bundle ID, and Team ID). Ad-hoc/unsigned builds fail closed.
- **No Plaintext Password Caching or Broadcasts:** Zero Keychain sudo password storage and zero `DistributedNotificationCenter` password IPC.
- **Hardened Path Safety Policy:** Checks `lstat`, canonical parent `realpath`, SIP `UF_RESTRICTED` flags, OS/root trees, and personal user directories (`~/Desktop`, `~/Documents`, `~/Downloads`, `~/.ssh`, Keychains, Mail, Messages, Photos).
- **Private Temp Directories:** Temporary manifests use `0700` per-user directories under `FileManager.default.temporaryDirectory` (never world-writable `/tmp`).

## Requirements

- macOS 26.0 or newer
- Apple Silicon (`arm64`)
- Xcode 26+ (Swift 6.0+)

## Building & Testing

### Swift Package & Unit Tests
```bash
swift test
swift build -c release
```

### Full macOS App Bundle (Local Ad-Hoc Signing)
By default, `macintize.xcodeproj` uses `Config/Local.xcconfig` so it builds and ad-hoc signs all targets cleanly without requiring a paid Apple Developer account:

```bash
xcodebuild -project macintize.xcodeproj -scheme macintize -configuration Debug -destination "platform=macOS,arch=arm64" build
```

### Switching to Developer ID Signing
Once your Apple Developer account is active:
1. Set `DEVELOPMENT_TEAM = YOUR_TEAM_ID` in `Config/LocalOverrides.xcconfig` (git-ignored) or `Config/DeveloperID.xcconfig`.
2. Switch the project's base configuration reference from `Config/Local.xcconfig` to `Config/DeveloperID.xcconfig`.
3. Add `MacintizeTeamID = $(DEVELOPMENT_TEAM)` to `App/Info.plist` to enable `SMAppService` LaunchDaemon XPC verification.

## CLI Usage

```bash
macintize apps [--json]
macintize inspect <app-path-or-name> [--sensitivity strict|balanced|deep] [--json]
macintize uninstall <app-path-or-name> [--app-only] [--dry-run] [--yes] [--json]
macintize orphans [--remove] [--dry-run] [--yes] [--json]
macintize thin <app-path> [--dry-run] [--resign] [--yes] [--json]
macintize caches [--clean <tool|all>] [--dry-run] [--yes] [--json]
macintize services [--broken-only] [--json]
macintize receipts [--inspect <package-id>] [--json]
macintize undo [--list | --restore <batch-id>] [--json]
macintize doctor [--json]
```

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

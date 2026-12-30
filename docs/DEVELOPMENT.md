# Developing & Building macintize

This guide covers building **macintize** from source, running the unit test suite, code signing, and the technical security architecture. For contributor guidelines and pull request conventions, see [CONTRIBUTING.md](../CONTRIBUTING.md).

## Build Requirements

- **macOS 26.0** or newer
- **Apple Silicon (`arm64`)**
- **Xcode 26+** (Swift 6.0+)
- **Zero third-party dependencies** — builds completely offline using Apple SDK frameworks only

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

Or open `macintize.xcodeproj` directly in Xcode and press **⌘R**.

### Packaging Release Artifacts (DMG, ZIP & Checksums)

```zsh
Scripts/release.sh --out /path/to/output-dir
```

`Scripts/release.sh` runs `swift test`, compiles a Release build of all targets, verifies strict code signatures, creates the `.zip` and `.dmg`, and writes `SHA256SUMS.txt`.

### Switching to Developer ID Signing

Once an Apple Developer account is active:
1. Set `DEVELOPMENT_TEAM = YOUR_TEAM_ID` in `Config/LocalOverrides.xcconfig` (git-ignored) or `Config/DeveloperID.xcconfig`.
2. Switch the project's base configuration reference from `Config/Local.xcconfig` to `Config/DeveloperID.xcconfig`.

Both `macintize.app` and `com.margun.macintize.helper` automatically derive the expected Team ID from their Apple-anchored code signatures via `SecCodeCopySelf` — no manual `Info.plist` Team ID key is required.

## Security Architecture

- **No Shell Command Strings:** All subprocess calls execute binaries directly via argument arrays (`SubprocessRunner`), draining stdout and stderr concurrently before waiting for exit to avoid 64 KB pipe-buffer deadlocks.
- **Structured Privileged Operations:** Both the `SMAppService` XPC daemon (`com.margun.macintize.helper`) and local authorized runner (`com.margun.macintize.privileged-runner`) accept only typed JSON `PrivilegedOperationRequest` values — never arbitrary shell commands.
- **No Request/Response Temp-File Races:** The local authorized runner receives payloads inline via `--request-base64` (or a SHA-256-verified `0600` manifest for oversized batches), validates caller UID/GID against `getuid()`/`getgid()` and `getpwuid`, and returns JSON directly over `stdout`.
- **Kernel `audit_token_t` XPC Verification:** XPC connections are verified using `audit_token_t` and a strict designated requirement (`anchor apple generic`, bundle ID, and Team ID automatically derived from the running binary's own Apple-anchored code signature via `SecCodeCopySelf`). Ad-hoc/unsigned builds fail closed.
- **Blocked Privileged Restores:** Privileged Trash restores cannot write into system autostart or privileged binary directories (`/Library/LaunchDaemons/`, `/Library/LaunchAgents/`, `/Library/PrivilegedHelperTools/`, `/usr/local/bin/`).
- **No Plaintext Password Caching or Broadcasts:** Zero Keychain sudo password storage and zero `DistributedNotificationCenter` password IPC.
- **Hardened Path Safety Policy:** Checks `lstat`, canonical parent `realpath`, SIP `UF_RESTRICTED` flags, OS/root trees, and personal user directories (`~/Desktop`, `~/Documents`, `~/Downloads`, `~/.ssh`, Keychains, Mail, Messages, Photos). `MachOThinner` refuses symlinks and validates every candidate binary stays within the `.app` bundle.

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

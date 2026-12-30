# Contributing to macintize

Thank you for your interest in contributing to **macintize**! Bug reports, feature ideas, documentation improvements, and pull requests are all welcome.

For full build instructions, release packaging, Developer ID signing, security architecture details, and bundle identifiers, see [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Project Standards

- **License:** All contributions are licensed under the [MIT License](LICENSE).
- **Clean-Room Policy:** Please only submit original code or code from compatible permissive open-source licenses. Do not copy code from source-available or copyleft projects.
- **Target Platform:** Apple Silicon (`arm64`), macOS 26+, Swift 6 strict concurrency.
- **Security First:**
  - Never pass user-controlled paths or metadata to `/bin/sh -c` or `/bin/bash -c` — always use `SubprocessRunner` with explicit argument arrays.
  - Validate all filesystem removal/modification targets with `PathSafetyPolicy`.
  - Keep privileged operations strictly typed in `PrivilegedOperationRequest` (`XPCProtocol.swift`).
  - Use `FileManager.default.temporaryDirectory` (`SystemPaths.makePrivateTempDirectory`) instead of world-writable `/tmp`.

## Local Development Setup

### 1. Run Unit Tests & CLI Build
```bash
swift test
swift build
```

### 2. Build the macOS App Bundle
The project defaults to `Config/Local.xcconfig` for provisioning-free local ad-hoc signing:
```bash
xcodebuild -project macintize.xcodeproj \
  -scheme macintize \
  -configuration Debug \
  -destination "platform=macOS,arch=arm64" \
  build
```
Or open `macintize.xcodeproj` directly in Xcode and press **⌘R**.

## Submitting a Pull Request

1. Fork the repository and create a topic branch from `main`.
2. Add or update tests in `Tests/MacintizeCoreTests/` for any new engine or security logic.
3. Verify `swift test` passes with zero warnings or errors.
4. Keep PRs focused and describe what changed and how you tested it.

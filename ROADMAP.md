# Roadmap

This roadmap tracks planned features and polish for **macintize**. Priorities may shift based on community feedback—feel free to open a [GitHub Issue](https://github.com/marinegundoctor/macintize/issues) or review [CONTRIBUTING.md](CONTRIBUTING.md) if you'd like to help build any of these!

## Near-Term (UX & Polish)

- [ ] **Complete `View` Menu Navigation**  
  Add the remaining sidebar sections to the `View` menu with keyboard shortcuts so every section is reachable from the menu bar:
  - `Launch Services`
  - `Installer Receipts`
  - `Homebrew`
  - `Undo History`  
  *(Currently included: `Applications`, `Orphaned Files`, `Universal Thinner`, `Developer Caches`, and `Statistics`.)*

- [ ] **Onboarding & Permissions Setup Wizard**  
  Add an optional first-launch setup wizard to help users grant **Full Disk Access** smoothly:
  - Clearly explain *why* Full Disk Access is recommended for best functionality, accurate leftover detection, and ease of use (while still letting users skip and run in Limited Access mode).
  - Allow clicking the bottom-left **`Limited Access`** status indicator (orange dot) to jump straight to System Settings → Privacy & Security → Full Disk Access.
  - Guide users through restarting the app after toggling permission (matching macOS's restart prompt) so the status flips to green **`Full Disk Access`**.

- [ ] **Interactive Guided Tour**  
  After completing (or skipping) the permissions setup wizard—and re-playable anytime from the `Help` menu—offer an interactive popover tour highlighting:
  - Where each tool lives in the sidebar and `View` menu
  - How match modes (`Strict`, `Balanced`, `Deep`), filters, and dry-run batch thinning work
  - Safety features (`Move to Trash` defaults, confirmation sheets, and `Undo History`)

## Packaging & Automation

- [ ] **Modernize Release Packaging Script**  
  Migrate DMG creation from deprecated `hdiutil create` to `diskutil image create` and add a single repeatable release script that builds, verifies signatures, packages `.dmg`/`.zip`, writes `SHA256SUMS.txt`, and prints updated cask metadata.

## Distribution & Signing (Pending Apple Developer Program)

- [ ] **Developer ID Signing & Notarization**  
  Ship notarized builds so macOS Gatekeeper opens `macintize.app` without requiring `xattr -cr`.
- [ ] **`SMAppService` XPC LaunchDaemon Activation**  
  Enable the signed privileged XPC helper daemon (`com.margun.macintize.helper`) by default once Developer ID signing is active (retaining the hardened on-demand runner as fallback).
- [ ] **Official Homebrew Cask Submission**  
  Submit `macintize` to `homebrew/homebrew-cask` once the project meets Homebrew's notoriety criteria (in addition to the current `marinegundoctor/tap/macintize` tap).

## Completed Highlights

- [x] Clean-room Swift 6 rewrite for Apple Silicon (`arm64`) & macOS 26+ with zero third-party dependencies
- [x] Hardened privilege boundary (`XPC` fail-closed on ad-hoc, autostart restore protection, inline Base64 / SHA-256 runner payloads, caller UID/GID validation, symlink hardening)
- [x] Automatic Team ID derivation from Apple-anchored code signature (`SecCodeCopySelf`)
- [x] Universal Binary Thinner dry-run multi-select batch workflow with confirmation summary
- [x] Orphaned Files **Select All** / **Select None** controls
- [x] Local Savings Statistics tab and sidebar daily-savings readout
- [x] Public Homebrew tap (`marinegundoctor/homebrew-tap`) and downloadable `v1.0.1` release

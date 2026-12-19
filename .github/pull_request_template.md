## Summary

<!-- Briefly describe what this PR changes and why. -->

## Verification

- [ ] `swift test` passes with zero errors
- [ ] `xcodebuild -project macintize.xcodeproj -scheme macintize -configuration Debug -destination "platform=macOS,arch=arm64" build` succeeds
- [ ] No shell command string interpolation or unvalidated path operations introduced

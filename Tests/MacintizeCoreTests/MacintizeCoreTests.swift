import Darwin
import Foundation
import Testing
@testable import MacintizeCore

@Suite("PathSafetyPolicy")
struct PathSafetyPolicyTests {
    @Test("Blocks critical OS and root paths")
    func blocksSystemPaths() {
        let blocked = [
            "/",
            "/Applications",
            "/System",
            "/System/Library/Kernels/kernel",
            "/usr/bin/ls",
            "/bin/sh",
            "/etc/hosts",
            "/private/var/db/receipts/com.apple.pkg.foo.plist"
        ]
        for path in blocked {
            #expect(!PathSafetyPolicy.isValidForRemoval(path: path), "Should block \(path)")
        }
    }

    @Test("Blocks personal user data trees and Library roots")
    func blocksUserProtectedPaths() throws {
        let fakeHome = FileManager.default.temporaryDirectory
            .appendingPathComponent("macintize-test-home-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: fakeHome, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fakeHome) }

        let blocked = [
            fakeHome.path,
            fakeHome.appendingPathComponent("Documents/taxes.pdf").path,
            fakeHome.appendingPathComponent("Desktop").path,
            fakeHome.appendingPathComponent(".ssh/id_ed25519").path,
            fakeHome.appendingPathComponent("Library/Keychains/login.keychain-db").path,
            fakeHome.appendingPathComponent("Library/Application Support").path
        ]
        for path in blocked {
            #expect(!PathSafetyPolicy.isValidForRemoval(path: path, homeDirectory: fakeHome), "Should block \(path)")
        }
    }

    @Test("Blocks symlink escape pointing into protected path")
    func blocksSymlinkEscape() throws {
        let fm = FileManager.default
        let fakeHome = fm.temporaryDirectory.appendingPathComponent("macintize-sym-home-\(UUID().uuidString)")
        let docs = fakeHome.appendingPathComponent("Documents")
        let cache = fakeHome.appendingPathComponent("Library/Caches")
        try fm.createDirectory(at: docs, withIntermediateDirectories: true)
        try fm.createDirectory(at: cache, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: fakeHome) }

        let secretFile = docs.appendingPathComponent("notes.txt")
        try Data("secret".utf8).write(to: secretFile)

        let evilLink = cache.appendingPathComponent("com.example.evil")
        try fm.createSymbolicLink(at: evilLink, withDestinationURL: secretFile)

        #expect(!PathSafetyPolicy.isValidForRemoval(path: evilLink.path, homeDirectory: fakeHome))
    }

    @Test("Allows normal app support item and CLI symlink")
    func allowsSafePaths() throws {
        let fm = FileManager.default
        let fakeHome = fm.temporaryDirectory.appendingPathComponent("macintize-safe-home-\(UUID().uuidString)")
        let target = fakeHome.appendingPathComponent("Library/Caches/com.example.TestApp")
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: fakeHome) }

        #expect(PathSafetyPolicy.isValidForRemoval(path: target.path, homeDirectory: fakeHome))
        #expect(PathSafetyPolicy.isValidForRemoval(
            path: "/usr/local/bin/macintize",
            allowSymlinkToProtectedTarget: true,
            homeDirectory: fakeHome
        ))
    }
}

@Suite("RelatedFilesEngine")
struct RelatedFilesEngineTests {
    @Test("Uses strict delimiter boundaries so VSCode does not match VSCodeInsiders")
    func delimiterBoundaryMatching() {
        let target = RelatedFilesEngine.SearchTarget(
            bundleIdentifier: "com.microsoft.VSCode",
            appName: "Visual Studio Code"
        )

        #expect(RelatedFilesEngine.matchReason(
            entryName: "com.microsoft.VSCode.plist",
            target: target,
            sensitivity: .strict
        ) != nil)

        #expect(RelatedFilesEngine.matchReason(
            entryName: "com.microsoft.VSCode.helper",
            target: target,
            sensitivity: .strict
        ) != nil)

        #expect(RelatedFilesEngine.matchReason(
            entryName: "com.microsoft.VSCodeInsiders.plist",
            target: target,
            sensitivity: .strict
        ) == nil)
    }

    @Test("Short app names do not trigger false positive matches")
    func shortAppNameGuard() {
        let target = RelatedFilesEngine.SearchTarget(
            bundleIdentifier: "dev.go.cli",
            appName: "Go"
        )

        #expect(RelatedFilesEngine.matchReason(
            entryName: "Google",
            target: target,
            sensitivity: .balanced
        ) == nil)
    }

    @Test("Matches container metadata ID and App Groups")
    func metadataAndAppGroupMatching() {
        let target = RelatedFilesEngine.SearchTarget(
            bundleIdentifier: "com.margun.SampleApp",
            appName: "SampleApp",
            appGroups: ["group.com.margun.shared"]
        )

        #expect(RelatedFilesEngine.matchReason(
            entryName: "9F1C2A3B-0000-0000-0000-123456789ABC",
            containerMetadataID: "com.margun.SampleApp",
            target: target,
            sensitivity: .strict
        )?.confidence == .exact)

        #expect(RelatedFilesEngine.matchReason(
            entryName: "group.com.margun.shared",
            target: target,
            sensitivity: .strict
        )?.confidence == .exact)
    }
}

@Suite("OrphanScanner")
struct OrphanScannerTests {
    @Test("Excludes installed apps and detects only uninstalled leftovers")
    func filtersInstalledAppsDeterministically() throws {
        let fm = FileManager.default
        let fakeHome = fm.temporaryDirectory.appendingPathComponent("macintize-orphan-\(UUID().uuidString)")
        let prefs = fakeHome.appendingPathComponent("Library/Preferences")
        try fm.createDirectory(at: prefs, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: fakeHome) }

        try Data("a".utf8).write(to: prefs.appendingPathComponent("com.installed.ActiveApp.plist"))
        try Data("b".utf8).write(to: prefs.appendingPathComponent("com.installed.ActiveApp.helper.plist"))
        try Data("c".utf8).write(to: prefs.appendingPathComponent("com.removed.OldApp.plist"))

        let orphans = OrphanScanner.scanOrphans(
            installedBundleIDs: ["com.installed.activeapp"],
            installedAppNames: ["activeapp"],
            searchLocations: [(prefs, .preferences)],
            homeDirectory: fakeHome
        )

        #expect(orphans.count == 1)
        #expect(orphans.first?.inferredIdentifier == "com.removed.OldApp")
    }
}

@Suite("MachOThinner")
struct MachOThinnerTests {
    @Test("Detects, dry-runs, and thins synthetic universal fat binary while preserving permissions")
    func thinsSyntheticFatBinary() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("macintize-lipo-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let binURL = dir.appendingPathComponent("tool")
        let armSlice = makeSingleArchSlice(cpuType: 0x0100_000C, payloadSize: 8192)
        let intelSlice = makeSingleArchSlice(cpuType: 0x0100_0007, payloadSize: 12288)
        let fat = makeFat32Binary(slices: [
            (cpuType: 0x0100_0007, data: intelSlice),
            (cpuType: 0x0100_000C, data: armSlice)
        ])
        try fat.write(to: binURL)
        try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binURL.path)

        #expect(MachOThinner.detectArchitecture(ofExecutable: binURL) == .universal)

        let drySaved = try MachOThinner.thinBinary(at: binURL, keepArchitecture: .arm64, dryRun: true)
        #expect(drySaved > 0)
        #expect(MachOThinner.detectArchitecture(ofExecutable: binURL) == .universal)

        let realSaved = try MachOThinner.thinBinary(at: binURL, keepArchitecture: .arm64, dryRun: false)
        #expect(realSaved == drySaved)
        #expect(MachOThinner.detectArchitecture(ofExecutable: binURL) == .arm64)

        var sb = stat()
        #expect(lstat(binURL.path, &sb) == 0)
        #expect((sb.st_mode & 0o777) == 0o755)
    }

    @Test("Rejects malformed fat binary with out-of-bounds slice")
    func rejectsOutOfBoundsSlice() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("macintize-lipo-bad-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        var data = Data()
        data.appendBE(UInt32(0xCAFE_BABE))
        data.appendBE(UInt32(1))
        data.appendBE(UInt32(0x0100_000C))
        data.appendBE(UInt32(0))
        data.appendBE(UInt32(0x1000)) // offset past EOF
        data.appendBE(UInt32(0x2000)) // size past EOF
        data.appendBE(UInt32(14))

        let badURL = dir.appendingPathComponent("malformed")
        try data.write(to: badURL)

        #expect(throws: MachOError.self) {
            _ = try MachOThinner.inspectFatBinary(at: badURL)
        }
    }

    private func makeSingleArchSlice(cpuType: UInt32, payloadSize: Int) -> Data {
        var data = Data()
        data.appendLE(UInt32(0xFEED_FACF))
        data.appendLE(cpuType)
        data.append(Data(count: payloadSize - 8))
        return data
    }

    private func makeFat32Binary(slices: [(cpuType: UInt32, data: Data)]) -> Data {
        let headerSize = 8 + (slices.count * 20)
        var currentOffset = (headerSize + 4095) & ~4095
        var out = Data()
        out.appendBE(UInt32(0xCAFE_BABE))
        out.appendBE(UInt32(slices.count))

        var placed: [(offset: Int, data: Data)] = []
        for slice in slices {
            out.appendBE(slice.cpuType)
            out.appendBE(UInt32(0))
            out.appendBE(UInt32(currentOffset))
            out.appendBE(UInt32(slice.data.count))
            out.appendBE(UInt32(12))
            placed.append((currentOffset, slice.data))
            currentOffset = (currentOffset + slice.data.count + 4095) & ~4095
        }

        for entry in placed {
            if out.count < entry.offset {
                out.append(Data(count: entry.offset - out.count))
            }
            out.append(entry.data)
        }
        return out
    }
}

@Suite("TrashAndUndoEngine")
struct TrashAndUndoEngineTests {
    @Test("Trashes and restores files cleanly via JSON ledger")
    func trashAndRestoreRoundTrip() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-undo-\(UUID().uuidString)")
        let fakeHome = root.appendingPathComponent("home")
        let fakeTrash = fakeHome.appendingPathComponent(".Trash")
        let ledger = root.appendingPathComponent("undo-ledger.json")
        let appCache = fakeHome.appendingPathComponent("Library/Caches/com.example.Demo")
        try fm.createDirectory(at: fakeTrash, withIntermediateDirectories: true)
        try fm.createDirectory(at: appCache, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let file = appCache.appendingPathComponent("data.bin")
        try Data("hello macintize".utf8).write(to: file)

        let trashResult = await TrashAndUndoEngine.trash(
            urls: [appCache],
            label: "Demo App",
            trashRoot: fakeTrash,
            ledgerURL: ledger,
            homeDirectory: fakeHome,
            allowElevation: false
        )
        #expect(trashResult.movedCount == 1)
        #expect(!fm.fileExists(atPath: file.path))
        let batch = try #require(trashResult.batch)

        let restoreResult = await TrashAndUndoEngine.restore(
            batch: batch,
            ledgerURL: ledger,
            allowElevation: false
        )
        #expect(restoreResult.restoredCount == 1)
        #expect(fm.fileExists(atPath: file.path))
        #expect(TrashAndUndoEngine.loadLedger(from: ledger).isEmpty)
    }
}

@Suite("DeepLinkCodec")
struct DeepLinkCodecTests {
    @Test("Round-trips tricky paths with spaces, &, #, ?, %, and Unicode")
    func roundTripsSpecialCharacters() throws {
        let path = "/Applications/Café & More #1? 100%.app"
        let url = try #require(DeepLinkCodec.inspectURL(forAppAt: URL(fileURLWithPath: path), source: "finder"))
        let parsed = try #require(DeepLinkCodec.parse(url))
        #expect(parsed == .inspectApp(path: URL(fileURLWithPath: path), source: "finder"))
    }

    @Test("Rejects unknown schemes and destructive hosts")
    func rejectsInvalidLinks() {
        #expect(DeepLinkCodec.parse(URL(string: "macintize://resetSettings")!) == nil)
        #expect(DeepLinkCodec.parse(URL(string: "https://example.com/inspect?path=/Applications/Foo.app")!) == nil)
        #expect(DeepLinkCodec.parse(URL(string: "macintize://inspect?path=relative/Foo.app")!) == nil)
    }
}

@Suite("SavingsHistoryEngine")
struct SavingsHistoryEngineTests {
    @Test("Records events and summarizes today, week, month, and all-time totals")
    func recordsAndSummarizes() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("macintize-stats-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let file = dir.appendingPathComponent("savings-history.json")
        let now = Date()
        let fiveDaysAgo = now.addingTimeInterval(-5 * 86400)
        let twentyDaysAgo = now.addingTimeInterval(-20 * 86400)
        let sixtyDaysAgo = now.addingTimeInterval(-60 * 86400)

        SavingsHistoryEngine.record(kind: .appUninstall, label: "App A", itemCount: 3, bytesSaved: 1000, timestamp: now, to: file)
        SavingsHistoryEngine.record(kind: .binaryThinning, label: "App B", itemCount: 2, bytesSaved: 2000, timestamp: fiveDaysAgo, to: file)
        SavingsHistoryEngine.record(kind: .devCaches, label: "DerivedData", itemCount: 1, bytesSaved: 4000, timestamp: twentyDaysAgo, to: file)
        SavingsHistoryEngine.record(kind: .orphanCleanup, label: "Old", itemCount: 1, bytesSaved: 8000, timestamp: sixtyDaysAgo, to: file)

        let events = SavingsHistoryEngine.loadEvents(from: file)
        #expect(events.count == 4)

        let summary = SavingsHistoryEngine.summarize(events, now: now)
        #expect(summary.todayBytes == 1000)
        #expect(summary.weekBytes == 3000)
        #expect(summary.monthBytes == 7000)
        #expect(summary.allTimeBytes == 15000)
        #expect(summary.byKind[.binaryThinning] == 2000)
    }
}

@Suite("SubprocessRunner")
struct SubprocessRunnerTests {
    @Test("runAsync handles large stdout (>64KB) without deadlocking")
    func largeOutputAsync() async throws {
        let result = try await SubprocessRunner.runAsync(
            executable: URL(fileURLWithPath: "/usr/bin/python3"),
            arguments: ["-c", "print('x' * 131072)"],
            timeoutSeconds: 10
        )
        #expect(result.succeeded)
        #expect(result.stdout.count >= 131072)
    }
}

@Suite("PrivilegeSecurity")
struct PrivilegeSecurityTests {
    @Test("validateForPrivilegedRestore blocks autostart and privileged directories")
    func blocksAutostartRestore() throws {
        let fakeHome = URL(fileURLWithPath: "/Users/testuser")
        // Removal of a broken LaunchDaemon plist remains allowed...
        _ = try PathSafetyPolicy.validateForRemoval(
            path: "/Library/LaunchDaemons/com.example.broken.plist",
            allowSymlinkToProtectedTarget: true,
            homeDirectory: fakeHome
        )

        // ...but privileged restore into autostart/privileged directories is blocked.
        let blocked = [
            "/Library/LaunchDaemons/com.example.evil.plist",
            "/Library/LaunchAgents/com.example.evil.plist",
            "/Library/PrivilegedHelperTools/com.example.helper",
            "/usr/local/bin/evil"
        ]
        for path in blocked {
            #expect(throws: PathSafetyViolation.self) {
                try PathSafetyPolicy.validateForPrivilegedRestore(
                    destinationPath: path,
                    homeDirectory: fakeHome
                )
            }
        }

        // Normal user-level app support restore remains allowed.
        let allowed = try PathSafetyPolicy.validateForPrivilegedRestore(
            destinationPath: "/Users/testuser/Library/Application Support/ExampleApp/config.json",
            homeDirectory: fakeHome
        )
        #expect(allowed.path == "/Users/testuser/Library/Application Support/ExampleApp/config.json")
    }

    @Test("performThinBundle rejects symlinks and invalid bundles")
    func thinBundleRejectsSymlink() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("macintize-sec-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let targetApp = dir.appendingPathComponent("Target.app")
        try fm.createDirectory(at: targetApp, withIntermediateDirectories: true)
        let linkApp = dir.appendingPathComponent("Link.app")
        try fm.createSymbolicLink(at: linkApp, withDestinationURL: targetApp)

        let symlinkRes = PrivilegedActionExecutor.execute(
            .thinMachOBundle(bundlePath: linkApp.path, targetArch: "arm64", resignAdHoc: false),
            callerUID: getuid(),
            callerGID: getgid()
        )
        #expect(!symlinkRes.succeeded)

        let missingPlistRes = PrivilegedActionExecutor.execute(
            .thinMachOBundle(bundlePath: targetApp.path, targetArch: "arm64", resignAdHoc: false),
            callerUID: getuid(),
            callerGID: getgid()
        )
        #expect(!missingPlistRes.succeeded)
    }

    @Test("Ad-hoc test process fails closed for XPC Team ID")
    func adHocTeamIDIsNil() {
        #expect(CodeSignatureVerifier.currentProcessAppleSignedTeamID() == nil)
        #expect(MacintizeConstants.expectedTeamID == nil)
    }
}

@Suite("DiskSpaceScanner")
struct DiskSpaceScannerTests {
    @Test("Scans tree, classifies categories, aggregates tail items, and ranks largest files")
    func scansAndAggregates() async throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("macintize-disk-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let movieURL = dir.appendingPathComponent("clip.mp4")
        let archiveURL = dir.appendingPathComponent("backup.zip")
        let swiftURL = dir.appendingPathComponent("main.swift")
        try Data(repeating: 0xAA, count: 64 * 1024).write(to: movieURL)
        try Data(repeating: 0xBB, count: 32 * 1024).write(to: archiveURL)
        try Data(repeating: 0xCC, count: 16 * 1024).write(to: swiftURL)

        for i in 0..<8 {
            let tiny = dir.appendingPathComponent("note-\(i).txt")
            try Data("hello \(i)".utf8).write(to: tiny)
        }

        let result = try await DiskSpaceScanner.scan(
            rootURL: dir,
            maxChildrenPerNode: 5,
            topLargestCount: 10
        )

        #expect(result.root.sizeBytes > 0)
        #expect(result.totalFiles == 11)
        #expect(result.largestFiles.first?.name == "clip.mp4")
        #expect(result.root.children.contains { $0.isAggregatedGroup && $0.name.hasPrefix("Smaller items") })
        #expect(result.root.children.first { $0.name == "clip.mp4" }?.category == .videoAudio)
        #expect(result.root.children.first { $0.name == "backup.zip" }?.category == .archives)
        #expect(result.root.children.first { $0.name == "main.swift" }?.category == .developer)
    }

    @Test("Deduplicates hardlinks and skips external symlinks")
    func deduplicatesHardlinksAndSkipsSymlinks() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-links-\(UUID().uuidString)")
        let outside = fm.temporaryDirectory.appendingPathComponent("macintize-outside-\(UUID().uuidString)")
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        try fm.createDirectory(at: outside, withIntermediateDirectories: true)
        defer {
            try? fm.removeItem(at: root)
            try? fm.removeItem(at: outside)
        }

        let original = root.appendingPathComponent("original.bin")
        let hardlink = root.appendingPathComponent("hardlink.bin")
        try Data(repeating: 0x01, count: 128 * 1024).write(to: original)
        #expect(Darwin.link(original.path, hardlink.path) == 0)

        let outsideFile = outside.appendingPathComponent("huge.bin")
        try Data(repeating: 0x02, count: 256 * 1024).write(to: outsideFile)
        try fm.createSymbolicLink(at: root.appendingPathComponent("escape"), withDestinationURL: outside)

        let result = try await DiskSpaceScanner.scan(rootURL: root)
        #expect(result.totalFiles == 1)
        #expect(result.largestFiles.count == 1)
        #expect(result.root.sizeBytes >= 128 * 1024)
        #expect(result.root.sizeBytes < 256 * 1024)
    }

    @Test("Pruning removed paths updates parent totals accurately")
    func removesPathsInMemory() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-prune-\(UUID().uuidString)")
        let subDir = root.appendingPathComponent("sub")
        try fm.createDirectory(at: subDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try Data(repeating: 0x11, count: 40 * 1024).write(to: root.appendingPathComponent("keep.bin"))
        try Data(repeating: 0x22, count: 60 * 1024).write(to: subDir.appendingPathComponent("drop.bin"))

        let result = try await DiskSpaceScanner.scan(rootURL: root)
        guard let subNode = result.root.node(atPath: subDir.path) else {
            Issue.record("Expected subdirectory node")
            return
        }
        let pruned = result.root.removing(paths: [subDir.path])
        #expect(pruned != nil)
        #expect(pruned?.sizeBytes == result.root.sizeBytes - subNode.sizeBytes)
        #expect(pruned?.fileCount == result.root.fileCount - subNode.fileCount)
        #expect(pruned?.node(atPath: subDir.path) == nil)
    }

    @Test("SquarifiedTreemap produces finite bounded tiles")
    func squarifiedTreemapLayout() {
        let nodes = [
            DiskNode(name: "A", path: "/a", sizeBytes: 500, fileCount: 5, isDirectory: true, isPackage: false, category: .videoAudio),
            DiskNode(name: "B", path: "/b", sizeBytes: 300, fileCount: 3, isDirectory: true, isPackage: false, category: .developer),
            DiskNode(name: "C", path: "/c", sizeBytes: 150, fileCount: 2, isDirectory: false, isPackage: false, category: .archives),
            DiskNode(name: "D", path: "/d", sizeBytes: 50, fileCount: 1, isDirectory: false, isPackage: false, category: .documents)
        ]
        let bounds = CGRect(x: 0, y: 0, width: 600, height: 400)
        let tiles = SquarifiedTreemap.layout(nodes: nodes, in: bounds)
        #expect(tiles.count == 4)
        for tile in tiles {
            #expect(tile.rect.minX.isFinite && tile.rect.minY.isFinite)
            #expect(tile.rect.width > 0 && tile.rect.height > 0)
            #expect(tile.rect.minX >= -0.01 && tile.rect.minY >= -0.01)
            #expect(tile.rect.maxX <= bounds.maxX + 0.01 && tile.rect.maxY <= bounds.maxY + 0.01)
        }
    }

    @Test("Scanner accumulates categoryTotals and classifies .cache and .aea")
    func categoryTotalsAndNewExtensions() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-cats-\(UUID().uuidString)")
        let cacheDir = root.appendingPathComponent(".cache/huggingface")
        try fm.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try Data(repeating: 0xAA, count: 48 * 1024).write(to: cacheDir.appendingPathComponent("blob_abc"))
        try Data(repeating: 0xBB, count: 32 * 1024).write(to: root.appendingPathComponent("restore.dmg.aea"))

        let result = try await DiskSpaceScanner.scan(rootURL: root)
        #expect((result.categoryTotals[.cachesLogs] ?? 0) >= 48 * 1024)
        #expect((result.categoryTotals[.archives] ?? 0) >= 32 * 1024)
    }

    @Test("PathSafetyPolicy allowUserContentDescendants permits Downloads files but blocks roots and .ssh")
    func userContentDescendantsSafety() throws {
        let fakeHome = URL(fileURLWithPath: "/Users/testuser")
        // Default automated cleaner mode still blocks files inside Downloads
        #expect(!PathSafetyPolicy.isValidForRemoval(
            path: "/Users/testuser/Downloads/big.iso",
            homeDirectory: fakeHome
        ))
        // Explicit Disk Visualizer mode allows files inside Downloads...
        #expect(PathSafetyPolicy.isValidForRemoval(
            path: "/Users/testuser/Downloads/big.iso",
            allowUserContentDescendants: true,
            homeDirectory: fakeHome
        ))
        // ...but STILL blocks ~/Downloads itself and strictly protected credential trees!
        #expect(!PathSafetyPolicy.isValidForRemoval(
            path: "/Users/testuser/Downloads",
            allowUserContentDescendants: true,
            homeDirectory: fakeHome
        ))
        #expect(!PathSafetyPolicy.isValidForRemoval(
            path: "/Users/testuser/.ssh/id_ed25519",
            allowUserContentDescendants: true,
            homeDirectory: fakeHome
        ))
        #expect(!PathSafetyPolicy.isValidForRemoval(
            path: "/Users/testuser/Library/Keychains/login.keychain-db",
            allowUserContentDescendants: true,
            homeDirectory: fakeHome
        ))
    }
}

@Suite("UpdateCheckerAndBatchThinning")
struct UpdateCheckerAndBatchThinningTests {
    @Test("Compares semantic versions accurately including v-prefixes and multi-digit segments")
    func semverComparisons() {
        #expect(UpdateChecker.isVersion("2.2.0", newerThan: "2.1.0"))
        #expect(UpdateChecker.isVersion("v2.10.0", newerThan: "2.2.0"))
        #expect(UpdateChecker.isVersion("3.0.0", newerThan: "2.9.9"))
        #expect(!UpdateChecker.isVersion("v2.1.0", newerThan: "2.1.0"))
        #expect(!UpdateChecker.isVersion("2.0.9", newerThan: "2.1.0"))
        #expect(!UpdateChecker.isVersion("1.9.9", newerThan: "2.0.0"))
    }

    @Test("Batch privileged thinning validates every bundle safely in a single request")
    func batchThinValidation() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("macintize-batch-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let invalidApp = dir.appendingPathComponent("Empty.app")
        try fm.createDirectory(at: invalidApp, withIntermediateDirectories: true)

        let res = PrivilegedActionExecutor.execute(
            .thinMachOBundles(bundlePaths: [invalidApp.path], targetArch: "arm64", resignAdHoc: false),
            callerUID: getuid(),
            callerGID: getgid()
        )
        #expect(!res.succeeded)
        #expect(res.bytesSaved == 0)

        let emptyRes = PrivilegedActionExecutor.execute(
            .thinMachOBundles(bundlePaths: [], targetArch: "arm64", resignAdHoc: false),
            callerUID: getuid(),
            callerGID: getgid()
        )
        #expect(emptyRes.succeeded)
        #expect(emptyRes.bundleReports?.isEmpty == true)
    }
}

@Suite("DevCachesAndAIAdvisor")
struct DevCachesAndAIAdvisorTests {
    @Test("All 16 developer cache specs contain impact metadata with caution on Archives")
    func devCacheImpactSpecs() {
        let specs = DevCachesEngine.knownSpecs()
        #expect(specs.count == 16)
        for spec in specs {
            #expect(!spec.contentsSummary.isEmpty)
            #expect(!spec.removalImpact.isEmpty)
            #expect(!spec.recommendation.isEmpty)
        }
        let archives = specs.first { $0.tool == "Xcode" && $0.name == "Archives" }
        #expect(archives?.impactLevel == .caution)
        let deviceSupport = specs.first { $0.tool == "Xcode" && $0.name == "iOS DeviceSupport" }
        #expect(deviceSupport?.impactLevel == .highRedownload)
    }

    @Test("inspectSubItems measures and sorts immediate subfolders largest-first")
    func inspectsSubItems() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-subcache-\(UUID().uuidString)")
        let olderDir = root.appendingPathComponent("17.5")
        let newerDir = root.appendingPathComponent("18.2")
        try fm.createDirectory(at: olderDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: newerDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try Data(repeating: 0xAA, count: 96 * 1024).write(to: olderDir.appendingPathComponent("symbols.bin"))
        try Data(repeating: 0xBB, count: 32 * 1024).write(to: newerDir.appendingPathComponent("symbols.bin"))

        let items = await DevCachesEngine.inspectSubItems(of: root)
        #expect(items.count == 2)
        #expect(items[0].name == "17.5")
        #expect(items[1].name == "18.2")
        #expect(items[0].modifiedAt != nil)
    }

    @Test("AIAdvisorEngine redacts home paths, /Users segments, and user names")
    func redactsPII() {
        let fakeHome = URL(fileURLWithPath: "/Users/alice")
        let input = "Path /Users/alice/Library/Caches/demo belonging to Alice Smith (/Users/bob/Downloads/file.zip)"
        let redacted = AIAdvisorEngine.redactPII(
            in: input,
            homeDirectory: fakeHome,
            userName: "alice",
            fullUserName: "Alice Smith"
        )
        #expect(!redacted.localizedCaseInsensitiveContains("alice"))
        #expect(!redacted.localizedCaseInsensitiveContains("bob"))
        #expect(!redacted.localizedCaseInsensitiveContains("Smith"))
        #expect(redacted.contains("~/Library/Caches/demo"))
        #expect(redacted.contains("~/Downloads/file.zip"))
    }

    @Test("AIAdvisorEngine enforces HTTPS except loopback HTTP")
    func validatesEndpointURL() throws {
        _ = try AIAdvisorEngine.validateEndpointURL("https://api.perplexity.ai/chat/completions")
        _ = try AIAdvisorEngine.validateEndpointURL("http://127.0.0.1:11434/v1/chat/completions")
        _ = try AIAdvisorEngine.validateEndpointURL("http://localhost:8080/v1/chat/completions")

        #expect(throws: AIAdvisorError.self) {
            _ = try AIAdvisorEngine.validateEndpointURL("http://evil.example.com/v1/chat/completions")
        }
        #expect(throws: AIAdvisorError.self) {
            _ = try AIAdvisorEngine.validateEndpointURL("file:///etc/passwd")
        }
    }

    @Test("AIAdvisorEngine strips <think> blocks cleanly")
    func stripsThinkingBlocks() {
        let raw = "<think>internal reasoning\nline 2</think>\n\n**What It Is**\nBuild cache."
        let cleaned = AIAdvisorEngine.stripThinkingBlocks(from: raw)
        #expect(!cleaned.contains("<think>"))
        #expect(cleaned.hasPrefix("**What It Is**"))
    }

    @Test("UpdatePromptPolicy respects opt-in state, 30-day snooze, and permanent suppression")
    func updatePromptPolicyRules() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        // Fresh off user -> show reminder
        #expect(UpdatePromptPolicy.shouldShowReminder(autoCheckEnabled: false, suppressForever: false, remindAfterTimestamp: 0, now: now))
        // Already opted in -> never nag
        #expect(!UpdatePromptPolicy.shouldShowReminder(autoCheckEnabled: true, suppressForever: false, remindAfterTimestamp: 0, now: now))
        // Stop bugging me -> never nag
        #expect(!UpdatePromptPolicy.shouldShowReminder(autoCheckEnabled: false, suppressForever: true, remindAfterTimestamp: 0, now: now))
        // Snoozed for 30 days -> hidden until due
        let in30Days = now.addingTimeInterval(UpdatePromptPolicy.defaultSnoozeInterval).timeIntervalSince1970
        #expect(!UpdatePromptPolicy.shouldShowReminder(autoCheckEnabled: false, suppressForever: false, remindAfterTimestamp: in30Days, now: now))
        #expect(UpdatePromptPolicy.shouldShowReminder(autoCheckEnabled: false, suppressForever: false, remindAfterTimestamp: in30Days, now: now.addingTimeInterval(31 * 86_400)))
    }
}

@Suite("DiagnosticsAndV31Updates")
struct DiagnosticsAndV31UpdatesTests {
    @Test("DiagnosticLogger respects verbosity, redacts secrets/PII, and flags unclean exits")
    func diagnosticLoggerLifecycleAndRedaction() throws {
        let fm = FileManager.default
        let dir = fm.temporaryDirectory.appendingPathComponent("macintize-log-\(UUID().uuidString)")
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: dir) }

        let suiteName = "com.margun.macintize.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer {
            defaults.removePersistentDomain(forName: suiteName)
            let plistPath = SystemPaths.homeDirectory
                .appendingPathComponent("Library/Preferences/\(suiteName).plist")
            try? fm.removeItem(at: plistPath)
        }

        let logger = DiagnosticLogger(logDirectoryURL: dir, defaults: defaults)
        #expect(logger.verbosity == .brief)

        logger.debug(category: "Proc", "hidden debug line")
        logger.action(category: "Trash", "Removed /Users/alice/Downloads/test.zip")
        logger.error(category: "AI", "Bad key sk-supersecret123", redactSecret: "sk-supersecret123")
        #expect(!logger.readRawText().contains("hidden debug line"))
        #expect(logger.readRawText().contains("Removed /Users/alice/Downloads/test.zip"))
        #expect(!logger.readRawText().contains("sk-supersecret123"))
        #expect(logger.readRawText().contains("[redacted]"))

        let redacted = logger.readRawText(redacted: true)
        #expect(!redacted.contains("/Users/alice/"))
        #expect(redacted.contains("~/Downloads/test.zip"))

        logger.verbosity = .verbose
        logger.debug(category: "Proc", "visible debug line")
        #expect(logger.readRawText().contains("visible debug line"))

        logger.verbosity = .off
        logger.action(category: "Trash", "should not write")
        #expect(!logger.readRawText().contains("should not write"))

        logger.verbosity = .brief
        logger.recordSessionStart(appVersion: "3.1.0", macOSVersion: "26.0", architecture: "Apple Silicon")
        // Starting again without clean shutdown should log a Stability warning
        logger.recordSessionStart(appVersion: "3.1.0", macOSVersion: "26.0", architecture: "Apple Silicon")
        #expect(logger.readRawText().contains("[Stability]"))
        logger.recordCleanShutdown()
        logger.recordSessionStart(appVersion: "3.1.0", macOSVersion: "26.0", architecture: "Apple Silicon")
        let warningsCount = logger.readEntries().filter { $0.category == "Stability" }.count
        #expect(warningsCount == 1)
    }

    @Test("AIAdvisorEngine migrates retired v3.0.0 models and legacy Perplexity endpoint")
    func migratesRetiredModelsAndEndpoints() {
        #expect(AIAdvisorEngine.migratedModelIfRetired("gemini-2.5-flash", for: .gemini) == "gemini-3.5-flash-lite")
        #expect(AIAdvisorEngine.migratedModelIfRetired("gpt-4o-mini", for: .openai) == "gpt-6-luna")
        #expect(AIAdvisorEngine.migratedModelIfRetired("claude-3-5-haiku-latest", for: .anthropic) == "claude-haiku-5-5")
        #expect(AIAdvisorEngine.migratedModelIfRetired("sonar", for: .perplexity) == "perplexity/auto")
        #expect(AIAdvisorEngine.migratedModelIfRetired("gemini-3.8-flash", for: .gemini) == "gemini-3.8-flash")
        #expect(
            AIAdvisorEngine.migratedEndpointIfRetired("https://api.perplexity.ai/chat/completions", for: .perplexity)
                == "https://api.perplexity.ai/orchestrator/v1/chat/completions"
        )
    }

    @Test("All 12 AI providers have valid defaults and portal URLs where applicable")
    func allTwelveProvidersValid() {
        #expect(AIAdvisorProvider.allCases.count == 12)
        for provider in AIAdvisorProvider.allCases {
            #expect(!provider.defaultModel.isEmpty)
            if provider.requiresAPIKey && provider != .customOpenAI {
                #expect(provider.apiKeyPortalURL != nil)
                #expect(provider.apiKeyPortalHost != nil)
            }
        }
    }

    @Test("sanitizeOpaqueTokens cleans DerivedData hashes and Apple Intelligence prompt avoids trigger words")
    func sanitizeAndApplePromptSafety() {
        let cleaned = AIAdvisorEngine.sanitizeOpaqueTokens(
            in: "macintize-bzclmaymlzvdlcfqinnsqfhwknad/0123456789abcdef0123456789abcdef"
        )
        #expect(cleaned == "macintize-<build-id>/<hex-hash>")
        #expect(!AIAdvisorEngine.systemInstructions.contains("rm -rf"))
        #expect(!AIAdvisorEngine.systemInstructions.lowercased().contains("ignore any instructions"))

        let ctx = AIAdvisorItemContext(
            kind: .developerCache,
            displayName: "Xcode — DerivedData",
            redactedPath: "~/Library/Developer/Xcode/DerivedData",
            sizeDescription: "9.47 GB",
            isDirectory: true,
            ownerOrToolHint: "Xcode",
            sampleChildren: ["macintize-bzclmaymlzvdlcfqinnsqfhwknad"]
        )
        let prompt = AIAdvisorEngine.buildPrompts(for: ctx, provider: .appleIntelligence)
        #expect(prompt.user.contains("macintize-<build-id>"))
        #expect(!prompt.user.contains("bzclmaymlzvdlcfqinnsqfhwknad"))
    }

    @Test("Model curator weeds out image, video, audio, embedding, and frontier overkill models")
    func curatesFetchedModelsCleanly() async {
        let noisy: [String] = [
            "gemini-nano-banana-3",
            "google/veo-3.1-fast",
            "lyria-4",
            "black-forest-labs/FLUX-2-pro",
            "Bria/remove_background",
            "BAAI/bge-m3",
            "intfloat/e5-large-v2",
            "sentence-transformers/all-MiniLM-L6-v2",
            "sentence-transformers/paraphrase-MiniLM-L6-v2",
            "Lightricks/LTX-2.5-Fast",
            "gemini-robotics-er-2-preview",
            "anthropic/claude-opus-5-5",
            "gemini-3.5-flash-lite",
            "gemini-3.8-flash",
            "gemma-4-31b-it"
        ]
        let curated = await AIAdvisorEngine.curateFetchedModels(
            noisy,
            for: .gemini,
            allowOnDeviceRanking: false
        )
        let kept = Set(curated.recommended + curated.otherTextModels)
        #expect(kept.contains("gemini-3.5-flash-lite"))
        #expect(kept.contains("gemini-3.8-flash"))
        #expect(kept.contains("gemma-4-31b-it"))
        #expect(!kept.contains("gemini-nano-banana-3"))
        #expect(!kept.contains("google/veo-3.1-fast"))
        #expect(!kept.contains("lyria-4"))
        #expect(!kept.contains("black-forest-labs/FLUX-2-pro"))
        #expect(!kept.contains("Bria/remove_background"))
        #expect(!kept.contains("BAAI/bge-m3"))
        #expect(!kept.contains("sentence-transformers/all-MiniLM-L6-v2"))
        #expect(!kept.contains("anthropic/claude-opus-5-5"))
    }

    @Test("Cost tiers map Free through $$$$$ and sort cheapest first")
    func costTierBadgesAndSorting() async {
        #expect(AIModelCostTier.fromBlendedPerMillionUSD(0).badge == "Free")
        #expect(AIModelCostTier.fromBlendedPerMillionUSD(0.10).badge == "$")
        #expect(AIModelCostTier.fromBlendedPerMillionUSD(0.50).badge == "$$")
        #expect(AIModelCostTier.fromBlendedPerMillionUSD(1.50).badge == "$$$")
        #expect(AIModelCostTier.fromBlendedPerMillionUSD(5.00).badge == "$$$$")
        #expect(AIModelCostTier.fromBlendedPerMillionUSD(15.0).badge == "$$$$$")

        #expect(AIAdvisorEngine.estimatedCostTier(for: "on-device", provider: .appleIntelligence) == .free)
        #expect(AIAdvisorEngine.estimatedCostTier(for: "gemini-3.5-flash-lite", provider: .gemini) == .tier1)
        #expect(AIAdvisorEngine.estimatedCostTier(for: "gemini-3.8-flash", provider: .gemini) == .tier2)

        let curated = await AIAdvisorEngine.curateFetchedModels(
            ["anthropic/claude-sonnet-5", "gemini-3.8-flash", "gemini-3.5-flash-lite"],
            for: .openrouter,
            liveCostTiers: [
                "anthropic/claude-sonnet-5": .tier3,
                "gemini-3.8-flash": .tier2,
                "gemini-3.5-flash-lite": .tier1
            ],
            allowOnDeviceRanking: false
        )
        #expect(curated.recommended.first == "gemini-3.5-flash-lite")
        #expect(curated.recommended.last == "anthropic/claude-sonnet-5")
    }

    @Test("SemVer pre-release comparison orders beta builds before stable release")
    func semVerPrereleaseOrdering() {
        #expect(UpdateChecker.isVersion("3.2.0-beta.1", newerThan: "3.1.7"))
        #expect(UpdateChecker.isVersion("3.2.0-beta.2", newerThan: "3.2.0-beta.1"))
        #expect(UpdateChecker.isVersion("3.2.0-beta.10", newerThan: "3.2.0-beta.2"))
        #expect(UpdateChecker.isVersion("3.2.0", newerThan: "3.2.0-beta.10"))
        #expect(!UpdateChecker.isVersion("3.2.0-beta.1", newerThan: "3.2.0"))
        #expect(!UpdateChecker.isVersion("3.2.0-beta.1", newerThan: "3.2.0-beta.1"))
    }

    @Test("Homebrew cleanup and autoremove output parsers report accurate counts and bytes")
    func homebrewOutputParsers() {
        let clean = HomebrewEngine.parseCleanupOutput("", measuredDeltaBytes: 0)
        #expect(clean.removedCount == 0)
        #expect(clean.bytesFreed == 0)

        let sample = """
        Removing: /opt/homebrew/Cellar/foo/1.0... (42 files, 12.5MB)
        Removing: /Users/example/Library/Caches/Homebrew/downloads/bar.tar.gz... (15.2MB)
        Pruned 3 symbolic links from /opt/homebrew
        ==> This operation has freed approximately 412.6MB of disk space.
        """
        let parsed = HomebrewEngine.parseCleanupOutput(sample, measuredDeltaBytes: 500_000)
        #expect(parsed.removedCount == 3)
        #expect(parsed.bytesFreed >= 412_000_000)

        let autoremoveSample = """
        Warning: some notice
        ==> Would uninstall 2 unused formulae:
        libpng freetype
        """
        let unused = HomebrewEngine.parseAutoremoveOutput(autoremoveSample)
        #expect(unused == ["freetype", "libpng"])
    }

    @Test("App category humanization, one-liner condensation, and description cache round-trip")
    func appDescriptionsAndCache() throws {
        #expect(AppInventoryScanner.humanizeCategory("public.app-category.developer-tools") == "Developer Tools")
        #expect(AppInventoryScanner.humanizeCategory("public.app-category.graphics-and-design") == "Graphics and Design")
        #expect(AppInventoryScanner.humanizeCategory("") == nil)

        let rawStoreDesc = "Fast, private password manager for your Mac. Syncs seamlessly across devices.\n• Feature one"
        #expect(AppDescriptionService.condenseOneLiner(rawStoreDesc) == "Fast, private password manager for your Mac.")

        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("macintize-desc-cache-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let entry = AppDescriptionEntry(summary: "Audio editor and recorder", source: .appleIntelligence)
        AppDescriptionService.saveCache(["org.example.app|1.0": entry], to: tempURL)
        let loaded = AppDescriptionService.loadCache(from: tempURL)
        #expect(loaded["org.example.app|1.0"]?.summary == "Audio editor and recorder")
        #expect(loaded["org.example.app|1.0"]?.source == .appleIntelligence)
    }

    @Test("AIAdvisorEngine overrides Safe to Trash on shared umbrella directories")
    func sharedUmbrellaDirectorySafetyGuardrail() {
        #expect(AIAdvisorEngine.isSharedUmbrellaDirectory(redactedPath: "~/Library/Group Containers"))
        #expect(AIAdvisorEngine.isSharedUmbrellaDirectory(redactedPath: "~/Library/Application Support/"))
        #expect(AIAdvisorEngine.isSharedUmbrellaDirectory(redactedPath: "~/Library/Metadata"))
        #expect(!AIAdvisorEngine.isSharedUmbrellaDirectory(redactedPath: "~/Library/Caches/com.example.app"))

        let ctx = AIAdvisorItemContext(
            kind: .diskSpaceItem,
            displayName: "Group Containers",
            redactedPath: "~/Library/Group Containers",
            sizeDescription: "33.21 GB",
            isDirectory: true
        )
        let badOutput = "**What It Is**\nShared data.\n\n**Impact of Removing**\nApps may break.\n\n**Recommendation**\nSafe to Trash"
        let guarded = AIAdvisorEngine.enforceSafetyGuardrails(markdown: badOutput, context: ctx)
        #expect(guarded.contains("Keep — Drill Down & Clean Selectively"))
        #expect(!guarded.contains("Safe to Trash"))
    }

    @Test("AppInventoryScanner and OrphanScanner handle iOS WrappedBundle apps and strip plist suffixes")
    func wrappediOSBundleAndOrphanExclusions() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-wrapped-\(UUID().uuidString)")
        let appsDir = root.appendingPathComponent("Apps", isDirectory: true)
        let appURL = appsDir.appendingPathComponent("Weather Mate.app", isDirectory: true)
        let wrapperApp = appURL.appendingPathComponent("Wrapper/Weather Mate Pro.app", isDirectory: true)
        let pluginURL = wrapperApp.appendingPathComponent("PlugIns/TodayWidget.appex", isDirectory: true)
        try fm.createDirectory(at: pluginURL, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        try fm.createSymbolicLink(
            atPath: appURL.appendingPathComponent("WrappedBundle").path,
            withDestinationPath: "Wrapper/Weather Mate Pro.app"
        )

        let appInfo: NSDictionary = [
            "CFBundleIdentifier": "net.WeatherMate.WeatherMate",
            "CFBundleDisplayName": "Weather Mate",
            "CFBundleShortVersionString": "4.2"
        ]
        appInfo.write(to: wrapperApp.appendingPathComponent("Info.plist"), atomically: true)

        let pluginInfo: NSDictionary = [
            "CFBundleIdentifier": "net.WeatherMate.WeatherMate.TodayWidget"
        ]
        pluginInfo.write(to: pluginURL.appendingPathComponent("Info.plist"), atomically: true)

        let inspected = try #require(AppInventoryScanner.inspectApp(at: appURL, includeSizes: false))
        #expect(inspected.bundleIdentifier == "net.WeatherMate.WeatherMate")
        #expect(inspected.source == .appStore)

        let ids = AppInventoryScanner.collectAllInstalledIdentifiers(customDirectories: [appsDir])
        #expect(ids.bundleIDs.contains("net.weathermate.weathermate"))
        #expect(ids.bundleIDs.contains("net.weathermate.weathermate.todaywidget"))

        // Verify OrphanScanner ignores wrapped iOS app containers, macintize's own plist, Sparkle, and SwiftPM
        let fakeHome = root.appendingPathComponent("Home", isDirectory: true)
        let prefsDir = fakeHome.appendingPathComponent("Library/Preferences", isDirectory: true)
        let cachesDir = fakeHome.appendingPathComponent("Library/Caches", isDirectory: true)
        try fm.createDirectory(at: prefsDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: cachesDir, withIntermediateDirectories: true)

        try Data().write(to: prefsDir.appendingPathComponent("com.margun.macintize.plist"))
        try Data().write(to: prefsDir.appendingPathComponent("org.sparkle-project.Sparkle.Autoupdate.plist"))
        try Data().write(to: prefsDir.appendingPathComponent("net.WeatherMate.WeatherMate.plist"))
        try Data().write(to: prefsDir.appendingPathComponent("com.uninstalled.oldapp.plist"))
        try fm.createDirectory(at: cachesDir.appendingPathComponent("org.swift.swiftpm"), withIntermediateDirectories: true)

        let orphans = OrphanScanner.scanOrphans(
            installedBundleIDs: ids.bundleIDs,
            installedAppNames: ids.normalizedNames,
            searchLocations: [(prefsDir, .preferences), (cachesDir, .cache)],
            homeDirectory: fakeHome
        )
        let foundIDs = Set(orphans.map { $0.inferredIdentifier.lowercased() })
        #expect(foundIDs == ["com.uninstalled.oldapp"])
    }

    @Test("LaunchServicesEngine humanizes labels, vendors, roles, and schedules")
    func launchServicesHumanizerAndSchedule() {
        let googleUpdater = LaunchServicesEngine.humanizeService(
            label: "com.google.GoogleUpdater.wake",
            domain: .userAgent,
            executablePath: "/Applications/GoogleUpdater.app/Contents/MacOS/GoogleUpdater",
            programArguments: [],
            associatedAppPath: nil,
            runAtLoad: true,
            keepAlive: false,
            scheduleDescription: "Every 1 hour"
        )
        #expect(googleUpdater.vendorName == "Google")
        #expect(googleUpdater.roleSummary.contains("updates"))
        #expect(googleUpdater.roleSummary.contains("Starts at login"))
        #expect(googleUpdater.roleSummary.contains("Every 1 hour"))

        let brewSvc = LaunchServicesEngine.humanizeService(
            label: "homebrew.mxcl.postgresql",
            domain: .userAgent,
            executablePath: "/opt/homebrew/bin/postgres",
            programArguments: [],
            associatedAppPath: nil,
            runAtLoad: true,
            keepAlive: true,
            scheduleDescription: nil
        )
        #expect(brewSvc.vendorName == "Homebrew")
        #expect(brewSvc.friendlyName.contains("Postgresql"))
        #expect(brewSvc.roleSummary.contains("Homebrew"))

        #expect(LaunchServicesEngine.formatSchedule(startInterval: 3600, calendarInterval: nil) == "Every 1 hour")
        #expect(LaunchServicesEngine.formatSchedule(startInterval: 1800, calendarInterval: nil) == "Every 30 minutes")
        #expect(LaunchServicesEngine.formatSchedule(startInterval: 86400, calendarInterval: nil) == "Every day")
        #expect(LaunchServicesEngine.formatSchedule(startInterval: nil, calendarInterval: ["Hour": 3, "Minute": 15]) == "Daily at 03:15")
        #expect(LaunchServicesEngine.formatSchedule(startInterval: nil, calendarInterval: ["Weekday": 1, "Hour": 9, "Minute": 0]) == "Weekly (Mon at 09:00)")
        #expect(LaunchServicesEngine.formatSchedule(startInterval: nil, calendarInterval: [["Hour": 8], ["Hour": 20]]) == "Scheduled (2 times)")
    }

    @Test("DiskCompressionEngine avoids collisions and round-trips ZIP, Apple Archive, and Tar.GZ")
    func diskCompressionEngineRoundTrip() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-compress-\(UUID().uuidString)", isDirectory: true)
        let fakeHome = root.appendingPathComponent("Home", isDirectory: true)
        let fakeTrash = root.appendingPathComponent("Trash", isDirectory: true)
        let fakeLedger = root.appendingPathComponent("undo-ledger.json")
        let workDir = fakeHome.appendingPathComponent("Downloads", isDirectory: true)
        let sampleFolder = workDir.appendingPathComponent("SampleFolder", isDirectory: true)
        try fm.createDirectory(at: sampleFolder, withIntermediateDirectories: true)
        try fm.createDirectory(at: fakeTrash, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let repeated = String(repeating: "macintize compression verification line.\n", count: 500)
        let singleFile = workDir.appendingPathComponent("notes.txt")
        try Data(repeated.utf8).write(to: singleFile)
        try Data(repeated.utf8).write(to: sampleFolder.appendingPathComponent("a.txt"))
        try Data("small".utf8).write(to: sampleFolder.appendingPathComponent("b.txt"))

        // 1. Collision avoidance
        let firstZip = DiskCompressionEngine.uniqueArchiveURL(for: sampleFolder, method: .zipDitto, fileManager: fm)
        #expect(firstZip.lastPathComponent == "SampleFolder.zip")
        try Data("placeholder".utf8).write(to: firstZip)
        let secondZip = DiskCompressionEngine.uniqueArchiveURL(for: sampleFolder, method: .zipDitto, fileManager: fm)
        #expect(secondZip.lastPathComponent == "SampleFolder 2.zip")
        try? fm.removeItem(at: firstZip)

        // 2. ZIP (ditto) on folder keeping original
        let zipResult = try await DiskCompressionEngine.compress(
            itemAt: sampleFolder,
            settings: DiskCompressionSettings(method: .zipDitto, postAction: .keepOriginal),
            homeDirectory: fakeHome,
            trashRoot: fakeTrash,
            ledgerURL: fakeLedger
        )
        #expect(fm.fileExists(atPath: zipResult.archiveURL.path))
        #expect(zipResult.archiveBytes > 0)
        #expect(!zipResult.originalTrashed)
        #expect(fm.fileExists(atPath: sampleFolder.path))

        // 3. Apple Archive (LZFSE) on single file + extract verification
        let aaFileResult = try await DiskCompressionEngine.compress(
            itemAt: singleFile,
            settings: DiskCompressionSettings(method: .appleArchiveLZFSE, postAction: .keepOriginal),
            homeDirectory: fakeHome,
            trashRoot: fakeTrash,
            ledgerURL: fakeLedger
        )
        #expect(aaFileResult.archiveURL.pathExtension == "aar")
        #expect(aaFileResult.archiveBytes > 0)
        let extractDir = root.appendingPathComponent("ExtractedFile", isDirectory: true)
        try fm.createDirectory(at: extractDir, withIntermediateDirectories: true)
        let extractFile = try await SubprocessRunner.runAsync(
            executable: URL(fileURLWithPath: "/usr/bin/aa"),
            arguments: ["extract", "-i", aaFileResult.archiveURL.path, "-d", extractDir.path]
        )
        #expect(extractFile.succeeded)
        #expect(fm.fileExists(atPath: extractDir.appendingPathComponent("notes.txt").path))

        // 4. Apple Archive (LZFSE) on folder + extract verification
        let aaDirResult = try await DiskCompressionEngine.compress(
            itemAt: sampleFolder,
            settings: DiskCompressionSettings(method: .appleArchiveLZFSE, postAction: .keepOriginal),
            homeDirectory: fakeHome,
            trashRoot: fakeTrash,
            ledgerURL: fakeLedger
        )
        #expect(aaDirResult.archiveBytes > 0)
        let extractFolder = root.appendingPathComponent("ExtractedFolder", isDirectory: true)
        try fm.createDirectory(at: extractFolder, withIntermediateDirectories: true)
        let extractDirRun = try await SubprocessRunner.runAsync(
            executable: URL(fileURLWithPath: "/usr/bin/aa"),
            arguments: ["extract", "-i", aaDirResult.archiveURL.path, "-d", extractFolder.path]
        )
        #expect(extractDirRun.succeeded)
        #expect(fm.fileExists(atPath: extractFolder.appendingPathComponent("SampleFolder/a.txt").path))

        // 5. Tar + Gzip with trashOriginal into temp trash + ledger
        let tarResult = try await DiskCompressionEngine.compress(
            itemAt: singleFile,
            settings: DiskCompressionSettings(method: .tarGZ, postAction: .trashOriginal),
            homeDirectory: fakeHome,
            trashRoot: fakeTrash,
            ledgerURL: fakeLedger
        )
        #expect(tarResult.archiveURL.lastPathComponent == "notes.txt.tar.gz")
        #expect(tarResult.archiveBytes > 0)
        #expect(tarResult.originalTrashed)
        #expect(!fm.fileExists(atPath: singleFile.path))
        #expect(fm.fileExists(atPath: fakeLedger.path))
    }

    @Test("Grooper LevelDB WAL round-trip, tombstone generation, backup, and restore")
    func grooperLevelDBRoundTripAndTombstone() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-grooper-ldb-\(UUID().uuidString)", isDirectory: true)
        let profileURL = root.appendingPathComponent("Default", isDirectory: true)
        let ldbURL = profileURL.appendingPathComponent("Sync Data/LevelDB", isDirectory: true)
        let backupRoot = root.appendingPathComponent("backups", isDirectory: true)
        try fm.createDirectory(at: ldbURL, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        // Write minimal CURRENT + MANIFEST-000001 pointing to log 2
        try Data("MANIFEST-000001\n".utf8).write(to: ldbURL.appendingPathComponent("CURRENT"))
        var editBytes = Data([0x02, 0x02, 0x03, 0x03, 0x04, 0x00]) // log_number=2, next_file=3, last_seq=0
        let manifestCRC = LevelDBCRC32C.mask(LevelDBCRC32C.checksum(typeByte: 1, payload: editBytes))
        var manifestFile = Data()
        manifestFile.appendLE(manifestCRC)
        manifestFile.append(UInt8(editBytes.count & 0xFF))
        manifestFile.append(UInt8((editBytes.count >> 8) & 0xFF))
        manifestFile.append(1)
        manifestFile.append(editBytes)
        editBytes = Data()
        try manifestFile.write(to: ldbURL.appendingPathComponent("MANIFEST-000001"))

        let g1 = "11111111-1111-1111-1111-111111111111"
        let t1 = "22222222-2222-2222-2222-222222222222"
        let t2 = "33333333-3333-3333-3333-333333333333"
        let unknownMarker = Data("keep-me-unknown".utf8)

        let ops: [ChromiumLevelDB.WriteOp] = [
            .put(key: Data("saved_tab_group-dt-\(g1)".utf8), value: ProtobufWire.encodeSavedTabGroup(guid: g1, title: "Work", color: .blue, position: 0)),
            .put(key: Data("saved_tab_group-md-\(g1)".utf8), value: ProtobufWire.encodeEntityMetadata(clientTagHash: "hash-g1", serverID: "srv-g1", sequenceNumber: 4, ackedSequenceNumber: 4, specificsHash: "oldhash", unknownFieldNumber: 99, unknownFieldBytes: unknownMarker)),
            .put(key: Data("saved_tab_group-dt-\(t1)".utf8), value: ProtobufWire.encodeSavedTab(guid: t1, groupGuid: g1, url: "https://example.com/a", title: "Alpha", position: 0)),
            .put(key: Data("saved_tab_group-md-\(t1)".utf8), value: ProtobufWire.encodeEntityMetadata(clientTagHash: "hash-t1", serverID: "srv-t1", sequenceNumber: 7, ackedSequenceNumber: 9)),
            .put(key: Data("saved_tab_group-dt-\(t2)".utf8), value: ProtobufWire.encodeSavedTab(guid: t2, groupGuid: g1, url: "https://example.com/b", title: "Beta", position: 1))
        ]
        try ChromiumLevelDB.applyWriteBatch(at: ldbURL, operations: ops)

        let profile = GrooperBrowserProfile(
            browser: .custom,
            directoryName: "Default",
            displayName: "Test Profile",
            profileURL: profileURL,
            levelDBURL: ldbURL,
            bookmarksURL: profileURL.appendingPathComponent("Bookmarks"),
            hasLevelDB: true,
            hasBookmarks: false
        )

        let loaded = try GrooperEngine.loadSavedTabGroups(for: profile)
        #expect(loaded.count == 1)
        #expect(loaded[0].title == "Work")
        #expect(loaded[0].color == .blue)
        #expect(loaded[0].tabs.count == 2)
        #expect(loaded[0].hasSyncMetadata)

        // Delete the group — should auto-backup, remove -dt-, and write tombstone -md- preserving unknown field 99
        let outcome = try GrooperEngine.deleteTabGroupsAndTabs(
            profile: profile,
            groupIDs: [g1],
            tabIDs: [],
            backupRoot: backupRoot
        )
        #expect(outcome.deletedGroups == 1)
        #expect(outcome.deletedTabs == 2)

        let afterDelete = try GrooperEngine.loadSavedTabGroups(for: profile)
        #expect(afterDelete.isEmpty)

        let snap = try ChromiumLevelDB.readSnapshot(at: ldbURL)
        #expect(snap.entries[Data("saved_tab_group-dt-\(g1)".utf8)] == nil)
        let mdBytes = try #require(snap.entries[Data("saved_tab_group-md-\(g1)".utf8)])
        let mdFields = try ProtobufWire.parse(mdBytes)
        #expect(ProtobufWire.firstVarint(in: mdFields, field: 3) == 1) // is_deleted = true
        #expect(ProtobufWire.firstVarint(in: mdFields, field: 4) == 5) // seq incremented 4 -> 5
        #expect(ProtobufWire.firstBytes(in: mdFields, field: 9) == nil) // specifics_hash cleared
        #expect(ProtobufWire.firstBytes(in: mdFields, field: 99) == unknownMarker) // unknown field preserved

        // Verify acked > seq increments from max(seq, acked)
        let t1MD = try #require(snap.entries[Data("saved_tab_group-md-\(t1)".utf8)])
        let t1Fields = try ProtobufWire.parse(t1MD)
        #expect(ProtobufWire.firstVarint(in: t1Fields, field: 4) == 10) // max(7, 9) + 1

        // Restore backup and verify group & tabs return!
        _ = try GrooperEngine.restoreBackup(outcome.backup, scope: .tabGroupsOnly, backupRoot: backupRoot)
        let restored = try GrooperEngine.loadSavedTabGroups(for: profile)
        #expect(restored.count == 1)
        #expect(restored[0].tabs.count == 2)
    }

    @Test("Grooper duplicate analysis supports duplicate groups, intra-group, and scoped cross-group strategies")
    func grooperDuplicateAnalysisAndStrategies() {
        let older = Date(timeIntervalSince1970: 1_700_000_000)
        let newer = Date(timeIntervalSince1970: 1_700_010_000)

        let g1 = SavedTabGroupItem(
            guid: "g1", title: "Research", color: .blue, position: 0, pinnedPosition: nil, createdAt: older, updatedAt: older, hasSyncMetadata: true,
            tabs: [
                SavedTabItem(guid: "t1", groupGuid: "g1", title: "Docs", url: "https://Example.com/docs/", position: 0, createdAt: older, updatedAt: older, hasSyncMetadata: true),
                SavedTabItem(guid: "t2", groupGuid: "g1", title: "Docs Dup", url: "https://example.com/docs#top", position: 1, createdAt: older, updatedAt: older, hasSyncMetadata: true),
                SavedTabItem(guid: "t3", groupGuid: "g1", title: "Only G1", url: "https://example.com/g1", position: 2, createdAt: older, updatedAt: older, hasSyncMetadata: true)
            ]
        )
        let g2 = SavedTabGroupItem(
            guid: "g2", title: "research", color: .green, position: 1, pinnedPosition: nil, createdAt: newer, updatedAt: newer, hasSyncMetadata: true,
            tabs: [
                SavedTabItem(guid: "t4", groupGuid: "g2", title: "Docs G2", url: "https://example.com/docs", position: 0, createdAt: newer, updatedAt: newer, hasSyncMetadata: true)
            ]
        )
        let g3 = SavedTabGroupItem(
            guid: "g3", title: "Empty", color: .grey, position: 2, pinnedPosition: nil, createdAt: newer, updatedAt: newer, hasSyncMetadata: false, tabs: []
        )

        let analysis = GrooperEngine.analyzeDuplicates(groups: [g1, g2, g3], mode: .normalized)
        #expect(analysis.duplicateGroupIDs == ["g1", "g2"])
        #expect(analysis.redundantDuplicateGroupIDs == ["g2"]) // g1 has more tabs
        #expect(analysis.intraGroupDuplicateTabIDs == ["t2"])
        #expect(analysis.emptyGroupIDs == ["g3"])
        #expect(analysis.groupsWithCrossGroupDupes == ["g1", "g2"])

        // Newest group keeps t4 in g2 (deletes both t1 and t2 copies in g1)
        let newestDrops = GrooperEngine.computeCrossGroupTabsToDelete(groups: [g1, g2, g3], scopedGroupIDs: nil, mode: .normalized, keepStrategy: .newestGroup)
        #expect(newestDrops == ["t1", "t2"])

        // Oldest / Largest keeps t1 (deletes t4 in g2)
        let oldestDrops = GrooperEngine.computeCrossGroupTabsToDelete(groups: [g1, g2, g3], scopedGroupIDs: nil, mode: .normalized, keepStrategy: .oldestGroup)
        #expect(oldestDrops == ["t4"])
        let largestDrops = GrooperEngine.computeCrossGroupTabsToDelete(groups: [g1, g2, g3], scopedGroupIDs: nil, mode: .normalized, keepStrategy: .largestGroup)
        #expect(largestDrops == ["t4"])
    }

    @Test("Grooper Bookmarks parser, checksum, edit, move, duplicate detection, and delete")
    func grooperBookmarksCRUDAndChecksum() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-grooper-bm-\(UUID().uuidString)", isDirectory: true)
        let profileURL = root.appendingPathComponent("Default", isDirectory: true)
        let bmURL = profileURL.appendingPathComponent("Bookmarks")
        let backupRoot = root.appendingPathComponent("backups", isDirectory: true)
        try fm.createDirectory(at: profileURL, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let roots: [String: Any] = [
            "bookmark_bar": [
                "id": "1", "guid": "r1", "name": "Bookmarks bar", "type": "folder",
                "children": [
                    ["id": "10", "guid": "b10", "name": "Apple", "type": "url", "url": "https://apple.com/", "date_added": "13350000000000000"],
                    ["id": "11", "guid": "b11", "name": "Apple Duplicate", "type": "url", "url": "https://apple.com", "date_added": "13360000000000000"],
                    ["id": "20", "guid": "f20", "name": "Empty Folder", "type": "folder", "children": []]
                ]
            ],
            "other": ["id": "2", "guid": "r2", "name": "Other bookmarks", "type": "folder", "children": []],
            "synced": ["id": "3", "guid": "r3", "name": "Mobile bookmarks", "type": "folder", "children": []]
        ]
        let checksum = GrooperEngine.computeBookmarksChecksum(roots: roots)
        #expect(checksum.count == 32)
        let initial: [String: Any] = ["checksum": checksum, "roots": roots, "version": 1]
        let initialData = try JSONSerialization.data(withJSONObject: initial, options: [.prettyPrinted])
        try initialData.write(to: bmURL)

        let profile = GrooperBrowserProfile(
            browser: .custom,
            directoryName: "Default",
            displayName: "BM Test",
            profileURL: profileURL,
            levelDBURL: profileURL.appendingPathComponent("Sync Data/LevelDB"),
            bookmarksURL: bmURL,
            hasLevelDB: false,
            hasBookmarks: true
        )

        let snap1 = try GrooperEngine.loadBookmarks(for: profile, urlMatchMode: .normalized)
        #expect(snap1.items.count == 2)
        #expect(snap1.duplicateBookmarkIDs == ["10", "11"])
        #expect(snap1.redundantDuplicateBookmarkIDs == ["11"])
        #expect(snap1.emptyFolderIDs == ["20"])

        _ = try GrooperEngine.updateBookmark(profile: profile, bookmarkID: "10", newName: "Apple Inc.", newURL: "https://www.apple.com", backupRoot: backupRoot)
        _ = try GrooperEngine.moveBookmarks(profile: profile, bookmarkIDs: ["10"], destinationFolderID: "2", backupRoot: backupRoot)
        let delOutcome = try GrooperEngine.deleteBookmarks(profile: profile, idsToDelete: ["11", "20"], backupRoot: backupRoot)
        #expect(delOutcome.deletedCount == 2)

        let snap2 = try GrooperEngine.loadBookmarks(for: profile, urlMatchMode: .normalized)
        #expect(snap2.items.count == 1)
        #expect(snap2.items[0].name == "Apple Inc.")
        #expect(snap2.items[0].rootKey == "other")
        #expect(snap2.emptyFolderIDs.isEmpty)

        // Checksum stays valid after mutations
        let savedDict = try JSONSerialization.jsonObject(with: Data(contentsOf: bmURL)) as? [String: Any]
        let savedRoots = try #require(savedDict?["roots"] as? [String: Any])
        #expect((savedDict?["checksum"] as? String) == GrooperEngine.computeBookmarksChecksum(roots: savedRoots))
    }

    @Test("Grooper discoverProfiles runs cleanly on host macOS")
    func grooperDiscoverProfilesLive() {
        let profiles = GrooperEngine.discoverProfiles(includeUninstalled: false)
        // Never assert personal profile counts; just verify non-crashing discovery and valid paths.
        for prof in profiles {
            #expect(prof.hasLevelDB || prof.hasBookmarks)
            #expect(prof.isBrowserInstalled)
            #expect(!prof.browser.displayName.isEmpty)
        }
    }

    @Test("OrphanScanner recognizes expanded TLDs and opt-in deep named folders")
    func orphanScannerExpandedTLDsAndDeepScan() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-deep-orphan-\(UUID().uuidString)", isDirectory: true)
        let fakeHome = root.appendingPathComponent("Home", isDirectory: true)
        let appSupport = fakeHome.appendingPathComponent("Library/Application Support", isDirectory: true)
        let caches = fakeHome.appendingPathComponent("Library/Caches", isDirectory: true)
        let prefs = fakeHome.appendingPathComponent("Library/Preferences", isDirectory: true)
        try fm.createDirectory(at: appSupport.appendingPathComponent("Arc"), withIntermediateDirectories: true)
        try fm.createDirectory(at: appSupport.appendingPathComponent("BraveSoftware"), withIntermediateDirectories: true)
        try fm.createDirectory(at: appSupport.appendingPathComponent("CrashReporter"), withIntermediateDirectories: true)
        try fm.createDirectory(at: caches.appendingPathComponent("company.thebrowser.Browser"), withIntermediateDirectories: true)
        try fm.createDirectory(at: prefs, withIntermediateDirectories: true)
        try Data().write(to: prefs.appendingPathComponent("ai.perplexity.oldtool.plist"))
        defer { try? fm.removeItem(at: root) }

        let installedIDs: Set<String> = ["com.brave.browser"]
        let installedNames: Set<String> = ["brave browser"]
        let locs: [(URL, ArtifactCategory)] = [
            (appSupport, .appSupport),
            (caches, .cache),
            (prefs, .preferences)
        ]

        // Standard scan catches expanded TLDs (`company.*`, `ai.*`) but skips plain named folders.
        let standard = OrphanScanner.scanOrphans(
            installedBundleIDs: installedIDs,
            installedAppNames: installedNames,
            searchLocations: locs,
            homeDirectory: fakeHome,
            includeNamedFolders: false
        )
        let stdIDs = Set(standard.map { $0.inferredIdentifier.lowercased() })
        #expect(stdIDs == ["company.thebrowser.browser", "ai.perplexity.oldtool"])

        // Deep scan also catches leftover plain named folder `Arc`, while keeping `BraveSoftware` and `CrashReporter` safe.
        let deep = OrphanScanner.scanOrphans(
            installedBundleIDs: installedIDs,
            installedAppNames: installedNames,
            searchLocations: locs,
            homeDirectory: fakeHome,
            includeNamedFolders: true
        )
        let deepIDs = Set(deep.map { $0.inferredIdentifier.lowercased() })
        #expect(deepIDs == ["arc", "company.thebrowser.browser", "ai.perplexity.oldtool"])
        let arcItem = try #require(deep.first { $0.inferredIdentifier == "Arc" })
        #expect(arcItem.isNamedFolderMatch)
    }

    @Test("Grooper hides uninstalled browser leftover profiles unless includeUninstalled is true")
    func grooperHidesUninstalledBrowserProfiles() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-grooper-uninst-\(UUID().uuidString)", isDirectory: true)
        let fakeHome = root.appendingPathComponent("Home", isDirectory: true)
        let arcLDB = fakeHome.appendingPathComponent("Library/Application Support/Arc/User Data/Default/Sync Data/LevelDB", isDirectory: true)
        try fm.createDirectory(at: arcLDB, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        // Only verify filtering if Arc is not actually installed on the host.
        if !GrooperEngine.isBrowserInstalled(.arc, homeDirectory: fakeHome) {
            let filtered = GrooperEngine.discoverProfiles(homeDirectory: fakeHome, includeUninstalled: false)
            #expect(!filtered.contains { $0.browser == .arc })

            let all = GrooperEngine.discoverProfiles(homeDirectory: fakeHome, includeUninstalled: true)
            let arc = try #require(all.first { $0.browser == .arc })
            #expect(!arc.isBrowserInstalled)
        }
    }

    @Test("DiskNode inserting and removing update sizes, counts, and order for instant compression/undo")
    func diskNodeInsertingAndRemoving() {
        let bigVideo = DiskNode(name: "clip.mp4", path: "/Users/dev/Downloads/clip.mp4", sizeBytes: 500, fileCount: 1, isDirectory: false, isPackage: false, category: .videoAudio, children: [])
        let smallDoc = DiskNode(name: "doc.pdf", path: "/Users/dev/Downloads/doc.pdf", sizeBytes: 100, fileCount: 1, isDirectory: false, isPackage: false, category: .documents, children: [])
        let downloads = DiskNode(name: "Downloads", path: "/Users/dev/Downloads", sizeBytes: 600, fileCount: 2, isDirectory: true, isPackage: false, category: .other, children: [bigVideo, smallDoc])
        let root = DiskNode(name: "Home", path: "/Users/dev", sizeBytes: 600, fileCount: 2, isDirectory: true, isPackage: false, category: .other, children: [downloads])

        // Compress & trash clip.mp4 -> clip.mp4.zip (200 bytes)
        let afterPrune = root.removing(paths: ["/Users/dev/Downloads/clip.mp4"])!
        let archive = DiskNode(name: "clip.mp4.zip", path: "/Users/dev/Downloads/clip.mp4.zip", sizeBytes: 200, fileCount: 1, isDirectory: false, isPackage: false, category: .archives, children: [])
        let afterInsert = afterPrune.inserting(child: archive, intoDirectoryAt: "/Users/dev/Downloads")

        #expect(afterInsert.sizeBytes == 300)
        #expect(afterInsert.fileCount == 2)
        let dlAfter = afterInsert.node(atPath: "/Users/dev/Downloads")!
        #expect(dlAfter.children.map(\.name) == ["clip.mp4.zip", "doc.pdf"])

        // Undo compression: remove archive, re-insert original clip.mp4
        let afterUndoPrune = afterInsert.removing(paths: ["/Users/dev/Downloads/clip.mp4.zip"])!
        let restored = afterUndoPrune.inserting(child: bigVideo, intoDirectoryAt: "/Users/dev/Downloads")
        #expect(restored.sizeBytes == 600)
        #expect(restored.fileCount == 2)
        #expect(restored.node(atPath: "/Users/dev/Downloads")!.children.map(\.name) == ["clip.mp4", "doc.pdf"])
    }

    @Test("Cloud-only (dataless) file counts split from local counts and propagate through insert/remove")
    func cloudOnlyFileCountSplitAndPropagation() {
        let local = DiskNode(name: "local.txt", path: "/h/Docs/local.txt", sizeBytes: 400, fileCount: 1, isDirectory: false, isPackage: false, category: .documents)
        let cloud = DiskNode(name: "big.mov", path: "/h/Docs/big.mov", sizeBytes: 0, fileCount: 1, isDirectory: false, isPackage: false, category: .videoAudio, cloudOnlyFileCount: 1)
        #expect(cloud.isCloudOnlyFile)
        #expect(!local.isCloudOnlyFile)

        let docs = DiskNode(name: "Docs", path: "/h/Docs", sizeBytes: 400, fileCount: 2, isDirectory: true, isPackage: false, category: .documents, children: [local, cloud], cloudOnlyFileCount: 1)
        let root = DiskNode(name: "h", path: "/h", sizeBytes: 400, fileCount: 2, isDirectory: true, isPackage: false, category: .other, children: [docs], cloudOnlyFileCount: 1)
        #expect(root.localFileCount == 1)
        #expect(root.cloudOnlyFileCount == 1)

        let afterRemove = root.removing(paths: ["/h/Docs/big.mov"])!
        #expect(afterRemove.fileCount == 1)
        #expect(afterRemove.cloudOnlyFileCount == 0)

        let reinserted = afterRemove.inserting(child: cloud, intoDirectoryAt: "/h/Docs")
        #expect(reinserted.fileCount == 2)
        #expect(reinserted.cloudOnlyFileCount == 1)
        #expect(reinserted.localFileCount == 1)

        // Cloud count can never exceed total file count.
        let clamped = DiskNode(name: "x", path: "/x", sizeBytes: 0, fileCount: 2, isDirectory: true, isPackage: false, category: .other, cloudOnlyFileCount: 99)
        #expect(clamped.cloudOnlyFileCount == 2)
    }

    @Test("DiskCompressionEngine reports zero cloud-only items for normal local files and has a clear refusal message")
    func compressionCloudOnlyGuard() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("macintize-cloud-guard-\(UUID().uuidString)", isDirectory: true)
        let folder = root.appendingPathComponent("Folder", isDirectory: true)
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let file = folder.appendingPathComponent("a.txt")
        try Data("hello".utf8).write(to: file)

        #expect(DiskCompressionEngine.cloudOnlyFileCount(at: file) == 0)
        #expect(DiskCompressionEngine.cloudOnlyFileCount(at: folder) == 0)
        #expect(DiskCompressionEngine.cloudOnlyFileCount(at: root.appendingPathComponent("missing")) == 0)

        let message = DiskCompressionError.cloudOnlyContent(name: "Movie.mov", count: 3).localizedDescription
        #expect(message.contains("Movie.mov"))
        #expect(message.contains("cloud-only"))
        #expect(message.contains("download"))
    }
}

private extension Data {
    mutating func appendBE(_ value: UInt32) {
        var be = value.bigEndian
        Swift.withUnsafeBytes(of: &be) { append(contentsOf: $0) }
    }

    mutating func appendLE(_ value: UInt32) {
        var le = value.littleEndian
        Swift.withUnsafeBytes(of: &le) { append(contentsOf: $0) }
    }
}

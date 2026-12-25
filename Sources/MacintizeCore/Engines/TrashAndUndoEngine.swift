import AppKit
import Foundation

public struct TrashExecutionResult: Sendable {
    public let batch: TrashBatchRecord?
    public let movedCount: Int
    public let failedMessages: [String]
}

/// Safely groups removed files into `~/.Trash/macintize-<Name>-<Timestamp>/`.
/// - User-writable items are moved directly as the current user (NEVER root!).
/// - Only genuinely protected items are routed through `PrivilegeBroker`.
/// - Persists a JSON ledger so batches can be cleanly restored later.
public enum TrashAndUndoEngine {
    public static func terminateAppIfRunning(bundleIdentifier: String, waitSeconds: TimeInterval = 2.0) async {
        guard !bundleIdentifier.isEmpty, bundleIdentifier != MacintizeConstants.bundleID else {
            return
        }
        let matching = await MainActor.run {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
        }
        for app in matching {
            await MainActor.run {
                _ = app.terminate()
            }
        }
        let deadline = Date().addingTimeInterval(waitSeconds)
        while Date() < deadline {
            let stillRunning = await MainActor.run {
                NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).contains { !$0.isTerminated }
            }
            if !stillRunning { return }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        let leftovers = await MainActor.run {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).filter { !$0.isTerminated }
        }
        for app in leftovers {
            await MainActor.run {
                _ = app.forceTerminate()
            }
        }
    }

    public static func trash(
        urls: [URL],
        label: String,
        trashRoot: URL = SystemPaths.userTrashDirectory,
        ledgerURL: URL = SystemPaths.undoLedgerURL,
        homeDirectory: URL = SystemPaths.homeDirectory,
        allowElevation: Bool = true,
        allowUserContentDescendants: Bool = false
    ) async -> TrashExecutionResult {
        let fm = FileManager.default
        let timestamp = Formatting.timestampForFolder()
        let safeLabel = Formatting.sanitizeFolderComponent(label)
        let batchDir = trashRoot.appendingPathComponent("macintize-\(safeLabel)-\(timestamp)", isDirectory: true)

        var userPairs: [(pair: FileMovePair, size: Int64)] = []
        var privilegedPairs: [(pair: FileMovePair, size: Int64)] = []
        var failures: [String] = []
        var usedNames = Set<String>()

        func allocateDestination(for url: URL) -> URL {
            let base = url.lastPathComponent
            var candidate = base
            var counter = 1
            while usedNames.contains(candidate) || fm.fileExists(atPath: batchDir.appendingPathComponent(candidate).path) {
                candidate = "\(base)-\(counter)"
                counter += 1
            }
            usedNames.insert(candidate)
            return batchDir.appendingPathComponent(candidate)
        }

        for url in urls {
            do {
                let valid = try PathSafetyPolicy.validateForRemoval(
                    path: url.path,
                    allowSymlinkToProtectedTarget: false,
                    allowUserContentDescendants: allowUserContentDescendants,
                    homeDirectory: homeDirectory
                )
                guard fm.fileExists(atPath: valid.path) else {
                    continue
                }
                let size = AppInventoryScanner.allocatedSize(of: valid)
                let dst = allocateDestination(for: valid)
                let pair = FileMovePair(source: valid.path, destination: dst.path)

                let parentWritable = fm.isWritableFile(atPath: valid.deletingLastPathComponent().path)
                let itemWritable = fm.isWritableFile(atPath: valid.path)
                if parentWritable && itemWritable {
                    userPairs.append((pair, size))
                } else {
                    privilegedPairs.append((pair, size))
                }
            } catch {
                failures.append("\(url.path): \(error.localizedDescription)")
            }
        }

        guard !userPairs.isEmpty || !privilegedPairs.isEmpty else {
            return TrashExecutionResult(batch: nil, movedCount: 0, failedMessages: failures)
        }

        var recordedItems: [TrashItemRecord] = []

        if !userPairs.isEmpty {
            do {
                try fm.createDirectory(at: batchDir, withIntermediateDirectories: true)
            } catch {
                failures.append("Could not create Trash batch directory: \(error.localizedDescription)")
                return TrashExecutionResult(batch: nil, movedCount: 0, failedMessages: failures)
            }

            for entry in userPairs {
                do {
                    try fm.moveItem(
                        at: URL(fileURLWithPath: entry.pair.source),
                        to: URL(fileURLWithPath: entry.pair.destination)
                    )
                    recordedItems.append(TrashItemRecord(
                        originalPath: entry.pair.source,
                        trashedPath: entry.pair.destination,
                        sizeBytes: entry.size,
                        requiresElevation: false
                    ))
                } catch {
                    if allowElevation {
                        privilegedPairs.append(entry)
                    } else {
                        failures.append("\(entry.pair.source): \(error.localizedDescription)")
                    }
                }
            }
        }

        if !privilegedPairs.isEmpty {
            if allowElevation {
                let request = PrivilegedOperationRequest.trashItems(
                    pairs: privilegedPairs.map(\.pair),
                    batchDirectory: batchDir.path
                )
                do {
                    let response = try await PrivilegeBroker.shared.execute(request)
                    if response.succeeded {
                        for entry in privilegedPairs where !fm.fileExists(atPath: entry.pair.source) {
                            recordedItems.append(TrashItemRecord(
                                originalPath: entry.pair.source,
                                trashedPath: entry.pair.destination,
                                sizeBytes: entry.size,
                                requiresElevation: true
                            ))
                        }
                    } else {
                        failures.append(response.message)
                    }
                } catch {
                    failures.append(error.localizedDescription)
                }
            } else {
                for entry in privilegedPairs {
                    failures.append("\(entry.pair.source): Requires administrator permission.")
                }
            }
        }

        guard !recordedItems.isEmpty else {
            // Remove empty batch folder if nothing was moved
            if let contents = try? fm.contentsOfDirectory(atPath: batchDir.path), contents.isEmpty {
                try? fm.removeItem(at: batchDir)
            }
            return TrashExecutionResult(batch: nil, movedCount: 0, failedMessages: failures)
        }

        let totalBytes = recordedItems.reduce(Int64(0)) { $0 + $1.sizeBytes }
        let batch = TrashBatchRecord(
            label: label,
            batchDirectory: batchDir.path,
            totalBytes: totalBytes,
            items: recordedItems
        )

        var ledger = loadLedger(from: ledgerURL)
        ledger.insert(batch, at: 0)
        if ledger.count > 50 {
            ledger = Array(ledger.prefix(50))
        }
        try? saveLedger(ledger, to: ledgerURL)

        DiagnosticLogger.shared.action(
            category: "Trash",
            "Moved \(recordedItems.count) item(s) for '\(label)' (\(Formatting.byteString(totalBytes))) to Trash."
        )
        for msg in failures {
            DiagnosticLogger.shared.warning(category: "Trash", msg)
        }

        return TrashExecutionResult(batch: batch, movedCount: recordedItems.count, failedMessages: failures)
    }

    public static func restore(
        batch: TrashBatchRecord,
        ledgerURL: URL = SystemPaths.undoLedgerURL,
        allowElevation: Bool = true
    ) async -> (restoredCount: Int, failures: [String]) {
        let fm = FileManager.default
        var restored = 0
        var failures: [String] = []
        var privilegedPairs: [FileMovePair] = []

        for item in batch.items {
            guard fm.fileExists(atPath: item.trashedPath) else {
                failures.append("Missing from Trash: \(item.trashedPath)")
                continue
            }
            let srcURL = URL(fileURLWithPath: item.trashedPath)
            let dstURL = URL(fileURLWithPath: item.originalPath)
            let parent = dstURL.deletingLastPathComponent()

            let canRestoreDirectly = !item.requiresElevation && (
                (fm.fileExists(atPath: parent.path) && fm.isWritableFile(atPath: parent.path)) ||
                (!fm.fileExists(atPath: parent.path) && fm.isWritableFile(atPath: parent.deletingLastPathComponent().path))
            )

            if canRestoreDirectly {
                do {
                    if !fm.fileExists(atPath: parent.path) {
                        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
                    }
                    try fm.moveItem(at: srcURL, to: dstURL)
                    restored += 1
                } catch {
                    if allowElevation {
                        privilegedPairs.append(FileMovePair(source: item.trashedPath, destination: item.originalPath))
                    } else {
                        failures.append("\(item.originalPath): \(error.localizedDescription)")
                    }
                }
            } else if allowElevation {
                privilegedPairs.append(FileMovePair(source: item.trashedPath, destination: item.originalPath))
            } else {
                failures.append("\(item.originalPath): Requires administrator permission.")
            }
        }

        if !privilegedPairs.isEmpty {
            do {
                let response = try await PrivilegeBroker.shared.execute(
                    .restoreItems(pairs: privilegedPairs, removeEmptyBatchDirectory: batch.batchDirectory)
                )
                if response.succeeded {
                    restored += privilegedPairs.filter { !fm.fileExists(atPath: $0.source) }.count
                } else {
                    failures.append(response.message)
                }
            } catch {
                failures.append(error.localizedDescription)
            }
        }

        // Remove batch directory if empty
        if let contents = try? fm.contentsOfDirectory(atPath: batch.batchDirectory), contents.isEmpty {
            try? fm.removeItem(atPath: batch.batchDirectory)
        }

        if failures.isEmpty || restored == batch.items.count {
            let updated = loadLedger(from: ledgerURL).filter { $0.id != batch.id }
            try? saveLedger(updated, to: ledgerURL)
        }

        DiagnosticLogger.shared.action(
            category: "Restore",
            "Restored \(restored) item(s) from batch '\(batch.label)'."
        )
        for msg in failures {
            DiagnosticLogger.shared.warning(category: "Restore", msg)
        }

        return (restored, failures)
    }

    public static func loadLedger(from url: URL = SystemPaths.undoLedgerURL) -> [TrashBatchRecord] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([TrashBatchRecord].self, from: data)) ?? []
    }

    public static func saveLedger(_ records: [TrashBatchRecord], to url: URL = SystemPaths.undoLedgerURL) throws {
        try SystemPaths.ensurePrivateDirectory(at: url.deletingLastPathComponent(), permissions: 0o700)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(records)
        try data.write(to: url, options: [.atomic])
    }
}

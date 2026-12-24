import Foundation
import MacintizeCore

@main
enum MacintizeCLI {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else {
            printUsage()
            exit(0)
        }

        let rest = Array(args.dropFirst())
        let jsonOutput = rest.contains("--json")
        let dryRun = rest.contains("--dry-run")
        let assumeYes = rest.contains("--yes") || rest.contains("-y")

        do {
            switch command {
            case "--help", "-h", "help":
                printUsage()

            case "--version", "-v", "version":
                print("\(MacintizeConstants.appName) \(MacintizeConstants.version)")

            case "apps":
                let apps = await AppInventoryScanner.scanInstalledApps()
                if jsonOutput {
                    printJSON(apps)
                } else {
                    for app in apps {
                        print("\(app.name) (\(app.version)) [\(app.architecture.displayName), \(Formatting.byteString(app.sizeBytes))] — \(app.bundleURL.path)")
                    }
                    print("\nTotal: \(apps.count) application(s)")
                }

            case "inspect":
                guard let target = firstPositional(in: rest) else {
                    fail("Missing app path or name. Usage: macintize inspect <app> [--sensitivity strict|balanced|deep] [--json]")
                }
                let sensitivity = parseSensitivity(in: rest)
                guard let app = await AppInventoryScanner.resolveApp(identifierOrPath: target) else {
                    fail("Could not find application: \(target)")
                }
                let artifacts = RelatedFilesEngine.findRelatedArtifacts(for: app, sensitivity: sensitivity)
                if jsonOutput {
                    printJSON(artifacts)
                } else {
                    let total = artifacts.reduce(Int64(0)) { $0 + $1.sizeBytes }
                    print("\(app.name) (\(app.bundleIdentifier)) — \(artifacts.count) item(s), \(Formatting.byteString(total))")
                    for item in artifacts {
                        print("  [\(item.confidence.rawValue.uppercased())] \(item.category.rawValue): \(item.url.path) (\(Formatting.byteString(item.sizeBytes)))")
                    }
                }

            case "uninstall":
                guard let target = firstPositional(in: rest) else {
                    fail("Missing app path or name. Usage: macintize uninstall <app> [--app-only] [--sensitivity strict|balanced|deep] [--dry-run] [--yes] [--json]")
                }
                let appOnly = rest.contains("--app-only")
                let sensitivity = parseSensitivity(in: rest)
                guard let app = await AppInventoryScanner.resolveApp(identifierOrPath: target) else {
                    fail("Could not find application: \(target)")
                }
                let artifacts = appOnly
                    ? [RelatedArtifact(
                        url: app.bundleURL,
                        category: .appBundle,
                        sizeBytes: app.sizeBytes,
                        confidence: .exact,
                        reason: "Application bundle",
                        requiresElevation: false
                    )]
                    : RelatedFilesEngine.findRelatedArtifacts(for: app, sensitivity: sensitivity).filter(\.isSelectedByDefault)

                let total = artifacts.reduce(Int64(0)) { $0 + $1.sizeBytes }
                if dryRun {
                    if jsonOutput {
                        printJSON(artifacts)
                    } else {
                        print("Dry run — would move \(artifacts.count) item(s) (\(Formatting.byteString(total))) to Trash:")
                        for item in artifacts { print("  - \(item.url.path)") }
                    }
                    return
                }

                if !assumeYes && !confirm("Move \(artifacts.count) item(s) (\(Formatting.byteString(total))) for '\(app.name)' to Trash?") {
                    print("Cancelled.")
                    return
                }

                await TrashAndUndoEngine.terminateAppIfRunning(bundleIdentifier: app.bundleIdentifier)
                let result = await TrashAndUndoEngine.trash(urls: artifacts.map(\.url), label: app.name)
                if let batch = result.batch {
                    SavingsHistoryEngine.record(
                        kind: .appUninstall,
                        label: app.name,
                        itemCount: batch.items.count,
                        bytesSaved: batch.totalBytes
                    )
                }
                if jsonOutput {
                    printJSON(result.batch)
                } else {
                    print("Moved \(result.movedCount) item(s) to Trash.")
                    for msg in result.failedMessages { fputs("Warning: \(msg)\n", stderr) }
                }
                if result.movedCount == 0 && !result.failedMessages.isEmpty { exit(1) }

            case "orphans":
                let remove = rest.contains("--remove")
                let orphans = await OrphanScanner.scanOrphans()
                let total = orphans.reduce(Int64(0)) { $0 + $1.sizeBytes }

                if !remove || dryRun {
                    if jsonOutput {
                        printJSON(orphans)
                    } else {
                        if orphans.isEmpty {
                            print("No orphaned files found.")
                        } else {
                            let prefix = dryRun ? "Dry run — would remove" : "Found"
                            print("\(prefix) \(orphans.count) orphaned item(s) (\(Formatting.byteString(total))):")
                            for item in orphans {
                                print("  \(item.category.rawValue): \(item.url.path) (\(Formatting.byteString(item.sizeBytes)))")
                            }
                        }
                    }
                    return
                }

                guard !orphans.isEmpty else {
                    print("No orphaned files to remove.")
                    return
                }
                if !assumeYes && !confirm("Move \(orphans.count) orphaned item(s) (\(Formatting.byteString(total))) to Trash?") {
                    print("Cancelled.")
                    return
                }
                let result = await TrashAndUndoEngine.trash(urls: orphans.map(\.url), label: "orphans")
                if let batch = result.batch {
                    SavingsHistoryEngine.record(
                        kind: .orphanCleanup,
                        label: "Orphaned Files",
                        itemCount: batch.items.count,
                        bytesSaved: batch.totalBytes
                    )
                }
                if jsonOutput {
                    printJSON(result.batch)
                } else {
                    print("Moved \(result.movedCount) orphaned item(s) to Trash.")
                    for msg in result.failedMessages { fputs("Warning: \(msg)\n", stderr) }
                }

            case "thin":
                guard let target = firstPositional(in: rest) else {
                    fail("Missing app path. Usage: macintize thin <app-path> [--dry-run] [--resign] [--yes] [--json]")
                }
                let expanded = (target as NSString).expandingTildeInPath
                let url = URL(fileURLWithPath: expanded)
                let resign = rest.contains("--resign")
                let targetArch = MachOThinner.nativeArchitecture()

                let dryReport = try MachOThinner.thinBundle(at: url, keepArchitecture: targetArch, dryRun: true, resignAdHoc: false)
                if dryRun {
                    if jsonOutput {
                        printJSON(dryReport)
                    } else {
                        print("Dry run — \(dryReport.thinnedBinaryCount) universal binary(s) would be thinned to \(targetArch.displayName), saving \(Formatting.byteString(dryReport.bytesSaved)).")
                    }
                    return
                }

                if dryReport.thinnedBinaryCount == 0 {
                    if jsonOutput { printJSON(dryReport) } else { print("No universal binaries to thin.") }
                    return
                }

                if !assumeYes && !confirm("Thin \(dryReport.thinnedBinaryCount) binary(s) in '\(url.lastPathComponent)' to \(targetArch.displayName) (saves \(Formatting.byteString(dryReport.bytesSaved)))?") {
                    print("Cancelled.")
                    return
                }

                let finalReport = try MachOThinner.thinBundle(at: url, keepArchitecture: targetArch, dryRun: false, resignAdHoc: resign)
                if finalReport.thinnedBinaryCount > 0 {
                    SavingsHistoryEngine.record(
                        kind: .binaryThinning,
                        label: url.deletingPathExtension().lastPathComponent,
                        itemCount: finalReport.thinnedBinaryCount,
                        bytesSaved: Int64(min(finalReport.bytesSaved, UInt64(Int64.max)))
                    )
                }
                if jsonOutput {
                    printJSON(finalReport)
                } else {
                    print("Thinned \(finalReport.thinnedBinaryCount) binary(s), saved \(Formatting.byteString(finalReport.bytesSaved)).")
                    if finalReport.resigned { print("Re-signed bundle ad-hoc.") }
                    for f in finalReport.failedBinaries { fputs("Warning: \(f)\n", stderr) }
                }

            case "caches":
                let caches = await DevCachesEngine.scan()
                if let cleanArg = optionValue(named: "--clean", in: rest) {
                    let selected = (cleanArg.lowercased() == "all")
                        ? caches
                        : caches.filter { $0.tool.lowercased() == cleanArg.lowercased() || $0.name.lowercased().contains(cleanArg.lowercased()) }
                    let total = selected.reduce(Int64(0)) { $0 + $1.sizeBytes }
                    if dryRun {
                        if jsonOutput { printJSON(selected) } else {
                            print("Dry run — would trash \(selected.count) cache(s) (\(Formatting.byteString(total))):")
                            for c in selected { print("  - \(c.tool) / \(c.name): \(c.url.path)") }
                        }
                        return
                    }
                    guard !selected.isEmpty else {
                        print("No matching developer caches found.")
                        return
                    }
                    if !assumeYes && !confirm("Move \(selected.count) cache folder(s) (\(Formatting.byteString(total))) to Trash?") {
                        print("Cancelled.")
                        return
                    }
                    let result = await TrashAndUndoEngine.trash(urls: selected.map(\.url), label: "dev-caches")
                    if let batch = result.batch {
                        SavingsHistoryEngine.record(
                            kind: .devCaches,
                            label: "Developer Caches",
                            itemCount: batch.items.count,
                            bytesSaved: batch.totalBytes
                        )
                    }
                    if jsonOutput { printJSON(result.batch) } else {
                        print("Moved \(result.movedCount) cache folder(s) to Trash.")
                    }
                } else if jsonOutput {
                    printJSON(caches)
                } else {
                    let total = caches.reduce(Int64(0)) { $0 + $1.sizeBytes }
                    for c in caches {
                        print("\(c.tool) — \(c.name): \(Formatting.byteString(c.sizeBytes)) (\(c.url.path))")
                    }
                    print("\nTotal: \(Formatting.byteString(total)) across \(caches.count) cache(s)")
                }

            case "services":
                let brokenOnly = rest.contains("--broken-only")
                let items = await LaunchServicesEngine.scan().filter { !brokenOnly || $0.isExecutableMissing }
                if jsonOutput {
                    printJSON(items)
                } else {
                    for item in items {
                        let status = item.isExecutableMissing ? "MISSING TARGET" : (item.isLoaded ? "LOADED" : "UNLOADED")
                        print("[\(status)] \(item.domain.rawValue): \(item.label) — \(item.plistURL.path)")
                    }
                    print("\nTotal: \(items.count) service(s)")
                }

            case "receipts":
                if let pkgID = optionValue(named: "--inspect", in: rest) {
                    let files = await PackageReceiptsEngine.listFiles(for: pkgID)
                    if jsonOutput {
                        printJSON(files)
                    } else {
                        for f in files { print(f) }
                        print("\nTotal: \(files.count) file(s)")
                    }
                } else {
                    let receipts = await PackageReceiptsEngine.listThirdPartyReceipts()
                    if jsonOutput {
                        printJSON(receipts)
                    } else {
                        for r in receipts {
                            print("\(r.packageID) (\(r.version)) — \(r.installLocation)")
                        }
                        print("\nTotal: \(receipts.count) receipt(s)")
                    }
                }

            case "undo":
                let ledger = TrashAndUndoEngine.loadLedger()
                if let restoreID = optionValue(named: "--restore", in: rest) {
                    guard let uuid = UUID(uuidString: restoreID),
                          let batch = ledger.first(where: { $0.id == uuid })
                    else {
                        fail("Batch ID not found: \(restoreID)")
                    }
                    let outcome = await TrashAndUndoEngine.restore(batch: batch)
                    print("Restored \(outcome.restoredCount) item(s).")
                    for msg in outcome.failures { fputs("Warning: \(msg)\n", stderr) }
                    if outcome.restoredCount == 0 && !outcome.failures.isEmpty { exit(1) }
                } else if jsonOutput {
                    printJSON(ledger)
                } else if ledger.isEmpty {
                    print("Undo history is empty.")
                } else {
                    for batch in ledger {
                        print("\(batch.id.uuidString)  \(batch.label)  (\(batch.items.count) items, \(Formatting.byteString(batch.totalBytes)))")
                    }
                }

            case "doctor":
                let report = await DoctorEngine.runDiagnostics()
                if jsonOutput {
                    printJSON(report)
                } else {
                    print("macintize \(report.version)")
                    print("macOS:             \(report.macOSVersion)")
                    print("Architecture:      \(report.architecture)")
                    print("Full Disk Access:  \(report.hasFullDiskAccess ? "Granted" : "Not Granted")")
                    print("Privileged Helper: \(report.helperStatus)")
                    print("CLI Symlink:       \(report.cliSymlinkInstalled ? (report.cliSymlinkTarget ?? "Installed") : "Not installed")")
                    print("Homebrew:          \(report.homebrewPath ?? "Not installed")")
                    print("App Support:       \(report.appSupportDirectory)")
                    print("Logs:              \(report.logsDirectory)")
                }

            case "space":
                let rawPath = firstPositional(in: rest) ?? SystemPaths.homeDirectory.path
                let expandedPath = (rawPath as NSString).expandingTildeInPath
                let targetURL = URL(fileURLWithPath: PathSafetyPolicy.normalizePath(expandedPath), isDirectory: true)
                let topCount = max(1, Int(optionValue(named: "--top", in: rest) ?? "15") ?? 15)
                let result = try await DiskSpaceScanner.scan(rootURL: targetURL, topLargestCount: topCount)
                if jsonOutput {
                    printJSON(result)
                } else {
                    print("\(result.volume.volumeName): \(Formatting.byteString(result.volume.usedBytes)) used · \(Formatting.byteString(result.volume.availableBytes)) available of \(Formatting.byteString(result.volume.totalBytes))")
                    print(String(format: "Scanned %@ (%d files, %d folders) in %.2fs\n", result.root.path, result.totalFiles, result.totalDirectories, result.elapsedSeconds))
                    print("Top items in \(result.root.name):")
                    let rootTotal = max(Int64(1), result.root.sizeBytes)
                    for child in result.root.children.prefix(topCount) {
                        let pct = (Double(child.sizeBytes) / Double(rootTotal)) * 100.0
                        let sizeCol = Formatting.byteString(child.sizeBytes).padding(toLength: 10, withPad: " ", startingAt: 0)
                        print(String(format: "  %6.1f%%  %@  [%@] %@", pct, sizeCol, child.category.rawValue, child.name))
                    }
                    if !result.largestFiles.isEmpty {
                        print("\nLargest files:")
                        for file in result.largestFiles.prefix(topCount) {
                            let sizeCol = Formatting.byteString(file.sizeBytes).padding(toLength: 10, withPad: " ", startingAt: 0)
                            print(String(format: "  %@  [%@] %@", sizeCol, file.category.rawValue, file.path))
                        }
                    }
                }

            default:
                fail("Unknown command '\(command)'. Run 'macintize --help' for usage.")
            }
        } catch {
            fail(error.localizedDescription)
        }
    }

    private static func printUsage() {
        print("""
        macintize \(MacintizeConstants.version) — macOS app cleaner and maintenance CLI

        Usage:
          macintize apps [--json]
          macintize inspect <app-path-or-name> [--sensitivity strict|balanced|deep] [--json]
          macintize uninstall <app-path-or-name> [--app-only] [--sensitivity strict|balanced|deep] [--dry-run] [--yes] [--json]
          macintize orphans [--remove] [--dry-run] [--yes] [--json]
          macintize thin <app-path> [--dry-run] [--resign] [--yes] [--json]
          macintize caches [--clean <tool|all>] [--dry-run] [--yes] [--json]
          macintize services [--broken-only] [--json]
          macintize receipts [--inspect <package-id>] [--json]
          macintize undo [--list | --restore <batch-id>] [--json]
          macintize space [path] [--top <n>] [--json]
          macintize doctor [--json]
          macintize --version
        """)
    }

    private static func firstPositional(in args: [String]) -> String? {
        var skipNext = false
        for arg in args {
            if skipNext {
                skipNext = false
                continue
            }
            if arg == "--sensitivity" || arg == "--clean" || arg == "--inspect" || arg == "--restore" || arg == "--top" {
                skipNext = true
                continue
            }
            if arg.hasPrefix("-") {
                continue
            }
            return arg
        }
        return nil
    }

    private static func optionValue(named flag: String, in args: [String]) -> String? {
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else {
            return nil
        }
        return args[idx + 1]
    }

    private static func parseSensitivity(in args: [String]) -> ScanSensitivity {
        if let raw = optionValue(named: "--sensitivity", in: args)?.lowercased(),
           let level = ScanSensitivity(rawValue: raw) {
            return level
        }
        return .strict
    }

    private static func confirm(_ prompt: String) -> Bool {
        print("\(prompt) [y/N]: ", terminator: "")
        fflush(stdout)
        guard let line = readLine()?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return false
        }
        return line == "y" || line == "yes"
    }

    private static func printJSON<T: Encodable>(_ value: T) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(value),
           let text = String(data: data, encoding: .utf8) {
            print(text)
        }
    }

    private static func fail(_ message: String) -> Never {
        fputs("Error: \(message)\n", stderr)
        exit(1)
    }
}

import Foundation

public enum HomebrewEngine {
    public static func brewExecutable() -> URL? {
        let fm = FileManager.default
        let candidates = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]
        return candidates.first { fm.isExecutableFile(atPath: $0) }.map { URL(fileURLWithPath: $0) }
    }

    public static var autoUpdatePlistURL: URL {
        SystemPaths.homeDirectory
            .appendingPathComponent("Library/LaunchAgents/\(MacintizeConstants.brewAutoUpdateLabel).plist")
    }

    public static var autoUpdateLogURL: URL {
        SystemPaths.logsDirectory.appendingPathComponent("brew-autoupdate.log")
    }

    public static func listInstalledPackages() async -> [BrewPackage] {
        guard let brew = brewExecutable(),
              let infoResult = try? await SubprocessRunner.runAsync(
                  executable: brew,
                  arguments: ["info", "--json=v2", "--installed"],
                  timeoutSeconds: 60
              ),
              infoResult.succeeded,
              let data = infoResult.stdout.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return []
        }

        let outdatedMap = await fetchOutdatedVersions(brew: brew)
        let brewPrefix = brew.deletingLastPathComponent().deletingLastPathComponent()

        struct PendingPackage: Sendable {
            let name: String
            let displayName: String
            let version: String
            let latestVersion: String?
            let isCask: Bool
            let isOutdated: Bool
            let descriptionText: String
            let homepage: String?
            let tap: String
            let license: String?
            let installedDate: Date?
            let installedOnRequest: Bool
            let dependencies: [String]
            let caveats: String?
            let autoUpdates: Bool
            let isPinned: Bool
            let isDeprecated: Bool
            let linkedAppPath: String?
            let zapTargets: [String]
            let pathsToMeasure: [URL]
        }

        var pending: [PendingPackage] = []

        if let formulae = json["formulae"] as? [[String: Any]] {
            for item in formulae {
                guard let name = item["name"] as? String else { continue }
                let versions = item["versions"] as? [String: Any]
                let installed = (item["installed"] as? [[String: Any]])?.first
                let version = (installed?["version"] as? String) ?? (versions?["stable"] as? String) ?? "—"
                let desc = (item["desc"] as? String) ?? ""
                let latest = outdatedMap["formula:\(name)"]
                let homepage = item["homepage"] as? String
                let tap = (item["tap"] as? String) ?? ""
                let license = item["license"] as? String
                let installedDate: Date?
                if let ts = installed?["time"] as? Double {
                    installedDate = Date(timeIntervalSince1970: ts)
                } else if let ts = installed?["time"] as? Int {
                    installedDate = Date(timeIntervalSince1970: Double(ts))
                } else {
                    installedDate = nil
                }
                let installedOnRequest = (installed?["installed_on_request"] as? Bool) ?? true
                let runtimeDeps: [String]
                if let rt = installed?["runtime_dependencies"] as? [[String: Any]], !rt.isEmpty {
                    runtimeDeps = Array(Set(rt.compactMap { ($0["full_name"] as? String) ?? ($0["pkg_name"] as? String) }))
                        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                } else {
                    runtimeDeps = (item["dependencies"] as? [String]) ?? []
                }
                let rawCaveats = (item["caveats"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let caveats = rawCaveats.flatMap { $0.isEmpty ? nil : $0 }
                let isPinned = (item["pinned"] as? Bool) ?? false
                let isDeprecated = (item["deprecated"] as? Bool) ?? false

                let versionDir = brewPrefix.appendingPathComponent("Cellar/\(name)/\(version)", isDirectory: true)
                let formulaDir = brewPrefix.appendingPathComponent("Cellar/\(name)", isDirectory: true)
                let path = FileManager.default.fileExists(atPath: versionDir.path) ? versionDir : formulaDir

                pending.append(PendingPackage(
                    name: name,
                    displayName: name,
                    version: version,
                    latestVersion: latest,
                    isCask: false,
                    isOutdated: latest != nil,
                    descriptionText: desc,
                    homepage: homepage,
                    tap: tap,
                    license: license,
                    installedDate: installedDate,
                    installedOnRequest: installedOnRequest,
                    dependencies: runtimeDeps,
                    caveats: caveats,
                    autoUpdates: false,
                    isPinned: isPinned,
                    isDeprecated: isDeprecated,
                    linkedAppPath: nil,
                    zapTargets: [],
                    pathsToMeasure: [path]
                ))
            }
        }

        if let casks = json["casks"] as? [[String: Any]] {
            for item in casks {
                guard let token = item["token"] as? String else { continue }
                let displayName = ((item["name"] as? [String])?.first) ?? token
                let version = (item["installed"] as? String) ?? (item["version"] as? String) ?? "—"
                let desc = (item["desc"] as? String) ?? ""
                let latest = outdatedMap["cask:\(token)"]
                let homepage = item["homepage"] as? String
                let tap = (item["tap"] as? String) ?? ""
                let installedDate: Date?
                if let ts = item["installed_time"] as? Double {
                    installedDate = Date(timeIntervalSince1970: ts)
                } else if let ts = item["installed_time"] as? Int {
                    installedDate = Date(timeIntervalSince1970: Double(ts))
                } else {
                    installedDate = nil
                }
                let dependsOnDict = item["depends_on"] as? [String: Any]
                let caskDeps = ((dependsOnDict?["formula"] as? [String]) ?? []) + ((dependsOnDict?["cask"] as? [String]) ?? [])
                let rawCaveats = (item["caveats"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let caveats = rawCaveats.flatMap { $0.isEmpty ? nil : $0 }
                let autoUpdates = (item["auto_updates"] as? Bool) ?? false
                let isDeprecated = (item["deprecated"] as? Bool) ?? false

                var paths: [URL] = []
                let versionDir = brewPrefix.appendingPathComponent("Caskroom/\(token)/\(version)", isDirectory: true)
                let caskDir = brewPrefix.appendingPathComponent("Caskroom/\(token)", isDirectory: true)
                if FileManager.default.fileExists(atPath: versionDir.path) {
                    paths.append(versionDir)
                } else if FileManager.default.fileExists(atPath: caskDir.path) {
                    paths.append(caskDir)
                }

                var linkedAppPath: String?
                var zapTargets: [String] = []
                var seenZaps = Set<String>()

                if let artifacts = item["artifacts"] as? [[String: Any]] {
                    for artifact in artifacts {
                        if let apps = artifact["app"] as? [Any] {
                            for entry in apps {
                                guard let appName = entry as? String else { continue }
                                let candidates: [URL]
                                if appName.hasPrefix("/") {
                                    candidates = [URL(fileURLWithPath: appName)]
                                } else {
                                    candidates = [
                                        URL(fileURLWithPath: "/Applications").appendingPathComponent(appName),
                                        SystemPaths.homeDirectory.appendingPathComponent("Applications/\(appName)")
                                    ]
                                }
                                if let existing = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) {
                                    paths.append(existing)
                                    if linkedAppPath == nil {
                                        linkedAppPath = existing.standardizedFileURL.path
                                    }
                                }
                            }
                        }
                        if let rawZap = artifact["zap"] {
                            let zapDicts: [[String: Any]]
                            if let arr = rawZap as? [[String: Any]] {
                                zapDicts = arr
                            } else if let dict = rawZap as? [String: Any] {
                                zapDicts = [dict]
                            } else {
                                zapDicts = []
                            }
                            for dict in zapDicts {
                                for key in ["trash", "delete", "rmdir", "launchctl", "pkgutil"] {
                                    if let str = dict[key] as? String, !str.isEmpty, seenZaps.insert(str).inserted {
                                        zapTargets.append(str)
                                    } else if let list = dict[key] as? [String] {
                                        for str in list where !str.isEmpty && seenZaps.insert(str).inserted {
                                            zapTargets.append(str)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                pending.append(PendingPackage(
                    name: token,
                    displayName: displayName,
                    version: version,
                    latestVersion: latest,
                    isCask: true,
                    isOutdated: latest != nil,
                    descriptionText: desc,
                    homepage: homepage,
                    tap: tap,
                    license: nil,
                    installedDate: installedDate,
                    installedOnRequest: true,
                    dependencies: caskDeps.sorted { $0.localizedStandardCompare($1) == .orderedAscending },
                    caveats: caveats,
                    autoUpdates: autoUpdates,
                    isPinned: false,
                    isDeprecated: isDeprecated,
                    linkedAppPath: linkedAppPath,
                    zapTargets: zapTargets,
                    pathsToMeasure: paths
                ))
            }
        }

        // Invert dependencies so each package knows which installed packages depend on it.
        var dependentsMap: [String: Set<String>] = [:]
        let knownNames = Set(pending.map(\.name))
        for item in pending {
            for dep in item.dependencies {
                let shortDep = dep.split(separator: "/").last.map(String.init) ?? dep
                if knownNames.contains(shortDep) && shortDep != item.name {
                    dependentsMap[shortDep, default: []].insert(item.name)
                }
                if knownNames.contains(dep) && dep != item.name {
                    dependentsMap[dep, default: []].insert(item.name)
                }
            }
        }
        let finalizedDependents = dependentsMap

        let packages = await withTaskGroup(of: BrewPackage.self, returning: [BrewPackage].self) { group in
            for item in pending {
                let depsOfItem = Array(finalizedDependents[item.name] ?? [])
                    .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                group.addTask {
                    var seen = Set<String>()
                    var totalSize: Int64 = 0
                    var existingPaths: [String] = []
                    for url in item.pathsToMeasure {
                        let resolved = PathSafetyPolicy.normalizePath(url.resolvingSymlinksInPath().path)
                        guard seen.insert(resolved).inserted,
                              FileManager.default.fileExists(atPath: url.path) else {
                            continue
                        }
                        existingPaths.append(url.standardizedFileURL.path)
                        totalSize += AppInventoryScanner.allocatedSize(of: url)
                    }
                    return BrewPackage(
                        name: item.name,
                        displayName: item.displayName,
                        version: item.version,
                        latestVersion: item.latestVersion,
                        isCask: item.isCask,
                        isOutdated: item.isOutdated,
                        descriptionText: item.descriptionText,
                        sizeBytes: totalSize,
                        homepage: item.homepage,
                        tap: item.tap,
                        license: item.license,
                        installedDate: item.installedDate,
                        installedOnRequest: item.installedOnRequest,
                        dependencies: item.dependencies,
                        dependents: depsOfItem,
                        caveats: item.caveats,
                        autoUpdates: item.autoUpdates,
                        isPinned: item.isPinned,
                        isDeprecated: item.isDeprecated,
                        installPaths: existingPaths,
                        linkedAppPath: item.linkedAppPath,
                        zapTargets: item.zapTargets
                    )
                }
            }
            var measured: [BrewPackage] = []
            measured.reserveCapacity(pending.count)
            for await pkg in group {
                measured.append(pkg)
            }
            return measured
        }

        return packages.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public static func uninstall(_ packages: [BrewPackage]) async throws -> SubprocessResult {
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        let formulae = packages.filter { !$0.isCask }.map(\.name)
        let casks = packages.filter(\.isCask).map(\.name)
        var combinedStdout = ""
        var combinedStderr = ""
        var lastExit: Int32 = 0

        if !formulae.isEmpty {
            let res = try await SubprocessRunner.runAsync(
                executable: brew,
                arguments: ["uninstall"] + formulae,
                timeoutSeconds: max(180, Double(formulae.count) * 45)
            )
            combinedStdout += res.stdout
            combinedStderr += res.stderr
            if !res.succeeded { lastExit = res.exitCode }
        }
        if !casks.isEmpty {
            let res = try await SubprocessRunner.runAsync(
                executable: brew,
                arguments: ["uninstall", "--cask"] + casks,
                timeoutSeconds: max(180, Double(casks.count) * 60)
            )
            combinedStdout += res.stdout
            combinedStderr += res.stderr
            if !res.succeeded { lastExit = res.exitCode }
        }
        return SubprocessResult(exitCode: lastExit, stdout: combinedStdout, stderr: combinedStderr)
    }

    public static func upgrade(_ packages: [BrewPackage]) async throws -> SubprocessResult {
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        let formulae = packages.filter { !$0.isCask }.map(\.name)
        let casks = packages.filter(\.isCask).map(\.name)
        var combinedStdout = ""
        var combinedStderr = ""
        var lastExit: Int32 = 0

        if !formulae.isEmpty {
            let res = try await SubprocessRunner.runAsync(
                executable: brew,
                arguments: ["upgrade"] + formulae,
                timeoutSeconds: max(300, Double(formulae.count) * 90)
            )
            combinedStdout += res.stdout
            combinedStderr += res.stderr
            if !res.succeeded { lastExit = res.exitCode }
        }
        if !casks.isEmpty {
            let res = try await SubprocessRunner.runAsync(
                executable: brew,
                arguments: ["upgrade", "--cask"] + casks,
                timeoutSeconds: max(300, Double(casks.count) * 90)
            )
            combinedStdout += res.stdout
            combinedStderr += res.stderr
            if !res.succeeded { lastExit = res.exitCode }
        }
        return SubprocessResult(exitCode: lastExit, stdout: combinedStdout, stderr: combinedStderr)
    }

    public static func uninstall(_ package: BrewPackage) async throws -> SubprocessResult {
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        var args = ["uninstall"]
        if package.isCask { args.append("--cask") }
        args.append(package.name)
        return try await SubprocessRunner.runAsync(executable: brew, arguments: args, timeoutSeconds: 180)
    }

    public static func upgrade(_ package: BrewPackage) async throws -> SubprocessResult {
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        var args = ["upgrade"]
        if package.isCask { args.append("--cask") }
        args.append(package.name)
        return try await SubprocessRunner.runAsync(executable: brew, arguments: args, timeoutSeconds: 300)
    }

    public static func zapCask(_ package: BrewPackage) async throws -> SubprocessResult {
        guard package.isCask else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Zap is only available for Homebrew casks.")
        }
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        return try await SubprocessRunner.runAsync(
            executable: brew,
            arguments: ["uninstall", "--cask", "--zap", package.name],
            timeoutSeconds: 240
        )
    }

    public static func runCleanup() async throws -> SubprocessResult {
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        return try await SubprocessRunner.runAsync(executable: brew, arguments: ["cleanup", "--prune=all"], timeoutSeconds: 180)
    }

    public static func runCleanupDetailed() async throws -> BrewCleanupReport {
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        let cachePathRes = try? await SubprocessRunner.runAsync(executable: brew, arguments: ["--cache"], timeoutSeconds: 20)
        let cachePathTrimmed = cachePathRes?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cacheURL = !cachePathTrimmed.isEmpty
            ? URL(fileURLWithPath: cachePathTrimmed, isDirectory: true)
            : SystemPaths.homeDirectory.appendingPathComponent("Library/Caches/Homebrew", isDirectory: true)

        let beforeBytes = AppInventoryScanner.allocatedSize(of: cacheURL)
        let res = try await SubprocessRunner.runAsync(executable: brew, arguments: ["cleanup", "--prune=all"], timeoutSeconds: 180)
        let afterBytes = AppInventoryScanner.allocatedSize(of: cacheURL)
        let deltaBytes = max(0, beforeBytes - afterBytes)

        let combinedOutput = [res.stdout, res.stderr].filter { !$0.isEmpty }.joined(separator: "\n")
        if !res.succeeded {
            let errMsg = res.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return BrewCleanupReport(
                succeeded: false,
                removedItemCount: 0,
                bytesFreed: 0,
                detailMessage: errMsg.isEmpty ? "Homebrew cleanup failed (exit \(res.exitCode))." : errMsg,
                rawOutput: combinedOutput
            )
        }

        let parsed = parseCleanupOutput(combinedOutput, measuredDeltaBytes: deltaBytes)
        let message: String
        if parsed.removedCount == 0 && parsed.bytesFreed == 0 {
            message = "Homebrew cache is already clean — 0 old downloads or outdated versions to remove."
        } else if parsed.bytesFreed > 0 {
            message = "Homebrew cleanup removed \(max(1, parsed.removedCount)) cached item(s) and freed \(Formatting.byteString(parsed.bytesFreed))."
        } else {
            message = "Homebrew cleanup removed \(parsed.removedCount) stale item(s) / symlinks."
        }
        return BrewCleanupReport(
            succeeded: true,
            removedItemCount: parsed.removedCount,
            bytesFreed: parsed.bytesFreed,
            detailMessage: message,
            rawOutput: combinedOutput
        )
    }

    public static func parseCleanupOutput(_ output: String, measuredDeltaBytes: Int64 = 0) -> (removedCount: Int, bytesFreed: Int64) {
        let lines = output.components(separatedBy: .newlines)
        var removedCount = 0
        var lineSumBytes: Int64 = 0
        var summaryBytes: Int64 = 0

        let freedRegex = try? NSRegularExpression(
            pattern: #"(?i)freed\s+(?:approximately\s+)?([0-9]+(?:\.[0-9]+)?)\s*(B|KB|MB|GB|TB)"#
        )
        let itemSizeRegex = try? NSRegularExpression(
            pattern: #"(?i)\([^)]*,\s*([0-9]+(?:\.[0-9]+)?)\s*(B|KB|MB|GB|TB)\)"#
        )

        func toBytes(value: Double, unit: String) -> Int64 {
            let u = unit.uppercased()
            let mult: Double
            switch u {
            case "TB": mult = 1_000_000_000_000
            case "GB": mult = 1_000_000_000
            case "MB": mult = 1_000_000
            case "KB": mult = 1_000
            default: mult = 1
            }
            return Int64((value * mult).rounded())
        }

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            let range = NSRange(line.startIndex..<line.endIndex, in: line)
            if line.hasPrefix("Removing:") || line.hasPrefix("Pruned ") {
                removedCount += 1
                if let match = itemSizeRegex?.firstMatch(in: line, range: range),
                   let numRange = Range(match.range(at: 1), in: line),
                   let unitRange = Range(match.range(at: 2), in: line),
                   let val = Double(line[numRange]) {
                    lineSumBytes += toBytes(value: val, unit: String(line[unitRange]))
                }
            }
            if let match = freedRegex?.firstMatch(in: line, range: range),
               let numRange = Range(match.range(at: 1), in: line),
               let unitRange = Range(match.range(at: 2), in: line),
               let val = Double(line[numRange]) {
                summaryBytes = max(summaryBytes, toBytes(value: val, unit: String(line[unitRange])))
            }
        }

        let bestBytes = max(summaryBytes, lineSumBytes, max(0, measuredDeltaBytes))
        return (removedCount, bestBytes)
    }

    public static func previewAutoremove() async throws -> [String] {
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        let res = try await SubprocessRunner.runAsync(
            executable: brew,
            arguments: ["autoremove", "--dry-run"],
            timeoutSeconds: 60
        )
        return parseAutoremoveOutput(res.stdout)
    }

    public static func parseAutoremoveOutput(_ stdout: String) -> [String] {
        var names: [String] = []
        var collecting = false
        for rawLine in stdout.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("Warning:") || line.hasPrefix("Report this issue") {
                continue
            }
            if line.contains("Would uninstall") {
                collecting = true
                continue
            }
            if line.hasPrefix("==>") {
                collecting = false
                continue
            }
            if collecting {
                names.append(contentsOf: line.split(whereSeparator: \.isWhitespace).map(String.init))
            }
        }
        return Array(Set(names)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    public static func runAutoremove() async throws -> SubprocessResult {
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        return try await SubprocessRunner.runAsync(
            executable: brew,
            arguments: ["autoremove"],
            timeoutSeconds: 180
        )
    }

    public static func isAutoUpdateEnabled() -> Bool {
        FileManager.default.fileExists(atPath: autoUpdatePlistURL.path)
    }

    /// Writes a cleanly serialized plist using `PropertyListSerialization` (no XML string interpolation)
    /// and logs into `~/Library/Logs/macintize/brew-autoupdate.log` (never `/tmp`).
    public static func setAutoUpdateEnabled(_ enabled: Bool, hour: Int = 9, minute: Int = 0) async throws {
        let fm = FileManager.default
        let uid = getuid()
        let launchctl = URL(fileURLWithPath: "/bin/launchctl")

        if !enabled {
            _ = try? await SubprocessRunner.runAsync(
                executable: launchctl,
                arguments: ["bootout", "gui/\(uid)/\(MacintizeConstants.brewAutoUpdateLabel)"]
            )
            if fm.fileExists(atPath: autoUpdatePlistURL.path) {
                try fm.removeItem(at: autoUpdatePlistURL)
            }
            return
        }

        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }

        try SystemPaths.ensurePrivateDirectory(at: SystemPaths.logsDirectory, permissions: 0o700)
        try fm.createDirectory(at: autoUpdatePlistURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        let plist: [String: Any] = [
            "Label": MacintizeConstants.brewAutoUpdateLabel,
            "ProgramArguments": [brew.path, "upgrade"],
            "StartCalendarInterval": [
                "Hour": max(0, min(23, hour)),
                "Minute": max(0, min(59, minute))
            ],
            "StandardOutPath": autoUpdateLogURL.path,
            "StandardErrorPath": autoUpdateLogURL.path,
            "RunAtLoad": false
        ]

        let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try data.write(to: autoUpdatePlistURL, options: [.atomic])

        _ = try? await SubprocessRunner.runAsync(
            executable: launchctl,
            arguments: ["bootout", "gui/\(uid)/\(MacintizeConstants.brewAutoUpdateLabel)"]
        )
        let bootstrap = try await SubprocessRunner.runAsync(
            executable: launchctl,
            arguments: ["bootstrap", "gui/\(uid)", autoUpdatePlistURL.path]
        )
        if !bootstrap.succeeded {
            throw SubprocessError.launchFailed(executable: "launchctl", reason: bootstrap.stderr)
        }
    }

    private static func fetchOutdatedVersions(brew: URL) async -> [String: String] {
        guard let result = try? await SubprocessRunner.runAsync(
            executable: brew,
            arguments: ["outdated", "--json=v2"],
            timeoutSeconds: 60
        ), result.succeeded,
              let data = result.stdout.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else {
            return [:]
        }

        var map: [String: String] = [:]
        if let formulae = json["formulae"] as? [[String: Any]] {
            for item in formulae {
                if let name = item["name"] as? String,
                   let current = item["current_version"] as? String {
                    map["formula:\(name)"] = current
                }
            }
        }
        if let casks = json["casks"] as? [[String: Any]] {
            for item in casks {
                if let name = item["name"] as? String,
                   let current = item["current_version"] as? String {
                    map["cask:\(name)"] = current
                }
            }
        }
        return map
    }
}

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
            let version: String
            let latestVersion: String?
            let isCask: Bool
            let isOutdated: Bool
            let descriptionText: String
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

                let versionDir = brewPrefix.appendingPathComponent("Cellar/\(name)/\(version)", isDirectory: true)
                let formulaDir = brewPrefix.appendingPathComponent("Cellar/\(name)", isDirectory: true)
                let path = FileManager.default.fileExists(atPath: versionDir.path) ? versionDir : formulaDir

                pending.append(PendingPackage(
                    name: name,
                    version: version,
                    latestVersion: latest,
                    isCask: false,
                    isOutdated: latest != nil,
                    descriptionText: desc,
                    pathsToMeasure: [path]
                ))
            }
        }

        if let casks = json["casks"] as? [[String: Any]] {
            for item in casks {
                guard let token = item["token"] as? String else { continue }
                let version = (item["installed"] as? String) ?? (item["version"] as? String) ?? "—"
                let desc = (item["desc"] as? String) ?? ""
                let latest = outdatedMap["cask:\(token)"]

                var paths: [URL] = []
                let versionDir = brewPrefix.appendingPathComponent("Caskroom/\(token)/\(version)", isDirectory: true)
                let caskDir = brewPrefix.appendingPathComponent("Caskroom/\(token)", isDirectory: true)
                if FileManager.default.fileExists(atPath: versionDir.path) {
                    paths.append(versionDir)
                } else if FileManager.default.fileExists(atPath: caskDir.path) {
                    paths.append(caskDir)
                }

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
                                }
                            }
                        }
                    }
                }

                pending.append(PendingPackage(
                    name: token,
                    version: version,
                    latestVersion: latest,
                    isCask: true,
                    isOutdated: latest != nil,
                    descriptionText: desc,
                    pathsToMeasure: paths
                ))
            }
        }

        let packages = await withTaskGroup(of: BrewPackage.self, returning: [BrewPackage].self) { group in
            for item in pending {
                group.addTask {
                    var seen = Set<String>()
                    var totalSize: Int64 = 0
                    for url in item.pathsToMeasure {
                        let resolved = PathSafetyPolicy.normalizePath(url.resolvingSymlinksInPath().path)
                        guard seen.insert(resolved).inserted,
                              FileManager.default.fileExists(atPath: url.path) else {
                            continue
                        }
                        totalSize += AppInventoryScanner.allocatedSize(of: url)
                    }
                    return BrewPackage(
                        name: item.name,
                        version: item.version,
                        latestVersion: item.latestVersion,
                        isCask: item.isCask,
                        isOutdated: item.isOutdated,
                        descriptionText: item.descriptionText,
                        sizeBytes: totalSize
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

    public static func runCleanup() async throws -> SubprocessResult {
        guard let brew = brewExecutable() else {
            throw SubprocessError.launchFailed(executable: "brew", reason: "Homebrew is not installed.")
        }
        return try await SubprocessRunner.runAsync(executable: brew, arguments: ["cleanup", "--prune=all"], timeoutSeconds: 180)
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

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
        var packages: [BrewPackage] = []

        if let formulae = json["formulae"] as? [[String: Any]] {
            for item in formulae {
                guard let name = item["name"] as? String else { continue }
                let versions = item["versions"] as? [String: Any]
                let installed = (item["installed"] as? [[String: Any]])?.first
                let version = (installed?["version"] as? String) ?? (versions?["stable"] as? String) ?? "—"
                let desc = (item["desc"] as? String) ?? ""
                let latest = outdatedMap["formula:\(name)"]
                packages.append(BrewPackage(
                    name: name,
                    version: version,
                    latestVersion: latest,
                    isCask: false,
                    isOutdated: latest != nil,
                    descriptionText: desc
                ))
            }
        }

        if let casks = json["casks"] as? [[String: Any]] {
            for item in casks {
                guard let token = item["token"] as? String else { continue }
                let version = (item["installed"] as? String) ?? (item["version"] as? String) ?? "—"
                let desc = (item["desc"] as? String) ?? ""
                let latest = outdatedMap["cask:\(token)"]
                packages.append(BrewPackage(
                    name: token,
                    version: version,
                    latestVersion: latest,
                    isCask: true,
                    isOutdated: latest != nil,
                    descriptionText: desc
                ))
            }
        }

        return packages.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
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

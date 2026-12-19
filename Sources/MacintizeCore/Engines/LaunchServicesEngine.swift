import Foundation

public enum LaunchServicesEngine {
    public static func scan(homeDirectory: URL = SystemPaths.homeDirectory) async -> [LaunchServiceItem] {
        let locations: [(URL, LaunchItemDomain)] = [
            (homeDirectory.appendingPathComponent("Library/LaunchAgents", isDirectory: true), .userAgent),
            (URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true), .globalAgent),
            (URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true), .globalDaemon)
        ]

        let fm = FileManager.default
        let loadedLabels = await fetchLoadedLabels()
        var items: [LaunchServiceItem] = []

        for (dir, domain) in locations {
            guard let files = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for file in files where file.pathExtension.lowercased() == "plist" {
                guard let dict = NSDictionary(contentsOf: file) as? [String: Any] else { continue }
                let label = (dict["Label"] as? String) ?? file.deletingPathExtension().lastPathComponent
                let program = (dict["Program"] as? String)
                    ?? ((dict["ProgramArguments"] as? [String])?.first)
                let runAtLoad = (dict["RunAtLoad"] as? Bool) ?? false
                let keepAlive = (dict["KeepAlive"] as? Bool) ?? (dict["KeepAlive"] != nil)

                let isMissing: Bool
                if let program, program.hasPrefix("/") {
                    isMissing = !fm.fileExists(atPath: program)
                } else {
                    isMissing = false
                }

                items.append(LaunchServiceItem(
                    label: label,
                    plistURL: file,
                    domain: domain,
                    executablePath: program,
                    isExecutableMissing: isMissing,
                    runAtLoad: runAtLoad,
                    keepAlive: keepAlive,
                    isLoaded: loadedLabels.contains(label)
                ))
            }
        }

        return items.sorted {
            if $0.isExecutableMissing != $1.isExecutableMissing {
                return $0.isExecutableMissing && !$1.isExecutableMissing
            }
            return $0.label.localizedStandardCompare($1.label) == .orderedAscending
        }
    }

    public static func unloadAndTrash(_ item: LaunchServiceItem) async -> TrashExecutionResult {
        if item.isLoaded {
            let domainTarget: String
            switch item.domain {
            case .userAgent, .globalAgent:
                domainTarget = "gui/\(getuid())/\(item.label)"
            case .globalDaemon:
                domainTarget = "system/\(item.label)"
            }
            _ = try? await SubprocessRunner.runAsync(
                executable: URL(fileURLWithPath: "/bin/launchctl"),
                arguments: ["bootout", domainTarget]
            )
        }
        return await TrashAndUndoEngine.trash(urls: [item.plistURL], label: "launch-\(item.label)")
    }

    private static func fetchLoadedLabels() async -> Set<String> {
        guard let result = try? await SubprocessRunner.runAsync(
            executable: URL(fileURLWithPath: "/bin/launchctl"),
            arguments: ["list"]
        ), result.succeeded else {
            return []
        }

        var labels = Set<String>()
        for line in result.stdout.split(separator: "\n").dropFirst() {
            let columns = line.split(separator: "\t")
            if let last = columns.last {
                labels.insert(String(last))
            }
        }
        return labels
    }
}

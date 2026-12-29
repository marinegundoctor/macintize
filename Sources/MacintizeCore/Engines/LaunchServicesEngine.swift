import Foundation

public enum LaunchServicesEngine {
    private static let knownVendors: [(prefix: String, name: String)] = [
        ("com.google", "Google"),
        ("com.microsoft", "Microsoft"),
        ("com.logitech", "Logitech"),
        ("com.logi", "Logitech"),
        ("com.adobe", "Adobe"),
        ("com.vmware", "VMware"),
        ("com.displaylink", "DisplayLink"),
        ("com.teamviewer", "TeamViewer"),
        ("ai.perplexity", "Perplexity"),
        ("com.margun", "macintize"),
        ("homebrew.mxcl", "Homebrew"),
        ("com.docker", "Docker"),
        ("com.dropbox", "Dropbox"),
        ("com.valvesoftware", "Valve"),
        ("com.tailscale", "Tailscale"),
        ("com.cloudflare", "Cloudflare"),
        ("com.nordvpn", "NordVPN"),
        ("ch.protonmail", "Proton"),
        ("com.proton", "Proton"),
        ("me.proton", "Proton"),
        ("com.muse", "Muse"),
        ("org.mozilla", "Mozilla"),
        ("com.brave", "Brave"),
        ("com.1password", "1Password"),
        ("com.agilebits", "1Password"),
        ("com.elgato", "Elgato"),
        ("com.razer", "Razer"),
        ("com.synology", "Synology"),
        ("com.backblaze", "Backblaze"),
        ("com.bjango", "Bjango"),
        ("com.hegenberg", "BetterTouchTool"),
        ("com.spotify", "Spotify"),
        ("us.zoom", "Zoom"),
        ("com.slack", "Slack"),
        ("com.anthropic", "Anthropic"),
        ("com.openai", "OpenAI"),
        ("org.sparkle-project", "Sparkle"),
        ("com.apple", "Apple")
    ]

    public static func scan(homeDirectory: URL = SystemPaths.homeDirectory) async -> [LaunchServiceItem] {
        let locations: [(URL, LaunchItemDomain)] = [
            (homeDirectory.appendingPathComponent("Library/LaunchAgents", isDirectory: true), .userAgent),
            (URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true), .globalAgent),
            (URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true), .globalDaemon)
        ]

        let fm = FileManager.default
        let loadedLabels = await fetchLoadedLabels()
        let disabledLabels = await fetchDisabledLabels()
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
                let rawProgram = dict["Program"] as? String
                let rawArgs = (dict["ProgramArguments"] as? [String]) ?? []
                let program = rawProgram ?? rawArgs.first
                let programArgs = rawArgs.isEmpty ? (program.map { [$0] } ?? []) : rawArgs
                let runAtLoad = (dict["RunAtLoad"] as? Bool) ?? false
                let keepAlive = (dict["KeepAlive"] as? Bool) ?? (dict["KeepAlive"] != nil)
                let plistDisabled = (dict["Disabled"] as? Bool) ?? false
                let isDisabled = plistDisabled || disabledLabels.contains(label)
                let startInterval = dict["StartInterval"] as? Int
                let calendarInterval = dict["StartCalendarInterval"]
                let schedule = formatSchedule(startInterval: startInterval, calendarInterval: calendarInterval)

                let resolvedAppPath = resolveAssociatedAppPath(
                    executablePath: program,
                    programArguments: programArgs,
                    fileManager: fm
                )

                let isMissing: Bool
                if let program, program == "/usr/bin/open" {
                    // For `/usr/bin/open`, check whether the `.app` target argument still exists.
                    if let appArg = appBundleArgument(in: programArgs) {
                        isMissing = !fm.fileExists(atPath: appArg)
                    } else {
                        isMissing = false
                    }
                } else if let program, program.hasPrefix("/") {
                    isMissing = !fm.fileExists(atPath: program)
                } else {
                    isMissing = false
                }

                let humanized = humanizeService(
                    label: label,
                    domain: domain,
                    executablePath: program,
                    programArguments: programArgs,
                    associatedAppPath: resolvedAppPath,
                    runAtLoad: runAtLoad,
                    keepAlive: keepAlive,
                    scheduleDescription: schedule
                )

                items.append(LaunchServiceItem(
                    label: label,
                    plistURL: file,
                    domain: domain,
                    executablePath: program,
                    programArguments: programArgs,
                    isExecutableMissing: isMissing,
                    runAtLoad: runAtLoad,
                    keepAlive: keepAlive,
                    isLoaded: loadedLabels.contains(label),
                    isDisabled: isDisabled,
                    friendlyName: humanized.friendlyName,
                    vendorName: humanized.vendorName,
                    roleSummary: humanized.roleSummary,
                    scheduleDescription: schedule,
                    associatedAppPath: resolvedAppPath
                ))
            }
        }

        return items.sorted {
            if $0.isExecutableMissing != $1.isExecutableMissing {
                return $0.isExecutableMissing && !$1.isExecutableMissing
            }
            let cmp = $0.friendlyName.localizedStandardCompare($1.friendlyName)
            if cmp != .orderedSame { return cmp == .orderedAscending }
            return $0.label.localizedStandardCompare($1.label) == .orderedAscending
        }
    }

    public static func setEnabled(_ enabled: Bool, for item: LaunchServiceItem) async -> (succeeded: Bool, message: String) {
        guard item.domain == .userAgent else {
            return (
                false,
                "\(item.friendlyName) is a \(item.domain.plainEnglishScope) service. Manage it in System Settings → Login Items & Extensions or remove it with an administrator password."
            )
        }

        let uid = getuid()
        let domainTarget = "gui/\(uid)"
        let serviceTarget = "\(domainTarget)/\(item.label)"

        if enabled {
            let enableResult = try? await SubprocessRunner.runAsync(
                executable: URL(fileURLWithPath: "/bin/launchctl"),
                arguments: ["enable", serviceTarget]
            )
            let bootstrapResult = try? await SubprocessRunner.runAsync(
                executable: URL(fileURLWithPath: "/bin/launchctl"),
                arguments: ["bootstrap", domainTarget, item.plistURL.path]
            )
            let ok = (enableResult?.succeeded ?? false) || (bootstrapResult?.succeeded ?? false)
            if ok {
                return (true, "Resumed \(item.friendlyName).")
            }
            let errText = [enableResult?.stderr, bootstrapResult?.stderr]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty } ?? "launchctl could not resume the service."
            return (false, errText)
        } else {
            let disableResult = try? await SubprocessRunner.runAsync(
                executable: URL(fileURLWithPath: "/bin/launchctl"),
                arguments: ["disable", serviceTarget]
            )
            if item.isLoaded {
                _ = try? await SubprocessRunner.runAsync(
                    executable: URL(fileURLWithPath: "/bin/launchctl"),
                    arguments: ["bootout", serviceTarget]
                )
            }
            if disableResult?.succeeded == true {
                return (true, "Paused \(item.friendlyName). It will not start automatically until you resume it.")
            }
            let errText = disableResult?.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return (false, (errText?.isEmpty == false ? errText! : "launchctl could not pause the service."))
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

    public static func formatSchedule(startInterval: Int?, calendarInterval: Any?) -> String? {
        if let seconds = startInterval, seconds > 0 {
            if seconds % 86400 == 0 {
                let days = seconds / 86400
                return days == 1 ? "Every day" : "Every \(days) days"
            }
            if seconds % 3600 == 0 {
                let hours = seconds / 3600
                return hours == 1 ? "Every 1 hour" : "Every \(hours) hours"
            }
            if seconds % 60 == 0 {
                let minutes = seconds / 60
                return minutes == 1 ? "Every 1 minute" : "Every \(minutes) minutes"
            }
            return "Every \(seconds) seconds"
        }

        if let dict = calendarInterval as? [String: Any] {
            return formatSingleCalendarEntry(dict)
        }

        if let array = calendarInterval as? [[String: Any]], !array.isEmpty {
            if array.count == 1 {
                return formatSingleCalendarEntry(array[0])
            }
            return "Scheduled (\(array.count) times)"
        }

        return nil
    }

    private static func formatSingleCalendarEntry(_ entry: [String: Any]) -> String {
        let hour = entry["Hour"] as? Int
        let minute = entry["Minute"] as? Int
        let weekday = entry["Weekday"] as? Int
        let day = entry["Day"] as? Int

        let weekdayNames = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

        let timeString: String?
        if let hour {
            timeString = String(format: "%02d:%02d", hour, minute ?? 0)
        } else if let minute {
            return String(format: "Hourly at :%02d", minute)
        } else {
            timeString = nil
        }

        if let day, let timeString {
            return "Monthly (day \(day) at \(timeString))"
        }
        if let weekday, weekday >= 0, weekday < weekdayNames.count {
            if let timeString {
                return "Weekly (\(weekdayNames[weekday]) at \(timeString))"
            }
            return "Weekly (\(weekdayNames[weekday]))"
        }
        if let timeString {
            return "Daily at \(timeString)"
        }
        return "On a schedule"
    }

    public static func humanizeService(
        label: String,
        domain: LaunchItemDomain,
        executablePath: String?,
        programArguments: [String],
        associatedAppPath: String?,
        runAtLoad: Bool,
        keepAlive: Bool,
        scheduleDescription: String?
    ) -> (friendlyName: String, vendorName: String?, roleSummary: String) {
        let lowerLabel = label.lowercased()

        // 1. Identify vendor from known reverse-DNS prefixes, else heuristic from 2nd segment.
        var vendorName: String?
        for entry in knownVendors where lowerLabel.hasPrefix(entry.prefix + ".") || lowerLabel == entry.prefix {
            vendorName = entry.name
            break
        }
        if vendorName == nil {
            let parts = label.split(separator: ".").map(String.init)
            let knownTLDs = Set(["com", "org", "net", "io", "ai", "ch", "app", "de", "uk", "me", "co", "dev"])
            if parts.count >= 3, knownTLDs.contains(parts[0].lowercased()) {
                let candidate = parts[1]
                if candidate.count >= 2 {
                    vendorName = prettifyToken(candidate)
                }
            }
        }

        // 2. Determine base friendly name from associated `.app` bundle or reverse-DNS label.
        let appDisplayName: String?
        if let appPath = associatedAppPath {
            let appURL = URL(fileURLWithPath: appPath)
            let infoPlist = appURL.appendingPathComponent("Contents/Info.plist")
            if let info = NSDictionary(contentsOf: infoPlist) as? [String: Any],
               let display = (info["CFBundleDisplayName"] as? String) ?? (info["CFBundleName"] as? String),
               !display.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                appDisplayName = display.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                appDisplayName = appURL.deletingPathExtension().lastPathComponent
            }
        } else {
            appDisplayName = nil
        }

        let detectedRoleSuffix: String?
        if lowerLabel.contains("keystone") || lowerLabel.contains("autoupdate") || lowerLabel.contains("updater") || lowerLabel.contains("update") {
            detectedRoleSuffix = "Updater"
        } else if lowerLabel.contains("uninstall") {
            detectedRoleSuffix = "Uninstaller"
        } else if lowerLabel.contains("sentinel") {
            detectedRoleSuffix = "Trash Watcher"
        } else if lowerLabel.contains("xpc") {
            detectedRoleSuffix = "XPC Helper"
        } else if lowerLabel.contains("auth") {
            detectedRoleSuffix = "Auth Helper"
        } else if lowerLabel.contains("helper") {
            detectedRoleSuffix = "Helper"
        } else if domain == .globalDaemon && lowerLabel.contains("daemon") {
            detectedRoleSuffix = "Daemon"
        } else {
            detectedRoleSuffix = nil
        }

        let friendlyName: String
        if let appName = appDisplayName, !appName.isEmpty {
            if let suffix = detectedRoleSuffix,
               !appName.lowercased().contains(suffix.lowercased()),
               lowerLabel != label.split(separator: ".").first.map(String.init) {
                friendlyName = "\(appName) \(suffix)"
            } else {
                friendlyName = appName
            }
        } else if lowerLabel.hasPrefix("homebrew.mxcl.") {
            let formula = String(label.dropFirst("homebrew.mxcl.".count))
            friendlyName = "\(prettifyToken(formula)) (Homebrew)"
        } else {
            let parts = label.split(separator: ".").map(String.init)
            let filtered = parts.filter { part in
                let p = part.lowercased()
                return p != "com" && p != "org" && p != "net" && p != "io" && p != "ai" && p != "ch" && p != "app" && p != "me" && p != "wake" && p != "system"
            }
            if filtered.count >= 2 {
                let tail = filtered.suffix(2).map(prettifyToken)
                if tail[0].lowercased() == tail[1].lowercased() {
                    friendlyName = tail[1]
                } else if let vendor = vendorName, tail[0].lowercased() == vendor.lowercased() {
                    friendlyName = "\(vendor) \(tail[1])"
                } else {
                    friendlyName = tail.joined(separator: " ")
                }
            } else if let single = filtered.last {
                friendlyName = prettifyToken(single)
            } else {
                friendlyName = label
            }
        }

        // 3. Plain-English role summary.
        let subject = vendorName ?? appDisplayName ?? "its app"
        let baseRole: String
        if lowerLabel.contains("keystone") || lowerLabel.contains("autoupdate") || lowerLabel.contains("updater") || lowerLabel.contains("update") {
            baseRole = "Checks for and installs \(subject) updates in the background."
        } else if lowerLabel.contains("uninstall") {
            baseRole = "Helper used when uninstalling or cleaning up \(subject)."
        } else if lowerLabel.contains("sentinel") {
            baseRole = "Watches Trash for removed apps so you can inspect leftover files."
        } else if lowerLabel.contains("auth") || lowerLabel.contains("login") {
            baseRole = "Handles sign-in or authentication for \(subject)."
        } else if lowerLabel.contains("vpn") || lowerLabel.contains("tunnel") || lowerLabel.contains("proxy") {
            baseRole = "Manages background network or VPN connections for \(subject)."
        } else if lowerLabel.contains("sync") || lowerLabel.contains("drive") || lowerLabel.contains("cloud") || lowerLabel.contains("backup") {
            baseRole = "Syncs or backs up files in the background for \(subject)."
        } else if lowerLabel.hasPrefix("homebrew.mxcl.") {
            baseRole = "Runs a Homebrew-installed background service."
        } else if lowerLabel.contains("xpc") {
            baseRole = "Supports internal communication between \(subject) components."
        } else if lowerLabel.contains("helper") || lowerLabel.contains("daemon") || lowerLabel.contains("agent") {
            baseRole = "Background helper service for \(subject)."
        } else if let exe = executablePath, exe == "/usr/bin/open", let appName = appDisplayName {
            baseRole = "Automatically opens \(appName) in the background."
        } else {
            baseRole = "Background service registered by \(subject)."
        }

        var triggerHints: [String] = []
        if runAtLoad { triggerHints.append("Starts at login") }
        if keepAlive { triggerHints.append("Runs continuously") }
        if let scheduleDescription { triggerHints.append(scheduleDescription) }

        let roleSummary: String
        if triggerHints.isEmpty {
            roleSummary = baseRole
        } else {
            roleSummary = "\(baseRole) (\(triggerHints.joined(separator: " · ")))"
        }

        return (friendlyName, vendorName, roleSummary)
    }

    private static func prettifyToken(_ raw: String) -> String {
        let withSpaces = raw
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "([a-z])([A-Z])", with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: "([A-Z]+)([A-Z][a-z])", with: "$1 $2", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let upperWords: Set<String> = ["vpn", "xpc", "ui", "dns", "ssh", "api", "usb", "gpu", "cpu", "cli", "pdf", "mac", "ios", "cp"]
        return withSpaces
            .split(separator: " ")
            .map { word in
                let lower = word.lowercased()
                if upperWords.contains(lower) { return lower.uppercased() }
                if word.count == 1 { return word.uppercased() }
                if word == word.uppercased() && word.count <= 4 { return String(word) }
                return lower.prefix(1).uppercased() + lower.dropFirst()
            }
            .joined(separator: " ")
    }

    private static func appBundleArgument(in programArgs: [String]) -> String? {
        for arg in programArgs.dropFirst() {
            if arg.hasPrefix("/"), let appURL = enclosingAppBundle(for: arg) {
                return appURL
            }
        }
        return nil
    }

    private static func resolveAssociatedAppPath(
        executablePath: String?,
        programArguments: [String],
        fileManager: FileManager
    ) -> String? {
        var candidates: [String] = []
        if let executablePath { candidates.append(executablePath) }
        candidates.append(contentsOf: programArguments.dropFirst())

        for candidate in candidates where candidate.hasPrefix("/") {
            if let appPath = enclosingAppBundle(for: candidate), fileManager.fileExists(atPath: appPath) {
                return appPath
            }
        }
        return nil
    }

    private static func enclosingAppBundle(for path: String) -> String? {
        var url = URL(fileURLWithPath: path)
        while url.path != "/" && url.path != "" {
            if url.pathExtension.lowercased() == "app" {
                return url.path
            }
            let parent = url.deletingLastPathComponent()
            if parent.path == url.path { break }
            url = parent
        }
        return nil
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

    private static func fetchDisabledLabels() async -> Set<String> {
        guard let result = try? await SubprocessRunner.runAsync(
            executable: URL(fileURLWithPath: "/bin/launchctl"),
            arguments: ["print-disabled", "gui/\(getuid())"]
        ), result.succeeded else {
            return []
        }

        var disabled = Set<String>()
        for rawLine in result.stdout.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard let arrowRange = line.range(of: "=>") else { continue }
            let value = line[arrowRange.upperBound...].trimmingCharacters(in: .whitespaces).lowercased()
            guard value == "disabled" || value == "true" else { continue }
            let key = line[..<arrowRange.lowerBound]
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if !key.isEmpty {
                disabled.insert(key)
            }
        }
        return disabled
    }
}

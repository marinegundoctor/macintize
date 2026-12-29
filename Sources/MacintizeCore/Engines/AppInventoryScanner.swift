import AppKit
import CoreServices
import Foundation
import Security
#if canImport(FoundationModels)
import FoundationModels
#endif

public enum AppInventoryScanner {
    public static func defaultSearchDirectories() -> [URL] {
        [
            URL(fileURLWithPath: "/Applications", isDirectory: true),
            URL(fileURLWithPath: "/Applications/Setapp", isDirectory: true),
            SystemPaths.homeDirectory.appendingPathComponent("Applications", isDirectory: true)
        ]
    }

    public static func systemProtectedAppDirectories() -> [URL] {
        [
            URL(fileURLWithPath: "/System/Applications", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices", isDirectory: true),
            URL(fileURLWithPath: "/System/Library/CoreServices/Applications", isDirectory: true),
            URL(fileURLWithPath: "/Applications/Utilities", isDirectory: true)
        ]
    }

    /// Scans user-removable applications concurrently using Swift TaskGroup.
    public static func scanInstalledApps(
        in directories: [URL] = defaultSearchDirectories(),
        includeSystemApps: Bool = false
    ) async -> [InstalledApp] {
        let runningIDs = await MainActor.run {
            Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        }
        let caskByAppName = indexHomebrewCaskApps()

        var searchDirs = directories
        if includeSystemApps {
            searchDirs.append(contentsOf: systemProtectedAppDirectories())
        }

        let appURLs = collectAppBundleURLs(in: searchDirs)

        let apps = await withTaskGroup(of: InstalledApp?.self, returning: [InstalledApp].self) { group in
            for url in appURLs {
                group.addTask {
                    inspectApp(
                        at: url,
                        runningBundleIDs: runningIDs,
                        caskByAppName: caskByAppName,
                        includeSizes: true
                    )
                }
            }

            var results: [InstalledApp] = []
            for await app in group {
                if let app {
                    results.append(app)
                }
            }
            return results
        }

        return apps.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// Resolves `Info.plist` for macOS `.app` bundles (`Contents/Info.plist`),
    /// Apple Silicon iOS/iPadOS apps (`WrappedBundle/Info.plist`), and flat extension bundles (`Info.plist`).
    public static func resolveInfoPlistURL(for bundleURL: URL) -> URL? {
        let fm = FileManager.default
        let candidates = [
            bundleURL.appendingPathComponent("Contents/Info.plist"),
            bundleURL.appendingPathComponent("WrappedBundle/Info.plist"),
            bundleURL.appendingPathComponent("Versions/Current/Resources/Info.plist"),
            bundleURL.appendingPathComponent("Resources/Info.plist"),
            bundleURL.appendingPathComponent("Info.plist")
        ]
        return candidates.first { fm.fileExists(atPath: $0.path) }
    }

    /// Fast inventory of all installed bundle IDs and names (including `/System/Applications`,
    /// `/System/Library/CoreServices`, iOS/iPadOS `WrappedBundle` apps, embedded helpers/frameworks,
    /// `/Library/Application Support` helper apps, and active LaunchAgents/Daemons)
    /// used by `OrphanScanner` to avoid false positives.
    public static func collectAllInstalledIdentifiers(
        customDirectories: [URL] = []
    ) -> (bundleIDs: Set<String>, normalizedNames: Set<String>) {
        let fm = FileManager.default
        let dirs = defaultSearchDirectories() + systemProtectedAppDirectories() + customDirectories
        var urls = collectAppBundleURLs(in: dirs)

        // Also discover helper `.app` bundles installed in standard system support folders
        // (e.g., Microsoft AutoUpdate in /Library/Application Support/Microsoft/MAU2.0, Logitech helpers).
        let helperAppRoots = [
            URL(fileURLWithPath: "/Library/Application Support", isDirectory: true),
            URL(fileURLWithPath: "/Library/Input Methods", isDirectory: true),
            URL(fileURLWithPath: "/Library/PreferencePanes", isDirectory: true)
        ]
        urls.append(contentsOf: collectAppBundleURLs(in: helperAppRoots, maxDepth: 3))

        var bundleIDs = Set<String>([
            MacintizeConstants.bundleID.lowercased(),
            MacintizeConstants.finderExtensionBundleID.lowercased(),
            MacintizeConstants.helperBundleID.lowercased(),
            MacintizeConstants.sentinelBundleID.lowercased(),
            MacintizeConstants.brewAutoUpdateLabel.lowercased()
        ])
        var names = Set<String>([MacintizeConstants.appName.lowercased()])

        func recordBundleInfo(at bundleURL: URL) {
            if let plistURL = resolveInfoPlistURL(for: bundleURL),
               let dict = NSDictionary(contentsOf: plistURL) as? [String: Any] {
                if let bid = dict["CFBundleIdentifier"] as? String, !bid.isEmpty {
                    bundleIDs.insert(bid.lowercased())
                }
                if let name = dict["CFBundleDisplayName"] as? String ?? dict["CFBundleName"] as? String, !name.isEmpty {
                    names.insert(name.lowercased())
                }
            }
            let fileName = bundleURL.deletingPathExtension().lastPathComponent
            if !fileName.isEmpty {
                names.insert(fileName.lowercased())
            }
        }

        let embeddedSubdirs = [
            "Contents/Library/LoginItems",
            "Contents/PlugIns",
            "Contents/Helpers",
            "Contents/XPCServices",
            "Contents/Frameworks",
            "Contents/SharedSupport",
            "Contents/Resources",
            "WrappedBundle/PlugIns",
            "WrappedBundle/Extensions",
            "WrappedBundle/Frameworks"
        ]
        let embeddedBundleExts: Set<String> = ["app", "appex", "xpc", "framework", "bundle", "plugin"]

        for url in urls {
            recordBundleInfo(at: url)

            // Also index embedded XPCServices / PlugIns / Helper apps / Frameworks so their containers
            // and preferences are never flagged as orphaned.
            for sub in embeddedSubdirs {
                let subDir = url.appendingPathComponent(sub, isDirectory: true)
                guard let entries = try? fm.contentsOfDirectory(
                    at: subDir,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                ) else { continue }
                for entry in entries {
                    if sub == "Contents/Resources" && !embeddedBundleExts.contains(entry.pathExtension.lowercased()) {
                        continue
                    }
                    if let plistURL = resolveInfoPlistURL(for: entry),
                       let dict = NSDictionary(contentsOf: plistURL) as? [String: Any],
                       let bid = dict["CFBundleIdentifier"] as? String, !bid.isEmpty {
                        bundleIDs.insert(bid.lowercased())
                    }
                    // Frameworks (e.g. Sparkle.framework) often embed helper `.app`/`.xpc` bundles inside Versions/Current/
                    if entry.pathExtension.lowercased() == "framework" {
                        for fwSub in ["Versions/Current/XPCServices", "Versions/Current/Resources", "XPCServices", "Resources"] {
                            let fwDir = entry.appendingPathComponent(fwSub, isDirectory: true)
                            guard let fwEntries = try? fm.contentsOfDirectory(
                                at: fwDir,
                                includingPropertiesForKeys: nil,
                                options: [.skipsHiddenFiles]
                            ) else { continue }
                            for fwEntry in fwEntries where embeddedBundleExts.contains(fwEntry.pathExtension.lowercased()) {
                                if let plistURL = resolveInfoPlistURL(for: fwEntry),
                                   let dict = NSDictionary(contentsOf: plistURL) as? [String: Any],
                                   let bid = dict["CFBundleIdentifier"] as? String, !bid.isEmpty {
                                    bundleIDs.insert(bid.lowercased())
                                }
                            }
                        }
                    }
                }
            }
        }

        // Index active LaunchAgents / LaunchDaemons whose target executable still exists on disk
        // (so legitimate background services like com.logi.cp-dev-mgr aren't flagged, while broken ones don't mask orphans).
        let launchDirs = [
            SystemPaths.homeDirectory.appendingPathComponent("Library/LaunchAgents", isDirectory: true),
            URL(fileURLWithPath: "/Library/LaunchAgents", isDirectory: true),
            URL(fileURLWithPath: "/Library/LaunchDaemons", isDirectory: true)
        ]
        for launchDir in launchDirs {
            guard let plists = try? fm.contentsOfDirectory(
                at: launchDir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            for plistURL in plists where plistURL.pathExtension.lowercased() == "plist" {
                guard let dict = NSDictionary(contentsOf: plistURL) as? [String: Any],
                      let label = dict["Label"] as? String, !label.isEmpty else { continue }
                let program = (dict["Program"] as? String)
                    ?? (dict["ProgramArguments"] as? [String])?.first
                if let program, !program.isEmpty, fm.fileExists(atPath: program) {
                    bundleIDs.insert(label.lowercased())
                }
            }
        }

        return (bundleIDs, names)
    }

    public static func inspectApp(
        at bundleURL: URL,
        runningBundleIDs: Set<String> = [],
        caskByAppName: [String: String] = [:],
        includeSizes: Bool = true
    ) -> InstalledApp? {
        let fm = FileManager.default
        let resolvedURL = bundleURL.standardizedFileURL
        guard fm.fileExists(atPath: resolvedURL.path),
              resolvedURL.pathExtension.lowercased() == "app"
        else {
            return nil
        }

        let infoPlistURL = resolveInfoPlistURL(for: resolvedURL)
            ?? resolvedURL.appendingPathComponent("Contents/Info.plist")
        let isWrappediOS = infoPlistURL.path.contains("/WrappedBundle/")
        let info = (NSDictionary(contentsOf: infoPlistURL) as? [String: Any]) ?? [:]

        let bundleID = (info["CFBundleIdentifier"] as? String) ?? ""
        let rawName = (info["CFBundleDisplayName"] as? String)
            ?? (info["CFBundleName"] as? String)
            ?? resolvedURL.deletingPathExtension().lastPathComponent
        let version = (info["CFBundleShortVersionString"] as? String)
            ?? (info["CFBundleVersion"] as? String)
            ?? "—"
        let execName = info["CFBundleExecutable"] as? String

        let architecture: MachOArchitecture
        if let execName {
            let execURL = isWrappediOS
                ? resolvedURL.appendingPathComponent("WrappedBundle/\(execName)")
                : resolvedURL.appendingPathComponent("Contents/MacOS/\(execName)")
            architecture = MachOThinner.detectArchitecture(ofExecutable: execURL)
        } else {
            architecture = .unknown
        }

        let isAppStore = fm.fileExists(atPath: resolvedURL.appendingPathComponent("Contents/_MASReceipt/receipt").path)
            || fm.fileExists(atPath: resolvedURL.appendingPathComponent("WrappedBundle/SC_Info").path)
            || fm.fileExists(atPath: resolvedURL.appendingPathComponent("Wrapper/iTunesMetadata.plist").path)
            || isWrappediOS
        let isSystem = resolvedURL.path.hasPrefix("/System/") || resolvedURL.path == "/Applications/Safari.app"
        let caskToken = caskByAppName[resolvedURL.lastPathComponent.lowercased()]

        let source: AppSource
        if isSystem {
            source = .system
        } else if isAppStore {
            source = .appStore
        } else if caskToken != nil {
            source = .homebrew
        } else {
            source = .user
        }

        let sizeBytes = includeSizes ? allocatedSize(of: resolvedURL) : 0
        let bundleValues = try? resolvedURL.resourceValues(forKeys: [.addedToDirectoryDateKey, .creationDateKey, .contentModificationDateKey])
        let plistModified = (try? infoPlistURL.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        let mdItem = MDItemCreateWithURL(kCFAllocatorDefault, resolvedURL as CFURL)
        let mdDateAdded = mdItem.flatMap { MDItemCopyAttribute($0, kMDItemDateAdded) as? Date }
        let mdLastUsed = mdItem.flatMap { MDItemCopyAttribute($0, kMDItemLastUsedDate) as? Date }

        let installedDate = bundleValues?.addedToDirectoryDate ?? mdDateAdded ?? bundleValues?.creationDate
        let updatedDate = plistModified ?? bundleValues?.contentModificationDate
        let teamID = readTeamIdentifier(at: resolvedURL)
        let appCategory = humanizeCategory(info["LSApplicationCategoryType"] as? String)
        let rawCopyright = ((info["NSHumanReadableCopyright"] as? String) ?? (info["CFBundleGetInfoString"] as? String))?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let copyrightText = rawCopyright.flatMap { $0.isEmpty ? nil : String($0.prefix(120)) }

        return InstalledApp(
            name: rawName,
            bundleIdentifier: bundleID,
            version: version,
            bundleURL: resolvedURL,
            executableName: execName,
            architecture: architecture,
            source: source,
            sizeBytes: sizeBytes,
            isRunning: !bundleID.isEmpty && runningBundleIDs.contains(bundleID),
            installedDate: installedDate,
            lastModified: updatedDate,
            lastUsedDate: mdLastUsed,
            teamIdentifier: teamID,
            homebrewCaskToken: caskToken,
            appCategory: appCategory,
            copyrightText: copyrightText
        )
    }

    public static func humanizeCategory(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        let prefix = "public.app-category."
        let stripped = trimmed.hasPrefix(prefix) ? String(trimmed.dropFirst(prefix.count)) : trimmed
        let spaced = stripped
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !spaced.isEmpty else { return nil }
        return spaced
            .split(separator: " ")
            .map { word in
                let lower = word.lowercased()
                if lower == "and" || lower == "of" { return lower }
                return lower.prefix(1).uppercased() + lower.dropFirst()
            }
            .joined(separator: " ")
    }

    public static func resolveApp(identifierOrPath: String, in directories: [URL] = defaultSearchDirectories()) async -> InstalledApp? {
        if identifierOrPath.hasPrefix("/") || identifierOrPath.hasPrefix("~") {
            let expanded = (identifierOrPath as NSString).expandingTildeInPath
            let url = URL(fileURLWithPath: expanded)
            return inspectApp(at: url)
        }

        let apps = await scanInstalledApps(in: directories)
        let needle = identifierOrPath.lowercased()
        return apps.first {
            $0.name.lowercased() == needle ||
            $0.bundleIdentifier.lowercased() == needle ||
            $0.bundleURL.lastPathComponent.lowercased() == needle ||
            $0.bundleURL.deletingPathExtension().lastPathComponent.lowercased() == needle
        }
    }

    public static func allocatedSize(of url: URL) -> Int64 {
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: url.path, isDirectory: &isDir) else {
            return 0
        }

        let keys: Set<URLResourceKey> = [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey]
        if !isDir.boolValue {
            let values = try? url.resourceValues(forKeys: keys)
            return Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
        }

        guard let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: Array(keys),
            options: []
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let values = try? fileURL.resourceValues(forKeys: keys), values.isRegularFile == true {
                total += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
            }
        }
        return total
    }

    private static func collectAppBundleURLs(in directories: [URL], maxDepth: Int = 2) -> [URL] {
        let fm = FileManager.default
        var seen = Set<String>()
        var result: [URL] = []

        func walk(_ dir: URL, depth: Int) {
            guard depth <= maxDepth,
                  let items = try? fm.contentsOfDirectory(
                      at: dir,
                      includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                      options: [.skipsHiddenFiles]
                  )
            else {
                return
            }

            for item in items {
                let values = try? item.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard values?.isSymbolicLink != true, values?.isDirectory == true else { continue }
                let path = item.standardizedFileURL.path
                if item.pathExtension.lowercased() == "app" {
                    if path == "/Applications/\(MacintizeConstants.appName).app" {
                        continue
                    }
                    if seen.insert(path).inserted {
                        result.append(item.standardizedFileURL)
                    }
                } else {
                    walk(item, depth: depth + 1)
                }
            }
        }

        for dir in directories {
            walk(dir, depth: 0)
        }
        return result
    }

    private static func indexHomebrewCaskApps() -> [String: String] {
        let fm = FileManager.default
        let roots = ["/opt/homebrew/Caskroom", "/usr/local/Caskroom"]
        var map: [String: String] = [:]

        for root in roots where fm.fileExists(atPath: root) {
            guard let casks = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for cask in casks {
                let caskPath = (root as NSString).appendingPathComponent(cask)
                guard let versions = try? fm.contentsOfDirectory(atPath: caskPath) else { continue }
                for version in versions where !version.hasPrefix(".") {
                    let versionPath = (caskPath as NSString).appendingPathComponent(version)
                    guard let entries = try? fm.contentsOfDirectory(atPath: versionPath) else { continue }
                    for entry in entries where entry.lowercased().hasSuffix(".app") {
                        map[entry.lowercased()] = cask
                    }
                }
            }
        }
        return map
    }

    private static func readTeamIdentifier(at url: URL) -> String? {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(url as CFURL, [], &staticCode) == errSecSuccess,
              let staticCode
        else {
            return nil
        }
        var infoCF: CFDictionary?
        guard SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &infoCF) == errSecSuccess,
              let info = infoCF as? [String: Any]
        else {
            return nil
        }
        return info[kSecCodeInfoTeamIdentifier as String] as? String
    }
}

public enum AppDescriptionSource: String, Codable, Sendable, Equatable {
    case homebrew
    case appStore
    case appleIntelligence

    public var label: String {
        switch self {
        case .homebrew: return "Homebrew description"
        case .appStore: return "Mac App Store description"
        case .appleIntelligence: return "AI-generated (On-Device Apple Intelligence) — may be inaccurate"
        }
    }
}

public struct AppDescriptionEntry: Codable, Sendable, Equatable {
    public let summary: String
    public let source: AppDescriptionSource
    public let updatedAt: Date

    public init(summary: String, source: AppDescriptionSource, updatedAt: Date = Date()) {
        self.summary = summary
        self.source = source
        self.updatedAt = updatedAt
    }
}

/// Three-tier one-line app description resolver:
/// 1. Exact Homebrew cask `desc` metadata (when installed via Homebrew).
/// 2. Public Mac App Store lookup (`itunes.apple.com/lookup`) for App Store apps.
/// 3. On-device Apple Intelligence (`FoundationModels`) using safe bundle metadata only.
public enum AppDescriptionService {
    public static var defaultCacheURL: URL {
        SystemPaths.appSupportDirectory.appendingPathComponent("app-descriptions.json")
    }

    public static func cacheKey(for app: InstalledApp) -> String {
        let identifier = app.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        let keyBase = identifier.isEmpty ? app.name.lowercased() : identifier.lowercased()
        return "\(keyBase)|\(app.version)"
    }

    public static func loadCache(from url: URL = defaultCacheURL) -> [String: AppDescriptionEntry] {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: AppDescriptionEntry].self, from: data) else {
            return [:]
        }
        return decoded
    }

    public static func saveCache(_ cache: [String: AppDescriptionEntry], to url: URL = defaultCacheURL) {
        do {
            try SystemPaths.ensurePrivateDirectory(at: url.deletingLastPathComponent(), permissions: 0o700)
            let data = try JSONEncoder().encode(cache)
            try data.write(to: url, options: [.atomic])
        } catch {
            DiagnosticLogger.shared.debug(category: "AppDescriptions", "Could not save description cache: \(error.localizedDescription)")
        }
    }

    public static func homebrewDescriptionEntry(for app: InstalledApp, in packages: [BrewPackage]) -> AppDescriptionEntry? {
        let normalizedAppPath = app.bundleURL.standardizedFileURL.path
        let tokenLower = app.homebrewCaskToken?.lowercased()
        guard let match = packages.first(where: { pkg in
            guard pkg.isCask else { return false }
            let desc = pkg.descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !desc.isEmpty else { return false }
            if let tokenLower, pkg.name.lowercased() == tokenLower { return true }
            if let linked = pkg.linkedAppPath, URL(fileURLWithPath: linked).standardizedFileURL.path == normalizedAppPath {
                return true
            }
            return false
        }) else {
            return nil
        }
        let cleaned = match.descriptionText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        return AppDescriptionEntry(summary: cleaned, source: .homebrew)
    }

    public static func fetchAppStoreSummary(bundleID: String) async -> String? {
        let trimmed = bundleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let encoded = trimmed.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://itunes.apple.com/lookup?bundleId=\(encoded)&entity=macSoftware") else {
            return nil
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.cachePolicy = .returnCacheDataElseLoad
        request.setValue("macintize/\(MacintizeConstants.version)", forHTTPHeaderField: "User-Agent")

        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let results = json["results"] as? [[String: Any]],
              !results.isEmpty else {
            return nil
        }

        let preferred = results.first(where: { ($0["kind"] as? String) == "mac-software" }) ?? results.first
        guard let description = preferred?["description"] as? String else { return nil }
        return condenseOneLiner(description)
    }

    public static func condenseOneLiner(_ raw: String, maxChars: Int = 105) -> String? {
        let lines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { line in
                line.count >= 12
                    && !line.hasPrefix("•")
                    && !line.hasPrefix("-")
                    && !line.hasPrefix("*")
                    && !line.hasPrefix("http")
            }

        guard let firstLine = lines.first else { return nil }
        var sentence = firstLine
        if let dotRange = firstLine.range(of: #"(?<=[.!?])\s+"#, options: .regularExpression) {
            let candidate = String(firstLine[..<dotRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            if candidate.count >= 16 {
                sentence = candidate
            }
        }
        sentence = sentence.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sentence.isEmpty else { return nil }
        if sentence.count <= maxChars {
            return sentence
        }
        let prefix = sentence.prefix(maxChars - 1)
        if let lastSpace = prefix.lastIndex(of: " ") {
            return String(prefix[..<lastSpace]).trimmingCharacters(in: CharacterSet(charactersIn: ",;:- ")) + "…"
        }
        return String(prefix) + "…"
    }

    public static func generateOnDeviceSummary(for app: InstalledApp) async -> String? {
        guard AIAdvisorEngine.appleIntelligenceStatus().isAvailable else { return nil }
        #if canImport(FoundationModels)
        let safeBundle = AIAdvisorEngine.sanitizeOpaqueTokens(in: app.bundleIdentifier)
        let safeCopyright = app.copyrightText.map { AIAdvisorEngine.redactPII(in: $0) } ?? ""
        var lines = [
            "App Name: \(app.name)",
            "Bundle ID: \(safeBundle.isEmpty ? "Unknown" : safeBundle)",
            "Category: \(app.appCategory ?? "macOS Application")",
            "Source: \(app.source.displayName)"
        ]
        if !safeCopyright.isEmpty {
            lines.append("Publisher: \(safeCopyright)")
        }

        let instructions = """
        Write a concise one-line description (6 to 13 words, plain text, no markdown, no quotes, do not repeat the app's name at the start) explaining what the described macOS application is used for.
        """
        do {
            let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
            let session = LanguageModelSession(model: model, instructions: instructions)
            let response = try await session.respond(to: lines.joined(separator: "\n"))
            var cleaned = response.content
                .replacingOccurrences(of: "\n", with: " ")
                .replacingOccurrences(of: "**", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: " \"'`•-"))
            let prefixToStrip = "\(app.name) is "
            if cleaned.lowercased().hasPrefix(prefixToStrip.lowercased()) {
                cleaned = String(cleaned.dropFirst(prefixToStrip.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let first = cleaned.first {
                cleaned = first.uppercased() + cleaned.dropFirst()
            }
            cleaned = cleaned.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            guard cleaned.count >= 6 else { return nil }
            if cleaned.count > 110 {
                let prefix = cleaned.prefix(109)
                if let lastSpace = prefix.lastIndex(of: " ") {
                    cleaned = String(prefix[..<lastSpace]) + "…"
                } else {
                    cleaned = String(prefix) + "…"
                }
            }
            return cleaned
        } catch {
            DiagnosticLogger.shared.debug(
                category: "AppDescriptions",
                "On-device summary skipped for \(app.name): \(error.localizedDescription)"
            )
            return nil
        }
        #else
        return nil
        #endif
    }
}

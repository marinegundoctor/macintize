import Foundation

/// Discovers application support files, caches, preferences, containers, and launch items
/// using delimiter-aware boundary matching and O(1) container metadata indexing.
public enum RelatedFilesEngine {
    public struct SearchTarget: Sendable {
        public let bundleIdentifier: String
        public let appName: String
        public let appGroups: Set<String>
        public let teamIdentifier: String?

        public init(bundleIdentifier: String, appName: String, appGroups: Set<String> = [], teamIdentifier: String? = nil) {
            self.bundleIdentifier = bundleIdentifier
            self.appName = appName
            self.appGroups = appGroups
            self.teamIdentifier = teamIdentifier
        }
    }

    public static func findRelatedArtifacts(
        for app: InstalledApp,
        sensitivity: ScanSensitivity = .strict,
        customSearchRoots: [(URL, ArtifactCategory)]? = nil,
        homeDirectory: URL = SystemPaths.homeDirectory
    ) -> [RelatedArtifact] {
        let entitlements = CodeSignatureVerifier.readEntitlements(at: app.bundleURL)
        let appGroups = Set((entitlements["com.apple.security.application-groups"] as? [String]) ?? [])

        let target = SearchTarget(
            bundleIdentifier: app.bundleIdentifier,
            appName: app.name,
            appGroups: appGroups,
            teamIdentifier: app.teamIdentifier
        )

        var artifacts: [RelatedArtifact] = []
        var seenPaths = Set<String>()

        // Always include the app bundle itself first.
        let appPath = app.bundleURL.standardizedFileURL.path
        seenPaths.insert(appPath)
        artifacts.append(RelatedArtifact(
            url: app.bundleURL,
            category: .appBundle,
            sizeBytes: app.sizeBytes > 0 ? app.sizeBytes : AppInventoryScanner.allocatedSize(of: app.bundleURL),
            confidence: .exact,
            reason: "Application bundle",
            requiresElevation: !FileManager.default.isWritableFile(atPath: app.bundleURL.deletingLastPathComponent().path),
            isSelectedByDefault: true
        ))

        let matches = scanLocations(
            for: target,
            sensitivity: sensitivity,
            searchRoots: customSearchRoots ?? defaultSearchRoots(homeDirectory: homeDirectory),
            homeDirectory: homeDirectory
        )

        for match in matches where seenPaths.insert(match.url.standardizedFileURL.path).inserted {
            if match.url.standardizedFileURL.path.hasPrefix(appPath + "/") {
                continue
            }
            if PathSafetyPolicy.isValidForRemoval(
                path: match.url.path,
                allowSymlinkToProtectedTarget: false,
                homeDirectory: homeDirectory
            ) {
                artifacts.append(match)
            }
        }

        return artifacts.sorted {
            if $0.category == .appBundle { return true }
            if $1.category == .appBundle { return false }
            return $0.sizeBytes > $1.sizeBytes
        }
    }

    /// Pure matching helper exposed for deterministic unit testing.
    public static func matchReason(
        entryName: String,
        containerMetadataID: String? = nil,
        target: SearchTarget,
        sensitivity: ScanSensitivity
    ) -> (confidence: MatchConfidence, reason: String)? {
        let lowerEntry = entryName.lowercased()
        let lowerBundleID = target.bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // 1. Exact sandbox container metadata match (highest accuracy)
        if let metaID = containerMetadataID?.lowercased(), !metaID.isEmpty, !lowerBundleID.isEmpty {
            if matchesIdentifierBoundary(candidate: metaID, identifier: lowerBundleID) {
                return (.exact, "Container metadata ID matches \(target.bundleIdentifier)")
            }
        }

        // 2. App Group entitlements match
        for group in target.appGroups where !group.isEmpty {
            let lowerGroup = group.lowercased()
            if lowerEntry == lowerGroup || matchesIdentifierBoundary(candidate: lowerEntry, identifier: lowerGroup) {
                return (.exact, "Matches App Group entitlement \(group)")
            }
        }

        // 3. Bundle ID delimiter-aware boundary match
        //    e.g., `com.microsoft.VSCode` matches `com.microsoft.VSCode.plist` and `com.microsoft.VSCode.helper`,
        //    but NEVER `com.microsoft.VSCodeInsiders.plist`.
        if !lowerBundleID.isEmpty && matchesIdentifierBoundary(candidate: lowerEntry, identifier: lowerBundleID) {
            return (.exact, "Matches bundle ID \(target.bundleIdentifier)")
        }

        // 4. Balanced / Deep: exact app name matching (minimum 4 chars to prevent "Go" matching "Google")
        if sensitivity == .balanced || sensitivity == .deep {
            let cleanName = target.appName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let strippedEntry = stripKnownExtensions(lowerEntry)
            if cleanName.count >= 4 {
                if strippedEntry == cleanName || strippedEntry == cleanName.replacingOccurrences(of: " ", with: "") {
                    return (.high, "Matches app name \(target.appName)")
                }
            }
        }

        // 5. Deep: vendor + app token correlation for 3+ component bundle IDs
        if sensitivity == .deep, !lowerBundleID.isEmpty {
            let parts = lowerBundleID.split(separator: ".").map(String.init)
            if parts.count >= 3 {
                let product = parts.last!
                if product.count >= 5 {
                    let strippedEntry = stripKnownExtensions(lowerEntry)
                    if strippedEntry == product {
                        return (.heuristic, "Matches bundle product name '\(product)'")
                    }
                }
            }
        }

        return nil
    }

    public static func matchesIdentifierBoundary(candidate: String, identifier: String) -> Bool {
        guard !identifier.isEmpty else { return false }
        if candidate == identifier {
            return true
        }
        guard candidate.hasPrefix(identifier) else {
            return false
        }
        let nextIndex = candidate.index(candidate.startIndex, offsetBy: identifier.count)
        guard nextIndex < candidate.endIndex else {
            return true
        }
        let nextChar = candidate[nextIndex]
        // Only treat true identifier delimiters as valid boundaries!
        return nextChar == "." || nextChar == "-" || nextChar == "_" || nextChar == " "
    }

    public static func defaultSearchRoots(homeDirectory: URL = SystemPaths.homeDirectory) -> [(URL, ArtifactCategory)] {
        let lib = homeDirectory.appendingPathComponent("Library", isDirectory: true)
        var roots: [(URL, ArtifactCategory)] = [
            (lib.appendingPathComponent("Application Support"), .appSupport),
            (lib.appendingPathComponent("Caches"), .cache),
            (lib.appendingPathComponent("Preferences"), .preferences),
            (lib.appendingPathComponent("Preferences/ByHost"), .preferences),
            (lib.appendingPathComponent("Containers"), .container),
            (lib.appendingPathComponent("Group Containers"), .groupContainer),
            (lib.appendingPathComponent("Saved Application State"), .savedState),
            (lib.appendingPathComponent("HTTPStorages"), .httpStorage),
            (lib.appendingPathComponent("WebKit"), .webKit),
            (lib.appendingPathComponent("Cookies"), .cookies),
            (lib.appendingPathComponent("Application Scripts"), .scripts),
            (lib.appendingPathComponent("Logs"), .logs),
            (lib.appendingPathComponent("Logs/DiagnosticReports"), .logs),
            (lib.appendingPathComponent("LaunchAgents"), .launchAgent),
            (URL(fileURLWithPath: "/Library/Application Support"), .appSupport),
            (URL(fileURLWithPath: "/Library/Caches"), .cache),
            (URL(fileURLWithPath: "/Library/Preferences"), .preferences),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), .launchAgent),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), .launchDaemon),
            (URL(fileURLWithPath: "/Library/PrivilegedHelperTools"), .privilegedHelper)
        ]

        if let darwinCache = SystemPaths.darwinUserCacheDirectory {
            roots.append((darwinCache, .cache))
        }
        return roots
    }

    /// Indexes `~/Library/Containers/*/.com.apple.containermanagerd.metadata.plist` once in O(N).
    public static func buildContainerMetadataIndex(homeDirectory: URL = SystemPaths.homeDirectory) -> [String: String] {
        let containersDir = homeDirectory.appendingPathComponent("Library/Containers", isDirectory: true)
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: containersDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return [:]
        }

        var index: [String: String] = [:]
        for entry in entries {
            let metaURL = entry.appendingPathComponent(".com.apple.containermanagerd.metadata.plist")
            if let dict = NSDictionary(contentsOf: metaURL),
               let bundleID = dict["MCMMetadataIdentifier"] as? String,
               !bundleID.isEmpty {
                index[entry.lastPathComponent] = bundleID
            }
        }
        return index
    }

    private static func scanLocations(
        for target: SearchTarget,
        sensitivity: ScanSensitivity,
        searchRoots: [(URL, ArtifactCategory)],
        homeDirectory: URL
    ) -> [RelatedArtifact] {
        let fm = FileManager.default
        let containerIndex = buildContainerMetadataIndex(homeDirectory: homeDirectory)
        var results: [RelatedArtifact] = []

        for (root, category) in searchRoots {
            guard let entries = try? fm.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for entry in entries {
                let name = entry.lastPathComponent
                if name.lowercased().hasPrefix("com.apple.") {
                    continue
                }
                let metaID = (category == .container) ? containerIndex[name] : nil
                guard let match = matchReason(
                    entryName: name,
                    containerMetadataID: metaID,
                    target: target,
                    sensitivity: sensitivity
                ) else {
                    continue
                }

                let size = AppInventoryScanner.allocatedSize(of: entry)
                let needsElevation = !fm.isWritableFile(atPath: root.path) || !fm.isWritableFile(atPath: entry.path)
                results.append(RelatedArtifact(
                    url: entry,
                    category: category,
                    sizeBytes: size,
                    confidence: match.confidence,
                    reason: match.reason,
                    requiresElevation: needsElevation,
                    isSelectedByDefault: match.confidence != .heuristic
                ))
            }
        }

        return results
    }

    private static func stripKnownExtensions(_ name: String) -> String {
        let extensions = [".plist", ".savedstate", ".binarycookies", ".httpstorages", ".log", ".crash", ".ips", ".diag", ".sfl3", ".sfl2"]
        for ext in extensions where name.hasSuffix(ext) {
            return String(name.dropLast(ext.count))
        }
        return name
    }
}

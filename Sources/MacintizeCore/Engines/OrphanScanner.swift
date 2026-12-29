import Foundation

/// Scans user `Library` directories for leftovers whose parent app is no longer installed.
/// ALWAYS computes the complete installed app inventory (including system apps and embedded helpers)
/// *before* inspecting any candidate directory to eliminate race-condition data loss.
public enum OrphanScanner {
    private static let systemIgnoredPrefixes: [String] = [
        "com.apple.",
        "group.com.apple.",
        "systemgroup.com.apple.",
        "org.sparkle-project.",
        "org.swift.swiftpm"
    ]

    private static let systemIgnoredNames: Set<String> = [
        ".ds_store",
        "addressbook",
        "askpermission",
        "callhistorydb",
        "callhistorytransactions",
        "clouddocs",
        "crashreporter",
        "diskimages",
        "facetime",
        "fileprovider",
        "icdd",
        "icloud",
        "instruments",
        "knowledge",
        "mobilesync",
        "syncservices",
        "xcode",
        "com.margun.macintize"
    ]

    public static func scanOrphans(
        customAppDirectories: [URL] = [],
        homeDirectory: URL = SystemPaths.homeDirectory
    ) async -> [OrphanItem] {
        // Guaranteed synchronous completion before any orphan evaluation runs.
        let identifiers = await Task.detached(priority: .userInitiated) {
            AppInventoryScanner.collectAllInstalledIdentifiers(customDirectories: customAppDirectories)
        }.value

        return scanOrphans(
            installedBundleIDs: identifiers.bundleIDs,
            installedAppNames: identifiers.normalizedNames,
            searchLocations: defaultOrphanLocations(homeDirectory: homeDirectory),
            homeDirectory: homeDirectory
        )
    }

    /// Deterministic overload exposed for unit testing.
    public static func scanOrphans(
        installedBundleIDs: Set<String>,
        installedAppNames: Set<String>,
        searchLocations: [(URL, ArtifactCategory)],
        homeDirectory: URL = SystemPaths.homeDirectory
    ) -> [OrphanItem] {
        let fm = FileManager.default
        let containerIndex = RelatedFilesEngine.buildContainerMetadataIndex(homeDirectory: homeDirectory)
        var results: [OrphanItem] = []

        for (dir, category) in searchLocations {
            guard let entries = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for entry in entries {
                let name = entry.lastPathComponent
                if shouldIgnore(name: name) { continue }
                guard PathSafetyPolicy.isValidForRemoval(path: entry.path, homeDirectory: homeDirectory) else {
                    continue
                }

                let metaID = (category == .container) ? containerIndex[name] : nil
                let candidateID = (metaID ?? stripKnownSuffixes(from: name)).lowercased()
                if shouldIgnore(name: candidateID) { continue }

                // Only flag entries that look like reverse-DNS bundle identifiers in standard directories
                // (dramatically lowers false positives compared to arbitrary folder name heuristics).
                guard looksLikeBundleIdentifier(candidateID) else {
                    continue
                }

                if isOwnedByInstalledApp(
                    candidateID: candidateID,
                    installedBundleIDs: installedBundleIDs,
                    installedAppNames: installedAppNames
                ) {
                    continue
                }

                let size = AppInventoryScanner.allocatedSize(of: entry)
                let modified = (try? entry.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                results.append(OrphanItem(
                    url: entry,
                    category: category,
                    inferredIdentifier: metaID ?? stripKnownSuffixes(from: name),
                    sizeBytes: size,
                    lastModified: modified,
                    requiresElevation: !fm.isWritableFile(atPath: dir.path) || !fm.isWritableFile(atPath: entry.path)
                ))
            }
        }

        return results.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    public static func defaultOrphanLocations(homeDirectory: URL = SystemPaths.homeDirectory) -> [(URL, ArtifactCategory)] {
        let lib = homeDirectory.appendingPathComponent("Library", isDirectory: true)
        return [
            (lib.appendingPathComponent("Application Support"), .appSupport),
            (lib.appendingPathComponent("Caches"), .cache),
            (lib.appendingPathComponent("Containers"), .container),
            (lib.appendingPathComponent("Preferences"), .preferences),
            (lib.appendingPathComponent("Saved Application State"), .savedState),
            (lib.appendingPathComponent("HTTPStorages"), .httpStorage),
            (lib.appendingPathComponent("LaunchAgents"), .launchAgent)
        ]
    }

    private static func shouldIgnore(name: String) -> Bool {
        let lowerRaw = name.lowercased()
        let lowerStripped = stripKnownSuffixes(from: name).lowercased()
        if systemIgnoredNames.contains(lowerRaw) || systemIgnoredNames.contains(lowerStripped) {
            return true
        }
        return systemIgnoredPrefixes.contains {
            lowerRaw.hasPrefix($0) || lowerStripped.hasPrefix($0)
        }
    }

    private static func stripKnownSuffixes(from name: String) -> String {
        let suffixes = [".plist", ".savedState", ".httpstorages", ".binarycookies"]
        for suffix in suffixes where name.hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
        }
        return name
    }

    private static func looksLikeBundleIdentifier(_ value: String) -> Bool {
        let parts = value.split(separator: ".")
        guard parts.count >= 3 else { return false }
        let first = parts[0]
        return first == "com" || first == "org" || first == "net" || first == "io" ||
            first == "dev" || first == "app" || first == "me" || first == "co" ||
            first == "de" || first == "uk" || first == "jp" || first == "ch" ||
            first == "fr" || first == "nl" || first == "se"
    }

    private static func isOwnedByInstalledApp(
        candidateID: String,
        installedBundleIDs: Set<String>,
        installedAppNames: Set<String>
    ) -> Bool {
        if installedBundleIDs.contains(candidateID) {
            return true
        }
        // Check if candidate is a sub-component of an installed bundle ID (e.g. `.helper`, `.shipit`)
        for installed in installedBundleIDs {
            if RelatedFilesEngine.matchesIdentifierBoundary(candidate: candidateID, identifier: installed) {
                return true
            }
            if RelatedFilesEngine.matchesIdentifierBoundary(candidate: installed, identifier: candidateID) {
                return true
            }
        }
        // Check product token fallback against installed app names
        if let last = candidateID.split(separator: ".").last.map(String.init),
           last.count >= 4,
           installedAppNames.contains(last) {
            return true
        }
        return false
    }
}

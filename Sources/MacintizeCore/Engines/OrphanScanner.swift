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

    private static let recognizedTLDs: Set<String> = [
        "com", "org", "net", "io", "dev", "app", "me", "co", "de", "uk", "jp", "ch",
        "fr", "nl", "se", "company", "ai", "us", "ca", "au", "eu", "edu", "gov", "tv",
        "gg", "fm", "cc", "sh", "so", "is", "it", "es", "pt", "pl", "fi", "no", "dk",
        "be", "at", "cz", "nz", "in", "br", "mx", "tw", "hk", "sg", "kr", "cn", "li",
        "to", "la", "ly", "vc", "ws", "tech", "tools", "cloud", "software", "studio",
        "design", "xyz", "one", "pro", "info", "biz", "site", "online", "space", "works",
        "systems", "network", "digital", "media", "games", "video", "music", "chat",
        "social", "store", "shop", "email", "im", "team", "run", "build", "code", "page",
        "world", "life", "live", "today", "club", "plus", "zone", "labs", "land", "house",
        "group", "center", "direct", "express", "global", "link", "click", "art", "bot",
        "box", "pub", "ink", "bio", "eco", "fit", "law", "win", "top", "vip", "icu", "moe"
    ]

    private static let deepIgnoredNamedFolders: Set<String> = [
        "apple", "addressbook", "application scripts", "assistant", "audio", "caches",
        "callhistorydb", "callhistorytransactions", "cef", "cef_cache", "clouddocs",
        "console", "controlcenter", "coresimulator", "crashpad", "crashreporter",
        "developer", "diskimages", "dock", "facetime", "familycircle", "fileprovider",
        "fontcollections", "geoservices", "helpviewer", "homekit", "icloud",
        "ilifeassetmanagement", "instruments", "knowledge", "mail", "maps", "messages",
        "metadata", "mobilesync", "music", "notes", "notifications", "passkit", "photos",
        "podcasts", "preview", "quick look", "reminders", "safari", "screentime",
        "shared", "shortcuts", "siri", "spotlight", "stickies", "syncservices", "system",
        "temp", "temporaryitems", "textedit", "tips", "tv", "voicememos", "weather",
        "webkit", "widgets", "workflows", "xcode", "swift", "swiftpm", "cocoapods",
        "homebrew", "pip", "npm", "pnpm", "yarn", "bun", "cargo", "go", "gradle", "uv",
        "node", "python", "ruby", "rust", "macintize", "cctclearcutlogger", "crash",
        "diagnosticreports", "mozilla", "chromium", "openssl", "fontconfig", "glib",
        "gtk", "qt", "xdg", "clang", "llvm", "dtrace", "git", "ssh", "gpg", "gnupg",
        "terminal", "configurationprofiles", "identityservices", "networkserviceproxy",
        "differentialprivacy", "duetexpertd", "proactived", "suggestions", "transparencyd",
        "trustd", "usereventagent", "windowserver", "coreservices", "coreaudio",
        "corelocation", "coremedia", "corevideo", "coretext", "coreimage", "metal",
        "passbook", "wallet", "stocks", "news", "books", "freeform", "journal",
        "passwords", "findmy", "airdrop", "bluetooth", "wifi", "vpn", "printer", "cups",
        "scanner", "siriinferenced", "intelligenceplatform", "generative", "appleintelligence",
        "spotlightknowledge", "searchparty", "sharing", "screenrecording", "continuity",
        "docktiles", "menubar", "loginwindow", "launchservices", "dockhelper"
    ]

    public static func scanOrphans(
        customAppDirectories: [URL] = [],
        homeDirectory: URL = SystemPaths.homeDirectory,
        includeNamedFolders: Bool = false
    ) async -> [OrphanItem] {
        // Guaranteed synchronous completion before any orphan evaluation runs.
        let identifiers = await Task.detached(priority: .userInitiated) {
            AppInventoryScanner.collectAllInstalledIdentifiers(customDirectories: customAppDirectories)
        }.value

        return scanOrphans(
            installedBundleIDs: identifiers.bundleIDs,
            installedAppNames: identifiers.normalizedNames,
            searchLocations: defaultOrphanLocations(homeDirectory: homeDirectory),
            homeDirectory: homeDirectory,
            includeNamedFolders: includeNamedFolders
        )
    }

    /// Deterministic overload exposed for unit testing.
    public static func scanOrphans(
        installedBundleIDs: Set<String>,
        installedAppNames: Set<String>,
        searchLocations: [(URL, ArtifactCategory)],
        homeDirectory: URL = SystemPaths.homeDirectory,
        includeNamedFolders: Bool = false
    ) -> [OrphanItem] {
        let fm = FileManager.default
        let containerIndex = RelatedFilesEngine.buildContainerMetadataIndex(homeDirectory: homeDirectory)
        let ownedTokens = includeNamedFolders
            ? buildOwnedNamedFolderTokens(installedBundleIDs: installedBundleIDs, installedAppNames: installedAppNames)
            : Set<String>()
        var results: [OrphanItem] = []

        for (dir, category) in searchLocations {
            guard let entries = try? fm.contentsOfDirectory(
                at: dir,
                includingPropertiesForKeys: [.contentModificationDateKey, .isDirectoryKey],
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

                let isBundleID = looksLikeBundleIdentifier(candidateID)

                if isBundleID {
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
                        requiresElevation: !fm.isWritableFile(atPath: dir.path) || !fm.isWritableFile(atPath: entry.path),
                        isNamedFolderMatch: false
                    ))
                } else if includeNamedFolders && (category == .appSupport || category == .cache) {
                    let isDir = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                    guard isDir else { continue }
                    guard !shouldIgnoreNamedFolder(name: name, ownedTokens: ownedTokens) else { continue }

                    let size = AppInventoryScanner.allocatedSize(of: entry)
                    let modified = (try? entry.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                    results.append(OrphanItem(
                        url: entry,
                        category: category,
                        inferredIdentifier: name,
                        sizeBytes: size,
                        lastModified: modified,
                        requiresElevation: !fm.isWritableFile(atPath: dir.path) || !fm.isWritableFile(atPath: entry.path),
                        isNamedFolderMatch: true
                    ))
                }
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
        return recognizedTLDs.contains(String(parts[0]).lowercased())
    }

    private static func normalizeToken(_ raw: String) -> String {
        var value = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasSuffix(".localized") {
            value = String(value.dropLast(".localized".count))
        }
        return value
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
    }

    private static func buildOwnedNamedFolderTokens(
        installedBundleIDs: Set<String>,
        installedAppNames: Set<String>
    ) -> Set<String> {
        var tokens = Set<String>()

        for appName in installedAppNames {
            let lower = appName.lowercased()
            let compact = normalizeToken(appName)
            if lower.count >= 3 { tokens.insert(lower) }
            if compact.count >= 3 { tokens.insert(compact) }
        }

        let genericWords: Set<String> = ["app", "mac", "macos", "desktop", "helper", "agent", "service", "daemon", "client", "browser", "player", "viewer", "editor", "studio", "pro", "lite", "free", "beta", "main", "core", "sync", "cloud", "data", "tool", "tools", "manager", "updater"]

        for bundleID in installedBundleIDs {
            let parts = bundleID.lowercased().split(separator: ".").map(String.init)
            for (idx, part) in parts.enumerated() {
                if idx == 0 && recognizedTLDs.contains(part) { continue }
                if part.count >= 3 && !genericWords.contains(part) {
                    tokens.insert(part)
                    let compact = normalizeToken(part)
                    if compact.count >= 3 { tokens.insert(compact) }
                }
            }
            if bundleID.hasPrefix("com.logi") {
                tokens.insert("logitech")
                tokens.insert("logi")
            }
            if bundleID.hasPrefix("com.brave") {
                tokens.insert("bravesoftware")
            }
            if bundleID.hasPrefix("com.google") {
                tokens.insert("google")
            }
            if bundleID.hasPrefix("com.microsoft") {
                tokens.insert("microsoft")
            }
            if bundleID.hasPrefix("com.adobe") {
                tokens.insert("adobe")
            }
            if bundleID.hasPrefix("com.jetbrains") {
                tokens.insert("jetbrains")
            }
        }

        // Also avoid flagging folders owned by installed CLI tools in Homebrew / /usr/local/bin.
        let fm = FileManager.default
        for binDir in ["/opt/homebrew/bin", "/usr/local/bin"] {
            if let bins = try? fm.contentsOfDirectory(atPath: binDir) {
                for bin in bins where bin.count >= 3 {
                    tokens.insert(bin.lowercased())
                }
            }
        }

        return tokens
    }

    private static func shouldIgnoreNamedFolder(name: String, ownedTokens: Set<String>) -> Bool {
        let lower = name.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard lower.count >= 3, !lower.hasPrefix(".") else { return true }
        if deepIgnoredNamedFolders.contains(lower) { return true }

        let compact = normalizeToken(name)
        if deepIgnoredNamedFolders.contains(compact) { return true }
        if ownedTokens.contains(lower) || ownedTokens.contains(compact) { return true }

        // Strip trailing "software" / "browser" / "inc" / "app" vendor suffixes for vendor-folder matching.
        for suffix in ["software", "inc", "labs", "corp", "llc", "technologies"] {
            if compact.hasSuffix(suffix) {
                let stem = String(compact.dropLast(suffix.count))
                if stem.count >= 3 && ownedTokens.contains(stem) {
                    return true
                }
            }
        }

        // Check if any non-trivial word inside a multi-word folder name matches an installed vendor/app token.
        let words = lower.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 4 }
        if words.count >= 2 && words.contains(where: { ownedTokens.contains($0) }) {
            return true
        }

        return false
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

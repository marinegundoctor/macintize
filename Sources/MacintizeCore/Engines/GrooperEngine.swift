import AppKit
import CryptoKit
import Foundation

public enum GrooperEngine {
    private static let dataPrefix = "saved_tab_group-dt-"
    private static let metadataPrefix = "saved_tab_group-md-"

    // MARK: - Browser & Profile Discovery

    public static func isBrowserInstalled(
        _ browser: ChromiumBrowserKind,
        homeDirectory: URL = SystemPaths.homeDirectory
    ) -> Bool {
        if browser == .custom { return true }
        let fm = FileManager.default
        if !browser.appBundleName.isEmpty {
            let candidates = [
                URL(fileURLWithPath: "/Applications").appendingPathComponent(browser.appBundleName),
                homeDirectory.appendingPathComponent("Applications").appendingPathComponent(browser.appBundleName),
                URL(fileURLWithPath: "/System/Applications").appendingPathComponent(browser.appBundleName)
            ]
            if candidates.contains(where: { fm.fileExists(atPath: $0.path) }) {
                return true
            }
        }
        if !browser.bundleIdentifier.isEmpty,
           NSWorkspace.shared.urlForApplication(withBundleIdentifier: browser.bundleIdentifier) != nil {
            return true
        }
        return false
    }

    public static func discoverProfiles(
        homeDirectory: URL = SystemPaths.homeDirectory,
        includeUninstalled: Bool = false
    ) -> [GrooperBrowserProfile] {
        let fm = FileManager.default
        let appSupport = homeDirectory.appendingPathComponent("Library/Application Support", isDirectory: true)
        var profiles: [GrooperBrowserProfile] = []

        for browser in ChromiumBrowserKind.discoverableCases {
            let baseURL = appSupport.appendingPathComponent(browser.applicationSupportSubpath, isDirectory: true)
            guard fm.fileExists(atPath: baseURL.path) else { continue }

            let installed = isBrowserInstalled(browser, homeDirectory: homeDirectory)
            if !includeUninstalled && !installed {
                continue
            }

            let running = isBrowserRunning(browser)
            let profileNames = loadLocalStateProfileNames(from: baseURL.appendingPathComponent("Local State"))

            guard let entries = try? fm.contentsOfDirectory(
                at: baseURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            ) else {
                continue
            }

            for entry in entries.sorted(by: { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }) {
                let isDir = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                guard isDir else { continue }

                let levelDBURL = entry.appendingPathComponent("Sync Data/LevelDB", isDirectory: true)
                let bookmarksURL = entry.appendingPathComponent("Bookmarks", isDirectory: false)
                let hasLevelDB = fm.fileExists(atPath: levelDBURL.path)
                let hasBookmarks = fm.fileExists(atPath: bookmarksURL.path)
                guard hasLevelDB || hasBookmarks else { continue }

                let dirName = entry.lastPathComponent
                let displayName = profileNames[dirName].flatMap { $0.isEmpty ? nil : $0 } ?? dirName

                profiles.append(GrooperBrowserProfile(
                    browser: browser,
                    directoryName: dirName,
                    displayName: displayName,
                    profileURL: entry,
                    levelDBURL: levelDBURL,
                    bookmarksURL: bookmarksURL,
                    hasLevelDB: hasLevelDB,
                    hasBookmarks: hasBookmarks,
                    isBrowserInstalled: installed,
                    isBrowserRunning: running
                ))
            }
        }

        return profiles
    }

    public static func makeCustomProfile(at url: URL) -> GrooperBrowserProfile? {
        let fm = FileManager.default
        let standardized = url.standardizedFileURL
        guard fm.fileExists(atPath: standardized.path) else { return nil }

        let profileURL: URL
        let levelDBURL: URL
        if standardized.lastPathComponent == "LevelDB",
           standardized.deletingLastPathComponent().lastPathComponent == "Sync Data" {
            levelDBURL = standardized
            profileURL = standardized.deletingLastPathComponent().deletingLastPathComponent()
        } else {
            profileURL = standardized
            levelDBURL = standardized.appendingPathComponent("Sync Data/LevelDB", isDirectory: true)
        }

        let bookmarksURL = profileURL.appendingPathComponent("Bookmarks", isDirectory: false)
        let hasLevelDB = fm.fileExists(atPath: levelDBURL.path)
        let hasBookmarks = fm.fileExists(atPath: bookmarksURL.path)
        guard hasLevelDB || hasBookmarks else { return nil }

        let dirName = profileURL.lastPathComponent
        return GrooperBrowserProfile(
            browser: .custom,
            directoryName: dirName,
            displayName: dirName,
            profileURL: profileURL,
            levelDBURL: levelDBURL,
            bookmarksURL: bookmarksURL,
            hasLevelDB: hasLevelDB,
            hasBookmarks: hasBookmarks,
            isBrowserRunning: false
        )
    }

    public static func isBrowserRunning(_ browser: ChromiumBrowserKind) -> Bool {
        guard !browser.bundleIdentifier.isEmpty else { return false }
        return !NSRunningApplication.runningApplications(withBundleIdentifier: browser.bundleIdentifier).isEmpty
    }

    public static func quitBrowser(_ browser: ChromiumBrowserKind, timeoutSeconds: TimeInterval = 5.0) async -> Bool {
        guard !browser.bundleIdentifier.isEmpty else { return true }
        let apps = await MainActor.run {
            NSRunningApplication.runningApplications(withBundleIdentifier: browser.bundleIdentifier)
        }
        guard !apps.isEmpty else { return true }

        // Polite terminate only — never forceTerminate so Chrome flushes LevelDB cleanly.
        for app in apps {
            await MainActor.run { _ = app.terminate() }
        }
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            let stillRunning = await MainActor.run {
                NSRunningApplication.runningApplications(withBundleIdentifier: browser.bundleIdentifier).contains { !$0.isTerminated }
            }
            if !stillRunning { return true }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        return await MainActor.run {
            !NSRunningApplication.runningApplications(withBundleIdentifier: browser.bundleIdentifier).contains { !$0.isTerminated }
        }
    }

    private static func loadLocalStateProfileNames(from localStateURL: URL) -> [String: String] {
        guard let data = try? Data(contentsOf: localStateURL),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let profile = json["profile"] as? [String: Any],
              let infoCache = profile["info_cache"] as? [String: Any] else {
            return [:]
        }
        var names: [String: String] = [:]
        for (dirName, raw) in infoCache {
            guard let dict = raw as? [String: Any] else { continue }
            if let name = dict["name"] as? String, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                names[dirName] = name.trimmingCharacters(in: .whitespacesAndNewlines)
            } else if let shortcut = dict["shortcut_name"] as? String, !shortcut.isEmpty {
                names[dirName] = shortcut
            }
        }
        return names
    }

    // MARK: - Saved Tab Groups (LevelDB)

    public static func loadSavedTabGroups(for profile: GrooperBrowserProfile) throws -> [SavedTabGroupItem] {
        guard profile.hasLevelDB else { return [] }
        let snapshot = try ChromiumLevelDB.readSnapshot(at: profile.levelDBURL)

        var metadataPresent = Set<String>()
        var metadataDeleted = Set<String>()
        for (keyData, valData) in snapshot.entries {
            guard let key = String(data: keyData, encoding: .utf8), key.hasPrefix(metadataPrefix) else { continue }
            let guid = String(key.dropFirst(metadataPrefix.count))
            metadataPresent.insert(guid)
            if ProtobufWire.isEntityMetadataDeleted(valData) {
                metadataDeleted.insert(guid)
            }
        }

        var groupsByID: [String: SavedTabGroupItem] = [:]
        var tabsByGroupID: [String: [SavedTabItem]] = [:]

        for (keyData, valData) in snapshot.entries {
            guard let key = String(data: keyData, encoding: .utf8), key.hasPrefix(dataPrefix) else { continue }
            let guid = String(key.dropFirst(dataPrefix.count))
            if metadataDeleted.contains(guid) { continue }
            guard let decoded = ProtobufWire.decodeSavedTabGroupData(valData, hasSyncMetadata: metadataPresent.contains(guid)) else {
                continue
            }
            switch decoded {
            case .group(let group):
                groupsByID[group.guid] = group
            case .tab(let tab):
                tabsByGroupID[tab.groupGuid, default: []].append(tab)
            }
        }

        var groups: [SavedTabGroupItem] = []
        for (_, var group) in groupsByID {
            let sortedTabs = (tabsByGroupID[group.guid] ?? []).sorted {
                if $0.position != $1.position { return $0.position < $1.position }
                return ($0.createdAt ?? .distantPast) < ($1.createdAt ?? .distantPast)
            }
            group.tabs = sortedTabs
            groups.append(group)
        }

        return groups.sorted { lhs, rhs in
            if lhs.pinnedPosition != nil && rhs.pinnedPosition == nil { return true }
            if lhs.pinnedPosition == nil && rhs.pinnedPosition != nil { return false }
            if let lp = lhs.pinnedPosition, let rp = rhs.pinnedPosition, lp != rp {
                return lp < rp
            }
            if lhs.position != rhs.position { return lhs.position < rhs.position }
            return lhs.displayTitle.localizedStandardCompare(rhs.displayTitle) == .orderedAscending
        }
    }

    public static func normalizeURL(_ raw: String, mode: GrooperURLMatchMode) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard mode == .normalized else { return trimmed }
        guard var components = URLComponents(string: trimmed) else {
            return trimmed.lowercased()
        }
        components.scheme = components.scheme?.lowercased()
        components.host = components.host?.lowercased()
        components.fragment = nil
        if components.path == "/" {
            components.path = ""
        } else if components.path.hasSuffix("/") {
            components.path = String(components.path.dropLast())
        }
        return components.string ?? trimmed.lowercased()
    }

    public static func analyzeDuplicates(
        groups: [SavedTabGroupItem],
        mode: GrooperURLMatchMode = .normalized
    ) -> GrooperDuplicateAnalysis {
        var emptyGroupIDs = Set<String>()
        var clusters: [[String]] = []
        var visitedClusterPairs = Set<String>()

        // 1. Duplicate groups by exact case-insensitive non-empty title
        var byTitle: [String: [SavedTabGroupItem]] = [:]
        var byURLSet: [String: [SavedTabGroupItem]] = [:]

        for group in groups {
            if group.tabs.isEmpty {
                emptyGroupIDs.insert(group.guid)
            }
            let normTitle = group.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !normTitle.isEmpty {
                byTitle[normTitle, default: []].append(group)
            }
            let normURLs = group.tabs.map { normalizeURL($0.url, mode: mode) }.filter { !$0.isEmpty }.sorted()
            if !normURLs.isEmpty {
                let signature = normURLs.joined(separator: "\n")
                byURLSet[signature, default: []].append(group)
            }
        }

        // Union-find clusters across title matches and identical URL-set matches
        var duplicateGroupIDs = Set<String>()
        var redundantDuplicateGroupIDs = Set<String>()
        let groupMap = Dictionary(uniqueKeysWithValues: groups.map { ($0.guid, $0) })

        func addCluster(_ items: [SavedTabGroupItem]) {
            guard items.count >= 2 else { return }
            let sortedIDs = items.map(\.guid).sorted()
            let key = sortedIDs.joined(separator: "|")
            guard !visitedClusterPairs.contains(key) else { return }
            visitedClusterPairs.insert(key)
            clusters.append(sortedIDs)
            for gid in sortedIDs { duplicateGroupIDs.insert(gid) }

            // Keep winner: most tabs, then most recently updated
            let ranked = items.sorted { a, b in
                if a.tabs.count != b.tabs.count { return a.tabs.count > b.tabs.count }
                return (a.updatedAt ?? a.createdAt ?? .distantPast) > (b.updatedAt ?? b.createdAt ?? .distantPast)
            }
            for redundant in ranked.dropFirst() {
                redundantDuplicateGroupIDs.insert(redundant.guid)
            }
        }

        for (_, bucket) in byTitle where bucket.count >= 2 { addCluster(bucket) }
        for (_, bucket) in byURLSet where bucket.count >= 2 { addCluster(bucket) }

        // 2. Intra-group duplicate tabs (keep first occurrence by position)
        var intraGroupDupes = Set<String>()
        var groupsWithIntraDupes = Set<String>()
        // Track unique normalized URLs per group for cross-group detection
        var urlToGroupTabs: [String: [(group: SavedTabGroupItem, tab: SavedTabItem)]] = [:]

        for group in groups {
            var seenInGroup = Set<String>()
            for tab in group.tabs {
                let key = normalizeURL(tab.url, mode: mode)
                guard !key.isEmpty else { continue }
                if seenInGroup.contains(key) {
                    intraGroupDupes.insert(tab.guid)
                    groupsWithIntraDupes.insert(group.guid)
                } else {
                    seenInGroup.insert(key)
                }
                urlToGroupTabs[key, default: []].append((group, tab))
            }
        }

        // 3. Cross-group duplicate tabs
        var crossByGroup: [String: Set<String>] = [:]
        var otherGroupNames: [String: [String]] = [:]
        var groupsWithCross = Set<String>()

        for (_, occurrences) in urlToGroupTabs {
            let distinctGroupIDs = Set(occurrences.map { $0.group.guid })
            guard distinctGroupIDs.count >= 2 else { continue }

            for (group, tab) in occurrences {
                crossByGroup[group.guid, default: []].insert(tab.guid)
                groupsWithCross.insert(group.guid)
                let others = distinctGroupIDs
                    .filter { $0 != group.guid }
                    .compactMap { groupMap[$0]?.displayTitle }
                    .sorted()
                otherGroupNames[tab.guid] = Array(NSOrderedSet(array: others)) as? [String] ?? others
            }
        }

        return GrooperDuplicateAnalysis(
            duplicateGroupClusters: clusters,
            duplicateGroupIDs: duplicateGroupIDs,
            redundantDuplicateGroupIDs: redundantDuplicateGroupIDs,
            intraGroupDuplicateTabIDs: intraGroupDupes,
            groupsWithIntraGroupDupes: groupsWithIntraDupes,
            crossGroupDuplicateTabIDsByGroup: crossByGroup,
            tabOtherGroupNames: otherGroupNames,
            groupsWithCrossGroupDupes: groupsWithCross,
            emptyGroupIDs: emptyGroupIDs
        )
    }

    public static func computeCrossGroupTabsToDelete(
        groups: [SavedTabGroupItem],
        scopedGroupIDs: Set<String>?,
        mode: GrooperURLMatchMode,
        keepStrategy: GrooperCrossGroupKeepStrategy
    ) -> Set<String> {
        let candidateGroups = scopedGroupIDs.map { ids in groups.filter { ids.contains($0.guid) } } ?? groups
        guard candidateGroups.count >= 2 else { return [] }

        let rankedGroups: [SavedTabGroupItem]
        switch keepStrategy {
        case .newestGroup:
            rankedGroups = candidateGroups.sorted {
                let d0 = $0.updatedAt ?? $0.createdAt ?? .distantPast
                let d1 = $1.updatedAt ?? $1.createdAt ?? .distantPast
                if d0 != d1 { return d0 > d1 }
                return $0.guid < $1.guid
            }
        case .oldestGroup:
            rankedGroups = candidateGroups.sorted {
                let d0 = $0.createdAt ?? $0.updatedAt ?? .distantFuture
                let d1 = $1.createdAt ?? $1.updatedAt ?? .distantFuture
                if d0 != d1 { return d0 < d1 }
                return $0.guid < $1.guid
            }
        case .largestGroup:
            rankedGroups = candidateGroups.sorted {
                if $0.tabs.count != $1.tabs.count { return $0.tabs.count > $1.tabs.count }
                return ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast)
            }
        }

        var keptURLs = Set<String>()
        var toDelete = Set<String>()

        for group in rankedGroups {
            var seenInWinningGroup = Set<String>()
            for tab in group.tabs {
                let key = normalizeURL(tab.url, mode: mode)
                guard !key.isEmpty else { continue }
                if keptURLs.contains(key) {
                    if !seenInWinningGroup.contains(key) {
                        toDelete.insert(tab.guid)
                    }
                } else {
                    keptURLs.insert(key)
                    seenInWinningGroup.insert(key)
                }
            }
        }
        return toDelete
    }

    public static func deleteTabGroupsAndTabs(
        profile: GrooperBrowserProfile,
        groupIDs: Set<String>,
        tabIDs: Set<String>,
        backupRoot: URL = SystemPaths.grooperBackupsDirectory
    ) throws -> (deletedGroups: Int, deletedTabs: Int, backup: GrooperBackupRecord) {
        guard profile.hasLevelDB else {
            throw GrooperError.profileNotFound(profile.levelDBURL.path)
        }
        if profile.browser != .custom && isBrowserRunning(profile.browser) {
            throw GrooperError.browserRunning(profile.browser.displayName)
        }

        let currentGroups = try loadSavedTabGroups(for: profile)
        var targetGroupIDs = Set<String>()
        var targetTabIDs = tabIDs

        for group in currentGroups where groupIDs.contains(group.guid) {
            targetGroupIDs.insert(group.guid)
            for tab in group.tabs {
                targetTabIDs.insert(tab.guid)
            }
        }

        // Also keep track of valid tabs so deletedTabs count is accurate.
        let existingTabIDs = Set(currentGroups.flatMap { $0.tabs.map(\.guid) })
        targetTabIDs.formIntersection(existingTabIDs)

        guard !targetGroupIDs.isEmpty || !targetTabIDs.isEmpty else {
            let emptyBackup = try createBackup(for: profile, reason: "no-op", backupRoot: backupRoot)
            return (0, 0, emptyBackup)
        }

        let reason: String
        if !targetGroupIDs.isEmpty {
            reason = "delete-\(targetGroupIDs.count)-groups"
        } else {
            reason = "delete-\(targetTabIDs.count)-tabs"
        }
        let backup = try createBackup(for: profile, reason: reason, backupRoot: backupRoot)

        let snapshot = try ChromiumLevelDB.readSnapshot(at: profile.levelDBURL)
        let nowMillis = Int64(Date().timeIntervalSince1970 * 1000.0)
        var ops: [ChromiumLevelDB.WriteOp] = []

        for guid in targetGroupIDs.union(targetTabIDs).sorted() {
            let dtKey = Data((dataPrefix + guid).utf8)
            if snapshot.entries[dtKey] != nil {
                ops.append(.delete(key: dtKey))
            }
            let mdKey = Data((metadataPrefix + guid).utf8)
            if let mdValue = snapshot.entries[mdKey] {
                let tombstone = try ProtobufWire.makeTombstoneEntityMetadata(from: mdValue, nowMillis: nowMillis)
                ops.append(.put(key: mdKey, value: tombstone))
            }
        }

        try ChromiumLevelDB.applyWriteBatch(at: profile.levelDBURL, operations: ops)
        return (targetGroupIDs.count, targetTabIDs.count, backup)
    }

    // MARK: - Enhanced Bookmarks Manager (JSON + Chromium MD5 Checksum)

    public static func computeBookmarksChecksum(roots: [String: Any]) -> String {
        var md5 = Insecure.MD5()
        for rootKey in ["bookmark_bar", "other", "synced"] {
            if let node = roots[rootKey] as? [String: Any] {
                updateBookmarkChecksum(&md5, node: node)
            }
        }
        return md5.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func updateBookmarkChecksum(_ md5: inout Insecure.MD5, node: [String: Any]) {
        guard let id = node["id"] as? String,
              let name = node["name"] as? String,
              let type = node["type"] as? String else {
            return
        }
        md5.update(data: Data(id.utf8))
        if let nameUTF16 = name.data(using: .utf16LittleEndian) {
            md5.update(data: nameUTF16)
        }
        if type == "url" {
            md5.update(data: Data("url".utf8))
            if let url = node["url"] as? String {
                md5.update(data: Data(url.utf8))
            }
        } else {
            md5.update(data: Data("folder".utf8))
            if let children = node["children"] as? [[String: Any]] {
                for child in children {
                    updateBookmarkChecksum(&md5, node: child)
                }
            }
        }
    }

    public static func loadBookmarks(
        for profile: GrooperBrowserProfile,
        urlMatchMode: GrooperURLMatchMode = .normalized
    ) throws -> GrooperBookmarkSnapshot {
        guard profile.hasBookmarks else { return .empty }
        let json = try readBookmarksDictionary(at: profile.bookmarksURL)
        guard let roots = json["roots"] as? [String: Any] else {
            throw GrooperError.invalidBookmarksFile("Missing 'roots' dictionary.")
        }

        var items: [GrooperBookmarkItem] = []
        var folders: [GrooperBookmarkItem] = []
        var emptyFolderIDs = Set<String>()

        func walk(node: [String: Any], rootKey: String, pathParts: [String], parentID: String, isRoot: Bool) {
            guard let id = node["id"] as? String,
                  let type = node["type"] as? String else { return }
            let guid = (node["guid"] as? String) ?? id
            let name = (node["name"] as? String) ?? ""
            let dateAdded = (node["date_added"] as? String).flatMap(UInt64.init).flatMap(ProtobufWire.chromeMicrosToDate)

            if type == "folder" {
                let children = (node["children"] as? [[String: Any]]) ?? []
                let nextParts = isRoot ? [rootDisplayName(rootKey, fallback: name)] : (pathParts + [name])
                let folderPath = nextParts.joined(separator: " / ")
                let isEmpty = !isRoot && children.isEmpty
                if isEmpty { emptyFolderIDs.insert(id) }

                folders.append(GrooperBookmarkItem(
                    id: id,
                    guid: guid,
                    name: isRoot ? rootDisplayName(rootKey, fallback: name) : name,
                    url: nil,
                    kind: .folder,
                    rootKey: rootKey,
                    folderPath: folderPath,
                    parentID: parentID,
                    dateAdded: dateAdded,
                    childCount: children.count,
                    isEmptyFolder: isEmpty
                ))

                for child in children {
                    walk(node: child, rootKey: rootKey, pathParts: nextParts, parentID: id, isRoot: false)
                }
            } else if type == "url" {
                let url = node["url"] as? String ?? ""
                items.append(GrooperBookmarkItem(
                    id: id,
                    guid: guid,
                    name: name,
                    url: url,
                    kind: .url,
                    rootKey: rootKey,
                    folderPath: pathParts.joined(separator: " / "),
                    parentID: parentID,
                    dateAdded: dateAdded,
                    childCount: 0,
                    isEmptyFolder: false
                ))
            }
        }

        for rootKey in ["bookmark_bar", "other", "synced"] {
            if let rootNode = roots[rootKey] as? [String: Any] {
                walk(node: rootNode, rootKey: rootKey, pathParts: [], parentID: "", isRoot: true)
            }
        }

        // Duplicate bookmark detection (keep earliest/first)
        var byURL: [String: [GrooperBookmarkItem]] = [:]
        for item in items {
            let key = normalizeURL(item.url ?? "", mode: urlMatchMode)
            guard !key.isEmpty else { continue }
            byURL[key, default: []].append(item)
        }
        var duplicateIDs = Set<String>()
        var redundantIDs = Set<String>()
        for (_, bucket) in byURL where bucket.count >= 2 {
            for b in bucket { duplicateIDs.insert(b.id) }
            let sorted = bucket.sorted {
                let d0 = $0.dateAdded ?? .distantFuture
                let d1 = $1.dateAdded ?? .distantFuture
                if d0 != d1 { return d0 < d1 }
                return $0.id < $1.id
            }
            for extra in sorted.dropFirst() {
                redundantIDs.insert(extra.id)
            }
        }

        return GrooperBookmarkSnapshot(
            items: items,
            folders: folders,
            duplicateBookmarkIDs: duplicateIDs,
            redundantDuplicateBookmarkIDs: redundantIDs,
            emptyFolderIDs: emptyFolderIDs
        )
    }

    public static func deleteBookmarks(
        profile: GrooperBrowserProfile,
        idsToDelete: Set<String>,
        backupRoot: URL = SystemPaths.grooperBackupsDirectory
    ) throws -> (deletedCount: Int, backup: GrooperBackupRecord) {
        guard !idsToDelete.isEmpty else {
            let backup = try createBackup(for: profile, reason: "no-op", backupRoot: backupRoot)
            return (0, backup)
        }
        if profile.browser != .custom && isBrowserRunning(profile.browser) {
            throw GrooperError.browserRunning(profile.browser.displayName)
        }

        let backup = try createBackup(for: profile, reason: "delete-\(idsToDelete.count)-bookmarks", backupRoot: backupRoot)
        var json = try readBookmarksDictionary(at: profile.bookmarksURL)
        guard var roots = json["roots"] as? [String: Any] else {
            throw GrooperError.invalidBookmarksFile("Missing 'roots' dictionary.")
        }

        var removed = 0
        func prune(_ node: [String: Any]) -> [String: Any] {
            var copy = node
            guard let children = copy["children"] as? [[String: Any]] else { return copy }
            var newChildren: [[String: Any]] = []
            for child in children {
                let cid = (child["id"] as? String) ?? ""
                if idsToDelete.contains(cid) {
                    removed += 1
                    continue
                }
                newChildren.append(prune(child))
            }
            if newChildren.count != children.count {
                copy["date_modified"] = String(ProtobufWire.dateToChromeMicros(Date()))
            }
            copy["children"] = newChildren
            return copy
        }

        for rootKey in ["bookmark_bar", "other", "synced"] {
            if let rootNode = roots[rootKey] as? [String: Any] {
                roots[rootKey] = prune(rootNode)
            }
        }

        json["roots"] = roots
        json["checksum"] = computeBookmarksChecksum(roots: roots)
        try writeBookmarksDictionary(json, to: profile.bookmarksURL)
        return (removed, backup)
    }

    public static func updateBookmark(
        profile: GrooperBrowserProfile,
        bookmarkID: String,
        newName: String,
        newURL: String?,
        backupRoot: URL = SystemPaths.grooperBackupsDirectory
    ) throws -> GrooperBackupRecord {
        if profile.browser != .custom && isBrowserRunning(profile.browser) {
            throw GrooperError.browserRunning(profile.browser.displayName)
        }
        let backup = try createBackup(for: profile, reason: "edit-bookmark", backupRoot: backupRoot)
        var json = try readBookmarksDictionary(at: profile.bookmarksURL)
        guard var roots = json["roots"] as? [String: Any] else {
            throw GrooperError.invalidBookmarksFile("Missing 'roots' dictionary.")
        }

        let nowMicros = String(ProtobufWire.dateToChromeMicros(Date()))
        var updated = false

        func edit(_ node: [String: Any]) -> [String: Any] {
            var copy = node
            if (copy["id"] as? String) == bookmarkID {
                copy["name"] = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                if let newURL, (copy["type"] as? String) == "url" {
                    copy["url"] = newURL.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                copy["date_modified"] = nowMicros
                updated = true
                return copy
            }
            if let children = copy["children"] as? [[String: Any]] {
                copy["children"] = children.map { edit($0) }
            }
            return copy
        }

        for rootKey in ["bookmark_bar", "other", "synced"] {
            if let rootNode = roots[rootKey] as? [String: Any] {
                roots[rootKey] = edit(rootNode)
            }
        }

        guard updated else {
            throw GrooperError.invalidBookmarksFile("Bookmark with id \(bookmarkID) was not found.")
        }

        json["roots"] = roots
        json["checksum"] = computeBookmarksChecksum(roots: roots)
        try writeBookmarksDictionary(json, to: profile.bookmarksURL)
        return backup
    }

    public static func moveBookmarks(
        profile: GrooperBrowserProfile,
        bookmarkIDs: Set<String>,
        destinationFolderID: String,
        backupRoot: URL = SystemPaths.grooperBackupsDirectory
    ) throws -> (movedCount: Int, backup: GrooperBackupRecord) {
        if profile.browser != .custom && isBrowserRunning(profile.browser) {
            throw GrooperError.browserRunning(profile.browser.displayName)
        }
        let backup = try createBackup(for: profile, reason: "move-\(bookmarkIDs.count)-bookmarks", backupRoot: backupRoot)
        var json = try readBookmarksDictionary(at: profile.bookmarksURL)
        guard var roots = json["roots"] as? [String: Any] else {
            throw GrooperError.invalidBookmarksFile("Missing 'roots' dictionary.")
        }

        var extracted: [[String: Any]] = []
        let nowMicros = String(ProtobufWire.dateToChromeMicros(Date()))

        func extract(_ node: [String: Any]) -> [String: Any] {
            var copy = node
            guard let children = copy["children"] as? [[String: Any]] else { return copy }
            var remaining: [[String: Any]] = []
            for child in children {
                let cid = (child["id"] as? String) ?? ""
                if bookmarkIDs.contains(cid), (child["type"] as? String) == "url" {
                    extracted.append(child)
                    continue
                }
                remaining.append(extract(child))
            }
            if remaining.count != children.count {
                copy["date_modified"] = nowMicros
            }
            copy["children"] = remaining
            return copy
        }

        for rootKey in ["bookmark_bar", "other", "synced"] {
            if let rootNode = roots[rootKey] as? [String: Any] {
                roots[rootKey] = extract(rootNode)
            }
        }

        guard !extracted.isEmpty else { return (0, backup) }

        var inserted = false
        func insert(_ node: [String: Any]) -> [String: Any] {
            var copy = node
            if (copy["id"] as? String) == destinationFolderID, (copy["type"] as? String) == "folder" {
                var children = (copy["children"] as? [[String: Any]]) ?? []
                children.append(contentsOf: extracted)
                copy["children"] = children
                copy["date_modified"] = nowMicros
                inserted = true
                return copy
            }
            if let children = copy["children"] as? [[String: Any]] {
                copy["children"] = children.map { insert($0) }
            }
            return copy
        }

        for rootKey in ["bookmark_bar", "other", "synced"] {
            if let rootNode = roots[rootKey] as? [String: Any] {
                roots[rootKey] = insert(rootNode)
            }
        }

        guard inserted else {
            throw GrooperError.invalidBookmarksFile("Destination folder \(destinationFolderID) not found.")
        }

        json["roots"] = roots
        json["checksum"] = computeBookmarksChecksum(roots: roots)
        try writeBookmarksDictionary(json, to: profile.bookmarksURL)
        return (extracted.count, backup)
    }

    private static func rootDisplayName(_ rootKey: String, fallback: String) -> String {
        switch rootKey {
        case "bookmark_bar": return "Bookmarks Bar"
        case "other": return "Other Bookmarks"
        case "synced": return "Mobile / Synced"
        default: return fallback.isEmpty ? rootKey : fallback
        }
    }

    private static func readBookmarksDictionary(at url: URL) throws -> [String: Any] {
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw GrooperError.invalidBookmarksFile("Bookmarks file not found at \(url.path).")
        }
        let data = try Data(contentsOf: url)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw GrooperError.invalidBookmarksFile("Root JSON value is not an object.")
        }
        return json
    }

    private static func writeBookmarksDictionary(_ dict: [String: Any], to url: URL) throws {
        let data = try JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: url, options: .atomic)
    }

    // MARK: - Timestamped Backup & 1-Click Restore

    public static func createBackup(
        for profile: GrooperBrowserProfile,
        reason: String,
        backupRoot: URL = SystemPaths.grooperBackupsDirectory
    ) throws -> GrooperBackupRecord {
        let fm = FileManager.default
        let safeProfileKey = Formatting.sanitizeFolderComponent("\(profile.browser.rawValue)-\(profile.directoryName)")
        let profileBackupDir = backupRoot.appendingPathComponent(safeProfileKey, isDirectory: true)
        try SystemPaths.ensurePrivateDirectory(at: profileBackupDir, permissions: 0o700)

        let timestamp = Formatting.timestampForFolder()
        let safeReason = Formatting.sanitizeFolderComponent(reason)
        let backupID = "\(timestamp)-\(safeReason)"
        let targetDir = profileBackupDir.appendingPathComponent(backupID, isDirectory: true)
        try SystemPaths.ensurePrivateDirectory(at: targetDir, permissions: 0o700)

        var includesTabGroups = false
        var groupCount = 0
        var tabCount = 0
        var exportedGroups: [[String: Any]] = []

        if profile.hasLevelDB && fm.fileExists(atPath: profile.levelDBURL.path) {
            let ldbBackupDir = targetDir.appendingPathComponent("SyncDataLevelDB", isDirectory: true)
            try fm.createDirectory(at: ldbBackupDir, withIntermediateDirectories: true)
            let files = try fm.contentsOfDirectory(at: profile.levelDBURL, includingPropertiesForKeys: [.isRegularFileKey])
            for file in files {
                let name = file.lastPathComponent
                if name == "LOCK" || name == "LOG" || name == "LOG.old" { continue }
                let isReg = (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
                guard isReg else { continue }
                try fm.copyItem(at: file, to: ldbBackupDir.appendingPathComponent(name))
            }
            includesTabGroups = true
            if let groups = try? loadSavedTabGroups(for: profile) {
                groupCount = groups.count
                tabCount = groups.reduce(0) { $0 + $1.tabs.count }
                exportedGroups = groups.map { group in
                    [
                        "guid": group.guid,
                        "title": group.title,
                        "color": group.color.displayName,
                        "tabs": group.tabs.map { ["guid": $0.guid, "title": $0.title, "url": $0.url] }
                    ]
                }
            }
        }

        var includesBookmarks = false
        var bookmarkCount = 0
        if profile.hasBookmarks && fm.fileExists(atPath: profile.bookmarksURL.path) {
            try fm.copyItem(at: profile.bookmarksURL, to: targetDir.appendingPathComponent("Bookmarks"))
            includesBookmarks = true
            if let bm = try? loadBookmarks(for: profile) {
                bookmarkCount = bm.items.count
            }
        }

        // Write human-readable JSON summary alongside the exact binary backup.
        let exportSummary: [String: Any] = [
            "browser": profile.browser.displayName,
            "profile": profile.displayName,
            "createdAt": ISO8601DateFormatter().string(from: Date()),
            "reason": reason,
            "savedTabGroups": exportedGroups,
            "bookmarkCount": bookmarkCount
        ]
        if let summaryData = try? JSONSerialization.data(withJSONObject: exportSummary, options: [.prettyPrinted, .sortedKeys]) {
            try? summaryData.write(to: targetDir.appendingPathComponent("export-readable.json"), options: .atomic)
        }

        let sizeBytes = AppInventoryScanner.allocatedSize(of: targetDir)
        let record = GrooperBackupRecord(
            id: backupID,
            createdAt: Date(),
            browser: profile.browser,
            browserName: profile.browser.displayName,
            profileDirectoryName: profile.directoryName,
            profileDisplayName: profile.displayName,
            profilePath: profile.profileURL.path,
            reason: reason,
            includesTabGroups: includesTabGroups,
            includesBookmarks: includesBookmarks,
            groupCount: groupCount,
            tabCount: tabCount,
            bookmarkCount: bookmarkCount,
            sizeBytes: sizeBytes,
            backupDirectoryPath: targetDir.path
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let manifestData = try encoder.encode(record)
        try manifestData.write(to: targetDir.appendingPathComponent("manifest.json"), options: .atomic)
        return record
    }

    public static func listBackups(
        for profile: GrooperBrowserProfile? = nil,
        backupRoot: URL = SystemPaths.grooperBackupsDirectory
    ) -> [GrooperBackupRecord] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: backupRoot.path) else { return [] }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var records: [GrooperBackupRecord] = []

        let bucketDirs = (try? fm.contentsOfDirectory(at: backupRoot, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
        for bucket in bucketDirs {
            let snapshots = (try? fm.contentsOfDirectory(at: bucket, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            for snap in snapshots {
                let manifestURL = snap.appendingPathComponent("manifest.json")
                guard let data = try? Data(contentsOf: manifestURL),
                      let record = try? decoder.decode(GrooperBackupRecord.self, from: data) else {
                    continue
                }
                if let profile, record.profilePath != profile.profileURL.path {
                    continue
                }
                records.append(record)
            }
        }
        return records.sorted { $0.createdAt > $1.createdAt }
    }

    public static func restoreBackup(
        _ record: GrooperBackupRecord,
        scope: GrooperBackupScope,
        backupRoot: URL = SystemPaths.grooperBackupsDirectory
    ) throws -> GrooperBackupRecord {
        if record.browser != .custom && isBrowserRunning(record.browser) {
            throw GrooperError.browserRunning(record.browser.displayName)
        }

        let fm = FileManager.default
        let backupDir = URL(fileURLWithPath: record.backupDirectoryPath, isDirectory: true)
        let profileURL = URL(fileURLWithPath: record.profilePath, isDirectory: true)
        let levelDBURL = profileURL.appendingPathComponent("Sync Data/LevelDB", isDirectory: true)
        let bookmarksURL = profileURL.appendingPathComponent("Bookmarks", isDirectory: false)

        let liveProfile = GrooperBrowserProfile(
            browser: record.browser,
            directoryName: record.profileDirectoryName,
            displayName: record.profileDisplayName,
            profileURL: profileURL,
            levelDBURL: levelDBURL,
            bookmarksURL: bookmarksURL,
            hasLevelDB: fm.fileExists(atPath: levelDBURL.path),
            hasBookmarks: fm.fileExists(atPath: bookmarksURL.path),
            isBrowserRunning: false
        )

        // Always take a safety snapshot of the current state before restoring.
        let safetyBackup = try createBackup(for: liveProfile, reason: "pre-restore-safety", backupRoot: backupRoot)

        let wantTabGroups = (scope == .both || scope == .tabGroupsOnly) && record.includesTabGroups
        let wantBookmarks = (scope == .both || scope == .bookmarksOnly) && record.includesBookmarks

        if wantTabGroups {
            let savedLDB = backupDir.appendingPathComponent("SyncDataLevelDB", isDirectory: true)
            guard fm.fileExists(atPath: savedLDB.path) else {
                throw GrooperError.restoreFailed("Backup does not contain SyncDataLevelDB snapshot.")
            }
            if !fm.fileExists(atPath: levelDBURL.path) {
                try fm.createDirectory(at: levelDBURL, withIntermediateDirectories: true)
            }

            let lockPath = levelDBURL.appendingPathComponent("LOCK").path
            let lockFD = open(lockPath, O_CREAT | O_RDWR, 0o600)
            guard lockFD >= 0 else {
                throw GrooperError.databaseLocked("Unable to open LevelDB LOCK file before restore.")
            }
            defer {
                _ = flock(lockFD, LOCK_UN)
                close(lockFD)
            }
            if flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
                throw GrooperError.databaseLocked("Browser still holds a lock on Sync Data/LevelDB. Quit the browser and retry.")
            }

            // Clear old database files (preserving LOCK) and copy snapshot files into place.
            let existingFiles = try fm.contentsOfDirectory(at: levelDBURL, includingPropertiesForKeys: nil)
            for file in existingFiles where file.lastPathComponent != "LOCK" {
                try fm.removeItem(at: file)
            }
            let backupFiles = try fm.contentsOfDirectory(at: savedLDB, includingPropertiesForKeys: nil)
            for file in backupFiles where file.lastPathComponent != "LOCK" {
                try fm.copyItem(at: file, to: levelDBURL.appendingPathComponent(file.lastPathComponent))
            }
        }

        if wantBookmarks {
            let savedBM = backupDir.appendingPathComponent("Bookmarks", isDirectory: false)
            guard fm.fileExists(atPath: savedBM.path) else {
                throw GrooperError.restoreFailed("Backup does not contain a Bookmarks file.")
            }
            let data = try Data(contentsOf: savedBM)
            try data.write(to: bookmarksURL, options: .atomic)
        }

        return safetyBackup
    }

    public static func deleteBackup(
        _ record: GrooperBackupRecord,
        backupRoot: URL = SystemPaths.grooperBackupsDirectory
    ) throws {
        let rootPath = PathSafetyPolicy.normalizePath(backupRoot.path)
        let targetPath = PathSafetyPolicy.normalizePath(record.backupDirectoryPath)
        guard targetPath.hasPrefix(rootPath + "/"), targetPath != rootPath else {
            throw GrooperError.backupFailed("Refusing to delete a path outside Grooper's backups directory.")
        }
        try FileManager.default.removeItem(atPath: targetPath)
    }
}

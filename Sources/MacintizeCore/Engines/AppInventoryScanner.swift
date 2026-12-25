import AppKit
import CoreServices
import Foundation
import Security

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

    /// Fast inventory of all installed bundle IDs and names (including `/System/Applications`
    /// and `/System/Library/CoreServices`) used by `OrphanScanner` to avoid false positives.
    public static func collectAllInstalledIdentifiers(
        customDirectories: [URL] = []
    ) -> (bundleIDs: Set<String>, normalizedNames: Set<String>) {
        let dirs = defaultSearchDirectories() + systemProtectedAppDirectories() + customDirectories
        let urls = collectAppBundleURLs(in: dirs)

        var bundleIDs = Set<String>()
        var names = Set<String>()

        for url in urls {
            let plistURL = url.appendingPathComponent("Contents/Info.plist")
            if let dict = NSDictionary(contentsOf: plistURL) as? [String: Any] {
                if let bid = dict["CFBundleIdentifier"] as? String, !bid.isEmpty {
                    bundleIDs.insert(bid.lowercased())
                }
                if let name = dict["CFBundleDisplayName"] as? String ?? dict["CFBundleName"] as? String, !name.isEmpty {
                    names.insert(name.lowercased())
                }
            }
            let fileName = url.deletingPathExtension().lastPathComponent
            if !fileName.isEmpty {
                names.insert(fileName.lowercased())
            }
        }

        // Also index embedded XPCServices / PlugIns / Helper apps so their containers are never flagged as orphaned.
        for url in urls {
            for sub in ["Contents/Library/LoginItems", "Contents/PlugIns", "Contents/Helpers"] {
                let subDir = url.appendingPathComponent(sub, isDirectory: true)
                guard let entries = try? FileManager.default.contentsOfDirectory(
                    at: subDir,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                ) else { continue }
                for entry in entries {
                    let plistURL = entry.appendingPathComponent("Contents/Info.plist")
                    if let dict = NSDictionary(contentsOf: plistURL) as? [String: Any],
                       let bid = dict["CFBundleIdentifier"] as? String, !bid.isEmpty {
                        bundleIDs.insert(bid.lowercased())
                    }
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

        let infoPlistURL = resolvedURL.appendingPathComponent("Contents/Info.plist")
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
            let execURL = resolvedURL.appendingPathComponent("Contents/MacOS/\(execName)")
            architecture = MachOThinner.detectArchitecture(ofExecutable: execURL)
        } else {
            architecture = .unknown
        }

        let isAppStore = fm.fileExists(atPath: resolvedURL.appendingPathComponent("Contents/_MASReceipt/receipt").path)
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
            homebrewCaskToken: caskToken
        )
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

    private static func collectAppBundleURLs(in directories: [URL]) -> [URL] {
        let fm = FileManager.default
        var seen = Set<String>()
        var result: [URL] = []

        func walk(_ dir: URL, depth: Int) {
            guard depth <= 2,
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

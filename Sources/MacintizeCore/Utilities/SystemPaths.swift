import Darwin
import Foundation

public enum SystemPaths {
    public static let homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser

    public static let appSupportDirectory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? homeDirectory.appendingPathComponent("Library/Application Support", isDirectory: true)
        return base.appendingPathComponent(MacintizeConstants.bundleID, isDirectory: true)
    }()

    public static let logsDirectory: URL = {
        homeDirectory.appendingPathComponent("Library/Logs/\(MacintizeConstants.appName)", isDirectory: true)
    }()

    public static let undoLedgerURL: URL = {
        appSupportDirectory.appendingPathComponent("undo-ledger.json")
    }()

    public static let savingsHistoryURL: URL = {
        appSupportDirectory.appendingPathComponent("savings-history.json")
    }()

    public static let grooperBackupsDirectory: URL = {
        appSupportDirectory.appendingPathComponent("grooper-backups", isDirectory: true)
    }()

    public static let userTrashDirectory: URL = {
        homeDirectory.appendingPathComponent(".Trash", isDirectory: true)
    }()

    public static let darwinUserCacheDirectory: URL? = {
        confstrPath(_CS_DARWIN_USER_CACHE_DIR).map { URL(fileURLWithPath: $0, isDirectory: true) }
    }()

    public static let darwinUserTempDirectory: URL? = {
        confstrPath(_CS_DARWIN_USER_TEMP_DIR).map { URL(fileURLWithPath: $0, isDirectory: true) }
    }()

    public static func ensurePrivateDirectory(at url: URL, permissions: Int = 0o700) throws {
        let fm = FileManager.default
        if !fm.fileExists(atPath: url.path) {
            try fm.createDirectory(
                at: url,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: permissions]
            )
        }
        chmod(url.path, mode_t(permissions))
    }

    /// Creates a unique `0700` working directory under the user's private temporary directory
    /// (never world-writable `/tmp`).
    public static func makePrivateTempDirectory(prefix: String = "op") throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(MacintizeConstants.bundleID, isDirectory: true)
        try ensurePrivateDirectory(at: root, permissions: 0o700)

        let dir = root.appendingPathComponent("\(prefix)-\(UUID().uuidString)", isDirectory: true)
        try ensurePrivateDirectory(at: dir, permissions: 0o700)
        return dir
    }

    public static func cleanupStaleTempDirectories() {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(MacintizeConstants.bundleID, isDirectory: true)
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            return
        }
        let cutoff = Date().addingTimeInterval(-3600)
        for item in items {
            let modified = (try? item.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if modified < cutoff {
                try? fm.removeItem(at: item)
            }
        }
    }

    private static func confstrPath(_ name: Int32) -> String? {
        let required = confstr(name, nil, 0)
        guard required > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: required)
        let written = confstr(name, &buffer, required)
        guard written > 0 else { return nil }
        return String(decoding: buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

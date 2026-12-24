import Darwin
import Foundation

public enum PathSafetyViolation: LocalizedError, Equatable, Sendable {
    case emptyPath
    case relativePath(String)
    case rootOrSystemPath(String)
    case userProtectedData(String)
    case sipProtected(String)
    case symlinkEscape(path: String, target: String)

    public var errorDescription: String? {
        switch self {
        case .emptyPath:
            return "Path is empty."
        case let .relativePath(path):
            return "Refusing relative path: \(path)"
        case let .rootOrSystemPath(path):
            return "Refusing protected system path: \(path)"
        case let .userProtectedData(path):
            return "Refusing protected personal data path: \(path)"
        case let .sipProtected(path):
            return "Refusing SIP-restricted path: \(path)"
        case let .symlinkEscape(path, target):
            return "Refusing symlink pointing to protected location: \(path) -> \(target)"
        }
    }
}

public enum PathSafetyPolicy {
    private static let exactBlockedPaths: Set<String> = [
        "/",
        "/Applications",
        "/Applications/Utilities",
        "/Library",
        "/Library/Application Support",
        "/Library/Caches",
        "/Library/LaunchAgents",
        "/Library/LaunchDaemons",
        "/Library/Preferences",
        "/Library/PrivilegedHelperTools",
        "/System",
        "/System/Applications",
        "/Users",
        "/Volumes",
        "/bin",
        "/cores",
        "/dev",
        "/etc",
        "/opt",
        "/private",
        "/private/etc",
        "/private/var",
        "/private/var/db",
        "/sbin",
        "/tmp",
        "/usr",
        "/usr/local",
        "/usr/local/bin",
        "/var"
    ]

    private static let blockedSystemPrefixes: [String] = [
        "/System/",
        "/bin/",
        "/sbin/",
        "/dev/",
        "/cores/",
        "/private/etc/",
        "/private/var/db/ConfigurationProfiles/",
        "/private/var/db/receipts/",
        "/etc/",
        "/Library/Apple/"
    ]

    private static let blockedUsrPrefixes: [String] = [
        "/usr/bin/",
        "/usr/lib/",
        "/usr/libexec/",
        "/usr/sbin/",
        "/usr/share/",
        "/usr/standalone/"
    ]

    /// System autostart and privileged binary directories where individual files may be
    /// removed (e.g. broken LaunchDaemons), but privileged restore must never write into.
    private static let protectedPrivilegedRestorePrefixes: [String] = [
        "/Library/LaunchDaemons/",
        "/Library/LaunchAgents/",
        "/Library/PrivilegedHelperTools/",
        "/usr/local/bin/"
    ]

    private static let strictlyProtectedHomeSubdirectories: [String] = [
        ".ssh",
        ".gnupg",
        ".aws",
        ".kube",
        "Library/Keychains",
        "Library/Mail",
        "Library/Messages",
        "Library/Photos",
        "Library/Calendars",
        "Library/Contacts"
    ]

    private static let userContentHomeSubdirectories: [String] = [
        "Desktop",
        "Documents",
        "Downloads",
        "Movies",
        "Music",
        "Pictures",
        "Public"
    ]

    private static let exactProtectedHomeSubdirectories: Set<String> = [
        "Library",
        "Library/Application Support",
        "Library/Caches",
        "Library/Containers",
        "Library/Group Containers",
        "Library/LaunchAgents",
        "Library/Logs",
        "Library/Preferences",
        "Library/Saved Application State",
        "Library/HTTPStorages",
        "Library/WebKit",
        "Library/Mobile Documents",
        ".Trash"
    ]

    /// Validates a path for safe removal/modification.
    /// - Parameters:
    ///   - path: Absolute filesystem path.
    ///   - allowSymlinkToProtectedTarget: When `true`, allows removing a symlink file itself (e.g., `/usr/local/bin/macintize`)
    ///     even if its target is elsewhere, as long as the symlink's parent directory is safe.
    ///   - homeDirectory: Override for unit tests.
    public static func validateForRemoval(
        path: String,
        allowSymlinkToProtectedTarget: Bool = false,
        allowUserContentDescendants: Bool = false,
        homeDirectory: URL = SystemPaths.homeDirectory
    ) throws -> URL {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw PathSafetyViolation.emptyPath
        }
        guard trimmed.hasPrefix("/") else {
            throw PathSafetyViolation.relativePath(trimmed)
        }

        let normalized = normalizePath(trimmed)
        let home = normalizePath(homeDirectory.path)

        try checkBlockedRules(path: normalized, home: home, allowUserContentDescendants: allowUserContentDescendants)

        // Inspect with lstat so symlinks are not blindly followed.
        var statBuf = stat()
        let lstatResult = lstat(normalized, &statBuf)
        let isSymlink = (lstatResult == 0) && ((statBuf.st_mode & S_IFMT) == S_IFLNK)

        if lstatResult == 0 {
            let ufRestricted: UInt32 = 0x0000_0080
            if (statBuf.st_flags & ufRestricted) != 0 {
                throw PathSafetyViolation.sipProtected(normalized)
            }
        }

        // Canonicalize parent directory to prevent parent-directory symlink escapes.
        let nsPath = normalized as NSString
        let parentRaw = nsPath.deletingLastPathComponent
        let fileName = nsPath.lastPathComponent
        if let parentReal = realPathIfExists(parentRaw) {
            let canonicalViaParent = normalizePath((parentReal as NSString).appendingPathComponent(fileName))
            try checkBlockedRules(path: canonicalViaParent, home: home, allowUserContentDescendants: allowUserContentDescendants)
        }

        // If the item is a symlink, verify its resolved target isn't a protected location unless explicitly allowed.
        if isSymlink && !allowSymlinkToProtectedTarget {
            if let resolvedTarget = realPathIfExists(normalized) {
                do {
                    try checkBlockedRules(path: normalizePath(resolvedTarget), home: home, allowUserContentDescendants: allowUserContentDescendants)
                } catch {
                    throw PathSafetyViolation.symlinkEscape(path: normalized, target: resolvedTarget)
                }
            }
        }

        return URL(fileURLWithPath: normalized)
    }

    /// Validates a destination path for privileged restore from Trash.
    /// Blocks system autostart and privileged binary directories so an unprivileged user
    /// cannot use Trash restore as a root file-write primitive.
    public static func validateForPrivilegedRestore(
        destinationPath: String,
        homeDirectory: URL = SystemPaths.homeDirectory
    ) throws -> URL {
        let validURL = try validateForRemoval(
            path: destinationPath,
            allowSymlinkToProtectedTarget: false,
            homeDirectory: homeDirectory
        )
        let normalized = validURL.path
        for prefix in protectedPrivilegedRestorePrefixes where normalized.hasPrefix(prefix) {
            throw PathSafetyViolation.rootOrSystemPath(normalized)
        }

        let nsPath = normalized as NSString
        let parentRaw = nsPath.deletingLastPathComponent
        let fileName = nsPath.lastPathComponent
        if let parentReal = realPathIfExists(parentRaw) {
            let canonicalViaParent = normalizePath((parentReal as NSString).appendingPathComponent(fileName))
            for prefix in protectedPrivilegedRestorePrefixes where canonicalViaParent.hasPrefix(prefix) {
                throw PathSafetyViolation.rootOrSystemPath(canonicalViaParent)
            }
        }

        return validURL
    }

    public static func isValidForRemoval(
        path: String,
        allowSymlinkToProtectedTarget: Bool = false,
        allowUserContentDescendants: Bool = false,
        homeDirectory: URL = SystemPaths.homeDirectory
    ) -> Bool {
        (try? validateForRemoval(
            path: path,
            allowSymlinkToProtectedTarget: allowSymlinkToProtectedTarget,
            allowUserContentDescendants: allowUserContentDescendants,
            homeDirectory: homeDirectory
        )) != nil
    }

    private static func checkBlockedRules(path: String, home: String, allowUserContentDescendants: Bool = false) throws {
        if exactBlockedPaths.contains(path) || path == home {
            throw PathSafetyViolation.rootOrSystemPath(path)
        }

        for prefix in blockedSystemPrefixes where path.hasPrefix(prefix) {
            throw PathSafetyViolation.rootOrSystemPath(path)
        }

        for prefix in blockedUsrPrefixes where path.hasPrefix(prefix) {
            throw PathSafetyViolation.rootOrSystemPath(path)
        }

        // Check /usr/local/bin/macintize separately if caller is managing symlink; block /usr/local itself.
        if path == "/private/var/root" || path.hasPrefix("/private/var/root/") {
            throw PathSafetyViolation.rootOrSystemPath(path)
        }

        // Check exact protected home subdirectories
        for rel in exactProtectedHomeSubdirectories {
            let full = home + "/" + rel
            if path == full {
                throw PathSafetyViolation.userProtectedData(path)
            }
        }

        // Check strictly protected credential / database trees (always blocked: exact and descendants)
        for rel in strictlyProtectedHomeSubdirectories {
            let full = home + "/" + rel
            if path == full || path.hasPrefix(full + "/") {
                throw PathSafetyViolation.userProtectedData(path)
            }
        }

        // Check user content roots (Desktop, Downloads, Documents, etc.):
        // Always block the top-level directory itself; block descendants for automated cleaners,
        // while allowing explicit user-selected items inside them when `allowUserContentDescendants` is true.
        for rel in userContentHomeSubdirectories {
            let full = home + "/" + rel
            if path == full || (!allowUserContentDescendants && path.hasPrefix(full + "/")) {
                throw PathSafetyViolation.userProtectedData(path)
            }
        }
    }

    public static func normalizePath(_ path: String) -> String {
        let standardized = URL(fileURLWithPath: path).standardizedFileURL.path
        if standardized.count > 1 && standardized.hasSuffix("/") {
            return String(standardized.dropLast())
        }
        return standardized
    }

    private static func realPathIfExists(_ path: String) -> String? {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(path, &buffer) != nil else {
            return nil
        }
        return String(decoding: buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}

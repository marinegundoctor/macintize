import Darwin
import Foundation

public struct FileMovePair: Codable, Sendable, Equatable {
    public let source: String
    public let destination: String

    public init(source: String, destination: String) {
        self.source = source
        self.destination = destination
    }
}

public enum PrivilegedOperationRequest: Codable, Sendable {
    case trashItems(pairs: [FileMovePair], batchDirectory: String)
    case restoreItems(pairs: [FileMovePair], removeEmptyBatchDirectory: String?)
    case thinMachOBundle(bundlePath: String, targetArch: String, resignAdHoc: Bool)
    case thinMachOBundles(bundlePaths: [String], targetArch: String, resignAdHoc: Bool)
    case forgetPackageReceipt(packageID: String)
    case installCLISymlink(executablePath: String, symlinkPath: String)
    case removeCLISymlink(symlinkPath: String)
}

public struct PrivilegedOperationResponse: Codable, Sendable, Equatable {
    public let succeeded: Bool
    public let message: String
    public let bytesSaved: UInt64
    public let bundleReports: [ThinningReport]?

    public init(
        succeeded: Bool,
        message: String,
        bytesSaved: UInt64 = 0,
        bundleReports: [ThinningReport]? = nil
    ) {
        self.succeeded = succeeded
        self.message = message
        self.bytesSaved = bytesSaved
        self.bundleReports = bundleReports
    }
}

@objc(MacintizeHelperXPCProtocol)
public protocol MacintizeHelperXPCProtocol {
    func perform(requestData: Data, withReply reply: @escaping (Data) -> Void)
    func ping(withReply reply: @escaping (Bool, String) -> Void)
}

/// Shared executor used by both `MacintizeHelper` (XPC LaunchDaemon) and
/// `MacintizePrivilegedRunner` (local osascript fallback).
/// Never runs a shell interpreter and validates every path via `PathSafetyPolicy`.
public enum PrivilegedActionExecutor {
    public static func execute(
        _ request: PrivilegedOperationRequest,
        callerUID: uid_t,
        callerGID: gid_t
    ) -> PrivilegedOperationResponse {
        do {
            switch request {
            case let .trashItems(pairs, batchDirectory):
                return try performTrash(pairs: pairs, batchDirectory: batchDirectory, uid: callerUID, gid: callerGID)

            case let .restoreItems(pairs, batchDirectory):
                return try performRestore(pairs: pairs, batchDirectory: batchDirectory, uid: callerUID, gid: callerGID)

            case let .thinMachOBundle(bundlePath, targetArch, resignAdHoc):
                return try performThinBundle(bundlePath: bundlePath, targetArch: targetArch, resignAdHoc: resignAdHoc, uid: callerUID)

            case let .thinMachOBundles(bundlePaths, targetArch, resignAdHoc):
                return try performThinBundles(bundlePaths: bundlePaths, targetArch: targetArch, resignAdHoc: resignAdHoc, uid: callerUID)

            case let .forgetPackageReceipt(packageID):
                return try performForgetReceipt(packageID: packageID)

            case let .installCLISymlink(executablePath, symlinkPath):
                return try performInstallCLISymlink(executablePath: executablePath, symlinkPath: symlinkPath)

            case let .removeCLISymlink(symlinkPath):
                return try performRemoveCLISymlink(symlinkPath: symlinkPath)
            }
        } catch {
            return PrivilegedOperationResponse(succeeded: false, message: error.localizedDescription)
        }
    }

    private static func validatedHomeDirectory(forUID uid: uid_t) throws -> URL {
        if uid == 0 {
            return SystemPaths.homeDirectory
        }
        guard let pw = getpwuid(uid), let dirPtr = pw.pointee.pw_dir else {
            throw PathSafetyViolation.rootOrSystemPath("Unknown caller UID \(uid).")
        }
        let dir = PathSafetyPolicy.normalizePath(String(cString: dirPtr))
        guard dir != "/", FileManager.default.fileExists(atPath: dir) else {
            throw PathSafetyViolation.rootOrSystemPath("Invalid home directory for UID \(uid).")
        }
        return URL(fileURLWithPath: dir, isDirectory: true)
    }

    private static func performTrash(
        pairs: [FileMovePair],
        batchDirectory: String,
        uid: uid_t,
        gid: gid_t
    ) throws -> PrivilegedOperationResponse {
        let fm = FileManager.default
        let callerHome = try validatedHomeDirectory(forUID: uid)
        let allowedTrashRoot = PathSafetyPolicy.normalizePath(
            callerHome.appendingPathComponent(".Trash").path
        )
        let normalizedBatch = PathSafetyPolicy.normalizePath(batchDirectory)
        guard normalizedBatch.hasPrefix(allowedTrashRoot + "/") else {
            throw PathSafetyViolation.rootOrSystemPath("Trash batch must reside inside user's .Trash: \(batchDirectory)")
        }

        if !fm.fileExists(atPath: normalizedBatch) {
            try fm.createDirectory(atPath: normalizedBatch, withIntermediateDirectories: true)
        }
        chown(normalizedBatch, uid, gid)

        var moved = 0
        var errors: [String] = []

        for pair in pairs {
            let src = try PathSafetyPolicy.validateForRemoval(
                path: pair.source,
                allowSymlinkToProtectedTarget: true,
                homeDirectory: callerHome
            )
            let dstNormalized = PathSafetyPolicy.normalizePath(pair.destination)
            guard dstNormalized.hasPrefix(normalizedBatch + "/") else {
                errors.append("Destination outside batch directory: \(pair.destination)")
                continue
            }
            guard fm.fileExists(atPath: src.path) else {
                continue
            }

            do {
                try moveOrCopyDelete(from: src, to: URL(fileURLWithPath: dstNormalized))
                chownRecursivelyIfOwnedByRoot(atPath: dstNormalized, uid: uid, gid: gid)
                moved += 1
            } catch {
                errors.append("\(src.path): \(error.localizedDescription)")
            }
        }

        if errors.isEmpty {
            return PrivilegedOperationResponse(succeeded: true, message: "Moved \(moved) item(s) to Trash.")
        }
        return PrivilegedOperationResponse(
            succeeded: moved > 0,
            message: "Moved \(moved) item(s); errors: \(errors.joined(separator: "; "))"
        )
    }

    private static func performRestore(
        pairs: [FileMovePair],
        batchDirectory: String?,
        uid: uid_t,
        gid: gid_t
    ) throws -> PrivilegedOperationResponse {
        let fm = FileManager.default
        let callerHome = try validatedHomeDirectory(forUID: uid)
        let allowedTrashRoot = PathSafetyPolicy.normalizePath(
            callerHome.appendingPathComponent(".Trash").path
        )

        var restored = 0
        var errors: [String] = []

        for pair in pairs {
            let srcNormalized = PathSafetyPolicy.normalizePath(pair.source)
            guard srcNormalized.hasPrefix(allowedTrashRoot + "/") else {
                errors.append("Restore source must be inside user's .Trash: \(pair.source)")
                continue
            }
            let dst = try PathSafetyPolicy.validateForPrivilegedRestore(
                destinationPath: pair.destination,
                homeDirectory: callerHome
            )
            guard fm.fileExists(atPath: srcNormalized) else {
                errors.append("Missing in Trash: \(srcNormalized)")
                continue
            }

            do {
                let parent = dst.deletingLastPathComponent()
                if !fm.fileExists(atPath: parent.path) {
                    try fm.createDirectory(at: parent, withIntermediateDirectories: true)
                    if parent.path.hasPrefix(callerHome.path + "/") {
                        chown(parent.path, uid, gid)
                    }
                }
                try moveOrCopyDelete(from: URL(fileURLWithPath: srcNormalized), to: dst)
                restored += 1
            } catch {
                errors.append("\(dst.path): \(error.localizedDescription)")
            }
        }

        if let batchDirectory {
            let normalizedBatch = PathSafetyPolicy.normalizePath(batchDirectory)
            if normalizedBatch.hasPrefix(allowedTrashRoot + "/") {
                let contents = (try? fm.contentsOfDirectory(atPath: normalizedBatch)) ?? ["non-empty"]
                if contents.isEmpty {
                    try? fm.removeItem(atPath: normalizedBatch)
                }
            }
        }

        if errors.isEmpty {
            return PrivilegedOperationResponse(succeeded: true, message: "Restored \(restored) item(s).")
        }
        return PrivilegedOperationResponse(
            succeeded: restored > 0,
            message: "Restored \(restored) item(s); errors: \(errors.joined(separator: "; "))"
        )
    }

    private static func performThinBundle(
        bundlePath: String,
        targetArch: String,
        resignAdHoc: Bool,
        uid: uid_t
    ) throws -> PrivilegedOperationResponse {
        let callerHome = try validatedHomeDirectory(forUID: uid)
        let validURL = try PathSafetyPolicy.validateForRemoval(
            path: bundlePath,
            allowSymlinkToProtectedTarget: false,
            homeDirectory: callerHome
        )
        guard validURL.pathExtension.lowercased() == "app" else {
            return PrivilegedOperationResponse(succeeded: false, message: "Target must be a .app bundle.")
        }

        var sb = stat()
        guard lstat(validURL.path, &sb) == 0, (sb.st_mode & S_IFMT) == S_IFDIR else {
            return PrivilegedOperationResponse(succeeded: false, message: "Target must be a real .app directory, not a symlink.")
        }

        let resolvedBundle = validURL.resolvingSymlinksInPath()
        if geteuid() == 0 {
            let userApps = PathSafetyPolicy.normalizePath(callerHome.appendingPathComponent("Applications").path) + "/"
            guard resolvedBundle.path.hasPrefix("/Applications/") || resolvedBundle.path.hasPrefix(userApps) else {
                return PrivilegedOperationResponse(
                    succeeded: false,
                    message: "Privileged thinning is restricted to /Applications and ~/Applications."
                )
            }
        }

        let infoPlist = resolvedBundle.appendingPathComponent("Contents/Info.plist")
        guard FileManager.default.fileExists(atPath: infoPlist.path) else {
            return PrivilegedOperationResponse(succeeded: false, message: "Target is missing Contents/Info.plist.")
        }

        guard let arch = MachOArchitecture(rawValue: targetArch), arch == .arm64 || arch == .x86_64 else {
            return PrivilegedOperationResponse(succeeded: false, message: "Unsupported target architecture: \(targetArch)")
        }

        let report = try MachOThinner.thinBundle(
            at: resolvedBundle,
            keepArchitecture: arch,
            dryRun: false,
            resignAdHoc: resignAdHoc
        )
        return PrivilegedOperationResponse(
            succeeded: report.thinnedBinaryCount > 0 || report.failedBinaries.isEmpty,
            message: "Thinned \(report.thinnedBinaryCount) binary(s), saved \(Formatting.byteString(report.bytesSaved)).",
            bytesSaved: report.bytesSaved,
            bundleReports: [report]
        )
    }

    private static func performThinBundles(
        bundlePaths: [String],
        targetArch: String,
        resignAdHoc: Bool,
        uid: uid_t
    ) throws -> PrivilegedOperationResponse {
        guard !bundlePaths.isEmpty else {
            return PrivilegedOperationResponse(succeeded: true, message: "No bundles to thin.", bytesSaved: 0, bundleReports: [])
        }
        guard let arch = MachOArchitecture(rawValue: targetArch), arch == .arm64 || arch == .x86_64 else {
            return PrivilegedOperationResponse(succeeded: false, message: "Unsupported target architecture: \(targetArch)")
        }

        let callerHome = try validatedHomeDirectory(forUID: uid)
        let userApps = PathSafetyPolicy.normalizePath(callerHome.appendingPathComponent("Applications").path) + "/"

        var reports: [ThinningReport] = []
        reports.reserveCapacity(bundlePaths.count)
        var totalSaved: UInt64 = 0
        var successCount = 0
        var errors: [String] = []

        for bundlePath in bundlePaths {
            do {
                let validURL = try PathSafetyPolicy.validateForRemoval(
                    path: bundlePath,
                    allowSymlinkToProtectedTarget: false,
                    homeDirectory: callerHome
                )
                guard validURL.pathExtension.lowercased() == "app" else {
                    errors.append("\(bundlePath): target must be a .app bundle")
                    continue
                }
                var sb = stat()
                guard lstat(validURL.path, &sb) == 0, (sb.st_mode & S_IFMT) == S_IFDIR else {
                    errors.append("\(bundlePath): target must be a real .app directory")
                    continue
                }
                let resolvedBundle = validURL.resolvingSymlinksInPath()
                if geteuid() == 0 {
                    guard resolvedBundle.path.hasPrefix("/Applications/") || resolvedBundle.path.hasPrefix(userApps) else {
                        errors.append("\(bundlePath): privileged thinning restricted to /Applications and ~/Applications")
                        continue
                    }
                }
                let infoPlist = resolvedBundle.appendingPathComponent("Contents/Info.plist")
                guard FileManager.default.fileExists(atPath: infoPlist.path) else {
                    errors.append("\(bundlePath): missing Contents/Info.plist")
                    continue
                }

                let report = try MachOThinner.thinBundle(
                    at: resolvedBundle,
                    keepArchitecture: arch,
                    dryRun: false,
                    resignAdHoc: resignAdHoc
                )
                reports.append(report)
                totalSaved += report.bytesSaved
                if report.thinnedBinaryCount > 0 || report.failedBinaries.isEmpty {
                    successCount += 1
                } else {
                    errors.append("\(resolvedBundle.lastPathComponent): \(report.failedBinaries.first ?? "thinning failed")")
                }
            } catch {
                errors.append("\(URL(fileURLWithPath: bundlePath).lastPathComponent): \(error.localizedDescription)")
            }
        }

        if errors.isEmpty {
            return PrivilegedOperationResponse(
                succeeded: true,
                message: "Thinned \(successCount) protected app(s), saved \(Formatting.byteString(totalSaved)).",
                bytesSaved: totalSaved,
                bundleReports: reports
            )
        }
        return PrivilegedOperationResponse(
            succeeded: successCount > 0,
            message: "Thinned \(successCount) of \(bundlePaths.count) protected app(s) (\(Formatting.byteString(totalSaved))); \(errors.count) failed.",
            bytesSaved: totalSaved,
            bundleReports: reports
        )
    }

    private static func performForgetReceipt(packageID: String) throws -> PrivilegedOperationResponse {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        guard !packageID.isEmpty,
              packageID.unicodeScalars.allSatisfy({ allowed.contains($0) })
        else {
            return PrivilegedOperationResponse(succeeded: false, message: "Invalid package identifier.")
        }

        let result = try SubprocessRunner.run(
            executable: URL(fileURLWithPath: "/usr/sbin/pkgutil"),
            arguments: ["--forget", packageID]
        )
        return PrivilegedOperationResponse(
            succeeded: result.succeeded,
            message: result.succeeded ? "Forgot receipt \(packageID)." : result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    private static func performInstallCLISymlink(executablePath: String, symlinkPath: String) throws -> PrivilegedOperationResponse {
        guard symlinkPath == MacintizeConstants.cliSymlinkPath else {
            return PrivilegedOperationResponse(succeeded: false, message: "Refusing unexpected CLI symlink path.")
        }
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: executablePath) else {
            return PrivilegedOperationResponse(succeeded: false, message: "CLI executable not found at \(executablePath).")
        }

        let parent = URL(fileURLWithPath: symlinkPath).deletingLastPathComponent()
        if !fm.fileExists(atPath: parent.path) {
            try fm.createDirectory(at: parent, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        }

        // Only replace an existing symlink if it already points to macintize (never clobber another tool!).
        var sb = stat()
        if lstat(symlinkPath, &sb) == 0 {
            if (sb.st_mode & S_IFMT) == S_IFLNK,
               let dest = try? fm.destinationOfSymbolicLink(atPath: symlinkPath),
               dest.contains("macintize") {
                try fm.removeItem(atPath: symlinkPath)
            } else {
                return PrivilegedOperationResponse(
                    succeeded: false,
                    message: "A different file already exists at \(symlinkPath)."
                )
            }
        }

        try fm.createSymbolicLink(atPath: symlinkPath, withDestinationPath: executablePath)
        return PrivilegedOperationResponse(succeeded: true, message: "Installed CLI symlink at \(symlinkPath).")
    }

    private static func performRemoveCLISymlink(symlinkPath: String) throws -> PrivilegedOperationResponse {
        guard symlinkPath == MacintizeConstants.cliSymlinkPath else {
            return PrivilegedOperationResponse(succeeded: false, message: "Refusing unexpected CLI symlink path.")
        }
        let fm = FileManager.default
        var sb = stat()
        guard lstat(symlinkPath, &sb) == 0 else {
            return PrivilegedOperationResponse(succeeded: true, message: "CLI symlink is not installed.")
        }
        guard (sb.st_mode & S_IFMT) == S_IFLNK,
              let dest = try? fm.destinationOfSymbolicLink(atPath: symlinkPath),
              dest.contains("macintize")
        else {
            return PrivilegedOperationResponse(
                succeeded: false,
                message: "Refusing to remove \(symlinkPath) because it does not point to macintize."
            )
        }
        try fm.removeItem(atPath: symlinkPath)
        return PrivilegedOperationResponse(succeeded: true, message: "Removed CLI symlink at \(symlinkPath).")
    }

    private static func moveOrCopyDelete(from src: URL, to dst: URL) throws {
        let fm = FileManager.default
        do {
            try fm.moveItem(at: src, to: dst)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileWriteVolumeReadOnlyError {
            throw error
        } catch {
            // Handle cross-volume moves cleanly
            try fm.copyItem(at: src, to: dst)
            try fm.removeItem(at: src)
        }
    }

    private static func chownRecursivelyIfOwnedByRoot(atPath path: String, uid: uid_t, gid: gid_t) {
        var sb = stat()
        guard lstat(path, &sb) == 0 else { return }
        if sb.st_uid == 0 {
            lchown(path, uid, gid)
        }
        guard (sb.st_mode & S_IFMT) == S_IFDIR else { return }
        guard let enumerator = FileManager.default.enumerator(atPath: path) else { return }
        while let relative = enumerator.nextObject() as? String {
            let full = (path as NSString).appendingPathComponent(relative)
            var childStat = stat()
            if lstat(full, &childStat) == 0 && childStat.st_uid == 0 {
                lchown(full, uid, gid)
            }
        }
    }
}

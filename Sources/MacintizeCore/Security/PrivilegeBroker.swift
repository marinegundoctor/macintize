import CryptoKit
import Darwin
import Foundation
import ServiceManagement

public enum PrivilegeExecutionMode: String, Sendable {
    case smAppServiceDaemon
    case localPrivilegedRunner
}

public enum PrivilegeBrokerError: LocalizedError, Sendable {
    case helperUnavailable(String)
    case runnerMissing
    case cancelledOrFailed(String)

    public var errorDescription: String? {
        switch self {
        case let .helperUnavailable(reason):
            return "Privileged helper unavailable: \(reason)"
        case .runnerMissing:
            return "Bundled privileged runner binary was not found."
        case let .cancelledOrFailed(reason):
            return reason.isEmpty ? "Authorization was cancelled or failed." : reason
        }
    }
}

/// Brokers privileged operations safely:
/// 1. Never elevates when the current user already owns/can write the target.
/// 2. Uses `SMAppService` XPC daemon when signed with a Team ID and enabled.
/// 3. Otherwise invokes the bundled `com.margun.macintize.privileged-runner` binary
///    with a `0600` JSON manifest inside a `0700` private temp directory.
public actor PrivilegeBroker {
    public static let shared = PrivilegeBroker()

    private var connection: NSXPCConnection?

    public func currentMode() -> PrivilegeExecutionMode {
        if MacintizeConstants.expectedTeamID != nil {
            let service = SMAppService.daemon(plistName: MacintizeConstants.helperPlistName)
            if service.status == .enabled {
                return .smAppServiceDaemon
            }
        }
        return .localPrivilegedRunner
    }

    public func daemonStatusDescription() -> String {
        guard MacintizeConstants.expectedTeamID != nil else {
            return "Local signing mode (uses on-demand authorized runner for protected files)"
        }
        let service = SMAppService.daemon(plistName: MacintizeConstants.helperPlistName)
        switch service.status {
        case .notRegistered: return "Not registered"
        case .enabled: return "Enabled"
        case .requiresApproval: return "Requires approval in Login Items"
        case .notFound: return "Not found"
        @unknown default: return "Unknown (\(service.status.rawValue))"
        }
    }

    public func registerDaemonIfSupported() throws {
        guard MacintizeConstants.expectedTeamID != nil else {
            throw PrivilegeBrokerError.helperUnavailable(
                "SMAppService LaunchDaemon requires Developer ID signing. Set DEVELOPMENT_TEAM in Config/DeveloperID.xcconfig once approved by Apple."
            )
        }
        let service = SMAppService.daemon(plistName: MacintizeConstants.helperPlistName)
        try service.register()
    }

    public func unregisterDaemonIfSupported() async throws {
        let service = SMAppService.daemon(plistName: MacintizeConstants.helperPlistName)
        try await service.unregister()
        connection?.invalidate()
        connection = nil
    }

    public func execute(_ request: PrivilegedOperationRequest) async throws -> PrivilegedOperationResponse {
        let mode = currentMode()
        let desc = Self.describe(request)
        DiagnosticLogger.shared.info(category: "Privilege", "Requesting \(desc) via \(mode.rawValue).")
        do {
            let response: PrivilegedOperationResponse
            if mode == .smAppServiceDaemon {
                response = try await executeViaXPC(request)
            } else {
                response = try await executeViaAuthorizedRunner(request)
            }
            if response.succeeded {
                DiagnosticLogger.shared.info(category: "Privilege", "Completed \(desc): \(response.message)")
            } else {
                DiagnosticLogger.shared.warning(category: "Privilege", "Rejected/partial \(desc): \(response.message)")
            }
            return response
        } catch {
            DiagnosticLogger.shared.warning(category: "Privilege", "Cancelled/failed \(desc): \(error.localizedDescription)")
            throw error
        }
    }

    private static func describe(_ request: PrivilegedOperationRequest) -> String {
        switch request {
        case let .trashItems(pairs, _): return "trashItems(\(pairs.count))"
        case let .restoreItems(pairs, _): return "restoreItems(\(pairs.count))"
        case .thinMachOBundle: return "thinMachOBundle(1)"
        case let .thinMachOBundles(paths, _, _): return "thinMachOBundles(\(paths.count))"
        case .forgetPackageReceipt: return "forgetPackageReceipt"
        case .installCLISymlink: return "installCLISymlink"
        case .removeCLISymlink: return "removeCLISymlink"
        }
    }

    public func executeDirectlyAsCurrentUser(_ request: PrivilegedOperationRequest) -> PrivilegedOperationResponse {
        PrivilegedActionExecutor.execute(request, callerUID: getuid(), callerGID: getgid())
    }

    private func executeViaXPC(_ request: PrivilegedOperationRequest) async throws -> PrivilegedOperationResponse {
        let data = try JSONEncoder().encode(request)
        let conn = connection ?? makeConnection()
        connection = conn

        return try await withCheckedThrowingContinuation { continuation in
            let resumed = OnceFlag()
            guard let proxy = conn.remoteObjectProxyWithErrorHandler({ error in
                if resumed.trySet() {
                    continuation.resume(throwing: PrivilegeBrokerError.helperUnavailable(error.localizedDescription))
                }
            }) as? MacintizeHelperXPCProtocol else {
                if resumed.trySet() {
                    continuation.resume(throwing: PrivilegeBrokerError.helperUnavailable("Could not create XPC proxy."))
                }
                return
            }

            proxy.perform(requestData: data) { replyData in
                guard resumed.trySet() else { return }
                do {
                    let response = try JSONDecoder().decode(PrivilegedOperationResponse.self, from: replyData)
                    continuation.resume(returning: response)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func makeConnection() -> NSXPCConnection {
        let conn = NSXPCConnection(machServiceName: MacintizeConstants.helperBundleID, options: .privileged)
        conn.remoteObjectInterface = NSXPCInterface(with: MacintizeHelperXPCProtocol.self)
        conn.invalidationHandler = { [weak self] in
            Task { await self?.clearConnection() }
        }
        conn.resume()
        return conn
    }

    private func clearConnection() {
        connection = nil
    }

    private func executeViaAuthorizedRunner(_ request: PrivilegedOperationRequest) async throws -> PrivilegedOperationResponse {
        guard let runnerURL = locatePrivilegedRunner() else {
            throw PrivilegeBrokerError.runnerMissing
        }

        let uid = getuid()
        let gid = getgid()

        // If already running as root (e.g. `sudo macintize ...`), invoke executor directly.
        if uid == 0 {
            return PrivilegedActionExecutor.execute(request, callerUID: 0, callerGID: 0)
        }

        let encoded = try JSONEncoder().encode(request)
        let base64 = encoded.base64EncodedString()

        var workDir: URL?
        defer {
            if let workDir {
                try? FileManager.default.removeItem(at: workDir)
            }
        }

        var args: [String] = [Formatting.shellSingleQuote(runnerURL.path)]
        if base64.utf8.count <= 262_144 {
            args.append(contentsOf: ["--request-base64", Formatting.shellSingleQuote(base64)])
        } else {
            let dir = try SystemPaths.makePrivateTempDirectory(prefix: "priv")
            workDir = dir
            let requestURL = dir.appendingPathComponent("request.json")
            try encoded.write(to: requestURL, options: [.atomic])
            chmod(requestURL.path, 0o600)
            let digest = SHA256.hash(data: encoded).map { String(format: "%02x", $0) }.joined()
            args.append(contentsOf: [
                "--request", Formatting.shellSingleQuote(requestURL.path),
                "--request-sha256", Formatting.shellSingleQuote(digest)
            ])
        }
        args.append(contentsOf: [
            "--caller-uid", String(uid),
            "--caller-gid", String(gid)
        ])

        let shellCommand = args.joined(separator: " ")

        let promptText: String
        let timeout: TimeInterval
        switch request {
        case let .thinMachOBundles(paths, _, _):
            promptText = "macintize needs administrator permission once to thin \(paths.count) protected application(s)."
            timeout = min(1800, max(180, Double(paths.count) * 45))
        default:
            promptText = "macintize needs administrator permission to complete this action."
            timeout = 180
        }

        let appleScript = "do shell script \(Formatting.appleScriptStringLiteral(shellCommand)) with administrator privileges with prompt \(Formatting.appleScriptStringLiteral(promptText))"

        let result = try await SubprocessRunner.runAsync(
            executable: URL(fileURLWithPath: "/usr/bin/osascript"),
            arguments: ["-e", appleScript],
            timeoutSeconds: timeout
        )

        guard result.succeeded else {
            throw PrivilegeBrokerError.cancelledOrFailed(result.stderr.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        guard let replyData = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
              !replyData.isEmpty
        else {
            throw PrivilegeBrokerError.cancelledOrFailed("Privileged runner returned empty response.")
        }
        return try JSONDecoder().decode(PrivilegedOperationResponse.self, from: replyData)
    }

    private func locatePrivilegedRunner() -> URL? {
        let fm = FileManager.default
        let candidates: [URL] = [
            Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/\(MacintizeConstants.privilegedRunnerName)"),
            URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
                .deletingLastPathComponent()
                .appendingPathComponent(MacintizeConstants.privilegedRunnerName),
            URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appendingPathComponent("MacOS/\(MacintizeConstants.privilegedRunnerName)")
        ]
        return candidates.first { fm.isExecutableFile(atPath: $0.path) }
    }
}

private final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var didSet = false

    func trySet() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if didSet { return false }
        didSet = true
        return true
    }
}

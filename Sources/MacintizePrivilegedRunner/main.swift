import CryptoKit
import Darwin
import Foundation
import MacintizeCore

/// Executes a single structured `PrivilegedOperationRequest` passed inline as Base64
/// (or via a SHA-256-verified `0600` JSON manifest for oversized requests).
/// Never accepts arbitrary shell commands and writes the JSON response to stdout.
@main
enum PrivilegedRunnerMain {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let uidStr = value(for: "--caller-uid", in: args),
              let gidStr = value(for: "--caller-gid", in: args),
              let callerUID = uid_t(uidStr),
              let callerGID = gid_t(gidStr)
        else {
            fputs("Invalid arguments.\n", stderr)
            exit(2)
        }

        // Verify caller UID/GID against the real process UID/GID when available,
        // and ensure non-root callers resolve to a valid passwd entry.
        let realUID = getuid()
        if realUID != 0 {
            guard callerUID == realUID, callerGID == getgid() else {
                fputs("Caller UID/GID mismatch.\n", stderr)
                exit(4)
            }
        }
        if callerUID != 0 {
            guard getpwuid(callerUID) != nil else {
                fputs("Unknown caller UID.\n", stderr)
                exit(4)
            }
        }

        let requestData: Data
        if let b64 = value(for: "--request-base64", in: args) {
            guard let decoded = Data(base64Encoded: b64) else {
                fputs("Invalid base64 request payload.\n", stderr)
                exit(3)
            }
            requestData = decoded
        } else if let reqPath = value(for: "--request", in: args),
                  let expectedHash = value(for: "--request-sha256", in: args) {
            // Verify the request manifest is a regular file (not a symlink), not group/world-writable,
            // and matches the SHA-256 digest authenticated on the command line.
            var sb = stat()
            guard lstat(reqPath, &sb) == 0,
                  (sb.st_mode & S_IFMT) == S_IFREG,
                  (sb.st_mode & 0o077) == 0,
                  let fileData = try? Data(contentsOf: URL(fileURLWithPath: reqPath))
            else {
                fputs("Request manifest failed safety verification.\n", stderr)
                exit(3)
            }
            let actualHash = SHA256.hash(data: fileData).map { String(format: "%02x", $0) }.joined()
            guard actualHash == expectedHash.lowercased() else {
                fputs("Request manifest integrity check failed.\n", stderr)
                exit(3)
            }
            requestData = fileData
        } else {
            fputs("Missing request payload.\n", stderr)
            exit(2)
        }

        do {
            let request = try JSONDecoder().decode(PrivilegedOperationRequest.self, from: requestData)
            let response = PrivilegedActionExecutor.execute(request, callerUID: callerUID, callerGID: callerGID)
            let encoded = try JSONEncoder().encode(response)
            if let text = String(data: encoded, encoding: .utf8) {
                print(text)
            }
            exit(0)
        } catch {
            let errResponse = PrivilegedOperationResponse(succeeded: false, message: error.localizedDescription)
            if let encoded = try? JSONEncoder().encode(errResponse),
               let text = String(data: encoded, encoding: .utf8) {
                print(text)
                exit(0)
            }
            fputs("Runner error: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    private static func value(for flag: String, in args: [String]) -> String? {
        guard let idx = args.firstIndex(of: flag), idx + 1 < args.count else {
            return nil
        }
        return args[idx + 1]
    }
}

import Darwin
import Foundation
import MacintizeCore

/// Executes a single structured `PrivilegedOperationRequest` from a `0600` JSON manifest.
/// Never accepts arbitrary shell commands.
@main
enum PrivilegedRunnerMain {
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let reqPath = value(for: "--request", in: args),
              let resPath = value(for: "--response", in: args),
              let uidStr = value(for: "--caller-uid", in: args),
              let gidStr = value(for: "--caller-gid", in: args),
              let callerUID = uid_t(uidStr),
              let callerGID = gid_t(gidStr)
        else {
            fputs("Invalid arguments.\n", stderr)
            exit(2)
        }

        // Verify the request manifest is a regular file (not a symlink) and not group/world-writable.
        var sb = stat()
        guard lstat(reqPath, &sb) == 0,
              (sb.st_mode & S_IFMT) == S_IFREG,
              (sb.st_mode & 0o077) == 0
        else {
            fputs("Request manifest failed safety verification.\n", stderr)
            exit(3)
        }

        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: reqPath))
            let request = try JSONDecoder().decode(PrivilegedOperationRequest.self, from: data)
            let response = PrivilegedActionExecutor.execute(request, callerUID: callerUID, callerGID: callerGID)
            let encoded = try JSONEncoder().encode(response)
            let responseURL = URL(fileURLWithPath: resPath)
            try encoded.write(to: responseURL, options: [.atomic])
            chown(resPath, callerUID, callerGID)
            chmod(resPath, 0o600)
            exit(response.succeeded ? 0 : 1)
        } catch {
            let errResponse = PrivilegedOperationResponse(succeeded: false, message: error.localizedDescription)
            if let encoded = try? JSONEncoder().encode(errResponse) {
                try? encoded.write(to: URL(fileURLWithPath: resPath), options: [.atomic])
                chown(resPath, callerUID, callerGID)
                chmod(resPath, 0o600)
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

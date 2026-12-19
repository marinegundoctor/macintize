import Foundation

/// Public-API package receipt inspector.
/// Reads `/private/var/db/receipts/*.plist` directly for instant listing (no 100+ `pkgutil` spawns)
/// and uses `/usr/sbin/pkgutil` for file lists and forgetting receipts.
public enum PackageReceiptsEngine {
    private static let pkgutilURL = URL(fileURLWithPath: "/usr/sbin/pkgutil")
    private static let receiptsDir = URL(fileURLWithPath: "/private/var/db/receipts", isDirectory: true)

    public static func listThirdPartyReceipts() async -> [PackageReceipt] {
        await Task.detached(priority: .userInitiated) {
            let fm = FileManager.default
            if let files = try? fm.contentsOfDirectory(
                at: receiptsDir,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) {
                var receipts: [PackageReceipt] = []
                for file in files where file.pathExtension.lowercased() == "plist" {
                    let pkgID = file.deletingPathExtension().lastPathComponent
                    if pkgID.lowercased().hasPrefix("com.apple.") { continue }
                    let dict = (NSDictionary(contentsOf: file) as? [String: Any]) ?? [:]
                    let version = (dict["PackageVersion"] as? String) ?? "—"
                    let prefix = (dict["InstallPrefixPath"] as? String) ?? "/"
                    let installDate = dict["InstallDate"] as? Date
                    receipts.append(PackageReceipt(
                        packageID: pkgID,
                        version: version,
                        volume: "/",
                        installLocation: prefix.isEmpty ? "/" : prefix,
                        installTime: installDate
                    ))
                }
                return receipts.sorted {
                    $0.packageID.localizedStandardCompare($1.packageID) == .orderedAscending
                }
            }
            return []
        }.value
    }

    public static func listFiles(for packageID: String) async -> [String] {
        guard isValidPackageID(packageID),
              let result = try? await SubprocessRunner.runAsync(
                  executable: pkgutilURL,
                  arguments: ["--files", packageID],
                  timeoutSeconds: 30
              ),
              result.succeeded
        else {
            return []
        }

        return result.stdout
            .split(separator: "\n")
            .map { "/" + $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0 != "/" }
    }

    public static func forget(packageID: String) async throws -> PrivilegedOperationResponse {
        guard isValidPackageID(packageID) else {
            return PrivilegedOperationResponse(succeeded: false, message: "Invalid package ID.")
        }
        return try await PrivilegeBroker.shared.execute(.forgetPackageReceipt(packageID: packageID))
    }

    private static func isValidPackageID(_ id: String) -> Bool {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        return !id.isEmpty && id.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}

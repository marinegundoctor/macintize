import Foundation

/// Public-API package receipt inspector backed strictly by `/usr/sbin/pkgutil`
/// (zero dependency on Apple's private `PackageKit.framework`).
public enum PackageReceiptsEngine {
    private static let pkgutilURL = URL(fileURLWithPath: "/usr/sbin/pkgutil")

    public static func listThirdPartyReceipts() async -> [PackageReceipt] {
        guard let result = try? await SubprocessRunner.runAsync(
            executable: pkgutilURL,
            arguments: ["--pkgs"],
            timeoutSeconds: 30
        ), result.succeeded else {
            return []
        }

        let ids = result.stdout
            .split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.lowercased().hasPrefix("com.apple.") }

        let receipts = await withTaskGroup(of: PackageReceipt?.self, returning: [PackageReceipt].self) { group in
            for id in ids {
                group.addTask {
                    await fetchReceiptInfo(packageID: id)
                }
            }
            var items: [PackageReceipt] = []
            for await item in group {
                if let item { items.append(item) }
            }
            return items
        }

        return receipts.sorted { $0.packageID.localizedStandardCompare($1.packageID) == .orderedAscending }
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

    private static func fetchReceiptInfo(packageID: String) async -> PackageReceipt? {
        guard let result = try? await SubprocessRunner.runAsync(
            executable: pkgutilURL,
            arguments: ["--pkg-info-plist", packageID],
            timeoutSeconds: 10
        ), result.succeeded,
              let data = result.stdout.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else {
            return PackageReceipt(
                packageID: packageID,
                version: "—",
                volume: "/",
                installLocation: "/",
                installTime: nil
            )
        }

        let version = (plist["pkg-version"] as? String) ?? "—"
        let volume = (plist["volume"] as? String) ?? "/"
        let location = (plist["install-location"] as? String) ?? "/"
        let timeEpoch = plist["install-time"] as? Double
        let date = timeEpoch.map { Date(timeIntervalSince1970: $0) }

        return PackageReceipt(
            packageID: packageID,
            version: version,
            volume: volume,
            installLocation: location,
            installTime: date
        )
    }

    private static func isValidPackageID(_ id: String) -> Bool {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "._-"))
        return !id.isEmpty && id.unicodeScalars.allSatisfy { allowed.contains($0) }
    }
}

import CMacintizeXPC
import Foundation
import Security

/// Strict kernel `audit_token_t` + designated requirement verifier for XPC connections.
/// Fails closed on ad-hoc/unsigned builds so no unprivileged local process can ever gain root.
public enum CodeSignatureVerifier {
    public static func isAuthorizedXPCClient(
        connection: NSXPCConnection,
        expectedBundleID: String = MacintizeConstants.bundleID,
        expectedTeamID: String? = MacintizeConstants.expectedTeamID
    ) -> Bool {
        guard let teamID = expectedTeamID, !teamID.isEmpty else {
            return false
        }

        var token = audit_token_t()
        guard MacintizeGetXPCAuditToken(connection, &token) else {
            return false
        }

        let tokenData = withUnsafeBytes(of: &token) { Data($0) }
        var guestCode: SecCode?
        let attributes: [CFString: Any] = [
            kSecGuestAttributeAudit: tokenData
        ]

        guard SecCodeCopyGuestWithAttributes(nil, attributes as CFDictionary, [], &guestCode) == errSecSuccess,
              let guestCode
        else {
            return false
        }

        let requirementString = """
        anchor apple generic and identifier "\(expectedBundleID)" and certificate leaf[subject.OU] = "\(teamID)"
        """
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(requirementString as CFString, [], &requirement) == errSecSuccess,
              let requirement
        else {
            return false
        }

        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures)
        var error: Unmanaged<CFError>?
        let status = SecCodeCheckValidityWithErrors(guestCode, flags, requirement, &error)
        return status == errSecSuccess
    }

    /// Reads embedded code-signing entitlements from an app bundle using Security.framework (no subprocess).
    public static func readEntitlements(at appURL: URL) -> [String: Any] {
        var staticCode: SecStaticCode?
        guard SecStaticCodeCreateWithPath(appURL as CFURL, [], &staticCode) == errSecSuccess,
              let staticCode
        else {
            return [:]
        }

        var infoCF: CFDictionary?
        guard SecCodeCopySigningInformation(
            staticCode,
            SecCSFlags(rawValue: kSecCSSigningInformation),
            &infoCF
        ) == errSecSuccess,
              let info = infoCF as? [String: Any],
              let entitlements = info[kSecCodeInfoEntitlementsDict as String] as? [String: Any]
        else {
            return [:]
        }

        return entitlements
    }
}

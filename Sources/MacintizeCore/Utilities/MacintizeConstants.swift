import Foundation

public enum MacintizeConstants {
    public static let appName = "macintize"
    public static let version = "3.2.0-beta.2"
    public static var isPrereleaseBuild: Bool { version.contains("-") }
    public static let bundleID = "com.margun.macintize"
    public static let finderExtensionBundleID = "com.margun.macintize.finder-extension"
    public static let helperBundleID = "com.margun.macintize.helper"
    public static let helperPlistName = "com.margun.macintize.helper.plist"
    public static let privilegedRunnerName = "com.margun.macintize.privileged-runner"
    public static let sentinelBundleID = "com.margun.macintize.sentinel"
    public static let sentinelPlistName = "com.margun.macintize.sentinel.plist"
    public static let brewAutoUpdateLabel = "com.margun.macintize.brew-autoupdate"
    public static let cliName = "macintize"
    public static let cliSymlinkPath = "/usr/local/bin/macintize"
    public static let urlScheme = "macintize"
    public static let repositoryURL = URL(string: "https://github.com/marinegundoctor/macintize")!
    public static let userGuideURL = URL(string: "https://github.com/marinegundoctor/macintize/blob/main/docs/USER_GUIDE.md")!
    public static let issuesURL = URL(string: "https://github.com/marinegundoctor/macintize/issues")!

    /// Automatically derived from the running binary's Apple-anchored signature (works in both
    /// `macintize.app` and `MacintizeHelper`), or `nil` on local ad-hoc builds.
    public static let expectedTeamID: String? = {
        if let signedTeamID = CodeSignatureVerifier.currentProcessAppleSignedTeamID() {
            return signedTeamID
        }
        #if MACINTIZE_DEVELOPER_ID
        if let team = Bundle.main.object(forInfoDictionaryKey: "MacintizeTeamID") as? String,
           !team.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return team.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        #endif
        return nil
    }()
}

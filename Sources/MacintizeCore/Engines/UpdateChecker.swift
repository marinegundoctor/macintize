import Foundation

public struct AppReleaseInfo: Codable, Sendable, Equatable {
    public let version: String
    public let tagName: String
    public let title: String
    public let releaseNotes: String
    public let htmlURL: URL
    public let dmgDownloadURL: URL?
    public let publishedAt: Date?

    public init(
        version: String,
        tagName: String,
        title: String,
        releaseNotes: String,
        htmlURL: URL,
        dmgDownloadURL: URL?,
        publishedAt: Date?
    ) {
        self.version = version
        self.tagName = tagName
        self.title = title
        self.releaseNotes = releaseNotes
        self.htmlURL = htmlURL
        self.dmgDownloadURL = dmgDownloadURL
        self.publishedAt = publishedAt
    }
}

public enum UpdateCheckOutcome: Sendable, Equatable {
    case updateAvailable(AppReleaseInfo)
    case upToDate(currentVersion: String, latestVersion: String)
}

public enum UpdateCheckerError: LocalizedError, Sendable {
    case invalidResponse
    case httpStatus(Int)
    case missingReleaseMetadata

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Could not read GitHub Releases response."
        case let .httpStatus(code):
            return code == 403
                ? "GitHub API rate limit reached. Try again later."
                : "GitHub Releases returned HTTP \(code)."
        case .missingReleaseMetadata:
            return "Latest release metadata was incomplete."
        }
    }
}

/// Zero-dependency, opt-in GitHub Releases update checker.
/// Never sends telemetry or contacts the network unless explicitly opted in or triggered manually.
public enum UpdateChecker {
    public static let latestReleaseAPIURL = URL(
        string: "https://api.github.com/repos/marinegundoctor/macintize/releases/latest"
    )!

    public static func normalizedVersion(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            return String(trimmed.dropFirst())
        }
        return trimmed
    }

    public static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = parseVersionComponents(candidate)
        let rhs = parseVersionComponents(current)
        let maxCount = max(lhs.count, rhs.count)
        for i in 0..<maxCount {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            if a != b {
                return a > b
            }
        }
        return false
    }

    public static func fetchLatestRelease(
        currentVersion: String = MacintizeConstants.version,
        apiURL: URL = latestReleaseAPIURL
    ) async throws -> UpdateCheckOutcome {
        var lastError: Error = UpdateCheckerError.invalidResponse

        // Retry once on transient 5xx responses before falling back to the unthrottled HTML redirect.
        for attempt in 0..<2 {
            do {
                return try await fetchFromGitHubAPI(currentVersion: currentVersion, apiURL: apiURL)
            } catch let error as UpdateCheckerError {
                lastError = error
                if case let .httpStatus(code) = error, (500..<600).contains(code), attempt == 0 {
                    try? await Task.sleep(for: .milliseconds(700))
                    continue
                }
                if case let .httpStatus(code) = error, code == 403 || code == 429 || (500..<600).contains(code) {
                    if let fallback = try? await fetchFromReleasesRedirect(currentVersion: currentVersion) {
                        return fallback
                    }
                }
                throw error
            } catch {
                lastError = error
                if attempt == 0 {
                    try? await Task.sleep(for: .milliseconds(700))
                    continue
                }
                if let fallback = try? await fetchFromReleasesRedirect(currentVersion: currentVersion) {
                    return fallback
                }
                throw error
            }
        }
        throw lastError
    }

    private static func fetchFromGitHubAPI(
        currentVersion: String,
        apiURL: URL
    ) async throws -> UpdateCheckOutcome {
        var request = URLRequest(url: apiURL)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("macintize/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw UpdateCheckerError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw UpdateCheckerError.httpStatus(http.statusCode)
        }

        let decoded = try JSONDecoder().decode(GitHubReleasePayload.self, from: data)
        let latestVersion = normalizedVersion(decoded.tagName)
        guard !latestVersion.isEmpty, let htmlURL = URL(string: decoded.htmlURL) else {
            throw UpdateCheckerError.missingReleaseMetadata
        }

        if isVersion(latestVersion, newerThan: currentVersion) {
            let dmgURL = decoded.assets
                .first(where: { $0.name.lowercased().hasSuffix(".dmg") })
                .flatMap { URL(string: $0.browserDownloadURL) }
            let publishedDate = decoded.publishedAt.flatMap { ISO8601DateFormatter().date(from: $0) }
            let info = AppReleaseInfo(
                version: latestVersion,
                tagName: decoded.tagName,
                title: decoded.name.isEmpty ? "macintize \(decoded.tagName)" : decoded.name,
                releaseNotes: decoded.body,
                htmlURL: htmlURL,
                dmgDownloadURL: dmgURL,
                publishedAt: publishedDate
            )
            return .updateAvailable(info)
        }

        return .upToDate(currentVersion: normalizedVersion(currentVersion), latestVersion: latestVersion)
    }

    /// Fallback when api.github.com hits rate limits or transient 5xx timeouts:
    /// resolves the unthrottled `releases/latest` redirect to `/releases/tag/vX.Y.Z`.
    private static func fetchFromReleasesRedirect(currentVersion: String) async throws -> UpdateCheckOutcome {
        guard let latestWebURL = URL(string: "https://github.com/marinegundoctor/macintize/releases/latest") else {
            throw UpdateCheckerError.invalidResponse
        }
        var request = URLRequest(url: latestWebURL)
        request.httpMethod = "HEAD"
        request.timeoutInterval = 12
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("macintize/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let (_, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<400).contains(http.statusCode),
              let finalURL = http.url else {
            throw UpdateCheckerError.invalidResponse
        }
        let pathParts = finalURL.pathComponents
        guard let tagIdx = pathParts.firstIndex(of: "tag"), tagIdx + 1 < pathParts.count else {
            throw UpdateCheckerError.missingReleaseMetadata
        }
        let tagName = pathParts[tagIdx + 1]
        let latestVersion = normalizedVersion(tagName)
        guard !latestVersion.isEmpty else {
            throw UpdateCheckerError.missingReleaseMetadata
        }

        if isVersion(latestVersion, newerThan: currentVersion) {
            let dmgURL = URL(string: "https://github.com/marinegundoctor/macintize/releases/download/\(tagName)/macintize-\(latestVersion)-arm64.dmg")
            let info = AppReleaseInfo(
                version: latestVersion,
                tagName: tagName,
                title: "macintize \(tagName)",
                releaseNotes: "A new release (\(tagName)) is available on GitHub. Open GitHub Releases to read the full changelog.",
                htmlURL: finalURL,
                dmgDownloadURL: dmgURL,
                publishedAt: nil
            )
            return .updateAvailable(info)
        }

        return .upToDate(currentVersion: normalizedVersion(currentVersion), latestVersion: latestVersion)
    }

    private static func parseVersionComponents(_ raw: String) -> [Int] {
        let cleaned = normalizedVersion(raw)
        let core = cleaned.split(separator: "-", maxSplits: 1).first.map(String.init) ?? cleaned
        return core.split(separator: ".").map { Int($0) ?? 0 }
    }
}

/// Policy governing the optional 30-day reminder sheet prompting users to opt in to update checks.
public enum UpdatePromptPolicy {
    public static let defaultSnoozeInterval: TimeInterval = 30 * 86_400

    public static func shouldShowReminder(
        autoCheckEnabled: Bool,
        suppressForever: Bool,
        remindAfterTimestamp: TimeInterval,
        now: Date = Date()
    ) -> Bool {
        if autoCheckEnabled || suppressForever {
            return false
        }
        if remindAfterTimestamp <= 0 {
            return true
        }
        return now.timeIntervalSince1970 >= remindAfterTimestamp
    }
}

private struct GitHubReleasePayload: Decodable {
    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: String

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    let tagName: String
    let name: String
    let body: String
    let htmlURL: String
    let publishedAt: String?
    let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case assets
    }
}

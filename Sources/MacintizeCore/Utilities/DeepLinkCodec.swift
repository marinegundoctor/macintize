import Foundation

public enum DeepLinkAction: Equatable, Sendable {
    case inspectApp(path: URL, source: String?)
    case openSection(name: String)
}

/// Strictly validates and percent-encodes `macintize://` URLs via `URLComponents`.
/// Intentionally supports only read/navigation actions — never destructive mutations.
public enum DeepLinkCodec {
    public static let inspectHost = "inspect"
    public static let sectionHost = "section"

    public static func inspectURL(forAppAt url: URL, source: String? = nil) -> URL? {
        var components = URLComponents()
        components.scheme = MacintizeConstants.urlScheme
        components.host = inspectHost
        var items = [URLQueryItem(name: "path", value: url.path)]
        if let source, !source.isEmpty {
            items.append(URLQueryItem(name: "source", value: source))
        }
        components.queryItems = items
        return components.url
    }

    public static func sectionURL(named name: String) -> URL? {
        var components = URLComponents()
        components.scheme = MacintizeConstants.urlScheme
        components.host = sectionHost
        components.queryItems = [URLQueryItem(name: "name", value: name)]
        return components.url
    }

    public static func parse(_ url: URL) -> DeepLinkAction? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == MacintizeConstants.urlScheme,
              let host = components.host?.lowercased()
        else {
            return nil
        }

        let queryItems = components.queryItems ?? []

        switch host {
        case inspectHost:
            guard let pathValue = queryItems.first(where: { $0.name == "path" })?.value,
                  !pathValue.isEmpty,
                  pathValue.hasPrefix("/")
            else {
                return nil
            }
            let source = queryItems.first(where: { $0.name == "source" })?.value
            return .inspectApp(path: URL(fileURLWithPath: pathValue), source: source)

        case sectionHost:
            guard let name = queryItems.first(where: { $0.name == "name" })?.value,
                  !name.isEmpty
            else {
                return nil
            }
            return .openSection(name: name.lowercased())

        default:
            return nil
        }
    }
}

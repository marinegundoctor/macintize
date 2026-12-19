import AppKit
import FinderSync
import Foundation

final class FinderSyncExtension: FIFinderSync {
    override init() {
        super.init()
        var urls: Set<URL> = [URL(fileURLWithPath: "/Applications", isDirectory: true)]
        let userApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        urls.insert(userApps)
        FIFinderSyncController.default().directoryURLs = urls
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu {
        let menu = NSMenu(title: "")
        guard menuKind == .contextualMenuForItems,
              let selected = FIFinderSyncController.default().selectedItemURLs(),
              selected.contains(where: { $0.pathExtension.lowercased() == "app" })
        else {
            return menu
        }

        let item = NSMenuItem(
            title: "Uninstall with macintize",
            action: #selector(uninstallSelected(_:)),
            keyEquivalent: ""
        )
        menu.addItem(item)
        return menu
    }

    @objc private func uninstallSelected(_ sender: Any?) {
        guard let selected = FIFinderSyncController.default().selectedItemURLs() else {
            return
        }
        for url in selected where url.pathExtension.lowercased() == "app" {
            var components = URLComponents()
            components.scheme = "macintize"
            components.host = "inspect"
            components.queryItems = [
                URLQueryItem(name: "path", value: url.path),
                URLQueryItem(name: "source", value: "finder")
            ]
            if let deepLink = components.url {
                NSWorkspace.shared.open(deepLink)
            }
        }
    }
}

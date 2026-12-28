import AppKit
import FinderSync
import Foundation

final class FinderSyncExtension: FIFinderSync {
    override init() {
        super.init()
        // Watch `/` so APFS firmlinked `/Applications` and real `~/Applications` both match
        // inside a sandboxed Finder Sync extension; `menu(for:)` still filters strictly to `.app` bundles.
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/", isDirectory: true)]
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
        if let icon = Self.menuIcon() {
            item.image = icon
        }
        menu.addItem(item)
        return menu
    }

    private static func menuIcon() -> NSImage? {
        // Enclosing macintize.app is 3 levels above Contents/PlugIns/MacintizeFinderExtension.appex
        let hostAppURL = Bundle.main.bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let rawIcon = NSWorkspace.shared.icon(forFile: hostAppURL.path)
        guard let copy = rawIcon.copy() as? NSImage else { return nil }
        copy.size = NSSize(width: 16, height: 16)
        copy.isTemplate = false
        return copy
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

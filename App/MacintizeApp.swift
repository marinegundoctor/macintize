import AppKit
import MacintizeCore
import SwiftUI

@main
struct MacintizeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppViewModel.shared

    var body: some Scene {
        WindowGroup("macintize") {
            ContentView(model: model)
                .frame(minWidth: 960, minHeight: 620)
                .task {
                    await model.bootstrap()
                }
                .onOpenURL { url in
                    model.handleDeepLink(url)
                }
        }
        .windowStyle(.automatic)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Refresh Applications") {
                    Task { await model.refreshApps() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }

        Settings {
            SettingsView(model: model)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = self
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        Task { @MainActor in
            for url in urls {
                if url.isFileURL && url.pathExtension.lowercased() == "app" {
                    AppViewModel.shared.inspectExternalApp(at: url)
                } else {
                    AppViewModel.shared.handleDeepLink(url)
                }
            }
        }
    }

    @objc func handleUninstallService(
        _ pasteboard: NSPasteboard,
        userData: NSString,
        error: AutoreleasingUnsafeMutablePointer<NSString>
    ) {
        guard let urls = pasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL] else {
            return
        }

        Task { @MainActor in
            for url in urls where url.pathExtension.lowercased() == "app" {
                AppViewModel.shared.inspectExternalApp(at: url)
            }
        }
    }
}

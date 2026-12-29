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
                .frame(minWidth: 1080, minHeight: 660)
                .task {
                    await model.bootstrap()
                }
                .onOpenURL { url in
                    model.handleDeepLink(url)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    Task { await model.refreshDoctor() }
                }
        }
        .windowStyle(.automatic)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .appInfo) {
                Divider()
                Button("What's New in macintize…") {
                    model.openWhatsNew()
                }
                Button(model.isCheckingForUpdates ? "Checking for Updates…" : "Check for Updates…") {
                    Task { await model.checkForUpdates(manual: true) }
                }
                .disabled(model.isCheckingForUpdates)
            }
            CommandGroup(replacing: .newItem) {
                Button("Refresh Applications") {
                    Task { await model.refreshApps() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
            CommandGroup(after: .sidebar) {
                Divider()
                Button("Summary") { model.selectedSection = .statistics }
                    .keyboardShortcut("1", modifiers: .command)
                Divider()
                Button("Applications") { model.selectedSection = .applications }
                    .keyboardShortcut("2", modifiers: .command)
                Button("Homebrew Apps") { model.selectedSection = .homebrew }
                    .keyboardShortcut("3", modifiers: .command)
                Button("Disk Space") { model.selectedSection = .diskSpace }
                    .keyboardShortcut("4", modifiers: .command)
                Button("Orphaned Files") { model.selectedSection = .orphans }
                    .keyboardShortcut("5", modifiers: .command)
                Button("Universal Thinner") { model.selectedSection = .thinner }
                    .keyboardShortcut("6", modifiers: .command)
                Button("Developer Caches") { model.selectedSection = .devCaches }
                    .keyboardShortcut("7", modifiers: .command)
                Button("Launch Services") { model.selectedSection = .launchServices }
                    .keyboardShortcut("8", modifiers: .command)
                Button("Installer Receipts") { model.selectedSection = .receipts }
                    .keyboardShortcut("9", modifiers: .command)
                Button("Undo History") { model.selectedSection = .undoHistory }
                    .keyboardShortcut("0", modifiers: .command)
                if model.showGrooperTab {
                    Divider()
                    Button("Grooper (Tab Groups & Bookmarks)") { model.selectedSection = .grooper }
                        .keyboardShortcut("g", modifiers: [.command, .option])
                }
                Divider()
                Button("Settings") { model.selectedSection = .settings }
            }
            CommandGroup(replacing: .help) {
                Button("macintize Help") {
                    model.showHelpCenter = true
                }
                .keyboardShortcut("?", modifiers: .command)
                Button("Online User Guide & Screenshots (GitHub) ↗") {
                    NSWorkspace.shared.open(MacintizeConstants.userGuideURL)
                }
                Divider()
                Button("Activity & Diagnostic Log…") {
                    model.refreshDiagnosticLog()
                    model.showDiagnosticLog = true
                }
                .keyboardShortcut("l", modifiers: [.command, .option])
                Divider()
                Button("What's New in macintize…") {
                    model.openWhatsNew()
                }
                Button("Permissions Setup Wizard…") {
                    model.openOnboardingWizard()
                }
                Button("Start Guided Tour") {
                    model.startGuidedTour()
                }
                Divider()
                Button("Report an Issue on GitHub ↗") {
                    NSWorkspace.shared.open(MacintizeConstants.issuesURL)
                }
            }
        }

        Settings {
            SettingsView(model: model, embeddedInMainWindow: false)
        }
        .windowResizability(.contentMinSize)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = self
        NSWindow.allowsAutomaticWindowTabbing = false
        NSSetUncaughtExceptionHandler { exception in
            DiagnosticLogger.shared.recordUncaughtException(
                name: exception.name.rawValue,
                reason: exception.reason,
                callStack: exception.callStackSymbols
            )
        }
        DiagnosticLogger.shared.recordSessionStart(
            appVersion: MacintizeConstants.version,
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: MachOThinner.nativeArchitecture().displayName
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        DiagnosticLogger.shared.recordCleanShutdown()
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

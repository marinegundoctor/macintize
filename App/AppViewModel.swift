import AppKit
import Foundation
import MacintizeCore
import Observation
import ServiceManagement
import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case applications = "Applications"
    case orphans = "Orphaned Files"
    case thinner = "Universal Thinner"
    case devCaches = "Developer Caches"
    case launchServices = "Launch Services"
    case receipts = "Installer Receipts"
    case homebrew = "Homebrew"
    case undoHistory = "Undo History"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .applications: return "square.grid.2x2"
        case .orphans: return "sparkles"
        case .thinner: return "cpu"
        case .devCaches: return "hammer"
        case .launchServices: return "bolt.circle"
        case .receipts: return "shippingbox"
        case .homebrew: return "mug"
        case .undoHistory: return "arrow.uturn.backward.circle"
        }
    }
}

enum AppFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case universal = "Universal"
    case intel = "Intel"
    case homebrew = "Homebrew"
    case appStore = "App Store"

    var id: String { rawValue }
}

enum AppSort: String, CaseIterable, Identifiable {
    case name = "Name"
    case size = "Size"
    case architecture = "Architecture"

    var id: String { rawValue }
}

@MainActor
@Observable
final class AppViewModel {
    static let shared = AppViewModel()

    var selectedSection: SidebarSection = .applications
    var statusBanner: (message: String, isError: Bool)?

    // Applications
    var apps: [InstalledApp] = []
    var isLoadingApps = false
    var appSearchText = ""
    var appFilter: AppFilter = .all
    var appSort: AppSort = .name
    var showGridView = false
    var selectedApp: InstalledApp?
    var relatedArtifacts: [RelatedArtifact] = []
    var selectedArtifactIDs: Set<String> = []
    var isInspecting = false
    var sensitivity: ScanSensitivity = .strict

    // Orphans
    var orphans: [OrphanItem] = []
    var selectedOrphanIDs: Set<String> = []
    var isScanningOrphans = false

    // Thinner
    var thinnerReports: [String: ThinningReport] = [:]
    var isThinning = false
    var resignAfterThin = false

    // Dev caches
    var devCaches: [DevCacheItem] = []
    var selectedCacheIDs: Set<String> = []
    var isScanningCaches = false

    // Launch services
    var launchServices: [LaunchServiceItem] = []
    var showBrokenServicesOnly = false
    var isScanningServices = false

    // Installer receipts
    var receipts: [PackageReceipt] = []
    var isScanningReceipts = false
    var inspectedReceipt: PackageReceipt?
    var inspectedReceiptFiles: [String] = []

    // Homebrew
    var brewPackages: [BrewPackage] = []
    var brewOutdatedOnly = false
    var isLoadingBrew = false
    var brewAutoUpdateEnabled = false

    // Undo history
    var undoLedger: [TrashBatchRecord] = []

    // Diagnostics & Settings
    var doctorReport: DoctorReport?
    var sentinelEnabled = false

    var filteredApps: [InstalledApp] {
        var list = apps
        if !appSearchText.trimmingCharacters(in: .whitespaces).isEmpty {
            let q = appSearchText.lowercased()
            list = list.filter {
                $0.name.lowercased().contains(q) || $0.bundleIdentifier.lowercased().contains(q)
            }
        }
        switch appFilter {
        case .all: break
        case .universal: list = list.filter { $0.architecture == .universal }
        case .intel: list = list.filter { $0.architecture == .x86_64 }
        case .homebrew: list = list.filter { $0.source == .homebrew }
        case .appStore: list = list.filter { $0.source == .appStore }
        }
        switch appSort {
        case .name:
            list.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .size:
            list.sort { $0.sizeBytes > $1.sizeBytes }
        case .architecture:
            list.sort { $0.architecture.displayName < $1.architecture.displayName }
        }
        return list
    }

    var universalApps: [InstalledApp] {
        apps.filter { $0.architecture == .universal }.sorted { $0.sizeBytes > $1.sizeBytes }
    }

    var filteredLaunchServices: [LaunchServiceItem] {
        showBrokenServicesOnly ? launchServices.filter(\.isExecutableMissing) : launchServices
    }

    var filteredBrewPackages: [BrewPackage] {
        brewOutdatedOnly ? brewPackages.filter(\.isOutdated) : brewPackages
    }

    var selectedArtifactsSize: Int64 {
        relatedArtifacts.filter { selectedArtifactIDs.contains($0.id) }.reduce(0) { $0 + $1.sizeBytes }
    }

    func bootstrap() async {
        SystemPaths.cleanupStaleTempDirectories()
        reloadUndoLedger()
        brewAutoUpdateEnabled = HomebrewEngine.isAutoUpdateEnabled()
        sentinelEnabled = (SMAppService.agent(plistName: MacintizeConstants.sentinelPlistName).status == .enabled)
        await refreshApps()
        await refreshDoctor()
    }

    func setStatus(_ message: String, isError: Bool = false) {
        statusBanner = (message, isError)
    }

    func refreshApps() async {
        isLoadingApps = true
        defer { isLoadingApps = false }
        apps = await AppInventoryScanner.scanInstalledApps()
        if let selectedApp, let updated = apps.first(where: { $0.id == selectedApp.id }) {
            self.selectedApp = updated
        }
    }

    func inspectApp(_ app: InstalledApp) {
        selectedSection = .applications
        selectedApp = app
        isInspecting = true
        let currentSensitivity = sensitivity
        Task {
            let items = await Task.detached(priority: .userInitiated) {
                RelatedFilesEngine.findRelatedArtifacts(for: app, sensitivity: currentSensitivity)
            }.value
            if self.selectedApp?.id == app.id {
                self.relatedArtifacts = items
                self.selectedArtifactIDs = Set(items.filter(\.isSelectedByDefault).map(\.id))
                self.isInspecting = false
            }
        }
    }

    func inspectExternalApp(at url: URL) {
        guard let app = AppInventoryScanner.inspectApp(at: url) else {
            setStatus("Could not inspect \(url.lastPathComponent).", isError: true)
            return
        }
        inspectApp(app)
    }

    func handleDeepLink(_ url: URL) {
        guard let action = DeepLinkCodec.parse(url) else { return }
        switch action {
        case let .inspectApp(path, _):
            inspectExternalApp(at: path)
        case let .openSection(name):
            if let match = SidebarSection.allCases.first(where: { $0.rawValue.lowercased().contains(name) }) {
                selectedSection = match
            }
        }
    }

    func trashSelectedArtifacts() async {
        guard let app = selectedApp else { return }
        let urls = relatedArtifacts.filter { selectedArtifactIDs.contains($0.id) }.map(\.url)
        guard !urls.isEmpty else { return }

        await TrashAndUndoEngine.terminateAppIfRunning(bundleIdentifier: app.bundleIdentifier)
        let result = await TrashAndUndoEngine.trash(urls: urls, label: app.name)
        reloadUndoLedger()

        if result.movedCount > 0 {
            NSSound.beep()
            setStatus("Moved \(result.movedCount) item(s) for \(app.name) to Trash.", isError: !result.failedMessages.isEmpty)
            await refreshApps()
            selectedApp = nil
            relatedArtifacts = []
            selectedArtifactIDs = []
        } else {
            setStatus(result.failedMessages.joined(separator: " "), isError: true)
        }
    }

    func scanOrphans() async {
        isScanningOrphans = true
        defer { isScanningOrphans = false }
        orphans = await OrphanScanner.scanOrphans()
        selectedOrphanIDs = []
        setStatus("Found \(orphans.count) orphaned item(s).")
    }

    func trashSelectedOrphans() async {
        let urls = orphans.filter { selectedOrphanIDs.contains($0.id) }.map(\.url)
        guard !urls.isEmpty else { return }
        let result = await TrashAndUndoEngine.trash(urls: urls, label: "orphans")
        reloadUndoLedger()
        setStatus("Moved \(result.movedCount) orphaned item(s) to Trash.", isError: !result.failedMessages.isEmpty)
        await scanOrphans()
    }

    func dryRunThin(_ app: InstalledApp) async {
        isThinning = true
        defer { isThinning = false }
        let targetArch = MachOThinner.nativeArchitecture()
        let report = try? await Task.detached(priority: .userInitiated) {
            try MachOThinner.thinBundle(at: app.bundleURL, keepArchitecture: targetArch, dryRun: true, resignAdHoc: false)
        }.value
        if let report {
            thinnerReports[app.id] = report
            setStatus("Dry run for \(app.name): estimated savings \(Formatting.byteString(report.bytesSaved)).")
        }
    }

    func thinApp(_ app: InstalledApp) async {
        isThinning = true
        defer { isThinning = false }
        let targetArch = MachOThinner.nativeArchitecture()
        let resign = resignAfterThin
        let needsElevation = !FileManager.default.isWritableFile(atPath: app.bundleURL.path)

        if needsElevation {
            do {
                let response = try await PrivilegeBroker.shared.execute(
                    .thinMachOBundle(bundlePath: app.bundleURL.path, targetArch: targetArch.rawValue, resignAdHoc: resign)
                )
                setStatus(response.message, isError: !response.succeeded)
            } catch {
                setStatus(error.localizedDescription, isError: true)
            }
        } else {
            do {
                let report = try await Task.detached(priority: .userInitiated) {
                    try MachOThinner.thinBundle(at: app.bundleURL, keepArchitecture: targetArch, dryRun: false, resignAdHoc: resign)
                }.value
                thinnerReports[app.id] = report
                setStatus("Thinned \(app.name): saved \(Formatting.byteString(report.bytesSaved)).", isError: !report.failedBinaries.isEmpty)
            } catch {
                setStatus(error.localizedDescription, isError: true)
            }
        }
        await refreshApps()
    }

    func scanDevCaches() async {
        isScanningCaches = true
        defer { isScanningCaches = false }
        devCaches = await DevCachesEngine.scan()
        selectedCacheIDs = []
    }

    func trashSelectedCaches() async {
        let urls = devCaches.filter { selectedCacheIDs.contains($0.id) }.map(\.url)
        guard !urls.isEmpty else { return }
        let result = await TrashAndUndoEngine.trash(urls: urls, label: "dev-caches")
        reloadUndoLedger()
        setStatus("Moved \(result.movedCount) cache folder(s) to Trash.", isError: !result.failedMessages.isEmpty)
        await scanDevCaches()
    }

    func scanLaunchServices() async {
        isScanningServices = true
        defer { isScanningServices = false }
        launchServices = await LaunchServicesEngine.scan()
    }

    func removeLaunchService(_ item: LaunchServiceItem) async {
        let result = await LaunchServicesEngine.unloadAndTrash(item)
        reloadUndoLedger()
        setStatus(result.movedCount > 0 ? "Removed \(item.label)." : result.failedMessages.joined(separator: " "), isError: result.movedCount == 0)
        await scanLaunchServices()
    }

    func scanReceipts() async {
        isScanningReceipts = true
        defer { isScanningReceipts = false }
        receipts = await PackageReceiptsEngine.listThirdPartyReceipts()
    }

    func inspectReceipt(_ receipt: PackageReceipt) async {
        inspectedReceipt = receipt
        inspectedReceiptFiles = await PackageReceiptsEngine.listFiles(for: receipt.packageID)
    }

    func forgetReceipt(_ receipt: PackageReceipt) async {
        do {
            let response = try await PackageReceiptsEngine.forget(packageID: receipt.packageID)
            setStatus(response.message, isError: !response.succeeded)
            await scanReceipts()
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    func loadBrewPackages() async {
        isLoadingBrew = true
        defer { isLoadingBrew = false }
        brewPackages = await HomebrewEngine.listInstalledPackages()
        brewAutoUpdateEnabled = HomebrewEngine.isAutoUpdateEnabled()
    }

    func upgradeBrewPackage(_ pkg: BrewPackage) async {
        isLoadingBrew = true
        defer { isLoadingBrew = false }
        do {
            let result = try await HomebrewEngine.upgrade(pkg)
            setStatus(result.succeeded ? "Upgraded \(pkg.name)." : result.stderr, isError: !result.succeeded)
            await loadBrewPackages()
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    func uninstallBrewPackage(_ pkg: BrewPackage) async {
        isLoadingBrew = true
        defer { isLoadingBrew = false }
        do {
            let result = try await HomebrewEngine.uninstall(pkg)
            setStatus(result.succeeded ? "Uninstalled \(pkg.name)." : result.stderr, isError: !result.succeeded)
            await loadBrewPackages()
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    func runBrewCleanup() async {
        isLoadingBrew = true
        defer { isLoadingBrew = false }
        do {
            let result = try await HomebrewEngine.runCleanup()
            setStatus(result.succeeded ? "Homebrew cleanup complete." : result.stderr, isError: !result.succeeded)
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    func toggleBrewAutoUpdate(_ enabled: Bool) async {
        do {
            try await HomebrewEngine.setAutoUpdateEnabled(enabled)
            brewAutoUpdateEnabled = enabled
            setStatus(enabled ? "Enabled daily Homebrew auto-update agent." : "Disabled Homebrew auto-update agent.")
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
    }

    func reloadUndoLedger() {
        undoLedger = TrashAndUndoEngine.loadLedger()
    }

    func restoreBatch(_ batch: TrashBatchRecord) async {
        let outcome = await TrashAndUndoEngine.restore(batch: batch)
        reloadUndoLedger()
        setStatus(
            "Restored \(outcome.restoredCount) item(s) from '\(batch.label)'.",
            isError: !outcome.failures.isEmpty
        )
        await refreshApps()
    }

    func refreshDoctor() async {
        doctorReport = await DoctorEngine.runDiagnostics()
    }

    func toggleSentinel(_ enabled: Bool) {
        let service = SMAppService.agent(plistName: MacintizeConstants.sentinelPlistName)
        do {
            if enabled {
                try service.register()
                setStatus("Trash watcher enabled.")
            } else {
                try service.unregister()
                setStatus("Trash watcher disabled.")
            }
        } catch {
            setStatus("Could not update Trash watcher: \(error.localizedDescription)", isError: true)
        }
        sentinelEnabled = (service.status == .enabled)
    }

    func toggleCLISymlink(install: Bool) async {
        do {
            if install {
                let cliPath = Bundle.main.bundleURL
                    .appendingPathComponent("Contents/Helpers/\(MacintizeConstants.cliName)").path
                let response = try await PrivilegeBroker.shared.execute(
                    .installCLISymlink(executablePath: cliPath, symlinkPath: MacintizeConstants.cliSymlinkPath)
                )
                setStatus(response.message, isError: !response.succeeded)
            } else {
                let response = try await PrivilegeBroker.shared.execute(
                    .removeCLISymlink(symlinkPath: MacintizeConstants.cliSymlinkPath)
                )
                setStatus(response.message, isError: !response.succeeded)
            }
        } catch {
            setStatus(error.localizedDescription, isError: true)
        }
        await refreshDoctor()
    }
}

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
    case statistics = "Statistics"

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
        case .statistics: return "chart.bar.xaxis"
        }
    }
}

enum AppFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case universal = "Universal"
    case appleSilicon = "Apple Silicon"
    case intel = "Intel"
    case appStore = "App Store"
    case homebrew = "Homebrew"
    case direct = "Direct"
    case running = "Running"
    case notRunning = "Not Running"

    var id: String { rawValue }
}

enum AppSort: String, CaseIterable, Identifiable {
    case name = "Name"
    case size = "Size"
    case architecture = "Architecture"

    var id: String { rawValue }
}

struct StatusBanner: Equatable {
    let message: String
    let isError: Bool
    let section: SidebarSection?
}

@MainActor
@Observable
final class AppViewModel {
    static let shared = AppViewModel()

    var selectedSection: SidebarSection = .applications
    var statusBanner: StatusBanner?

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
    private var inspectionTask: Task<Void, Never>?

    // Orphans
    var orphans: [OrphanItem] = []
    var selectedOrphanIDs: Set<String> = []
    var isScanningOrphans = false

    // Thinner
    var thinnerReports: [String: ThinningReport] = [:]
    var selectedThinnerIDs: Set<String> = []
    var isThinning = false
    var isDryRunningAll = false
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

    // Statistics
    var savingsEvents: [SavingsEvent] = []
    var sessionBytesSaved: Int64 = 0

    // Diagnostics & Settings
    var doctorReport: DoctorReport?
    var sentinelEnabled = false

    var savingsSummary: SavingsSummary {
        SavingsHistoryEngine.summarize(savingsEvents)
    }

    var activeBannerForCurrentSection: StatusBanner? {
        guard let statusBanner else { return nil }
        if let section = statusBanner.section, section != selectedSection {
            return nil
        }
        return statusBanner
    }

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
        case .appleSilicon: list = list.filter { $0.architecture == .arm64 }
        case .intel: list = list.filter { $0.architecture == .x86_64 }
        case .appStore: list = list.filter { $0.source == .appStore }
        case .homebrew: list = list.filter { $0.source == .homebrew }
        case .direct: list = list.filter { $0.source == .user }
        case .running: list = list.filter(\.isRunning)
        case .notRunning: list = list.filter { !$0.isRunning }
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

    var selectedThinnerApps: [InstalledApp] {
        universalApps.filter { selectedThinnerIDs.contains($0.id) }
    }

    var projectedSelectedThinSavings: UInt64 {
        selectedThinnerApps.reduce(0) { sum, app in
            sum + (thinnerReports[app.id]?.bytesSaved ?? 0)
        }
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
        reloadSavingsHistory()
        brewAutoUpdateEnabled = HomebrewEngine.isAutoUpdateEnabled()
        sentinelEnabled = (SMAppService.agent(plistName: MacintizeConstants.sentinelPlistName).status == .enabled)
        await refreshApps()
        await refreshDoctor()
    }

    func setStatus(_ message: String, isError: Bool = false, section: SidebarSection? = nil) {
        statusBanner = StatusBanner(message: message, isError: isError, section: section ?? selectedSection)
    }

    func recordSavings(kind: SavingsEventKind, label: String, itemCount: Int, bytesSaved: Int64) {
        guard bytesSaved > 0 || itemCount > 0 else { return }
        SavingsHistoryEngine.record(kind: kind, label: label, itemCount: itemCount, bytesSaved: bytesSaved)
        sessionBytesSaved += max(0, bytesSaved)
        reloadSavingsHistory()
    }

    func reloadSavingsHistory() {
        savingsEvents = SavingsHistoryEngine.loadEvents()
    }

    func clearSavingsHistory() {
        SavingsHistoryEngine.clearHistory()
        sessionBytesSaved = 0
        reloadSavingsHistory()
        setStatus("Cleared historical savings statistics.", section: .statistics)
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
        inspectionTask?.cancel()
        selectedSection = .applications
        selectedApp = app
        relatedArtifacts = []
        selectedArtifactIDs = []
        isInspecting = true

        let currentSensitivity = sensitivity
        inspectionTask = Task {
            let items = await Task.detached(priority: .userInitiated) {
                RelatedFilesEngine.findRelatedArtifacts(for: app, sensitivity: currentSensitivity)
            }.value
            guard !Task.isCancelled else { return }
            if self.selectedApp?.id == app.id {
                self.relatedArtifacts = items
                self.selectedArtifactIDs = Set(items.filter(\.isSelectedByDefault).map(\.id))
                self.isInspecting = false
            }
        }
    }

    func inspectExternalApp(at url: URL) {
        guard let app = AppInventoryScanner.inspectApp(at: url) else {
            setStatus("Could not inspect \(url.lastPathComponent).", isError: true, section: .applications)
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

        if let batch = result.batch {
            recordSavings(kind: .appUninstall, label: app.name, itemCount: batch.items.count, bytesSaved: batch.totalBytes)
        }

        if result.movedCount > 0 {
            NSSound.beep()
            setStatus(
                "Moved \(result.movedCount) item(s) for \(app.name) to Trash.",
                isError: !result.failedMessages.isEmpty,
                section: .applications
            )
            await refreshApps()
            selectedApp = nil
            relatedArtifacts = []
            selectedArtifactIDs = []
        } else {
            setStatus(result.failedMessages.joined(separator: " "), isError: true, section: .applications)
        }
    }

    func scanOrphans() async {
        isScanningOrphans = true
        defer { isScanningOrphans = false }
        orphans = await OrphanScanner.scanOrphans()
        selectedOrphanIDs = []
        setStatus("Found \(orphans.count) orphaned item(s).", section: .orphans)
    }

    func trashSelectedOrphans() async {
        let urls = orphans.filter { selectedOrphanIDs.contains($0.id) }.map(\.url)
        guard !urls.isEmpty else { return }
        let result = await TrashAndUndoEngine.trash(urls: urls, label: "orphans")
        reloadUndoLedger()
        if let batch = result.batch {
            recordSavings(kind: .orphanCleanup, label: "Orphaned Files", itemCount: batch.items.count, bytesSaved: batch.totalBytes)
        }
        setStatus(
            "Moved \(result.movedCount) orphaned item(s) to Trash.",
            isError: !result.failedMessages.isEmpty,
            section: .orphans
        )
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
            if report.bytesSaved > 0 {
                selectedThinnerIDs.insert(app.id)
            } else {
                selectedThinnerIDs.remove(app.id)
            }
            setStatus(
                "Dry run for \(app.name): estimated savings \(Formatting.byteString(report.bytesSaved)).",
                section: .thinner
            )
        }
    }

    func dryRunAllUniversalApps() async {
        let targets = universalApps
        guard !targets.isEmpty else { return }
        isDryRunningAll = true
        defer { isDryRunningAll = false }

        let targetArch = MachOThinner.nativeArchitecture()
        var totalEstimated: UInt64 = 0

        for app in targets {
            let report = try? await Task.detached(priority: .userInitiated) {
                try MachOThinner.thinBundle(at: app.bundleURL, keepArchitecture: targetArch, dryRun: true, resignAdHoc: false)
            }.value
            if let report {
                thinnerReports[app.id] = report
                if report.bytesSaved > 0 {
                    selectedThinnerIDs.insert(app.id)
                    totalEstimated += report.bytesSaved
                } else {
                    selectedThinnerIDs.remove(app.id)
                }
            }
        }

        setStatus(
            "Dry run complete for \(targets.count) app(s): \(Formatting.byteString(totalEstimated)) total projected savings.",
            section: .thinner
        )
    }

    func thinApp(_ app: InstalledApp, refreshAfter: Bool = true) async -> Bool {
        isThinning = true
        defer { isThinning = false }
        let targetArch = MachOThinner.nativeArchitecture()
        let resign = resignAfterThin
        let needsElevation = !FileManager.default.isWritableFile(atPath: app.bundleURL.path)

        var succeeded = false
        if needsElevation {
            do {
                let response = try await PrivilegeBroker.shared.execute(
                    .thinMachOBundle(bundlePath: app.bundleURL.path, targetArch: targetArch.rawValue, resignAdHoc: resign)
                )
                succeeded = response.succeeded
                if response.succeeded && response.bytesSaved > 0 {
                    recordSavings(
                        kind: .binaryThinning,
                        label: app.name,
                        itemCount: 1,
                        bytesSaved: Int64(min(response.bytesSaved, UInt64(Int64.max)))
                    )
                }
                setStatus(response.message, isError: !response.succeeded, section: .thinner)
            } catch {
                setStatus(error.localizedDescription, isError: true, section: .thinner)
            }
        } else {
            do {
                let report = try await Task.detached(priority: .userInitiated) {
                    try MachOThinner.thinBundle(at: app.bundleURL, keepArchitecture: targetArch, dryRun: false, resignAdHoc: resign)
                }.value
                thinnerReports[app.id] = report
                succeeded = report.failedBinaries.isEmpty
                if report.thinnedBinaryCount > 0 && report.bytesSaved > 0 {
                    recordSavings(
                        kind: .binaryThinning,
                        label: app.name,
                        itemCount: report.thinnedBinaryCount,
                        bytesSaved: Int64(min(report.bytesSaved, UInt64(Int64.max)))
                    )
                }
                setStatus(
                    "Thinned \(app.name): saved \(Formatting.byteString(report.bytesSaved)).",
                    isError: !report.failedBinaries.isEmpty,
                    section: .thinner
                )
            } catch {
                setStatus(error.localizedDescription, isError: true, section: .thinner)
            }
        }

        if succeeded {
            selectedThinnerIDs.remove(app.id)
        }
        if refreshAfter {
            await refreshApps()
        }
        return succeeded
    }

    func thinSelectedApps() async {
        let targets = selectedThinnerApps
        guard !targets.isEmpty else { return }

        var successCount = 0
        for app in targets {
            if await thinApp(app, refreshAfter: false) {
                successCount += 1
            }
        }
        await refreshApps()
        setStatus(
            "Batch thinning complete: processed \(successCount) of \(targets.count) app(s).",
            isError: successCount < targets.count,
            section: .thinner
        )
    }

    func unselectAllThinner() {
        selectedThinnerIDs.removeAll()
    }

    func resetThinnerDryRuns() {
        thinnerReports.removeAll()
        selectedThinnerIDs.removeAll()
        setStatus("Cleared all dry-run results.", section: .thinner)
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
        if let batch = result.batch {
            recordSavings(kind: .devCaches, label: "Developer Caches", itemCount: batch.items.count, bytesSaved: batch.totalBytes)
        }
        setStatus(
            "Moved \(result.movedCount) cache folder(s) to Trash.",
            isError: !result.failedMessages.isEmpty,
            section: .devCaches
        )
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
        if let batch = result.batch {
            recordSavings(kind: .launchService, label: item.label, itemCount: batch.items.count, bytesSaved: batch.totalBytes)
        }
        setStatus(
            result.movedCount > 0 ? "Removed \(item.label)." : result.failedMessages.joined(separator: " "),
            isError: result.movedCount == 0,
            section: .launchServices
        )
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
            setStatus(response.message, isError: !response.succeeded, section: .receipts)
            await scanReceipts()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .receipts)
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
            setStatus(result.succeeded ? "Upgraded \(pkg.name)." : result.stderr, isError: !result.succeeded, section: .homebrew)
            await loadBrewPackages()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .homebrew)
        }
    }

    func uninstallBrewPackage(_ pkg: BrewPackage) async {
        isLoadingBrew = true
        defer { isLoadingBrew = false }
        do {
            let result = try await HomebrewEngine.uninstall(pkg)
            setStatus(result.succeeded ? "Uninstalled \(pkg.name)." : result.stderr, isError: !result.succeeded, section: .homebrew)
            await loadBrewPackages()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .homebrew)
        }
    }

    func runBrewCleanup() async {
        isLoadingBrew = true
        defer { isLoadingBrew = false }
        do {
            let result = try await HomebrewEngine.runCleanup()
            setStatus(result.succeeded ? "Homebrew cleanup complete." : result.stderr, isError: !result.succeeded, section: .homebrew)
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .homebrew)
        }
    }

    func toggleBrewAutoUpdate(_ enabled: Bool) async {
        do {
            try await HomebrewEngine.setAutoUpdateEnabled(enabled)
            brewAutoUpdateEnabled = enabled
            setStatus(enabled ? "Enabled daily Homebrew auto-update agent." : "Disabled Homebrew auto-update agent.", section: .homebrew)
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .homebrew)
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
            isError: !outcome.failures.isEmpty,
            section: .undoHistory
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

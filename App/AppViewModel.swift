import AppKit
import Foundation
import MacintizeCore
import Observation
import ServiceManagement
import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case statistics = "Summary"
    case applications = "Applications"
    case diskSpace = "Disk Space"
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
        case .statistics: return "chart.bar.xaxis"
        case .applications: return "square.grid.2x2"
        case .diskSpace: return "chart.pie.fill"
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

enum DiskVisualizerMode: String, CaseIterable, Identifiable {
    case sunburst = "Sunburst"
    case treemap = "Treemap"
    case largestFiles = "Top 50 Files"

    var id: String { rawValue }
}

enum DiskColorScheme: String, CaseIterable, Identifiable {
    case byCategory = "By File Type"
    case byFolder = "By Folder"

    var id: String { rawValue }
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

enum GuidedTourStep: Int, CaseIterable, Identifiable {
    case welcome = 0
    case statistics
    case applications
    case diskSpace
    case orphans
    case thinner
    case systemTools
    case undoHistory
    case permissionsFooter

    var id: Int { rawValue }

    var targetSection: SidebarSection {
        switch self {
        case .welcome, .statistics, .permissionsFooter: return .statistics
        case .applications: return .applications
        case .diskSpace: return .diskSpace
        case .orphans: return .orphans
        case .thinner: return .thinner
        case .systemTools: return .devCaches
        case .undoHistory: return .undoHistory
        }
    }

    var title: String {
        switch self {
        case .welcome: return "Welcome to macintize"
        case .statistics: return "Summary Dashboard"
        case .applications: return "Applications & Match Modes"
        case .diskSpace: return "Disk Space Visualizer"
        case .orphans: return "Orphaned Library Files"
        case .thinner: return "Universal Binary Thinner"
        case .systemTools: return "Developer & System Maintenance"
        case .undoHistory: return "Safe Trash & Undo History"
        case .permissionsFooter: return "Access Status & Settings"
        }
    }

    var icon: String {
        switch self {
        case .welcome: return "sparkles.rectangle.stack"
        case .statistics: return "chart.bar.xaxis"
        case .applications: return "square.grid.2x2"
        case .diskSpace: return "chart.pie.fill"
        case .orphans: return "sparkles"
        case .thinner: return "cpu"
        case .systemTools: return "hammer"
        case .undoHistory: return "arrow.uturn.backward.circle"
        case .permissionsFooter: return "lock.shield"
        }
    }

    var message: String {
        switch self {
        case .welcome:
            return "Everything you need lives in the sidebar and the View menu (⌘1–⌘0). By default, macintize moves files to Trash instead of deleting them permanently so you can always review or undo."
        case .statistics:
            return "Summary is your Home dashboard—tracking disk space reclaimed across Today, 7 Days, 30 Days, and All Time, broken down by category and recent activity. All logs stay strictly local on your Mac."
        case .applications:
            return "Filter by Universal, App Store, Homebrew, or running apps—or drag any .app onto the window. Pick Strict, Balanced, or Deep match mode to control how aggressively related files are discovered."
        case .diskSpace:
            return "Explore storage visually with interactive Sunburst rings, a Squarified Treemap, and a Top 50 Largest Files view. Click folders to drill down, preview with Quick Look, and stage space hogs safely for Trash."
        case .orphans:
            return "Scan user Library folders against your full installed app inventory to find leftovers from uninstalled apps. Use Select All / Select None and the live size readout before moving items to Trash."
        case .thinner:
            return "Strip unused Intel architecture slices from Universal apps on Apple Silicon. Run Dry Run (or Dry Run All) first to unlock multi-select checkboxes and review projected savings before thinning."
        case .systemTools:
            return "Clean build caches in Developer Caches (⌘6), remove broken Launch Services plists (⌘7), inspect or forget Installer Receipts (⌘8), and manage Homebrew packages and auto-updates (⌘9)."
        case .undoHistory:
            return "Every removal batch is grouped inside ~/.Trash and logged locally for one-click restoration. For security, restoring into system autostart directories like /Library/LaunchDaemons stays manual."
        case .permissionsFooter:
            return "The bottom-left indicator shows Full Disk Access (green) or Limited Access (orange)—click it anytime to open System Settings or reopen the setup wizard. Use Settings (⌘,) for the Trash Watcher (Sentinel), CLI symlink, and Finder Extension."
        }
    }

    var shortcutHint: String? {
        switch self {
        case .welcome: return "View menu: ⌘1–⌘0"
        case .statistics: return "⌘1"
        case .applications: return "⌘2"
        case .diskSpace: return "⌘3"
        case .orphans: return "⌘4"
        case .thinner: return "⌘5"
        case .systemTools: return "⌘6 – ⌘9"
        case .undoHistory: return "⌘0"
        case .permissionsFooter: return "Settings: ⌘,"
        }
    }
}

@MainActor
@Observable
final class AppViewModel {
    static let shared = AppViewModel()

    @ObservationIgnored private let onboardingCompleteKey = "macintize.hasCompletedOnboarding"
    @ObservationIgnored private let pendingTourAfterRestartKey = "macintize.pendingGuidedTourAfterRestart"
    @ObservationIgnored private let guidedTourCompleteKey = "macintize.hasCompletedGuidedTour"
    @ObservationIgnored private let autoCheckUpdatesKey = "macintize.autoCheckUpdates"
    @ObservationIgnored private let skippedUpdateVersionKey = "macintize.skippedUpdateVersion"
    @ObservationIgnored private let lastUpdateCheckKey = "macintize.lastUpdateCheckTimestamp"

    var selectedSection: SidebarSection = .statistics
    var statusBanner: StatusBanner?
    var showOnboardingWizard = false
    var activeTourStep: GuidedTourStep? = nil

    // Updates (strictly opt-in for automatic background checks)
    var autoCheckUpdates: Bool = UserDefaults.standard.bool(forKey: "macintize.autoCheckUpdates")
    var isCheckingForUpdates = false
    var availableUpdate: AppReleaseInfo?
    var showUpdateSheet = false
    var manualUpdateAlertMessage: String?
    var lastUpdateCheckDate: Date? = {
        let ts = UserDefaults.standard.double(forKey: "macintize.lastUpdateCheckTimestamp")
        return ts > 0 ? Date(timeIntervalSince1970: ts) : nil
    }()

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
    var thinningProgressText: String?
    var cancelThinningRequested = false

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

    // Disk Space Visualizer
    var diskScanTargetURL: URL = SystemPaths.homeDirectory
    var diskScanResult: DiskScanResult?
    var diskFocusPath: String?
    var diskVisualizerMode: DiskVisualizerMode = .sunburst
    var diskColorScheme: DiskColorScheme = .byCategory
    var diskHoveredNodeID: String?
    var selectedLargestFileID: String?
    var largestFilesCategoryFilter: DiskFileCategory?
    var largestFilesSearchText = ""
    var selectedDiskItems: [String: Int64] = [:]
    var isScanningDiskSpace = false
    var diskScanProgress: DiskScanProgress?
    @ObservationIgnored private var diskScanTask: Task<Void, Never>?

    // Undo history
    var undoLedger: [TrashBatchRecord] = []

    // Statistics
    var savingsEvents: [SavingsEvent] = []
    var sessionBytesSaved: Int64 = 0

    // Diagnostics & Settings
    var doctorReport: DoctorReport?
    var sentinelEnabled = false

    var diskFocusNode: DiskNode? {
        guard let root = diskScanResult?.root else { return nil }
        guard let focusPath = diskFocusPath else { return root }
        return root.node(atPath: focusPath) ?? root
    }

    var diskBreadcrumbs: [DiskNode] {
        guard let root = diskScanResult?.root, let focus = diskFocusNode else { return [] }
        return root.ancestryChain(to: focus.path)
    }

    var selectedDiskTotalBytes: Int64 {
        selectedDiskItems.values.reduce(0, +)
    }

    func startDiskScan(at url: URL? = nil) {
        diskScanTask?.cancel()
        if let url {
            diskScanTargetURL = URL(fileURLWithPath: PathSafetyPolicy.normalizePath(url.path), isDirectory: true)
        }
        let target = diskScanTargetURL
        isScanningDiskSpace = true
        diskScanProgress = DiskScanProgress(scannedFiles: 0, scannedDirectories: 0, scannedBytes: 0, currentPath: target.path)
        diskHoveredNodeID = nil
        selectedLargestFileID = nil
        largestFilesCategoryFilter = nil
        largestFilesSearchText = ""
        selectedDiskItems.removeAll()
        diskFocusPath = nil

        diskScanTask = Task { [weak self] in
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try await DiskSpaceScanner.scan(rootURL: target) { progress in
                        Task { @MainActor in
                            guard let self, self.isScanningDiskSpace else { return }
                            self.diskScanProgress = progress
                        }
                    }
                }.value
                guard !Task.isCancelled, let self else { return }
                self.diskScanResult = result
                self.diskFocusPath = result.root.path
                self.selectedLargestFileID = result.largestFiles.first?.id
                self.isScanningDiskSpace = false
                self.diskScanProgress = nil
                self.setStatus(
                    String(
                        format: "Scanned %d file(s) (%@) in %.1fs.",
                        result.totalFiles,
                        Formatting.byteString(result.root.sizeBytes),
                        result.elapsedSeconds
                    ),
                    section: .diskSpace
                )
            } catch is CancellationError {
                guard let self else { return }
                self.isScanningDiskSpace = false
                self.diskScanProgress = nil
                self.setStatus("Disk space scan cancelled.", section: .diskSpace)
            } catch {
                guard let self else { return }
                self.isScanningDiskSpace = false
                self.diskScanProgress = nil
                self.setStatus("Scan failed: \(error.localizedDescription)", isError: true, section: .diskSpace)
            }
        }
    }

    func cancelDiskScan() {
        diskScanTask?.cancel()
        diskScanTask = nil
        isScanningDiskSpace = false
        diskScanProgress = nil
    }

    func drillIntoDiskNode(_ node: DiskNode) {
        guard node.isDirectory, !node.isAggregatedGroup else { return }
        diskFocusPath = node.path
        diskHoveredNodeID = nil
    }

    func navigateDiskUp() {
        let chain = diskBreadcrumbs
        guard chain.count > 1 else { return }
        diskFocusPath = chain[chain.count - 2].path
        diskHoveredNodeID = nil
    }

    func isDiskPathSelectable(_ path: String, isAggregated: Bool = false) -> Bool {
        !isAggregated && PathSafetyPolicy.isValidForRemoval(path: path, allowUserContentDescendants: true)
    }

    func locateInChart(filePath: String, mode: DiskVisualizerMode) {
        guard let root = diskScanResult?.root else { return }
        var candidate = URL(fileURLWithPath: filePath).deletingLastPathComponent().path
        var foundPath = root.path
        while candidate.count >= root.path.count {
            if let match = root.node(atPath: candidate), match.isDirectory {
                foundPath = match.path
                break
            }
            let parent = URL(fileURLWithPath: candidate).deletingLastPathComponent().path
            if parent == candidate { break }
            candidate = parent
        }
        diskFocusPath = foundPath
        diskHoveredNodeID = root.node(atPath: filePath)?.id
        diskVisualizerMode = mode
    }

    func isDiskPathSelectedOrCovered(_ path: String) -> Bool {
        if selectedDiskItems[path] != nil { return true }
        for selected in selectedDiskItems.keys {
            let prefix = (selected == "/") ? "/" : (selected + "/")
            if path.hasPrefix(prefix) { return true }
        }
        return false
    }

    func toggleDiskSelection(path: String, sizeBytes: Int64, isAggregated: Bool = false) {
        guard isDiskPathSelectable(path, isAggregated: isAggregated) else { return }
        if selectedDiskItems.removeValue(forKey: path) != nil {
            return
        }
        // Prevent double-staging ancestor and descendant paths together.
        let pathPrefix = (path == "/") ? "/" : (path + "/")
        for existing in Array(selectedDiskItems.keys) {
            let existingPrefix = (existing == "/") ? "/" : (existing + "/")
            if existing.hasPrefix(pathPrefix) {
                selectedDiskItems.removeValue(forKey: existing)
            } else if path.hasPrefix(existingPrefix) {
                // An ancestor folder is already staged; ignore nested toggle.
                return
            }
        }
        selectedDiskItems[path] = max(0, sizeBytes)
    }

    func clearDiskSelection() {
        selectedDiskItems.removeAll()
    }

    func trashSelectedDiskItems() async {
        let sortedPaths = selectedDiskItems.keys.sorted()
        guard !sortedPaths.isEmpty else { return }
        let urls = sortedPaths.map { URL(fileURLWithPath: $0) }
        let result = await TrashAndUndoEngine.trash(
            urls: urls,
            label: "disk-space",
            allowUserContentDescendants: true
        )
        reloadUndoLedger()

        if let batch = result.batch {
            recordSavings(
                kind: .diskVisualizer,
                label: "Disk Space Visualizer",
                itemCount: batch.items.count,
                bytesSaved: batch.totalBytes
            )
            let movedPaths = Set(batch.items.map(\.originalPath))
            for path in movedPaths {
                selectedDiskItems.removeValue(forKey: path)
            }
            if let existing = diskScanResult {
                let updatedRoot = existing.root.removing(paths: movedPaths) ?? DiskNode(
                    name: existing.root.name,
                    path: existing.root.path,
                    sizeBytes: 0,
                    fileCount: 0,
                    isDirectory: true,
                    isPackage: existing.root.isPackage,
                    category: existing.root.category,
                    children: []
                )
                let updatedLargest = existing.largestFiles.filter { file in
                    !movedPaths.contains(file.path) && !movedPaths.contains(where: { file.path.hasPrefix($0 == "/" ? "/" : $0 + "/") })
                }
                let updatedVolume = DiskSpaceScanner.volumeCapacity(for: diskScanTargetURL)
                diskScanResult = DiskScanResult(
                    root: updatedRoot,
                    largestFiles: updatedLargest,
                    volume: updatedVolume,
                    elapsedSeconds: existing.elapsedSeconds,
                    totalFiles: updatedRoot.fileCount,
                    totalDirectories: existing.totalDirectories,
                    categoryTotals: existing.categoryTotals
                )
                if let selID = selectedLargestFileID, !updatedLargest.contains(where: { $0.id == selID }) {
                    selectedLargestFileID = updatedLargest.first?.id
                }
                if let focus = diskFocusPath, updatedRoot.node(atPath: focus) == nil {
                    var candidate = URL(fileURLWithPath: focus).deletingLastPathComponent().path
                    while candidate.count >= updatedRoot.path.count {
                        if updatedRoot.node(atPath: candidate) != nil {
                            diskFocusPath = candidate
                            break
                        }
                        let parent = URL(fileURLWithPath: candidate).deletingLastPathComponent().path
                        if parent == candidate {
                            diskFocusPath = updatedRoot.path
                            break
                        }
                        candidate = parent
                    }
                    if updatedRoot.node(atPath: diskFocusPath ?? "") == nil {
                        diskFocusPath = updatedRoot.path
                    }
                }
            }
            diskHoveredNodeID = nil
        }

        if result.failedMessages.isEmpty {
            setStatus("Moved \(result.movedCount) item(s) to Trash.", section: .diskSpace)
        } else {
            setStatus(
                "Moved \(result.movedCount) item(s); \(result.failedMessages.count) failed: \(result.failedMessages.first ?? "")",
                isError: true,
                section: .diskSpace
            )
        }
    }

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

        let defaults = UserDefaults.standard
        let pendingAfterRestart = defaults.bool(forKey: pendingTourAfterRestartKey)
        let hasCompletedOnboarding = defaults.bool(forKey: onboardingCompleteKey)
        if pendingAfterRestart && doctorReport?.hasFullDiskAccess == true {
            defaults.set(false, forKey: pendingTourAfterRestartKey)
            defaults.set(true, forKey: onboardingCompleteKey)
            startGuidedTour()
        } else if !hasCompletedOnboarding {
            showOnboardingWizard = true
        }

        if autoCheckUpdates {
            Task { await checkForUpdates(manual: false) }
        }
    }

    func setAutoCheckUpdates(_ enabled: Bool) {
        autoCheckUpdates = enabled
        UserDefaults.standard.set(enabled, forKey: autoCheckUpdatesKey)
        if enabled {
            Task { await checkForUpdates(manual: false) }
        }
    }

    func checkForUpdates(manual: Bool) async {
        guard !isCheckingForUpdates else { return }

        let defaults = UserDefaults.standard
        if !manual {
            guard autoCheckUpdates else { return }
            let lastTs = defaults.double(forKey: lastUpdateCheckKey)
            if lastTs > 0 && Date().timeIntervalSince1970 - lastTs < 86_400 {
                return
            }
        }

        isCheckingForUpdates = true
        defer { isCheckingForUpdates = false }

        do {
            let outcome = try await UpdateChecker.fetchLatestRelease()
            let now = Date()
            defaults.set(now.timeIntervalSince1970, forKey: lastUpdateCheckKey)
            lastUpdateCheckDate = now

            switch outcome {
            case let .updateAvailable(info):
                availableUpdate = info
                let skipped = defaults.string(forKey: skippedUpdateVersionKey)
                if manual || skipped != info.version {
                    showUpdateSheet = true
                }
            case let .upToDate(current, latest):
                availableUpdate = nil
                if manual {
                    manualUpdateAlertMessage = "You're up to date! macintize v\(current) is the latest version (GitHub latest: v\(latest))."
                }
            }
        } catch {
            if manual {
                manualUpdateAlertMessage = "Could not check for updates: \(error.localizedDescription)"
            }
        }
    }

    func skipAvailableUpdate() {
        if let version = availableUpdate?.version {
            UserDefaults.standard.set(version, forKey: skippedUpdateVersionKey)
        }
        showUpdateSheet = false
    }

    func openFullDiskAccessSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
            NSWorkspace.shared.open(url)
        }
    }

    func openOnboardingWizard() {
        activeTourStep = nil
        showOnboardingWizard = true
    }

    func markExpectingRestartForPermissions() {
        UserDefaults.standard.set(true, forKey: pendingTourAfterRestartKey)
    }

    func completeOnboarding(startTour: Bool) {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: onboardingCompleteKey)
        defaults.set(false, forKey: pendingTourAfterRestartKey)
        showOnboardingWizard = false
        if startTour {
            startGuidedTour()
        }
    }

    func startGuidedTour() {
        showOnboardingWizard = false
        activeTourStep = .welcome
        selectedSection = GuidedTourStep.welcome.targetSection
    }

    func advanceGuidedTour() {
        guard let current = activeTourStep else { return }
        if let next = GuidedTourStep(rawValue: current.rawValue + 1) {
            activeTourStep = next
            selectedSection = next.targetSection
        } else {
            finishGuidedTour()
        }
    }

    func previousGuidedTourStep() {
        guard let current = activeTourStep,
              let previous = GuidedTourStep(rawValue: current.rawValue - 1)
        else { return }
        activeTourStep = previous
        selectedSection = previous.targetSection
    }

    func finishGuidedTour() {
        UserDefaults.standard.set(true, forKey: guidedTourCompleteKey)
        activeTourStep = nil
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

    func appRequiresElevationForThinning(_ app: InstalledApp) -> Bool {
        let fm = FileManager.default
        if !fm.isWritableFile(atPath: app.bundleURL.path) {
            return true
        }
        let macOSDir = app.bundleURL.appendingPathComponent("Contents/MacOS").path
        if fm.fileExists(atPath: macOSDir) && !fm.isWritableFile(atPath: macOSDir) {
            return true
        }
        return false
    }

    var selectedProtectedThinnerCount: Int {
        selectedThinnerApps.filter { appRequiresElevationForThinning($0) }.count
    }

    func cancelBatchThinning() {
        cancelThinningRequested = true
    }

    func thinApp(_ app: InstalledApp, refreshAfter: Bool = true) async -> Bool {
        isThinning = true
        thinningProgressText = "Thinning \(app.name)…"
        defer {
            isThinning = false
            thinningProgressText = nil
        }
        let targetArch = MachOThinner.nativeArchitecture()
        let resign = resignAfterThin
        let needsElevation = appRequiresElevationForThinning(app)

        var succeeded = false
        if needsElevation {
            do {
                let response = try await PrivilegeBroker.shared.execute(
                    .thinMachOBundle(bundlePath: app.bundleURL.path, targetArch: targetArch.rawValue, resignAdHoc: resign)
                )
                succeeded = response.succeeded
                if let report = response.bundleReports?.first {
                    thinnerReports[app.id] = report
                }
                if response.succeeded && response.bytesSaved > 0 {
                    recordSavings(
                        kind: .binaryThinning,
                        label: app.name,
                        itemCount: response.bundleReports?.first?.thinnedBinaryCount ?? 1,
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

    /// Thins all selected Universal apps with AT MOST ONE administrator prompt:
    /// - User-writable apps thin directly with live progress and instant cancel support.
    /// - Protected/root-owned apps are batched into a single `.thinMachOBundles` privileged request.
    func thinSelectedApps() async {
        let targets = selectedThinnerApps
        guard !targets.isEmpty else { return }

        isThinning = true
        cancelThinningRequested = false
        defer {
            isThinning = false
            thinningProgressText = nil
            cancelThinningRequested = false
        }

        let targetArch = MachOThinner.nativeArchitecture()
        let resign = resignAfterThin
        let userTargets = targets.filter { !appRequiresElevationForThinning($0) }
        let elevatedTargets = targets.filter { appRequiresElevationForThinning($0) }

        var successCount = 0
        var totalSaved: UInt64 = 0
        var wasCancelled = false

        // 1. Thin all user-writable apps first (zero password prompts).
        for (idx, app) in userTargets.enumerated() {
            if cancelThinningRequested {
                wasCancelled = true
                break
            }
            thinningProgressText = "Thinning \(app.name) (\(idx + 1) of \(targets.count))…"
            do {
                let report = try await Task.detached(priority: .userInitiated) {
                    try MachOThinner.thinBundle(at: app.bundleURL, keepArchitecture: targetArch, dryRun: false, resignAdHoc: resign)
                }.value
                thinnerReports[app.id] = report
                if report.thinnedBinaryCount > 0 && report.bytesSaved > 0 {
                    totalSaved += report.bytesSaved
                    recordSavings(
                        kind: .binaryThinning,
                        label: app.name,
                        itemCount: report.thinnedBinaryCount,
                        bytesSaved: Int64(min(report.bytesSaved, UInt64(Int64.max)))
                    )
                }
                if report.failedBinaries.isEmpty {
                    successCount += 1
                    selectedThinnerIDs.remove(app.id)
                }
            } catch {
                continue
            }
        }

        // 2. Batch ALL protected/root-owned apps into ONE single privileged request (1 password prompt!).
        if !cancelThinningRequested && !elevatedTargets.isEmpty {
            thinningProgressText = "Authorizing once & thinning \(elevatedTargets.count) protected app(s)…"
            let appsByPath = Dictionary(
                uniqueKeysWithValues: elevatedTargets.map {
                    (PathSafetyPolicy.normalizePath($0.bundleURL.resolvingSymlinksInPath().path), $0)
                }
            )
            do {
                let response = try await PrivilegeBroker.shared.execute(
                    .thinMachOBundles(
                        bundlePaths: elevatedTargets.map(\.bundleURL.path),
                        targetArch: targetArch.rawValue,
                        resignAdHoc: resign
                    )
                )
                if let reports = response.bundleReports {
                    for report in reports {
                        let normalized = PathSafetyPolicy.normalizePath(report.bundlePath)
                        if let app = appsByPath[normalized] {
                            thinnerReports[app.id] = report
                            if report.thinnedBinaryCount > 0 && report.bytesSaved > 0 {
                                totalSaved += report.bytesSaved
                                recordSavings(
                                    kind: .binaryThinning,
                                    label: app.name,
                                    itemCount: report.thinnedBinaryCount,
                                    bytesSaved: Int64(min(report.bytesSaved, UInt64(Int64.max)))
                                )
                            }
                            if report.thinnedBinaryCount > 0 || report.failedBinaries.isEmpty {
                                successCount += 1
                                selectedThinnerIDs.remove(app.id)
                            }
                        }
                    }
                } else if response.succeeded {
                    totalSaved += response.bytesSaved
                    successCount += elevatedTargets.count
                    for app in elevatedTargets {
                        selectedThinnerIDs.remove(app.id)
                    }
                }
            } catch {
                wasCancelled = true
                await refreshApps()
                setStatus(
                    "Administrator authorization cancelled after \(successCount) app(s) (\(Formatting.byteString(totalSaved)) saved).",
                    isError: true,
                    section: .thinner
                )
                return
            }
        }

        await refreshApps()
        if wasCancelled {
            setStatus(
                "Batch thinning stopped: processed \(successCount) of \(targets.count) app(s), saved \(Formatting.byteString(totalSaved)).",
                section: .thinner
            )
        } else {
            setStatus(
                "Batch thinning complete: processed \(successCount) of \(targets.count) app(s), saved \(Formatting.byteString(totalSaved)).",
                isError: successCount < targets.count,
                section: .thinner
            )
        }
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

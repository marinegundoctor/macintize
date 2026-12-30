import AppKit
import Foundation
import MacintizeCore
import Observation
import ServiceManagement
import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case statistics = "Summary"
    case applications = "Applications"
    case homebrew = "Homebrew Apps"
    case diskSpace = "Disk Space"
    case orphans = "Orphaned Files"
    case thinner = "Universal Thinner"
    case devCaches = "Developer Caches"
    case launchServices = "Launch Services"
    case receipts = "Installer Receipts"
    case grooper = "Grooper"
    case undoHistory = "Undo History"
    case settings = "Settings"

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
        case .grooper: return "square.stack.3d.up.fill"
        case .undoHistory: return "arrow.uturn.backward.circle"
        case .settings: return "gearshape"
        }
    }
}

enum GrooperSubTab: String, CaseIterable, Identifiable {
    case tabGroups = "Saved Tab Groups"
    case bookmarks = "Bookmarks"
    case backups = "Backups"

    var id: String { rawValue }
}

enum GrooperTabGroupFilter: String, CaseIterable, Identifiable {
    case all = "All Groups"
    case duplicateGroups = "Duplicate Groups"
    case intraGroupDupes = "Dupes Within Group"
    case crossGroupDupes = "Dupes Across Groups"
    case emptyGroups = "Empty Groups"

    var id: String { rawValue }
}

enum GrooperBookmarkFilter: String, CaseIterable, Identifiable {
    case all = "All Bookmarks"
    case bookmarkBar = "Bookmarks Bar"
    case other = "Other Bookmarks"
    case synced = "Mobile / Synced"
    case duplicates = "Duplicate URLs"
    case emptyFolders = "Empty Folders"

    var id: String { rawValue }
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
    case lastUsed = "Last Used"
    case installed = "Installed"
    case architecture = "Architecture"

    var id: String { rawValue }
}

enum BrewFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case casks = "Casks (Apps)"
    case formulae = "Formulae (CLI)"
    case outdated = "Outdated"
    case requested = "Installed by You"
    case dependencies = "Dependencies Only"
    case zappable = "Has Zap Rules"

    var id: String { rawValue }
}

enum BrewSort: String, CaseIterable, Identifiable {
    case name = "Name"
    case size = "Size"
    case installed = "Installed"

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
    case homebrewApps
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
        case .homebrewApps: return .homebrew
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
        case .homebrewApps: return "Homebrew Apps & Inspector"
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
        case .homebrewApps: return "mug"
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
        case .homebrewApps:
            return "Inspect installed casks and formulae in a split-pane view—see dependencies, what depends on each package, disk sizes, unused dependencies (Autoremove), and optional Cask Zap cleanup."
        case .diskSpace:
            return "Explore storage visually with interactive Sunburst rings, a Squarified Treemap, and a Top 50 Largest Files view. Click folders to drill down, preview with Quick Look, and stage space hogs safely for Trash."
        case .orphans:
            return "Scan user Library folders against your full installed app inventory to find leftovers from uninstalled apps. Use Select All / Select None and the live size readout before moving items to Trash."
        case .thinner:
            return "Strip unused Intel architecture slices from Universal apps on Apple Silicon. Run Dry Run (or Dry Run All) first to unlock multi-select checkboxes and review projected savings before thinning."
        case .systemTools:
            return "Clean build caches in Developer Caches (⌘7), remove broken Launch Services plists (⌘8), and inspect or forget Installer Receipts (⌘9)."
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
        case .homebrewApps: return "⌘3"
        case .diskSpace: return "⌘4"
        case .orphans: return "⌘5"
        case .thinner: return "⌘6"
        case .systemTools: return "⌘7 – ⌘9"
        case .undoHistory: return "⌘0"
        case .permissionsFooter: return "Settings: ⌘,"
        }
    }
}

enum SidebarIconAction: String, CaseIterable, Identifiable {
    case openGitHub = "Open GitHub Repository"
    case showWhatsNew = "Show What's New"
    case openSummary = "Go to Summary (Home)"
    case openAIAdvisor = "Open AI Advisor Settings"
    case checkForUpdates = "Check for Updates"
    case customURL = "Open Custom URL"
    case none = "Do Nothing (Display Only)"

    var id: String { rawValue }
}

enum LaunchServiceFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case broken = "Broken"
    case running = "Running Now"
    case loginStartup = "Starts at Login"
    case myAccount = "My Account"
    case systemWide = "All Users & System"

    var id: String { rawValue }
}

struct DiskCompressionTarget: Identifiable {
    let id: String
    let url: URL
    let name: String
    let sizeBytes: Int64
    let isDirectory: Bool
    let canTrashOriginal: Bool
    let forcedPostAction: DiskCompressionPostAction?
}

struct LastDiskCompression {
    let result: DiskCompressionResult
    let parentPath: String
    let originalNode: DiskNode?
    let originalLargestFile: DiskLargestFile?
}

enum SettingsTab: String, Hashable {
    case general
    case aiAdvisor
    case security
    case about
}

@MainActor
@Observable
final class AppViewModel {
    static let shared = AppViewModel()

    @ObservationIgnored private let onboardingCompleteKey = "macintize.hasCompletedOnboarding"
    @ObservationIgnored private let pendingTourAfterRestartKey = "macintize.pendingGuidedTourAfterRestart"
    @ObservationIgnored private let guidedTourCompleteKey = "macintize.hasCompletedGuidedTour"
    @ObservationIgnored private let autoCheckUpdatesKey = "macintize.autoCheckUpdates"
    @ObservationIgnored private let includeBetaUpdatesKey = "macintize.includeBetaUpdates"
    @ObservationIgnored private let skippedUpdateVersionKey = "macintize.skippedUpdateVersion"
    @ObservationIgnored private let lastUpdateCheckKey = "macintize.lastUpdateCheckTimestamp"
    @ObservationIgnored private let lastSeenWhatsNewVersionKey = "macintize.lastSeenWhatsNewVersion"
    @ObservationIgnored private let updatePromptSuppressForeverKey = "macintize.updatePromptSuppressForever"
    @ObservationIgnored private let updatePromptRemindAfterKey = "macintize.updatePromptRemindAfterTimestamp"
    @ObservationIgnored private let sidebarIconActionKey = "macintize.sidebarIconAction"
    @ObservationIgnored private let sidebarIconCustomURLKey = "macintize.sidebarIconCustomURL"
    @ObservationIgnored private let aiAdvisorEnabledKey = "macintize.aiAdvisorEnabled"
    @ObservationIgnored private let aiAdvisorProviderKey = "macintize.aiAdvisorProvider"
    @ObservationIgnored private let aiAdvisorFallbackProviderKey = "macintize.aiAdvisorFallbackProvider"
    @ObservationIgnored private let aiAdvisorAutoFallbackKey = "macintize.aiAdvisorAutoFallback"
    @ObservationIgnored private let textSizeStepKey = "macintize.textSizeStep"
    @ObservationIgnored private let diskCompressionSettingsKey = "macintize.diskCompressionSettings"
    @ObservationIgnored private let showGrooperTabKey = "macintize.showGrooperTab"

    var selectedSection: SidebarSection = .statistics
    var selectedSettingsTab: SettingsTab = .general
    var statusBanner: StatusBanner?
    var showOnboardingWizard = false
    var showWhatsNewSheet = false
    var showUpdateReminderSheet = false
    var showHelpCenter = false
    var showDiagnosticLog = false
    var activeTourStep: GuidedTourStep? = nil

    // Appearance / Typography
    var textSizeStep: AppTextSizeStep = {
        let raw = UserDefaults.standard.object(forKey: "macintize.textSizeStep") as? Int ?? 0
        return AppTextSizeStep(rawValue: raw) ?? .standard
    }()
    var typography: AppTypography { AppTypography(step: textSizeStep) }

    // Diagnostics & Activity Log
    var diagnosticLogVerbosity: DiagnosticLogVerbosity = DiagnosticLogger.shared.verbosity
    var diagnosticLogEntries: [DiagnosticLogEntry] = []

    // Sidebar brand icon action
    var sidebarIconAction: SidebarIconAction = {
        let raw = UserDefaults.standard.string(forKey: "macintize.sidebarIconAction") ?? ""
        return SidebarIconAction(rawValue: raw) ?? .openGitHub
    }()
    var sidebarIconCustomURL: String = UserDefaults.standard.string(forKey: "macintize.sidebarIconCustomURL")
        ?? MacintizeConstants.repositoryURL.absoluteString

    // Updates (strictly opt-in for automatic background checks)
    var autoCheckUpdates: Bool = UserDefaults.standard.bool(forKey: "macintize.autoCheckUpdates")
    var includeBetaUpdates: Bool = {
        if UserDefaults.standard.object(forKey: "macintize.includeBetaUpdates") != nil {
            return UserDefaults.standard.bool(forKey: "macintize.includeBetaUpdates")
        }
        return MacintizeConstants.isPrereleaseBuild
    }()
    var isCheckingForUpdates = false
    var availableUpdate: AppReleaseInfo?
    var showUpdateSheet = false
    var manualUpdateAlertMessage: String?
    var lastUpdateCheckDate: Date? = {
        let ts = UserDefaults.standard.double(forKey: "macintize.lastUpdateCheckTimestamp")
        return ts > 0 ? Date(timeIntervalSince1970: ts) : nil
    }()

    // AI Advisor (defaults on with local on-device Apple Intelligence when available; keys stay in Keychain)
    var aiAdvisorEnabled: Bool = {
        if UserDefaults.standard.object(forKey: "macintize.aiAdvisorEnabled") != nil {
            return UserDefaults.standard.bool(forKey: "macintize.aiAdvisorEnabled")
        }
        return AIAdvisorEngine.appleIntelligenceStatus().isAvailable
    }()
    var aiAdvisorProvider: AIAdvisorProvider = {
        if let raw = UserDefaults.standard.string(forKey: "macintize.aiAdvisorProvider"),
           let parsed = AIAdvisorProvider(rawValue: raw) {
            return parsed
        }
        return AIAdvisorEngine.appleIntelligenceStatus().isAvailable ? .appleIntelligence : .gemini
    }()
    var aiFallbackProvider: AIAdvisorProvider? = {
        if let raw = UserDefaults.standard.string(forKey: "macintize.aiAdvisorFallbackProvider") {
            if raw == "none" { return nil }
            return AIAdvisorProvider(rawValue: raw)
        }
        return AIAdvisorEngine.appleIntelligenceStatus().isAvailable ? .appleIntelligence : nil
    }()
    var aiAutoFallbackOnError: Bool = UserDefaults.standard.bool(forKey: "macintize.aiAdvisorAutoFallback")
    var activeAIContext: AIAdvisorItemContext?
    var showAIAdvisorSheet = false
    var showNestedAIAdvisorSheet = false
    var nestedAIAdvisorHostCount = 0
    var showDevCacheSubfoldersSheet = false
    var isRunningAIAdvisor = false
    var currentAIResponse: AIAdvisorResponse?
    var currentAIError: String?
    var currentAIUsedFallbackNote: String?
    var aiResponseCache: [String: AIAdvisorResponse] = [:]
    var isTestingAIConnection = false
    var aiTestConnectionStatus: String?
    var aiTestConnectionSucceeded: Bool?
    var fetchedAIModels: [AIAdvisorProvider: CuratedAIModelList] = [:]
    var isFetchingAIModels = false
    var aiFetchModelsMessage: String?
    var aiFetchModelsSucceeded: Bool?

    // Applications
    var apps: [InstalledApp] = []
    var appDescriptions: [String: AppDescriptionEntry] = AppDescriptionService.loadCache()
    @ObservationIgnored private var inFlightDescriptionKeys: Set<String> = []
    @ObservationIgnored private var activeAIDescriptionCount = 0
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
    var deepOrphanScan = false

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
    var inspectedDevCache: DevCacheItem?
    var inspectedDevCacheSubItems: [DevCacheSubItem] = []
    var selectedDevCacheSubItemIDs: Set<String> = []
    var isInspectingDevCacheSubItems = false

    // Launch services
    var launchServices: [LaunchServiceItem] = []
    var showBrokenServicesOnly = false
    var launchServiceFilter: LaunchServiceFilter = .all
    var launchServiceSearchText = ""
    var selectedLaunchServiceID: String?
    var isScanningServices = false
    var isUpdatingLaunchService = false

    // Installer receipts
    var receipts: [PackageReceipt] = []
    var isScanningReceipts = false
    var inspectedReceipt: PackageReceipt?
    var inspectedReceiptFiles: [String] = []

    // Homebrew
    var brewPackages: [BrewPackage] = []
    var selectedBrewPackageIDs: Set<String> = []
    var selectedBrewInspectorPackageID: String?
    var brewFilter: BrewFilter = .all
    var brewSort: BrewSort = .name
    var brewSearchText = ""
    var brewOutdatedOnly = false
    var isLoadingBrew = false
    var brewAutoUpdateEnabled = false
    var unusedBrewDependencyNames: [String] = []
    var showUnusedBrewDepsSheet = false
    var isCheckingUnusedBrewDeps = false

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
    var diskCompressionSettings: DiskCompressionSettings = {
        if let data = UserDefaults.standard.data(forKey: "macintize.diskCompressionSettings"),
           let decoded = try? JSONDecoder().decode(DiskCompressionSettings.self, from: data) {
            return decoded
        }
        return DiskCompressionSettings()
    }()
    var pendingCompressionTarget: DiskCompressionTarget?
    var showCompressionOptionsSheet = false
    var isCompressingDiskItem = false
    var compressionProgressText = ""
    var lastDiskCompression: LastDiskCompression?
    var isUndoingCompression = false
    @ObservationIgnored private var diskScanTask: Task<Void, Never>?

    // Undo history
    var undoLedger: [TrashBatchRecord] = []

    // Statistics
    var savingsEvents: [SavingsEvent] = []
    var sessionBytesSaved: Int64 = 0

    // Diagnostics & Settings
    var doctorReport: DoctorReport?
    var sentinelEnabled = false
    var finderExtensionEnabled = false

    // Grooper (Chromium Tab Groups & Bookmarks)
    var showGrooperTab: Bool = {
        if UserDefaults.standard.object(forKey: "macintize.showGrooperTab") == nil { return true }
        return UserDefaults.standard.bool(forKey: "macintize.showGrooperTab")
    }()
    var grooperSubTab: GrooperSubTab = .tabGroups
    var grooperProfiles: [GrooperBrowserProfile] = []
    var customGrooperProfiles: [GrooperBrowserProfile] = []
    var selectedGrooperProfileID: String?
    var isLoadingGrooper = false
    var isMutatingGrooper = false
    var grooperTabGroups: [SavedTabGroupItem] = []
    var grooperDuplicateAnalysis: GrooperDuplicateAnalysis = .empty
    var grooperURLMatchMode: GrooperURLMatchMode = .normalized
    var grooperCrossGroupKeepStrategy: GrooperCrossGroupKeepStrategy = .newestGroup
    var grooperTabGroupFilter: GrooperTabGroupFilter = .all
    var grooperTabGroupSearchText = ""
    var selectedGrooperGroupIDs: Set<String> = []
    var inspectedGrooperGroupID: String?
    var selectedGrooperTabIDs: Set<String> = []
    var grooperBookmarksSnapshot: GrooperBookmarkSnapshot = .empty
    var grooperBookmarkFilter: GrooperBookmarkFilter = .all
    var grooperBookmarkFolderFilterID: String?
    var grooperBookmarkSearchText = ""
    var selectedGrooperBookmarkIDs: Set<String> = []
    var grooperBackups: [GrooperBackupRecord] = []
    var showAllGrooperBackups = false
    var showUninstalledGrooperProfiles = false
    var hiddenUninstalledGrooperProfileCount = 0

    var visibleSidebarSections: [SidebarSection] {
        showGrooperTab ? SidebarSection.allCases : SidebarSection.allCases.filter { $0 != .grooper }
    }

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
        lastDiskCompression = nil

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
                DiagnosticLogger.shared.info(
                    category: "DiskSpace",
                    String(format: "Scanned '%@': %d files (%@) in %.1fs.", target.path, result.totalFiles, Formatting.byteString(result.root.sizeBytes), result.elapsedSeconds)
                )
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
        case .lastUsed:
            list.sort {
                let d0 = $0.isRunning ? Date.distantFuture : ($0.lastUsedDate ?? Date.distantPast)
                let d1 = $1.isRunning ? Date.distantFuture : ($1.lastUsedDate ?? Date.distantPast)
                if d0 != d1 { return d0 > d1 }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        case .installed:
            list.sort {
                let d0 = $0.installedDate ?? Date.distantPast
                let d1 = $1.installedDate ?? Date.distantPast
                if d0 != d1 { return d0 > d1 }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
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
        var list = launchServices
        switch launchServiceFilter {
        case .all:
            if showBrokenServicesOnly {
                list = list.filter(\.isExecutableMissing)
            }
        case .broken:
            list = list.filter(\.isExecutableMissing)
        case .running:
            list = list.filter { $0.isLoaded && !$0.isDisabled }
        case .loginStartup:
            list = list.filter(\.runAtLoad)
        case .myAccount:
            list = list.filter { $0.domain == .userAgent }
        case .systemWide:
            list = list.filter { $0.domain == .globalAgent || $0.domain == .globalDaemon }
        }
        let q = launchServiceSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter { item in
                item.friendlyName.lowercased().contains(q)
                    || (item.vendorName?.lowercased().contains(q) ?? false)
                    || item.label.lowercased().contains(q)
                    || item.roleSummary.lowercased().contains(q)
                    || (item.executablePath?.lowercased().contains(q) ?? false)
                    || item.plistURL.path.lowercased().contains(q)
            }
        }
        return list
    }

    var selectedLaunchService: LaunchServiceItem? {
        let filtered = filteredLaunchServices
        if let id = selectedLaunchServiceID, let match = filtered.first(where: { $0.id == id }) {
            return match
        }
        return filtered.first
    }

    var filteredBrewPackages: [BrewPackage] {
        var list = brewPackages
        let q = brewSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter {
                $0.name.lowercased().contains(q)
                    || $0.displayName.lowercased().contains(q)
                    || $0.descriptionText.lowercased().contains(q)
                    || $0.tap.lowercased().contains(q)
            }
        }
        if brewOutdatedOnly {
            list = list.filter(\.isOutdated)
        }
        switch brewFilter {
        case .all: break
        case .casks: list = list.filter(\.isCask)
        case .formulae: list = list.filter { !$0.isCask }
        case .outdated: list = list.filter(\.isOutdated)
        case .requested: list = list.filter(\.installedOnRequest)
        case .dependencies: list = list.filter { !$0.installedOnRequest }
        case .zappable: list = list.filter { $0.isCask && !$0.zapTargets.isEmpty }
        }
        switch brewSort {
        case .name:
            list.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .size:
            list.sort { $0.sizeBytes > $1.sizeBytes }
        case .installed:
            list.sort {
                let d0 = $0.installedDate ?? Date.distantPast
                let d1 = $1.installedDate ?? Date.distantPast
                if d0 != d1 { return d0 > d1 }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
        return list
    }

    var selectedBrewInspectorPackage: BrewPackage? {
        guard let id = selectedBrewInspectorPackageID else { return nil }
        return brewPackages.first(where: { $0.id == id })
    }

    var selectedBrewPackages: [BrewPackage] {
        brewPackages.filter { selectedBrewPackageIDs.contains($0.id) }
    }

    var selectedBrewOutdatedPackages: [BrewPackage] {
        selectedBrewPackages.filter(\.isOutdated)
    }

    var selectedBrewBytes: Int64 {
        selectedBrewPackages.reduce(0) { $0 + $1.sizeBytes }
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
        } else {
            evaluateDeferredStartupModals()
        }

        if autoCheckUpdates {
            Task { await checkForUpdates(manual: false) }
        }
    }

    func setSidebarIconAction(_ action: SidebarIconAction) {
        sidebarIconAction = action
        UserDefaults.standard.set(action.rawValue, forKey: sidebarIconActionKey)
    }

    func setSidebarIconCustomURL(_ raw: String) {
        sidebarIconCustomURL = raw
        UserDefaults.standard.set(raw, forKey: sidebarIconCustomURLKey)
    }

    func performSidebarIconAction(openSettings: () -> Void) {
        switch sidebarIconAction {
        case .openGitHub:
            NSWorkspace.shared.open(MacintizeConstants.repositoryURL)
        case .showWhatsNew:
            showWhatsNewSheet = true
        case .openSummary:
            selectedSection = .statistics
        case .openAIAdvisor:
            selectedSettingsTab = .aiAdvisor
            selectedSection = .settings
        case .checkForUpdates:
            Task { await checkForUpdates(manual: true) }
        case .customURL:
            let trimmed = sidebarIconCustomURL.trimmingCharacters(in: .whitespacesAndNewlines)
            if let url = URL(string: trimmed),
               let scheme = url.scheme?.lowercased(),
               scheme == "https" || scheme == "http" {
                NSWorkspace.shared.open(url)
            } else {
                setStatus("Custom sidebar URL must start with http:// or https://.", isError: true)
            }
        case .none:
            break
        }
    }

    func evaluateDeferredStartupModals() {
        guard !showOnboardingWizard, activeTourStep == nil, !showUpdateSheet else { return }
        let defaults = UserDefaults.standard
        if defaults.string(forKey: lastSeenWhatsNewVersionKey) != MacintizeConstants.version {
            showWhatsNewSheet = true
            return
        }
        let suppress = defaults.bool(forKey: updatePromptSuppressForeverKey)
        let remindAfter = defaults.double(forKey: updatePromptRemindAfterKey)
        if UpdatePromptPolicy.shouldShowReminder(
            autoCheckEnabled: autoCheckUpdates,
            suppressForever: suppress,
            remindAfterTimestamp: remindAfter
        ) {
            showUpdateReminderSheet = true
        }
    }

    func dismissWhatsNew() {
        UserDefaults.standard.set(MacintizeConstants.version, forKey: lastSeenWhatsNewVersionKey)
        showWhatsNewSheet = false
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            self?.evaluateDeferredStartupModals()
        }
    }

    func openWhatsNew() {
        showWhatsNewSheet = true
    }

    func enableAutoUpdatesFromReminder() {
        setAutoCheckUpdates(true)
        showUpdateReminderSheet = false
    }

    func snoozeUpdateReminderThirtyDays() {
        let next = Date().addingTimeInterval(UpdatePromptPolicy.defaultSnoozeInterval).timeIntervalSince1970
        UserDefaults.standard.set(next, forKey: updatePromptRemindAfterKey)
        showUpdateReminderSheet = false
    }

    func suppressUpdateReminderForever() {
        UserDefaults.standard.set(true, forKey: updatePromptSuppressForeverKey)
        showUpdateReminderSheet = false
    }

    func setTextSizeStep(_ step: AppTextSizeStep) {
        textSizeStep = step
        UserDefaults.standard.set(step.rawValue, forKey: textSizeStepKey)
    }

    func setDiagnosticLogVerbosity(_ verbosity: DiagnosticLogVerbosity) {
        diagnosticLogVerbosity = verbosity
        DiagnosticLogger.shared.verbosity = verbosity
        if verbosity != .off {
            DiagnosticLogger.shared.info(category: "Settings", "Log verbosity changed to \(verbosity.rawValue).")
        }
        refreshDiagnosticLog()
    }

    func refreshDiagnosticLog() {
        diagnosticLogEntries = DiagnosticLogger.shared.readEntries()
    }

    func clearDiagnosticLog() {
        DiagnosticLogger.shared.clearLog()
        refreshDiagnosticLog()
    }

    func setAIAdvisorEnabled(_ enabled: Bool) {
        aiAdvisorEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: aiAdvisorEnabledKey)
    }

    func setAIAdvisorProvider(_ provider: AIAdvisorProvider) {
        aiAdvisorProvider = provider
        UserDefaults.standard.set(provider.rawValue, forKey: aiAdvisorProviderKey)
        aiTestConnectionStatus = nil
        aiTestConnectionSucceeded = nil
        aiFetchModelsMessage = nil
        aiFetchModelsSucceeded = nil
    }

    func setAIFallbackProvider(_ provider: AIAdvisorProvider?) {
        aiFallbackProvider = provider
        UserDefaults.standard.set(provider?.rawValue ?? "none", forKey: aiAdvisorFallbackProviderKey)
    }

    func setAIAutoFallbackOnError(_ enabled: Bool) {
        aiAutoFallbackOnError = enabled
        UserDefaults.standard.set(enabled, forKey: aiAdvisorAutoFallbackKey)
    }

    var effectiveAIFallbackProvider: AIAdvisorProvider? {
        guard let fallback = aiFallbackProvider, fallback != aiAdvisorProvider else { return nil }
        if fallback == .appleIntelligence && !AIAdvisorEngine.appleIntelligenceStatus().isAvailable {
            return nil
        }
        return fallback
    }

    func aiModel(for provider: AIAdvisorProvider) -> String {
        let key = "macintize.aiAdvisorModel.\(provider.rawValue)"
        let stored = UserDefaults.standard.string(forKey: key)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !stored.isEmpty else { return provider.defaultModel }
        let migrated = AIAdvisorEngine.migratedModelIfRetired(stored, for: provider)
        if migrated != stored {
            UserDefaults.standard.set(migrated, forKey: key)
            DiagnosticLogger.shared.info(
                category: "AIAdvisor",
                "Migrated retired \(provider.shortName) model '\(stored)' to '\(migrated)'."
            )
        }
        return migrated
    }

    func setAIModel(_ model: String, for provider: AIAdvisorProvider) {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(trimmed, forKey: "macintize.aiAdvisorModel.\(provider.rawValue)")
    }

    func aiEndpoint(for provider: AIAdvisorProvider) -> String {
        let key = "macintize.aiAdvisorEndpoint.\(provider.rawValue)"
        let stored = UserDefaults.standard.string(forKey: key)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !stored.isEmpty else { return provider.defaultEndpoint }
        let migrated = AIAdvisorEngine.migratedEndpointIfRetired(stored, for: provider)
        if migrated != stored {
            UserDefaults.standard.set(migrated, forKey: key)
            DiagnosticLogger.shared.info(
                category: "AIAdvisor",
                "Migrated legacy \(provider.shortName) endpoint to '\(migrated)'."
            )
        }
        return migrated
    }

    func setAIEndpoint(_ endpoint: String, for provider: AIAdvisorProvider) {
        let trimmed = endpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        UserDefaults.standard.set(trimmed, forKey: "macintize.aiAdvisorEndpoint.\(provider.rawValue)")
    }

    func fetchLiveAIModels(draftAPIKey: String?) async {
        isFetchingAIModels = true
        aiFetchModelsMessage = nil
        aiFetchModelsSucceeded = nil
        defer { isFetchingAIModels = false }

        let config = currentAIConfiguration()
        let trimmedDraft = draftAPIKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let key: String?
        if !config.provider.requiresAPIKey {
            key = nil
        } else if !trimmedDraft.isEmpty {
            key = trimmedDraft
        } else {
            key = AIKeychainStore.loadAPIKey(for: config.provider)
        }

        do {
            let curated = try await AIAdvisorEngine.fetchCuratedModels(configuration: config, apiKey: key)
            fetchedAIModels[config.provider] = curated
            aiFetchModelsSucceeded = true
            if curated.totalKeptCount == 0 {
                aiFetchModelsMessage = "No suitable text models returned by \(config.provider.shortName)."
            } else {
                let curatorNote = curated.usedAppleIntelligence ? " · curated with Apple Intelligence" : ""
                aiFetchModelsMessage = "Selected \(curated.totalKeptCount) text model(s) (\(curated.recommended.count) recommended) from \(curated.rawFetchedCount) fetched\(curatorNote)."
            }
        } catch {
            aiFetchModelsSucceeded = false
            aiFetchModelsMessage = error.localizedDescription
        }
    }

    func currentAIConfiguration() -> AIAdvisorConfiguration {
        AIAdvisorConfiguration(
            provider: aiAdvisorProvider,
            model: aiModel(for: aiAdvisorProvider),
            endpointURLString: aiEndpoint(for: aiAdvisorProvider)
        )
    }

    func askAIAdvisor(context: AIAdvisorItemContext) {
        activeAIContext = context
        currentAIError = nil
        let config = currentAIConfiguration()
        let cacheKey = "\(config.provider.rawValue):\(config.model):\(context.id)"
        currentAIResponse = aiResponseCache[cacheKey]
        if nestedAIAdvisorHostCount > 0 {
            showNestedAIAdvisorSheet = true
        } else {
            showAIAdvisorSheet = true
        }

        guard aiAdvisorEnabled else { return }
        if currentAIResponse != nil { return }
        if config.provider == .appleIntelligence && !AIAdvisorEngine.appleIntelligenceStatus().isAvailable {
            return
        }
        if config.provider.requiresAPIKey && !AIKeychainStore.hasAPIKey(for: config.provider) {
            return
        }

        Task {
            await runAIAdvisorAnalysis(forceRefresh: false)
        }
    }

    func openAISettingsFromAdvisor() {
        selectedSettingsTab = .aiAdvisor
        showNestedAIAdvisorSheet = false
        showAIAdvisorSheet = false
        showDevCacheSubfoldersSheet = false
        selectedSection = .settings
    }

    func runAIAdvisorAnalysis(forceRefresh: Bool = false) async {
        guard let context = activeAIContext else { return }
        let config = currentAIConfiguration()
        let cacheKey = "\(config.provider.rawValue):\(config.model):\(context.id)"

        if !forceRefresh, let cached = aiResponseCache[cacheKey] {
            currentAIResponse = cached
            currentAIError = nil
            currentAIUsedFallbackNote = nil
            return
        }

        isRunningAIAdvisor = true
        currentAIError = nil
        currentAIUsedFallbackNote = nil
        defer { isRunningAIAdvisor = false }

        let apiKey = config.provider.requiresAPIKey ? AIKeychainStore.loadAPIKey(for: config.provider) : nil
        do {
            let response = try await AIAdvisorEngine.analyze(
                context: context,
                configuration: config,
                apiKey: apiKey
            )
            aiResponseCache[cacheKey] = response
            if activeAIContext?.id == context.id {
                currentAIResponse = response
            }
        } catch {
            if aiAutoFallbackOnError, let fallback = effectiveAIFallbackProvider {
                let fallbackConfig = AIAdvisorConfiguration(
                    provider: fallback,
                    model: aiModel(for: fallback),
                    endpointURLString: aiEndpoint(for: fallback)
                )
                let fallbackKey = fallback.requiresAPIKey ? AIKeychainStore.loadAPIKey(for: fallback) : nil
                do {
                    let fallbackResponse = try await AIAdvisorEngine.analyze(
                        context: context,
                        configuration: fallbackConfig,
                        apiKey: fallbackKey
                    )
                    if activeAIContext?.id == context.id {
                        currentAIResponse = fallbackResponse
                        currentAIError = nil
                        currentAIUsedFallbackNote = "\(config.provider.shortName) was unavailable — answered via fallback (\(fallback.displayName))."
                    }
                    return
                } catch {
                    // Fall through to report primary error clearly.
                }
            }
            if activeAIContext?.id == context.id {
                currentAIError = error.localizedDescription
            }
        }
    }

    func runAIAdvisorWithFallback() async {
        guard let context = activeAIContext, let fallback = effectiveAIFallbackProvider else { return }
        let fallbackConfig = AIAdvisorConfiguration(
            provider: fallback,
            model: aiModel(for: fallback),
            endpointURLString: aiEndpoint(for: fallback)
        )
        let cacheKey = "\(fallbackConfig.provider.rawValue):\(fallbackConfig.model):\(context.id)"

        isRunningAIAdvisor = true
        currentAIError = nil
        currentAIUsedFallbackNote = nil
        defer { isRunningAIAdvisor = false }

        let fallbackKey = fallback.requiresAPIKey ? AIKeychainStore.loadAPIKey(for: fallback) : nil
        do {
            let response = try await AIAdvisorEngine.analyze(
                context: context,
                configuration: fallbackConfig,
                apiKey: fallbackKey
            )
            aiResponseCache[cacheKey] = response
            if activeAIContext?.id == context.id {
                currentAIResponse = response
                currentAIUsedFallbackNote = "Answered via fallback: \(fallback.displayName)."
            }
        } catch {
            if activeAIContext?.id == context.id {
                currentAIError = "Fallback (\(fallback.displayName)) failed: \(error.localizedDescription)"
            }
        }
    }

    func testAIAdvisorConnection(draftAPIKey: String?) async {
        isTestingAIConnection = true
        aiTestConnectionStatus = nil
        aiTestConnectionSucceeded = nil
        defer { isTestingAIConnection = false }

        let config = currentAIConfiguration()
        let trimmedDraft = draftAPIKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let key: String?
        if !config.provider.requiresAPIKey {
            key = nil
        } else if !trimmedDraft.isEmpty {
            key = trimmedDraft
        } else {
            key = AIKeychainStore.loadAPIKey(for: config.provider)
        }

        do {
            let message = try await AIAdvisorEngine.testConnection(configuration: config, apiKey: key)
            aiTestConnectionSucceeded = true
            aiTestConnectionStatus = message
        } catch {
            aiTestConnectionSucceeded = false
            aiTestConnectionStatus = error.localizedDescription
        }
    }

    func setAutoCheckUpdates(_ enabled: Bool) {
        autoCheckUpdates = enabled
        UserDefaults.standard.set(enabled, forKey: autoCheckUpdatesKey)
        if enabled {
            Task { await checkForUpdates(manual: false) }
        }
    }

    func setIncludeBetaUpdates(_ enabled: Bool) {
        includeBetaUpdates = enabled
        UserDefaults.standard.set(enabled, forKey: includeBetaUpdatesKey)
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
            let outcome = try await UpdateChecker.fetchLatestRelease(
                includePrereleases: includeBetaUpdates
            )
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
        } else {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                self?.evaluateDeferredStartupModals()
            }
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
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(250))
            self?.evaluateDeferredStartupModals()
        }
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
        DiagnosticLogger.shared.debug(category: "Apps", "Scanned \(apps.count) installed application(s).")
        if let selectedApp, let updated = apps.first(where: { $0.id == selectedApp.id }) {
            self.selectedApp = updated
        }
        syncHomebrewDescriptionsIntoCache()
        if brewPackages.isEmpty && HomebrewEngine.brewExecutable() != nil {
            Task { await loadBrewPackages() }
        }
    }

    func descriptionEntry(for app: InstalledApp) -> AppDescriptionEntry? {
        appDescriptions[AppDescriptionService.cacheKey(for: app)]
    }

    func syncHomebrewDescriptionsIntoCache() {
        guard !brewPackages.isEmpty, !apps.isEmpty else { return }
        var changed = false
        for app in apps {
            let key = AppDescriptionService.cacheKey(for: app)
            if appDescriptions[key]?.source == .homebrew { continue }
            if let entry = AppDescriptionService.homebrewDescriptionEntry(for: app, in: brewPackages) {
                appDescriptions[key] = entry
                changed = true
            }
        }
        if changed {
            let snapshot = appDescriptions
            Task.detached(priority: .utility) {
                AppDescriptionService.saveCache(snapshot)
            }
        }
    }

    func requestAppDescriptionIfNeeded(for app: InstalledApp) {
        let key = AppDescriptionService.cacheKey(for: app)
        if appDescriptions[key] != nil || inFlightDescriptionKeys.contains(key) {
            return
        }
        if let brewEntry = AppDescriptionService.homebrewDescriptionEntry(for: app, in: brewPackages) {
            appDescriptions[key] = brewEntry
            let snapshot = appDescriptions
            Task.detached(priority: .utility) {
                AppDescriptionService.saveCache(snapshot)
            }
            return
        }

        inFlightDescriptionKeys.insert(key)
        let shouldTryAI = aiAdvisorEnabled && AIAdvisorEngine.appleIntelligenceStatus().isAvailable
        Task { [weak self] in
            defer {
                Task { @MainActor [weak self] in
                    self?.inFlightDescriptionKeys.remove(key)
                }
            }

            if app.source == .appStore && !app.bundleIdentifier.isEmpty {
                if let storeSummary = await AppDescriptionService.fetchAppStoreSummary(bundleID: app.bundleIdentifier) {
                    await MainActor.run { [weak self] in
                        guard let self else { return }
                        self.appDescriptions[key] = AppDescriptionEntry(summary: storeSummary, source: .appStore)
                        let snapshot = self.appDescriptions
                        Task.detached(priority: .utility) {
                            AppDescriptionService.saveCache(snapshot)
                        }
                    }
                    return
                }
            }

            guard shouldTryAI else { return }
            while let self, self.activeAIDescriptionCount >= 2 {
                try? await Task.sleep(for: .milliseconds(150))
            }
            guard let self, self.aiAdvisorEnabled else { return }
            self.activeAIDescriptionCount += 1
            defer {
                self.activeAIDescriptionCount = max(0, self.activeAIDescriptionCount - 1)
            }
            if let aiSummary = await AppDescriptionService.generateOnDeviceSummary(for: app) {
                self.appDescriptions[key] = AppDescriptionEntry(summary: aiSummary, source: .appleIntelligence)
                let snapshot = self.appDescriptions
                Task.detached(priority: .utility) {
                    AppDescriptionService.saveCache(snapshot)
                }
            }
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
        let includeNamed = deepOrphanScan
        orphans = await OrphanScanner.scanOrphans(includeNamedFolders: includeNamed)
        DiagnosticLogger.shared.info(category: "Orphans", "Found \(orphans.count) orphaned Library item(s) (deep=\(includeNamed)).")
        selectedOrphanIDs = []
        setStatus("Found \(orphans.count) orphaned item(s)\(includeNamed ? " (deep scan)" : "").", section: .orphans)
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
        DiagnosticLogger.shared.info(category: "DevCaches", "Measured \(devCaches.count) developer cache location(s).")
        selectedCacheIDs = []
    }

    func inspectDevCacheSubfolders(_ item: DevCacheItem) async {
        inspectedDevCache = item
        inspectedDevCacheSubItems = []
        selectedDevCacheSubItemIDs = []
        isInspectingDevCacheSubItems = true
        defer { isInspectingDevCacheSubItems = false }
        inspectedDevCacheSubItems = await DevCachesEngine.inspectSubItems(of: item.url)
    }

    func selectDevCacheSubfoldersOlderThan(days: Int) {
        let cutoff = Date().addingTimeInterval(-Double(days) * 86_400)
        selectedDevCacheSubItemIDs = Set(
            inspectedDevCacheSubItems.compactMap { sub in
                guard let modified = sub.modifiedAt, modified < cutoff else { return nil }
                return sub.id
            }
        )
    }

    func trashSelectedDevCacheSubfolders() async {
        guard let cache = inspectedDevCache else { return }
        let urls = inspectedDevCacheSubItems.filter { selectedDevCacheSubItemIDs.contains($0.id) }.map(\.url)
        guard !urls.isEmpty else { return }
        let result = await TrashAndUndoEngine.trash(urls: urls, label: "\(cache.tool) \(cache.name)")
        reloadUndoLedger()
        if let batch = result.batch {
            recordSavings(
                kind: .devCaches,
                label: "\(cache.tool) — \(cache.name)",
                itemCount: batch.items.count,
                bytesSaved: batch.totalBytes
            )
        }
        setStatus(
            "Moved \(result.movedCount) item(s) from \(cache.tool) — \(cache.name) to Trash.",
            isError: !result.failedMessages.isEmpty,
            section: .devCaches
        )
        await inspectDevCacheSubfolders(cache)
        await scanDevCaches()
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
        let items = await LaunchServicesEngine.scan()
        launchServices = items
        if let selectedID = selectedLaunchServiceID, !items.contains(where: { $0.id == selectedID }) {
            selectedLaunchServiceID = items.first?.id
        } else if selectedLaunchServiceID == nil {
            selectedLaunchServiceID = items.first?.id
        }
    }

    func toggleLaunchServiceEnabled(_ item: LaunchServiceItem) async {
        guard !isUpdatingLaunchService else { return }
        isUpdatingLaunchService = true
        defer { isUpdatingLaunchService = false }
        let desiredEnabled = item.isDisabled
        let outcome = await LaunchServicesEngine.setEnabled(desiredEnabled, for: item)
        DiagnosticLogger.shared.action(category: "LaunchServices", outcome.message)
        setStatus(outcome.message, isError: !outcome.succeeded, section: .launchServices)
        await scanLaunchServices()
    }

    func removeLaunchService(_ item: LaunchServiceItem) async {
        let result = await LaunchServicesEngine.unloadAndTrash(item)
        reloadUndoLedger()
        if let batch = result.batch {
            recordSavings(kind: .launchService, label: item.friendlyName, itemCount: batch.items.count, bytesSaved: batch.totalBytes)
        }
        setStatus(
            result.movedCount > 0 ? "Removed \(item.friendlyName)." : result.failedMessages.joined(separator: " "),
            isError: result.movedCount == 0,
            section: .launchServices
        )
        await scanLaunchServices()
    }

    // MARK: - Disk Space Built-In Compression

    func setDiskCompressionSettings(_ settings: DiskCompressionSettings) {
        let clamped = DiskCompressionSettings(
            method: settings.method,
            zipLevel: min(9, max(1, settings.zipLevel)),
            postAction: settings.postAction,
            alwaysUseWithoutPrompt: settings.alwaysUseWithoutPrompt
        )
        diskCompressionSettings = clamped
        if let encoded = try? JSONEncoder().encode(clamped) {
            UserDefaults.standard.set(encoded, forKey: diskCompressionSettingsKey)
        }
    }

    func requestCompressDiskItem(
        url: URL,
        name: String,
        sizeBytes: Int64,
        isDirectory: Bool,
        forcedPostAction: DiskCompressionPostAction? = nil
    ) {
        let canTrash = isDiskPathSelectable(url.path)

        // Cloud-only (dataless) items would be downloaded by the archiver — refuse up front using the scan data.
        if let node = diskScanResult?.root.node(atPath: PathSafetyPolicy.normalizePath(url.path)),
           node.cloudOnlyFileCount > 0 {
            setStatus(
                DiskCompressionError.cloudOnlyContent(name: name, count: node.cloudOnlyFileCount).localizedDescription,
                isError: true,
                section: .diskSpace
            )
            return
        }

        let target = DiskCompressionTarget(
            id: url.path,
            url: url,
            name: name,
            sizeBytes: sizeBytes,
            isDirectory: isDirectory,
            canTrashOriginal: canTrash,
            forcedPostAction: forcedPostAction
        )

        if let forced = forcedPostAction {
            var effective = diskCompressionSettings
            effective.postAction = (forced == .trashOriginal && !canTrash) ? .keepOriginal : forced
            Task { await executeDiskCompression(target: target, settings: effective) }
            return
        }

        if diskCompressionSettings.alwaysUseWithoutPrompt {
            var effective = diskCompressionSettings
            if effective.postAction == .trashOriginal && !canTrash {
                effective.postAction = .keepOriginal
            }
            Task { await executeDiskCompression(target: target, settings: effective) }
            return
        }

        pendingCompressionTarget = target
        showCompressionOptionsSheet = true
    }

    func executeDiskCompression(target: DiskCompressionTarget, settings: DiskCompressionSettings) async {
        guard !isCompressingDiskItem else { return }
        isCompressingDiskItem = true
        compressionProgressText = "Compressing \(target.name) (\(settings.method.shortBadge))…"
        defer {
            isCompressingDiskItem = false
            compressionProgressText = ""
        }

        var effective = settings
        if effective.postAction == .trashOriginal && !target.canTrashOriginal {
            effective.postAction = .keepOriginal
        }

        let originalPath = PathSafetyPolicy.normalizePath(target.url.path)
        let parentPath = target.url.standardizedFileURL.deletingLastPathComponent().path
        let existingOriginalNode = diskScanResult?.root.node(atPath: originalPath)
        let existingLargestFile = diskScanResult?.largestFiles.first {
            PathSafetyPolicy.normalizePath($0.path) == originalPath
        }

        do {
            let result = try await DiskCompressionEngine.compress(itemAt: target.url, settings: effective)
            if result.originalTrashed {
                reloadUndoLedger()
                selectedDiskItems.removeValue(forKey: target.url.path)
                if result.bytesSaved > 0 {
                    recordSavings(
                        kind: .diskVisualizer,
                        label: "Compressed \(target.name)",
                        itemCount: 1,
                        bytesSaved: result.bytesSaved
                    )
                }
            }

            // Update the live Disk Space scan tree in memory immediately (no full rescan required).
            if let existing = diskScanResult {
                var updatedRoot = existing.root
                let sourceNorm = PathSafetyPolicy.normalizePath(result.sourceURL.path)
                let archiveNorm = PathSafetyPolicy.normalizePath(result.archiveURL.path)

                if result.originalTrashed {
                    updatedRoot = updatedRoot.removing(paths: [sourceNorm]) ?? DiskNode(
                        name: existing.root.name,
                        path: existing.root.path,
                        sizeBytes: 0,
                        fileCount: 0,
                        isDirectory: true,
                        isPackage: existing.root.isPackage,
                        category: existing.root.category,
                        children: []
                    )
                }

                let archiveNode = DiskNode(
                    name: result.archiveURL.lastPathComponent,
                    path: archiveNorm,
                    sizeBytes: result.archiveBytes,
                    fileCount: 1,
                    isDirectory: false,
                    isPackage: false,
                    category: .archives,
                    children: []
                )
                updatedRoot = updatedRoot.inserting(child: archiveNode, intoDirectoryAt: parentPath)

                var updatedLargest = existing.largestFiles.filter { file in
                    let fPath = PathSafetyPolicy.normalizePath(file.path)
                    if fPath == archiveNorm { return false }
                    if result.originalTrashed {
                        let prefix = sourceNorm == "/" ? "/" : sourceNorm + "/"
                        if fPath == sourceNorm || fPath.hasPrefix(prefix) { return false }
                    }
                    return true
                }
                if result.archiveBytes > 0 {
                    updatedLargest.append(DiskLargestFile(
                        name: result.archiveURL.lastPathComponent,
                        path: archiveNorm,
                        sizeBytes: result.archiveBytes,
                        category: .archives,
                        modifiedAt: Date()
                    ))
                    updatedLargest.sort { $0.sizeBytes > $1.sizeBytes }
                    let cap = max(50, existing.largestFiles.count)
                    if updatedLargest.count > cap {
                        updatedLargest.removeLast(updatedLargest.count - cap)
                    }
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
            }

            lastDiskCompression = LastDiskCompression(
                result: result,
                parentPath: parentPath,
                originalNode: existingOriginalNode,
                originalLargestFile: existingLargestFile
            )

            let archiveSize = Formatting.byteString(result.archiveBytes)
            let originalSize = Formatting.byteString(result.originalBytes)
            let ratioText: String
            if result.compressionRatioPercent > 0 {
                ratioText = "\(result.compressionRatioPercent)% smaller"
            } else if result.compressionRatioPercent < 0 {
                ratioText = "\(abs(result.compressionRatioPercent))% larger"
            } else {
                ratioText = "same size"
            }

            var message: String
            if result.originalTrashed {
                message = "Created \(result.archiveURL.lastPathComponent) (\(archiveSize), \(ratioText)) and moved original to Trash."
            } else {
                message = "Created \(result.archiveURL.lastPathComponent) (\(archiveSize) vs \(originalSize) original, \(ratioText))."
            }
            if let note = result.trashFailureMessage, !note.isEmpty {
                message += " \(note)"
            }
            DiagnosticLogger.shared.action(category: "DiskCompression", message)
            setStatus(message, isError: false, section: .diskSpace)
        } catch {
            DiagnosticLogger.shared.error(category: "DiskCompression", error.localizedDescription)
            setStatus(error.localizedDescription, isError: true, section: .diskSpace)
        }
    }

    func undoLastDiskCompression() async {
        guard let record = lastDiskCompression, !isUndoingCompression else { return }
        isUndoingCompression = true
        defer { isUndoingCompression = false }

        let fm = FileManager.default
        let archiveURL = record.result.archiveURL
        let sourceURL = record.result.sourceURL
        let archiveNorm = PathSafetyPolicy.normalizePath(archiveURL.path)

        if record.result.originalTrashed {
            guard let batch = record.result.trashBatch else {
                setStatus("Could not restore original automatically — check Undo History to restore \(sourceURL.lastPathComponent).", isError: true, section: .diskSpace)
                return
            }
            let restoreOutcome = await TrashAndUndoEngine.restore(batch: batch)
            reloadUndoLedger()
            guard fm.fileExists(atPath: sourceURL.path) else {
                let reason = restoreOutcome.failures.first ?? "Original could not be restored from Trash."
                setStatus("Undo aborted — kept \(archiveURL.lastPathComponent). \(reason)", isError: true, section: .diskSpace)
                return
            }
        }

        if fm.fileExists(atPath: archiveURL.path) {
            do {
                try fm.removeItem(at: archiveURL)
            } catch {
                setStatus("Could not remove \(archiveURL.lastPathComponent): \(error.localizedDescription)", isError: true, section: .diskSpace)
                return
            }
        }

        if let existing = diskScanResult {
            var updatedRoot = existing.root.removing(paths: [archiveNorm]) ?? existing.root
            if record.result.originalTrashed, let originalNode = record.originalNode {
                updatedRoot = updatedRoot.inserting(child: originalNode, intoDirectoryAt: record.parentPath)
            }

            var updatedLargest = existing.largestFiles.filter { PathSafetyPolicy.normalizePath($0.path) != archiveNorm }
            if record.result.originalTrashed, let originalLargest = record.originalLargestFile {
                if !updatedLargest.contains(where: { $0.id == originalLargest.id }) {
                    updatedLargest.append(originalLargest)
                }
                updatedLargest.sort { $0.sizeBytes > $1.sizeBytes }
                let cap = max(50, existing.largestFiles.count)
                if updatedLargest.count > cap {
                    updatedLargest.removeLast(updatedLargest.count - cap)
                }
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
        }

        lastDiskCompression = nil
        let msg = record.result.originalTrashed
            ? "Undid compression: restored \(sourceURL.lastPathComponent) and removed \(archiveURL.lastPathComponent)."
            : "Undid compression: removed \(archiveURL.lastPathComponent)."
        DiagnosticLogger.shared.action(category: "DiskCompression", msg)
        setStatus(msg, isError: false, section: .diskSpace)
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
        selectedBrewPackageIDs = selectedBrewPackageIDs.intersection(Set(brewPackages.map(\.id)))
        if let currentSel = selectedBrewInspectorPackageID,
           !brewPackages.contains(where: { $0.id == currentSel }) {
            selectedBrewInspectorPackageID = filteredBrewPackages.first?.id
        } else if selectedBrewInspectorPackageID == nil {
            selectedBrewInspectorPackageID = filteredBrewPackages.first?.id
        }
        brewAutoUpdateEnabled = HomebrewEngine.isAutoUpdateEnabled()
        syncHomebrewDescriptionsIntoCache()
    }

    func revealCaskInApplications(_ pkg: BrewPackage) {
        let linked = pkg.linkedAppPath.map { URL(fileURLWithPath: $0).standardizedFileURL.path }
        if let match = apps.first(where: {
            $0.homebrewCaskToken?.lowercased() == pkg.name.lowercased()
                || (linked != nil && $0.bundleURL.standardizedFileURL.path == linked)
        }) {
            inspectApp(match)
        } else if let linked {
            inspectExternalApp(at: URL(fileURLWithPath: linked))
        }
    }

    func zapBrewCask(_ pkg: BrewPackage) async {
        guard pkg.isCask else { return }
        isLoadingBrew = true
        defer { isLoadingBrew = false }
        do {
            let result = try await HomebrewEngine.zapCask(pkg)
            if result.succeeded && pkg.sizeBytes > 0 {
                recordSavings(
                    kind: .homebrewCleanup,
                    label: "Zap \(pkg.displayName)",
                    itemCount: 1 + pkg.zapTargets.count,
                    bytesSaved: pkg.sizeBytes
                )
            }
            DiagnosticLogger.shared.action(category: "Homebrew", "Zapped cask \(pkg.name) (\(pkg.zapTargets.count) zap target(s)).")
            setStatus(
                result.succeeded
                    ? "Zapped \(pkg.displayName) and its Homebrew-declared settings/data."
                    : result.stderr,
                isError: !result.succeeded,
                section: .homebrew
            )
            selectedBrewPackageIDs.remove(pkg.id)
            await loadBrewPackages()
            await refreshApps()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .homebrew)
        }
    }

    func checkUnusedBrewDependencies() async {
        isCheckingUnusedBrewDeps = true
        defer { isCheckingUnusedBrewDeps = false }
        do {
            unusedBrewDependencyNames = try await HomebrewEngine.previewAutoremove()
            showUnusedBrewDepsSheet = true
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .homebrew)
        }
    }

    func removeUnusedBrewDependencies() async {
        let names = unusedBrewDependencyNames
        guard !names.isEmpty else {
            showUnusedBrewDepsSheet = false
            return
        }
        let nameSet = Set(names)
        let estimatedBytes = brewPackages
            .filter { !$0.isCask && nameSet.contains($0.name) }
            .reduce(Int64(0)) { $0 + $1.sizeBytes }

        isLoadingBrew = true
        defer { isLoadingBrew = false }
        showUnusedBrewDepsSheet = false
        do {
            let result = try await HomebrewEngine.runAutoremove()
            if result.succeeded && estimatedBytes > 0 {
                recordSavings(
                    kind: .homebrewCleanup,
                    label: "Homebrew Autoremove (\(names.count) deps)",
                    itemCount: names.count,
                    bytesSaved: estimatedBytes
                )
            }
            DiagnosticLogger.shared.action(category: "Homebrew", "Autoremoved \(names.count) unused dependency formula(e).")
            setStatus(
                result.succeeded
                    ? "Removed \(names.count) unused dependency formula(e) (\(Formatting.byteString(estimatedBytes)))."
                    : result.stderr,
                isError: !result.succeeded,
                section: .homebrew
            )
            unusedBrewDependencyNames = []
            await loadBrewPackages()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .homebrew)
        }
    }

    func upgradeSelectedBrewPackages() async {
        let targets = selectedBrewOutdatedPackages
        guard !targets.isEmpty else { return }
        isLoadingBrew = true
        defer { isLoadingBrew = false }
        do {
            let result = try await HomebrewEngine.upgrade(targets)
            DiagnosticLogger.shared.action(category: "Homebrew", "Upgraded \(targets.count) selected package(s).")
            setStatus(
                result.succeeded ? "Upgraded \(targets.count) Homebrew package(s)." : result.stderr,
                isError: !result.succeeded,
                section: .homebrew
            )
            selectedBrewPackageIDs.removeAll()
            await loadBrewPackages()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .homebrew)
        }
    }

    func uninstallSelectedBrewPackages() async {
        let targets = selectedBrewPackages
        guard !targets.isEmpty else { return }
        let estimatedBytes = targets.reduce(Int64(0)) { $0 + $1.sizeBytes }
        isLoadingBrew = true
        defer { isLoadingBrew = false }
        do {
            let result = try await HomebrewEngine.uninstall(targets)
            if result.succeeded && estimatedBytes > 0 {
                recordSavings(
                    kind: .homebrewCleanup,
                    label: "Homebrew (\(targets.count) packages)",
                    itemCount: targets.count,
                    bytesSaved: estimatedBytes
                )
            }
            DiagnosticLogger.shared.action(category: "Homebrew", "Uninstalled \(targets.count) selected package(s) (\(Formatting.byteString(estimatedBytes))).")
            setStatus(
                result.succeeded ? "Uninstalled \(targets.count) Homebrew package(s)." : result.stderr,
                isError: !result.succeeded,
                section: .homebrew
            )
            selectedBrewPackageIDs.removeAll()
            await loadBrewPackages()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .homebrew)
        }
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
            let report = try await HomebrewEngine.runCleanupDetailed()
            if report.succeeded && report.bytesFreed > 0 {
                recordSavings(
                    kind: .homebrewCleanup,
                    label: "Homebrew Cache Cleanup",
                    itemCount: max(1, report.removedItemCount),
                    bytesSaved: report.bytesFreed
                )
            }
            DiagnosticLogger.shared.action(category: "Homebrew", report.detailMessage)
            setStatus(report.detailMessage, isError: !report.succeeded, section: .homebrew)
            if report.succeeded && report.removedItemCount > 0 {
                await loadBrewPackages()
            }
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
        await refreshFinderExtensionStatus()
    }

    func refreshFinderExtensionStatus() async {
        let pluginkit = URL(fileURLWithPath: "/usr/bin/pluginkit")
        guard let res = try? await SubprocessRunner.runAsync(
            executable: pluginkit,
            arguments: ["-m", "-i", MacintizeConstants.finderExtensionBundleID],
            timeoutSeconds: 10
        ) else {
            finderExtensionEnabled = false
            return
        }
        let lines = res.stdout.components(separatedBy: .newlines)
        finderExtensionEnabled = lines.contains { $0.trimmingCharacters(in: .whitespaces).hasPrefix("+") }
    }

    func toggleFinderExtension(_ enabled: Bool) async {
        let pluginkit = URL(fileURLWithPath: "/usr/bin/pluginkit")
        do {
            let res = try await SubprocessRunner.runAsync(
                executable: pluginkit,
                arguments: ["-e", enabled ? "use" : "ignore", "-i", MacintizeConstants.finderExtensionBundleID],
                timeoutSeconds: 10
            )
            await refreshFinderExtensionStatus()
            if res.succeeded {
                setStatus(
                    enabled
                        ? "Finder Context Menu Extension enabled. Right-click any .app in Finder for \"Uninstall with macintize\"."
                        : "Finder Context Menu Extension disabled."
                )
            } else {
                setStatus(res.stderr.isEmpty ? "Could not update Finder extension." : res.stderr, isError: true)
            }
        } catch {
            setStatus("Could not update Finder extension: \(error.localizedDescription)", isError: true)
        }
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

    // MARK: - Grooper (Chromium Tab Groups & Bookmarks)

    func setShowGrooperTab(_ enabled: Bool) {
        showGrooperTab = enabled
        UserDefaults.standard.set(enabled, forKey: showGrooperTabKey)
        if !enabled && selectedSection == .grooper {
            selectedSection = .statistics
        }
    }

    var selectedGrooperProfile: GrooperBrowserProfile? {
        if let id = selectedGrooperProfileID, let match = grooperProfiles.first(where: { $0.id == id }) {
            return match
        }
        return grooperProfiles.first
    }

    var filteredGrooperTabGroups: [SavedTabGroupItem] {
        var list = grooperTabGroups
        switch grooperTabGroupFilter {
        case .all:
            break
        case .duplicateGroups:
            list = list.filter { grooperDuplicateAnalysis.duplicateGroupIDs.contains($0.guid) }
        case .intraGroupDupes:
            list = list.filter { grooperDuplicateAnalysis.groupsWithIntraGroupDupes.contains($0.guid) }
        case .crossGroupDupes:
            list = list.filter { grooperDuplicateAnalysis.groupsWithCrossGroupDupes.contains($0.guid) }
        case .emptyGroups:
            list = list.filter { grooperDuplicateAnalysis.emptyGroupIDs.contains($0.guid) }
        }
        let q = grooperTabGroupSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter { group in
                group.displayTitle.lowercased().contains(q)
                    || group.tabs.contains { $0.title.lowercased().contains(q) || $0.url.lowercased().contains(q) }
            }
        }
        return list
    }

    var inspectedGrooperGroup: SavedTabGroupItem? {
        let visible = filteredGrooperTabGroups
        if let id = inspectedGrooperGroupID, let match = grooperTabGroups.first(where: { $0.guid == id }) {
            return match
        }
        return visible.first ?? grooperTabGroups.first
    }

    var filteredGrooperBookmarks: [GrooperBookmarkItem] {
        var list = grooperBookmarksSnapshot.items
        if let folderID = grooperBookmarkFolderFilterID {
            list = list.filter { $0.parentID == folderID }
        } else {
            switch grooperBookmarkFilter {
            case .all:
                break
            case .bookmarkBar:
                list = list.filter { $0.rootKey == "bookmark_bar" }
            case .other:
                list = list.filter { $0.rootKey == "other" }
            case .synced:
                list = list.filter { $0.rootKey == "synced" }
            case .duplicates:
                list = list.filter { grooperBookmarksSnapshot.duplicateBookmarkIDs.contains($0.id) }
            case .emptyFolders:
                list = grooperBookmarksSnapshot.folders.filter(\.isEmptyFolder)
            }
        }
        let q = grooperBookmarkSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter {
                $0.displayName.lowercased().contains(q)
                    || ($0.url?.lowercased().contains(q) ?? false)
                    || $0.folderPath.lowercased().contains(q)
            }
        }
        return list
    }

    @discardableResult
    func refreshGrooperRunningState(for browser: ChromiumBrowserKind? = nil) -> Bool {
        var runningByBrowser: [ChromiumBrowserKind: Bool] = [:]
        for idx in grooperProfiles.indices {
            let kind = grooperProfiles[idx].browser
            if kind == .custom {
                grooperProfiles[idx].isBrowserRunning = false
                continue
            }
            let running = runningByBrowser[kind] ?? GrooperEngine.isBrowserRunning(kind)
            runningByBrowser[kind] = running
            if grooperProfiles[idx].isBrowserRunning != running {
                grooperProfiles[idx].isBrowserRunning = running
            }
        }
        if let target = browser {
            guard target != .custom else { return false }
            return runningByBrowser[target] ?? GrooperEngine.isBrowserRunning(target)
        }
        guard let selected = selectedGrooperProfile, selected.browser != .custom else { return false }
        return runningByBrowser[selected.browser] ?? GrooperEngine.isBrowserRunning(selected.browser)
    }

    func refreshGrooperProfiles() async {
        let allDiscovered = GrooperEngine.discoverProfiles(includeUninstalled: true)
        hiddenUninstalledGrooperProfileCount = allDiscovered.filter { !$0.isBrowserInstalled }.count
        var merged = showUninstalledGrooperProfiles
            ? allDiscovered
            : allDiscovered.filter(\.isBrowserInstalled)
        for custom in customGrooperProfiles where !merged.contains(where: { $0.id == custom.id }) {
            merged.append(custom)
        }
        grooperProfiles = merged
        if let currentID = selectedGrooperProfileID, merged.contains(where: { $0.id == currentID }) {
            // Keep existing selection
        } else {
            selectedGrooperProfileID = merged.first(where: { $0.hasLevelDB })?.id ?? merged.first?.id
        }
        await loadSelectedGrooperProfileData()
    }

    func selectGrooperProfile(_ profile: GrooperBrowserProfile) async {
        selectedGrooperProfileID = profile.id
        selectedGrooperGroupIDs.removeAll()
        selectedGrooperTabIDs.removeAll()
        selectedGrooperBookmarkIDs.removeAll()
        inspectedGrooperGroupID = nil
        grooperBookmarkFolderFilterID = nil
        await loadSelectedGrooperProfileData()
    }

    func addCustomGrooperProfile(url: URL) async {
        guard let profile = GrooperEngine.makeCustomProfile(at: url) else {
            setStatus("Selected folder does not contain Sync Data/LevelDB or a Bookmarks file.", isError: true, section: .grooper)
            return
        }
        if !customGrooperProfiles.contains(where: { $0.id == profile.id }) {
            customGrooperProfiles.append(profile)
        }
        selectedGrooperProfileID = profile.id
        await refreshGrooperProfiles()
    }

    func loadSelectedGrooperProfileData() async {
        guard let profile = selectedGrooperProfile else {
            grooperTabGroups = []
            grooperDuplicateAnalysis = .empty
            grooperBookmarksSnapshot = .empty
            grooperBackups = GrooperEngine.listBackups(for: nil)
            return
        }

        isLoadingGrooper = true
        defer { isLoadingGrooper = false }

        // Refresh live running status for this browser.
        let running = GrooperEngine.isBrowserRunning(profile.browser)
        if let idx = grooperProfiles.firstIndex(where: { $0.id == profile.id }) {
            grooperProfiles[idx].isBrowserRunning = running
        }

        let matchMode = grooperURLMatchMode
        let showAll = showAllGrooperBackups

        let loaded = await Task.detached(priority: .userInitiated) { () -> (groups: [SavedTabGroupItem], dupes: GrooperDuplicateAnalysis, bookmarks: GrooperBookmarkSnapshot, backups: [GrooperBackupRecord], errorMessage: String?) in
            var errMessages: [String] = []
            var groups: [SavedTabGroupItem] = []
            if profile.hasLevelDB {
                do {
                    groups = try GrooperEngine.loadSavedTabGroups(for: profile)
                } catch {
                    errMessages.append(error.localizedDescription)
                }
            }
            let dupes = GrooperEngine.analyzeDuplicates(groups: groups, mode: matchMode)

            var bookmarks: GrooperBookmarkSnapshot = .empty
            if profile.hasBookmarks {
                do {
                    bookmarks = try GrooperEngine.loadBookmarks(for: profile, urlMatchMode: matchMode)
                } catch {
                    errMessages.append(error.localizedDescription)
                }
            }

            let backups = GrooperEngine.listBackups(for: showAll ? nil : profile)
            return (groups, dupes, bookmarks, backups, errMessages.isEmpty ? nil : errMessages.joined(separator: " | "))
        }.value

        grooperTabGroups = loaded.groups
        grooperDuplicateAnalysis = loaded.dupes
        grooperBookmarksSnapshot = loaded.bookmarks
        grooperBackups = loaded.backups

        let validGroupIDs = Set(loaded.groups.map(\.guid))
        selectedGrooperGroupIDs.formIntersection(validGroupIDs)
        if let inspected = inspectedGrooperGroupID, !validGroupIDs.contains(inspected) {
            inspectedGrooperGroupID = loaded.groups.first?.guid
        } else if inspectedGrooperGroupID == nil {
            inspectedGrooperGroupID = loaded.groups.first?.guid
        }
        let validTabIDs = Set(loaded.groups.flatMap { $0.tabs.map(\.guid) })
        selectedGrooperTabIDs.formIntersection(validTabIDs)

        let validBookmarkIDs = Set(loaded.bookmarks.items.map(\.id) + loaded.bookmarks.emptyFolderIDs)
        selectedGrooperBookmarkIDs.formIntersection(validBookmarkIDs)

        if let err = loaded.errorMessage {
            setStatus(err, isError: true, section: .grooper)
        }
    }

    func recomputeGrooperDuplicates() {
        grooperDuplicateAnalysis = GrooperEngine.analyzeDuplicates(groups: grooperTabGroups, mode: grooperURLMatchMode)
        if let profile = selectedGrooperProfile, profile.hasBookmarks,
           let snap = try? GrooperEngine.loadBookmarks(for: profile, urlMatchMode: grooperURLMatchMode) {
            grooperBookmarksSnapshot = snap
        }
    }

    func quitSelectedGrooperBrowser(_ browserOverride: ChromiumBrowserKind? = nil) async {
        let targetBrowser = browserOverride ?? selectedGrooperProfile?.browser
        guard let browser = targetBrowser, browser != .custom else { return }
        let stopped = await GrooperEngine.quitBrowser(browser)
        if stopped {
            setStatus("\(browser.displayName) closed cleanly. Ready to edit.", section: .grooper)
        } else {
            setStatus("Please finish closing \(browser.displayName) manually before editing.", isError: true, section: .grooper)
        }
        refreshGrooperRunningState(for: browser)
    }

    func createManualGrooperBackup() async {
        guard let profile = selectedGrooperProfile, !isMutatingGrooper else { return }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            let record = try GrooperEngine.createBackup(for: profile, reason: "manual")
            DiagnosticLogger.shared.action(category: "Grooper", "Created manual backup for \(profile.browser.displayName) (\(record.groupCount) groups, \(record.tabCount) tabs, \(record.bookmarkCount) bookmarks).")
            setStatus("Saved backup for \(profile.fullLabel) (\(Formatting.byteString(record.sizeBytes))).", section: .grooper)
            grooperBackups = GrooperEngine.listBackups(for: showAllGrooperBackups ? nil : profile)
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func deleteSelectedGrooperGroups() async {
        guard let profile = selectedGrooperProfile, !selectedGrooperGroupIDs.isEmpty, !isMutatingGrooper else { return }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            let outcome = try GrooperEngine.deleteTabGroupsAndTabs(
                profile: profile,
                groupIDs: selectedGrooperGroupIDs,
                tabIDs: []
            )
            selectedGrooperGroupIDs.removeAll()
            selectedGrooperTabIDs.removeAll()
            DiagnosticLogger.shared.action(category: "Grooper", "Deleted \(outcome.deletedGroups) tab group(s) and \(outcome.deletedTabs) tab(s) from \(profile.browser.displayName).")
            setStatus("Deleted \(outcome.deletedGroups) group(s) (\(outcome.deletedTabs) tab(s)). Automatic backup saved.", section: .grooper)
            await loadSelectedGrooperProfileData()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func deleteSelectedGrooperTabs() async {
        guard let profile = selectedGrooperProfile, !selectedGrooperTabIDs.isEmpty, !isMutatingGrooper else { return }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            let outcome = try GrooperEngine.deleteTabGroupsAndTabs(
                profile: profile,
                groupIDs: [],
                tabIDs: selectedGrooperTabIDs
            )
            selectedGrooperTabIDs.removeAll()
            DiagnosticLogger.shared.action(category: "Grooper", "Deleted \(outcome.deletedTabs) tab(s) from \(profile.browser.displayName).")
            setStatus("Deleted \(outcome.deletedTabs) tab(s). Automatic backup saved.", section: .grooper)
            await loadSelectedGrooperProfileData()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func intraGroupDuplicateTabIDs(scopedToSelectedGroups: Bool) -> Set<String> {
        let validGroupIDs: Set<String>
        if scopedToSelectedGroups {
            validGroupIDs = selectedGrooperGroupIDs
        } else {
            validGroupIDs = Set(grooperTabGroups.map(\.guid))
        }
        var result = Set<String>()
        for group in grooperTabGroups where validGroupIDs.contains(group.guid) {
            for tab in group.tabs where grooperDuplicateAnalysis.intraGroupDuplicateTabIDs.contains(tab.guid) {
                result.insert(tab.guid)
            }
        }
        return result
    }

    func crossGroupDuplicateTabIDs(scopedToSelectedGroups: Bool) -> Set<String> {
        GrooperEngine.computeCrossGroupTabsToDelete(
            groups: grooperTabGroups,
            scopedGroupIDs: scopedToSelectedGroups ? selectedGrooperGroupIDs : nil,
            mode: grooperURLMatchMode,
            keepStrategy: grooperCrossGroupKeepStrategy
        )
    }

    func deduplicateIntraGroupTabs(scopedToSelectedGroups: Bool) async {
        guard let profile = selectedGrooperProfile, !isMutatingGrooper else { return }
        let tabIDs = intraGroupDuplicateTabIDs(scopedToSelectedGroups: scopedToSelectedGroups)
        guard !tabIDs.isEmpty else {
            setStatus("No duplicate tabs found within those groups.", section: .grooper)
            return
        }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            let outcome = try GrooperEngine.deleteTabGroupsAndTabs(profile: profile, groupIDs: [], tabIDs: tabIDs)
            DiagnosticLogger.shared.action(category: "Grooper", "Removed \(outcome.deletedTabs) intra-group duplicate tab(s) from \(profile.browser.displayName).")
            setStatus("Removed \(outcome.deletedTabs) duplicate tab(s) within groups. Automatic backup saved.", section: .grooper)
            await loadSelectedGrooperProfileData()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func deduplicateCrossGroupTabs(scopedToSelectedGroups: Bool) async {
        guard let profile = selectedGrooperProfile, !isMutatingGrooper else { return }
        let tabIDs = crossGroupDuplicateTabIDs(scopedToSelectedGroups: scopedToSelectedGroups)
        guard !tabIDs.isEmpty else {
            setStatus("No duplicate tabs found across those groups.", section: .grooper)
            return
        }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            let outcome = try GrooperEngine.deleteTabGroupsAndTabs(profile: profile, groupIDs: [], tabIDs: tabIDs)
            DiagnosticLogger.shared.action(category: "Grooper", "Removed \(outcome.deletedTabs) cross-group duplicate tab(s) from \(profile.browser.displayName).")
            setStatus("Removed \(outcome.deletedTabs) duplicate tab(s) across groups (\(grooperCrossGroupKeepStrategy.rawValue)). Automatic backup saved.", section: .grooper)
            await loadSelectedGrooperProfileData()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func deleteSelectedGrooperBookmarks() async {
        guard let profile = selectedGrooperProfile, !selectedGrooperBookmarkIDs.isEmpty, !isMutatingGrooper else { return }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            let outcome = try GrooperEngine.deleteBookmarks(profile: profile, idsToDelete: selectedGrooperBookmarkIDs)
            selectedGrooperBookmarkIDs.removeAll()
            DiagnosticLogger.shared.action(category: "Grooper", "Deleted \(outcome.deletedCount) bookmark item(s) from \(profile.browser.displayName).")
            setStatus("Deleted \(outcome.deletedCount) bookmark item(s). Automatic backup saved.", section: .grooper)
            await loadSelectedGrooperProfileData()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func removeEmptyGrooperBookmarkFolders() async {
        guard let profile = selectedGrooperProfile, !grooperBookmarksSnapshot.emptyFolderIDs.isEmpty, !isMutatingGrooper else { return }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            let outcome = try GrooperEngine.deleteBookmarks(profile: profile, idsToDelete: grooperBookmarksSnapshot.emptyFolderIDs)
            DiagnosticLogger.shared.action(category: "Grooper", "Removed \(outcome.deletedCount) empty bookmark folder(s) from \(profile.browser.displayName).")
            setStatus("Removed \(outcome.deletedCount) empty bookmark folder(s). Automatic backup saved.", section: .grooper)
            await loadSelectedGrooperProfileData()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func editGrooperBookmark(id: String, name: String, url: String?) async {
        guard let profile = selectedGrooperProfile, !isMutatingGrooper else { return }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            _ = try GrooperEngine.updateBookmark(profile: profile, bookmarkID: id, newName: name, newURL: url)
            DiagnosticLogger.shared.action(category: "Grooper", "Updated a bookmark in \(profile.browser.displayName).")
            setStatus("Bookmark updated. Automatic backup saved.", section: .grooper)
            await loadSelectedGrooperProfileData()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func moveSelectedGrooperBookmarks(toFolderID destinationFolderID: String) async {
        guard let profile = selectedGrooperProfile, !selectedGrooperBookmarkIDs.isEmpty, !isMutatingGrooper else { return }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            let outcome = try GrooperEngine.moveBookmarks(
                profile: profile,
                bookmarkIDs: selectedGrooperBookmarkIDs,
                destinationFolderID: destinationFolderID
            )
            selectedGrooperBookmarkIDs.removeAll()
            DiagnosticLogger.shared.action(category: "Grooper", "Moved \(outcome.movedCount) bookmark(s) in \(profile.browser.displayName).")
            setStatus("Moved \(outcome.movedCount) bookmark(s). Automatic backup saved.", section: .grooper)
            await loadSelectedGrooperProfileData()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func restoreGrooperBackup(_ record: GrooperBackupRecord, scope: GrooperBackupScope) async {
        guard !isMutatingGrooper else { return }
        isMutatingGrooper = true
        defer { isMutatingGrooper = false }
        do {
            _ = try GrooperEngine.restoreBackup(record, scope: scope)
            DiagnosticLogger.shared.action(category: "Grooper", "Restored \(scope.rawValue) backup for \(record.browserName).")
            setStatus("Restored \(scope.rawValue) for \(record.browserName) — \(record.profileDisplayName). A pre-restore safety backup was saved.", section: .grooper)
            await loadSelectedGrooperProfileData()
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }

    func deleteGrooperBackup(_ record: GrooperBackupRecord) {
        do {
            try GrooperEngine.deleteBackup(record)
            grooperBackups = GrooperEngine.listBackups(for: showAllGrooperBackups ? nil : selectedGrooperProfile)
            setStatus("Deleted backup snapshot.", section: .grooper)
        } catch {
            setStatus(error.localizedDescription, isError: true, section: .grooper)
        }
    }
}

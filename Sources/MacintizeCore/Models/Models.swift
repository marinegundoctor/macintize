import Foundation

public enum MachOArchitecture: String, Codable, Sendable, CaseIterable, Identifiable {
    case arm64
    case x86_64
    case universal
    case unknown

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .arm64: return "Apple Silicon"
        case .x86_64: return "Intel"
        case .universal: return "Universal"
        case .unknown: return "Unknown"
        }
    }
}

public enum AppSource: String, Codable, Sendable, CaseIterable {
    case user
    case appStore
    case homebrew
    case system

    public var displayName: String {
        switch self {
        case .user: return "Direct"
        case .appStore: return "App Store"
        case .homebrew: return "Homebrew"
        case .system: return "System"
        }
    }
}

public enum ScanSensitivity: String, Codable, Sendable, CaseIterable, Identifiable {
    case strict
    case balanced
    case deep

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .strict: return "Strict"
        case .balanced: return "Balanced"
        case .deep: return "Deep"
        }
    }

    public var summary: String {
        switch self {
        case .strict: return "Exact bundle ID, container metadata, and app group matches."
        case .balanced: return "Includes exact app name matches (4+ chars) in standard Library folders."
        case .deep: return "Adds vendor-prefix and package receipt correlation for thorough cleanup."
        }
    }
}

public struct InstalledApp: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let name: String
    public let bundleIdentifier: String
    public let version: String
    public let bundleURL: URL
    public let executableName: String?
    public let architecture: MachOArchitecture
    public let source: AppSource
    public let sizeBytes: Int64
    public let isRunning: Bool
    public let installedDate: Date?
    public let lastModified: Date?
    public let lastUsedDate: Date?
    public let teamIdentifier: String?
    public let homebrewCaskToken: String?
    public let appCategory: String?
    public let copyrightText: String?

    public init(
        id: String? = nil,
        name: String,
        bundleIdentifier: String,
        version: String,
        bundleURL: URL,
        executableName: String?,
        architecture: MachOArchitecture,
        source: AppSource,
        sizeBytes: Int64,
        isRunning: Bool,
        installedDate: Date? = nil,
        lastModified: Date?,
        lastUsedDate: Date? = nil,
        teamIdentifier: String? = nil,
        homebrewCaskToken: String? = nil,
        appCategory: String? = nil,
        copyrightText: String? = nil
    ) {
        self.id = id ?? bundleURL.path
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.version = version
        self.bundleURL = bundleURL
        self.executableName = executableName
        self.architecture = architecture
        self.source = source
        self.sizeBytes = sizeBytes
        self.isRunning = isRunning
        self.installedDate = installedDate
        self.lastModified = lastModified
        self.lastUsedDate = lastUsedDate
        self.teamIdentifier = teamIdentifier
        self.homebrewCaskToken = homebrewCaskToken
        self.appCategory = appCategory
        self.copyrightText = copyrightText
    }
}

public enum ArtifactCategory: String, Codable, Sendable, CaseIterable {
    case appBundle = "Application"
    case appSupport = "Application Support"
    case cache = "Caches"
    case preferences = "Preferences"
    case container = "Containers"
    case groupContainer = "Group Containers"
    case savedState = "Saved State"
    case httpStorage = "HTTP Storage"
    case webKit = "WebKit Data"
    case cookies = "Cookies"
    case scripts = "Application Scripts"
    case logs = "Logs"
    case launchAgent = "Launch Agents"
    case launchDaemon = "Launch Daemons"
    case privilegedHelper = "Privileged Helpers"
    case other = "Other"
}

public enum MatchConfidence: String, Codable, Sendable {
    case exact
    case high
    case heuristic
}

public struct RelatedArtifact: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let url: URL
    public let category: ArtifactCategory
    public let sizeBytes: Int64
    public let confidence: MatchConfidence
    public let reason: String
    public let requiresElevation: Bool
    public let isSelectedByDefault: Bool

    public init(
        url: URL,
        category: ArtifactCategory,
        sizeBytes: Int64,
        confidence: MatchConfidence,
        reason: String,
        requiresElevation: Bool,
        isSelectedByDefault: Bool = true
    ) {
        self.id = url.path
        self.url = url
        self.category = category
        self.sizeBytes = sizeBytes
        self.confidence = confidence
        self.reason = reason
        self.requiresElevation = requiresElevation
        self.isSelectedByDefault = isSelectedByDefault
    }
}

public struct OrphanItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let url: URL
    public let category: ArtifactCategory
    public let inferredIdentifier: String
    public let sizeBytes: Int64
    public let lastModified: Date?
    public let requiresElevation: Bool
    public let isNamedFolderMatch: Bool

    public init(
        url: URL,
        category: ArtifactCategory,
        inferredIdentifier: String,
        sizeBytes: Int64,
        lastModified: Date?,
        requiresElevation: Bool,
        isNamedFolderMatch: Bool = false
    ) {
        self.id = url.path
        self.url = url
        self.category = category
        self.inferredIdentifier = inferredIdentifier
        self.sizeBytes = sizeBytes
        self.lastModified = lastModified
        self.requiresElevation = requiresElevation
        self.isNamedFolderMatch = isNamedFolderMatch
    }
}

public struct TrashItemRecord: Codable, Hashable, Sendable {
    public let originalPath: String
    public let trashedPath: String
    public let sizeBytes: Int64
    public let requiresElevation: Bool

    public init(originalPath: String, trashedPath: String, sizeBytes: Int64, requiresElevation: Bool) {
        self.originalPath = originalPath
        self.trashedPath = trashedPath
        self.sizeBytes = sizeBytes
        self.requiresElevation = requiresElevation
    }
}

public struct TrashBatchRecord: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let label: String
    public let createdAt: Date
    public let batchDirectory: String
    public let totalBytes: Int64
    public let items: [TrashItemRecord]

    public init(
        id: UUID = UUID(),
        label: String,
        createdAt: Date = Date(),
        batchDirectory: String,
        totalBytes: Int64,
        items: [TrashItemRecord]
    ) {
        self.id = id
        self.label = label
        self.createdAt = createdAt
        self.batchDirectory = batchDirectory
        self.totalBytes = totalBytes
        self.items = items
    }
}

public enum DevCacheImpactLevel: String, Codable, Sendable, Hashable, CaseIterable {
    case low = "Low Impact"
    case medium = "Rebuilds / Re-fetches"
    case highRedownload = "Large Re-download"
    case caution = "Caution — Not Rebuildable"
}

public struct DevCacheSubItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let name: String
    public let url: URL
    public let sizeBytes: Int64
    public let modifiedAt: Date?
    public let isDirectory: Bool

    public init(
        name: String,
        url: URL,
        sizeBytes: Int64,
        modifiedAt: Date? = nil,
        isDirectory: Bool = true
    ) {
        self.id = url.path
        self.name = name
        self.url = url
        self.sizeBytes = sizeBytes
        self.modifiedAt = modifiedAt
        self.isDirectory = isDirectory
    }
}

public struct DevCacheItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let name: String
    public let tool: String
    public let url: URL
    public let sizeBytes: Int64
    public let impactLevel: DevCacheImpactLevel
    public let contentsSummary: String
    public let removalImpact: String
    public let recommendation: String

    public init(
        name: String,
        tool: String,
        url: URL,
        sizeBytes: Int64,
        impactLevel: DevCacheImpactLevel = .medium,
        contentsSummary: String = "",
        removalImpact: String = "",
        recommendation: String = ""
    ) {
        self.id = url.path
        self.name = name
        self.tool = tool
        self.url = url
        self.sizeBytes = sizeBytes
        self.impactLevel = impactLevel
        self.contentsSummary = contentsSummary
        self.removalImpact = removalImpact
        self.recommendation = recommendation
    }
}

public enum LaunchItemDomain: String, Codable, Sendable {
    case userAgent = "User Agent"
    case globalAgent = "Global Agent"
    case globalDaemon = "Global Daemon"

    public var plainEnglishScope: String {
        switch self {
        case .userAgent: return "My Account"
        case .globalAgent: return "All Users"
        case .globalDaemon: return "System-Wide"
        }
    }

    public var plainEnglishExplanation: String {
        switch self {
        case .userAgent:
            return "Runs only when you are logged in to your Mac. You can pause, resume, or remove it without an admin password."
        case .globalAgent:
            return "Runs for every user account when someone logs in. Removing or changing it usually requires an administrator password."
        case .globalDaemon:
            return "Runs in the background for the entire Mac even before anyone logs in. Removing it requires an administrator password and should be done carefully."
        }
    }
}

public struct LaunchServiceItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let label: String
    public let plistURL: URL
    public let domain: LaunchItemDomain
    public let executablePath: String?
    public let programArguments: [String]
    public let isExecutableMissing: Bool
    public let runAtLoad: Bool
    public let keepAlive: Bool
    public let isLoaded: Bool
    public let isDisabled: Bool
    public let friendlyName: String
    public let vendorName: String?
    public let roleSummary: String
    public let scheduleDescription: String?
    public let associatedAppPath: String?

    public var associatedAppURL: URL? {
        associatedAppPath.map { URL(fileURLWithPath: $0) }
    }

    public var fullCommandString: String {
        if !programArguments.isEmpty {
            return programArguments.joined(separator: " ")
        }
        return executablePath ?? plistURL.path
    }

    public init(
        label: String,
        plistURL: URL,
        domain: LaunchItemDomain,
        executablePath: String?,
        programArguments: [String] = [],
        isExecutableMissing: Bool,
        runAtLoad: Bool,
        keepAlive: Bool,
        isLoaded: Bool,
        isDisabled: Bool = false,
        friendlyName: String = "",
        vendorName: String? = nil,
        roleSummary: String = "",
        scheduleDescription: String? = nil,
        associatedAppPath: String? = nil
    ) {
        self.id = plistURL.path
        self.label = label
        self.plistURL = plistURL
        self.domain = domain
        self.executablePath = executablePath
        self.programArguments = programArguments
        self.isExecutableMissing = isExecutableMissing
        self.runAtLoad = runAtLoad
        self.keepAlive = keepAlive
        self.isLoaded = isLoaded
        self.isDisabled = isDisabled
        self.friendlyName = friendlyName.isEmpty ? label : friendlyName
        self.vendorName = vendorName
        self.roleSummary = roleSummary
        self.scheduleDescription = scheduleDescription
        self.associatedAppPath = associatedAppPath
    }
}

public struct PackageReceipt: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let packageID: String
    public let version: String
    public let volume: String
    public let installLocation: String
    public let installTime: Date?

    public init(
        packageID: String,
        version: String,
        volume: String,
        installLocation: String,
        installTime: Date?
    ) {
        self.id = packageID
        self.packageID = packageID
        self.version = version
        self.volume = volume
        self.installLocation = installLocation
        self.installTime = installTime
    }
}

public struct ThinningReport: Codable, Sendable, Equatable {
    public let bundlePath: String
    public let targetArchitecture: String
    public let dryRun: Bool
    public let scannedBinaryCount: Int
    public let thinnedBinaryCount: Int
    public let bytesBefore: UInt64
    public let bytesSaved: UInt64
    public let failedBinaries: [String]
    public let resigned: Bool

    public init(
        bundlePath: String,
        targetArchitecture: String,
        dryRun: Bool,
        scannedBinaryCount: Int,
        thinnedBinaryCount: Int,
        bytesBefore: UInt64,
        bytesSaved: UInt64,
        failedBinaries: [String],
        resigned: Bool
    ) {
        self.bundlePath = bundlePath
        self.targetArchitecture = targetArchitecture
        self.dryRun = dryRun
        self.scannedBinaryCount = scannedBinaryCount
        self.thinnedBinaryCount = thinnedBinaryCount
        self.bytesBefore = bytesBefore
        self.bytesSaved = bytesSaved
        self.failedBinaries = failedBinaries
        self.resigned = resigned
    }
}

public struct BrewPackage: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let name: String
    public let displayName: String
    public let version: String
    public let latestVersion: String?
    public let isCask: Bool
    public let isOutdated: Bool
    public let descriptionText: String
    public let sizeBytes: Int64
    public let homepage: String?
    public let tap: String
    public let license: String?
    public let installedDate: Date?
    public let installedOnRequest: Bool
    public let dependencies: [String]
    public let dependents: [String]
    public let caveats: String?
    public let autoUpdates: Bool
    public let isPinned: Bool
    public let isDeprecated: Bool
    public let installPaths: [String]
    public let linkedAppPath: String?
    public let zapTargets: [String]

    public var linkedAppURL: URL? {
        linkedAppPath.map { URL(fileURLWithPath: $0) }
    }

    public init(
        name: String,
        displayName: String? = nil,
        version: String,
        latestVersion: String? = nil,
        isCask: Bool,
        isOutdated: Bool = false,
        descriptionText: String = "",
        sizeBytes: Int64 = 0,
        homepage: String? = nil,
        tap: String = "",
        license: String? = nil,
        installedDate: Date? = nil,
        installedOnRequest: Bool = true,
        dependencies: [String] = [],
        dependents: [String] = [],
        caveats: String? = nil,
        autoUpdates: Bool = false,
        isPinned: Bool = false,
        isDeprecated: Bool = false,
        installPaths: [String] = [],
        linkedAppPath: String? = nil,
        zapTargets: [String] = []
    ) {
        self.id = "\(isCask ? "cask" : "formula"):\(name)"
        self.name = name
        self.displayName = (displayName?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false) ? displayName! : name
        self.version = version
        self.latestVersion = latestVersion
        self.isCask = isCask
        self.isOutdated = isOutdated
        self.descriptionText = descriptionText
        self.sizeBytes = sizeBytes
        self.homepage = homepage
        self.tap = tap
        self.license = license
        self.installedDate = installedDate
        self.installedOnRequest = installedOnRequest
        self.dependencies = dependencies
        self.dependents = dependents
        self.caveats = caveats
        self.autoUpdates = autoUpdates
        self.isPinned = isPinned
        self.isDeprecated = isDeprecated
        self.installPaths = installPaths
        self.linkedAppPath = linkedAppPath
        self.zapTargets = zapTargets
    }
}

public struct BrewCleanupReport: Sendable, Equatable {
    public let succeeded: Bool
    public let removedItemCount: Int
    public let bytesFreed: Int64
    public let detailMessage: String
    public let rawOutput: String

    public init(
        succeeded: Bool,
        removedItemCount: Int,
        bytesFreed: Int64,
        detailMessage: String,
        rawOutput: String
    ) {
        self.succeeded = succeeded
        self.removedItemCount = removedItemCount
        self.bytesFreed = bytesFreed
        self.detailMessage = detailMessage
        self.rawOutput = rawOutput
    }
}

public struct DoctorReport: Codable, Sendable {
    public let version: String
    public let macOSVersion: String
    public let architecture: String
    public let hasFullDiskAccess: Bool
    public let helperStatus: String
    public let cliSymlinkInstalled: Bool
    public let cliSymlinkTarget: String?
    public let homebrewPath: String?
    public let appSupportDirectory: String
    public let logsDirectory: String
}

public enum SavingsEventKind: String, Codable, Sendable, CaseIterable {
    case appUninstall = "App Uninstall"
    case orphanCleanup = "Orphan Cleanup"
    case devCaches = "Developer Caches"
    case binaryThinning = "Universal Thinning"
    case launchService = "Launch Services"
    case homebrewCleanup = "Homebrew Cleanup"
    case diskVisualizer = "Disk Visualizer"
}

public struct SavingsEvent: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let kind: SavingsEventKind
    public let label: String
    public let itemCount: Int
    public let bytesSaved: Int64

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        kind: SavingsEventKind,
        label: String,
        itemCount: Int,
        bytesSaved: Int64
    ) {
        self.id = id
        self.timestamp = timestamp
        self.kind = kind
        self.label = label
        self.itemCount = itemCount
        self.bytesSaved = bytesSaved
    }
}

public struct SavingsSummary: Sendable, Equatable {
    public let todayBytes: Int64
    public let weekBytes: Int64
    public let monthBytes: Int64
    public let allTimeBytes: Int64
    public let totalEvents: Int
    public let byKind: [SavingsEventKind: Int64]
}

// MARK: - Disk Space Built-In Compression

public enum DiskCompressionMethod: String, CaseIterable, Identifiable, Codable, Sendable {
    case zipDitto = "zip-ditto"
    case zipCustom = "zip-custom"
    case appleArchiveLZFSE = "aa-lzfse"
    case appleArchiveLZMA = "aa-lzma"
    case appleArchiveLZ4 = "aa-lz4"
    case tarXZ = "tar-xz"
    case tarGZ = "tar-gz"

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .zipDitto, .zipCustom: return "zip"
        case .appleArchiveLZFSE, .appleArchiveLZMA, .appleArchiveLZ4: return "aar"
        case .tarXZ: return "tar.xz"
        case .tarGZ: return "tar.gz"
        }
    }

    public var displayName: String {
        switch self {
        case .zipDitto: return "ZIP (macOS Native)"
        case .zipCustom: return "ZIP (Custom Level 1–9)"
        case .appleArchiveLZFSE: return "Apple Archive (LZFSE — Fast & Modern)"
        case .appleArchiveLZMA: return "Apple Archive (LZMA — Smallest)"
        case .appleArchiveLZ4: return "Apple Archive (LZ4 — Ultra-Fast)"
        case .tarXZ: return "Tar + XZ (Maximum Compression)"
        case .tarGZ: return "Tar + Gzip (Unix Standard)"
        }
    }

    public var shortBadge: String {
        switch self {
        case .zipDitto, .zipCustom: return "ZIP"
        case .appleArchiveLZFSE: return "AAR · LZFSE"
        case .appleArchiveLZMA: return "AAR · LZMA"
        case .appleArchiveLZ4: return "AAR · LZ4"
        case .tarXZ: return "TAR.XZ"
        case .tarGZ: return "TAR.GZ"
        }
    }

    public var summary: String {
        switch self {
        case .zipDitto:
            return "Universal ZIP via Apple's ditto. Preserves macOS metadata, tags, and resource forks."
        case .zipCustom:
            return "Standard ZIP via Info-ZIP with adjustable compression level (1 fastest to 9 smallest)."
        case .appleArchiveLZFSE:
            return "Multi-threaded Apple Archive with LZFSE. Fast, strong compression; opens natively in macOS."
        case .appleArchiveLZMA:
            return "Multi-threaded Apple Archive with LZMA. High compression ratio; opens natively in macOS."
        case .appleArchiveLZ4:
            return "Multi-threaded Apple Archive with LZ4. Very fast archiving for large folders and logs."
        case .tarXZ:
            return "POSIX tar with XZ compression. Very small archives for text/code; slower to compress."
        case .tarGZ:
            return "POSIX tar with Gzip. Widely supported across macOS, Linux, and backup tools."
        }
    }

    public var supportsCompressionLevel: Bool {
        self == .zipCustom
    }
}

public enum DiskCompressionPostAction: String, CaseIterable, Identifiable, Codable, Sendable {
    case keepOriginal = "keep"
    case trashOriginal = "trash"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .keepOriginal: return "Keep Original"
        case .trashOriginal: return "Move Original to Trash"
        }
    }
}

public struct DiskCompressionSettings: Codable, Hashable, Sendable {
    public var method: DiskCompressionMethod
    public var zipLevel: Int
    public var postAction: DiskCompressionPostAction
    public var alwaysUseWithoutPrompt: Bool

    public init(
        method: DiskCompressionMethod = .zipDitto,
        zipLevel: Int = 6,
        postAction: DiskCompressionPostAction = .keepOriginal,
        alwaysUseWithoutPrompt: Bool = false
    ) {
        self.method = method
        self.zipLevel = min(9, max(1, zipLevel))
        self.postAction = postAction
        self.alwaysUseWithoutPrompt = alwaysUseWithoutPrompt
    }
}

public struct DiskCompressionResult: Sendable {
    public let sourceURL: URL
    public let archiveURL: URL
    public let method: DiskCompressionMethod
    public let originalBytes: Int64
    public let archiveBytes: Int64
    public let originalTrashed: Bool
    public let trashFailureMessage: String?
    public let trashBatch: TrashBatchRecord?

    public var bytesSaved: Int64 {
        originalTrashed ? max(0, originalBytes - archiveBytes) : 0
    }

    public var compressionRatioPercent: Int {
        guard originalBytes > 0 else { return 0 }
        let ratio = (1.0 - (Double(archiveBytes) / Double(originalBytes))) * 100.0
        return Int(ratio.rounded())
    }

    public init(
        sourceURL: URL,
        archiveURL: URL,
        method: DiskCompressionMethod,
        originalBytes: Int64,
        archiveBytes: Int64,
        originalTrashed: Bool,
        trashFailureMessage: String? = nil,
        trashBatch: TrashBatchRecord? = nil
    ) {
        self.sourceURL = sourceURL
        self.archiveURL = archiveURL
        self.method = method
        self.originalBytes = originalBytes
        self.archiveBytes = archiveBytes
        self.originalTrashed = originalTrashed
        self.trashFailureMessage = trashFailureMessage
        self.trashBatch = trashBatch
    }
}

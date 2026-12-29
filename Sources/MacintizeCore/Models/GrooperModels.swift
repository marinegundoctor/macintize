import Foundation

public enum ChromiumBrowserKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case chrome
    case chromeBeta
    case chromeCanary
    case brave
    case edge
    case arc
    case vivaldi
    case comet
    case chromium
    case opera
    case dia
    case custom

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .chrome: return "Google Chrome"
        case .chromeBeta: return "Google Chrome Beta"
        case .chromeCanary: return "Google Chrome Canary"
        case .brave: return "Brave Browser"
        case .edge: return "Microsoft Edge"
        case .arc: return "Arc"
        case .vivaldi: return "Vivaldi"
        case .comet: return "Comet"
        case .chromium: return "Chromium"
        case .opera: return "Opera"
        case .dia: return "Dia"
        case .custom: return "Custom Profile"
        }
    }

    public var applicationSupportSubpath: String {
        switch self {
        case .chrome: return "Google/Chrome"
        case .chromeBeta: return "Google/Chrome Beta"
        case .chromeCanary: return "Google/Chrome Canary"
        case .brave: return "BraveSoftware/Brave-Browser"
        case .edge: return "Microsoft Edge"
        case .arc: return "Arc/User Data"
        case .vivaldi: return "Vivaldi"
        case .comet: return "Comet"
        case .chromium: return "Chromium"
        case .opera: return "com.operasoftware.Opera"
        case .dia: return "Dia/User Data"
        case .custom: return ""
        }
    }

    public var bundleIdentifier: String {
        switch self {
        case .chrome: return "com.google.Chrome"
        case .chromeBeta: return "com.google.Chrome.beta"
        case .chromeCanary: return "com.google.Chrome.canary"
        case .brave: return "com.brave.Browser"
        case .edge: return "com.microsoft.edgemac"
        case .arc: return "company.thebrowser.Browser"
        case .vivaldi: return "com.vivaldi.Vivaldi"
        case .comet: return "ai.perplexity.comet"
        case .chromium: return "org.chromium.Chromium"
        case .opera: return "com.operasoftware.Opera"
        case .dia: return "company.thebrowser.dia"
        case .custom: return ""
        }
    }

    public var appBundleName: String {
        switch self {
        case .chrome: return "Google Chrome.app"
        case .chromeBeta: return "Google Chrome Beta.app"
        case .chromeCanary: return "Google Chrome Canary.app"
        case .brave: return "Brave Browser.app"
        case .edge: return "Microsoft Edge.app"
        case .arc: return "Arc.app"
        case .vivaldi: return "Vivaldi.app"
        case .comet: return "Comet.app"
        case .chromium: return "Chromium.app"
        case .opera: return "Opera.app"
        case .dia: return "Dia.app"
        case .custom: return ""
        }
    }

    public static var discoverableCases: [ChromiumBrowserKind] {
        allCases.filter { $0 != .custom }
    }
}

public struct GrooperBrowserProfile: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let browser: ChromiumBrowserKind
    public let directoryName: String
    public let displayName: String
    public let profileURL: URL
    public let levelDBURL: URL
    public let bookmarksURL: URL
    public let hasLevelDB: Bool
    public let hasBookmarks: Bool
    public let isBrowserInstalled: Bool
    public var isBrowserRunning: Bool

    public var fullLabel: String {
        "\(browser.displayName) — \(displayName)"
    }

    public init(
        browser: ChromiumBrowserKind,
        directoryName: String,
        displayName: String,
        profileURL: URL,
        levelDBURL: URL,
        bookmarksURL: URL,
        hasLevelDB: Bool,
        hasBookmarks: Bool,
        isBrowserInstalled: Bool = true,
        isBrowserRunning: Bool = false
    ) {
        self.id = profileURL.standardizedFileURL.path
        self.browser = browser
        self.directoryName = directoryName
        self.displayName = displayName
        self.profileURL = profileURL.standardizedFileURL
        self.levelDBURL = levelDBURL.standardizedFileURL
        self.bookmarksURL = bookmarksURL.standardizedFileURL
        self.hasLevelDB = hasLevelDB
        self.hasBookmarks = hasBookmarks
        self.isBrowserInstalled = isBrowserInstalled
        self.isBrowserRunning = isBrowserRunning
    }
}

public enum SavedTabGroupColor: Int, CaseIterable, Codable, Sendable {
    case unspecified = 0
    case grey = 1
    case blue = 2
    case red = 3
    case yellow = 4
    case green = 5
    case pink = 6
    case purple = 7
    case cyan = 8
    case orange = 9

    public var displayName: String {
        switch self {
        case .unspecified: return "Default"
        case .grey: return "Grey"
        case .blue: return "Blue"
        case .red: return "Red"
        case .yellow: return "Yellow"
        case .green: return "Green"
        case .pink: return "Pink"
        case .purple: return "Purple"
        case .cyan: return "Cyan"
        case .orange: return "Orange"
        }
    }
}

public struct SavedTabItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let guid: String
    public let groupGuid: String
    public let title: String
    public let url: String
    public let position: Int64
    public let createdAt: Date?
    public let updatedAt: Date?
    public let hasSyncMetadata: Bool

    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? url : trimmed
    }

    public init(
        guid: String,
        groupGuid: String,
        title: String,
        url: String,
        position: Int64,
        createdAt: Date?,
        updatedAt: Date?,
        hasSyncMetadata: Bool
    ) {
        self.id = guid
        self.guid = guid
        self.groupGuid = groupGuid
        self.title = title
        self.url = url
        self.position = position
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.hasSyncMetadata = hasSyncMetadata
    }
}

public struct SavedTabGroupItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let guid: String
    public let title: String
    public let color: SavedTabGroupColor
    public let position: Int64
    public let pinnedPosition: Int64?
    public let createdAt: Date?
    public let updatedAt: Date?
    public let hasSyncMetadata: Bool
    public var tabs: [SavedTabItem]

    public var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Untitled Group" : trimmed
    }

    public init(
        guid: String,
        title: String,
        color: SavedTabGroupColor,
        position: Int64,
        pinnedPosition: Int64?,
        createdAt: Date?,
        updatedAt: Date?,
        hasSyncMetadata: Bool,
        tabs: [SavedTabItem] = []
    ) {
        self.id = guid
        self.guid = guid
        self.title = title
        self.color = color
        self.position = position
        self.pinnedPosition = pinnedPosition
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.hasSyncMetadata = hasSyncMetadata
        self.tabs = tabs
    }
}

public enum GrooperURLMatchMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case normalized = "Normalized URL"
    case exact = "Exact URL"

    public var id: String { rawValue }
}

public enum GrooperCrossGroupKeepStrategy: String, CaseIterable, Identifiable, Codable, Sendable {
    case newestGroup = "Keep in Newest Group"
    case oldestGroup = "Keep in Oldest Group"
    case largestGroup = "Keep in Largest Group"

    public var id: String { rawValue }
}

public struct GrooperDuplicateAnalysis: Sendable, Equatable {
    public let duplicateGroupClusters: [[String]]
    public let duplicateGroupIDs: Set<String>
    public let redundantDuplicateGroupIDs: Set<String>
    public let intraGroupDuplicateTabIDs: Set<String>
    public let groupsWithIntraGroupDupes: Set<String>
    public let crossGroupDuplicateTabIDsByGroup: [String: Set<String>]
    public let tabOtherGroupNames: [String: [String]]
    public let groupsWithCrossGroupDupes: Set<String>
    public let emptyGroupIDs: Set<String>

    public static let empty = GrooperDuplicateAnalysis(
        duplicateGroupClusters: [],
        duplicateGroupIDs: [],
        redundantDuplicateGroupIDs: [],
        intraGroupDuplicateTabIDs: [],
        groupsWithIntraGroupDupes: [],
        crossGroupDuplicateTabIDsByGroup: [:],
        tabOtherGroupNames: [:],
        groupsWithCrossGroupDupes: [],
        emptyGroupIDs: []
    )

    public init(
        duplicateGroupClusters: [[String]],
        duplicateGroupIDs: Set<String>,
        redundantDuplicateGroupIDs: Set<String>,
        intraGroupDuplicateTabIDs: Set<String>,
        groupsWithIntraGroupDupes: Set<String>,
        crossGroupDuplicateTabIDsByGroup: [String: Set<String>],
        tabOtherGroupNames: [String: [String]],
        groupsWithCrossGroupDupes: Set<String>,
        emptyGroupIDs: Set<String>
    ) {
        self.duplicateGroupClusters = duplicateGroupClusters
        self.duplicateGroupIDs = duplicateGroupIDs
        self.redundantDuplicateGroupIDs = redundantDuplicateGroupIDs
        self.intraGroupDuplicateTabIDs = intraGroupDuplicateTabIDs
        self.groupsWithIntraGroupDupes = groupsWithIntraGroupDupes
        self.crossGroupDuplicateTabIDsByGroup = crossGroupDuplicateTabIDsByGroup
        self.tabOtherGroupNames = tabOtherGroupNames
        self.groupsWithCrossGroupDupes = groupsWithCrossGroupDupes
        self.emptyGroupIDs = emptyGroupIDs
    }
}

public enum GrooperBookmarkKind: String, Codable, Sendable {
    case url
    case folder
}

public struct GrooperBookmarkItem: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let guid: String
    public let name: String
    public let url: String?
    public let kind: GrooperBookmarkKind
    public let rootKey: String
    public let folderPath: String
    public let parentID: String
    public let dateAdded: Date?
    public let childCount: Int
    public let isEmptyFolder: Bool

    public var displayName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return url ?? "(Untitled)"
    }

    public init(
        id: String,
        guid: String,
        name: String,
        url: String?,
        kind: GrooperBookmarkKind,
        rootKey: String,
        folderPath: String,
        parentID: String,
        dateAdded: Date?,
        childCount: Int,
        isEmptyFolder: Bool
    ) {
        self.id = id
        self.guid = guid
        self.name = name
        self.url = url
        self.kind = kind
        self.rootKey = rootKey
        self.folderPath = folderPath
        self.parentID = parentID
        self.dateAdded = dateAdded
        self.childCount = childCount
        self.isEmptyFolder = isEmptyFolder
    }
}

public struct GrooperBookmarkSnapshot: Sendable {
    public let items: [GrooperBookmarkItem]
    public let folders: [GrooperBookmarkItem]
    public let duplicateBookmarkIDs: Set<String>
    public let redundantDuplicateBookmarkIDs: Set<String>
    public let emptyFolderIDs: Set<String>

    public static let empty = GrooperBookmarkSnapshot(
        items: [],
        folders: [],
        duplicateBookmarkIDs: [],
        redundantDuplicateBookmarkIDs: [],
        emptyFolderIDs: []
    )

    public init(
        items: [GrooperBookmarkItem],
        folders: [GrooperBookmarkItem],
        duplicateBookmarkIDs: Set<String>,
        redundantDuplicateBookmarkIDs: Set<String>,
        emptyFolderIDs: Set<String>
    ) {
        self.items = items
        self.folders = folders
        self.duplicateBookmarkIDs = duplicateBookmarkIDs
        self.redundantDuplicateBookmarkIDs = redundantDuplicateBookmarkIDs
        self.emptyFolderIDs = emptyFolderIDs
    }
}

public enum GrooperBackupScope: String, CaseIterable, Identifiable, Codable, Sendable {
    case both = "Tab Groups & Bookmarks"
    case tabGroupsOnly = "Tab Groups Only"
    case bookmarksOnly = "Bookmarks Only"

    public var id: String { rawValue }
}

public struct GrooperBackupRecord: Identifiable, Hashable, Codable, Sendable {
    public let id: String
    public let createdAt: Date
    public let browser: ChromiumBrowserKind
    public let browserName: String
    public let profileDirectoryName: String
    public let profileDisplayName: String
    public let profilePath: String
    public let reason: String
    public let includesTabGroups: Bool
    public let includesBookmarks: Bool
    public let groupCount: Int
    public let tabCount: Int
    public let bookmarkCount: Int
    public let sizeBytes: Int64
    public let backupDirectoryPath: String

    public init(
        id: String,
        createdAt: Date,
        browser: ChromiumBrowserKind,
        browserName: String,
        profileDirectoryName: String,
        profileDisplayName: String,
        profilePath: String,
        reason: String,
        includesTabGroups: Bool,
        includesBookmarks: Bool,
        groupCount: Int,
        tabCount: Int,
        bookmarkCount: Int,
        sizeBytes: Int64,
        backupDirectoryPath: String
    ) {
        self.id = id
        self.createdAt = createdAt
        self.browser = browser
        self.browserName = browserName
        self.profileDirectoryName = profileDirectoryName
        self.profileDisplayName = profileDisplayName
        self.profilePath = profilePath
        self.reason = reason
        self.includesTabGroups = includesTabGroups
        self.includesBookmarks = includesBookmarks
        self.groupCount = groupCount
        self.tabCount = tabCount
        self.bookmarkCount = bookmarkCount
        self.sizeBytes = sizeBytes
        self.backupDirectoryPath = backupDirectoryPath
    }
}

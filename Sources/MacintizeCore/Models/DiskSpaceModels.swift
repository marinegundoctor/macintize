import CoreGraphics
import Foundation

public enum DiskFileCategory: String, Codable, CaseIterable, Sendable {
    case applications = "Applications"
    case developer = "Developer & Code"
    case videoAudio = "Video & Audio"
    case images = "Images & Media"
    case archives = "Archives & Disk Images"
    case documents = "Documents & Data"
    case cachesLogs = "Caches & Logs"
    case other = "System & Other"

    private static let applicationExtensions: Set<String> = [
        "app", "appex", "pkg", "dmg"
    ]

    private static let developerExtensions: Set<String> = [
        "xcarchive", "xcodeproj", "xcworkspace", "framework", "bundle",
        "dylib", "so", "a", "o", "swift", "c", "cpp", "h", "m",
        "rs", "go", "py", "js", "ts", "tsx", "jsx", "java", "kt", "rb",
        "safetensors", "gguf", "mlmodel", "onnx", "pt"
    ]

    private static let videoAudioExtensions: Set<String> = [
        "mp4", "mov", "m4v", "mkv", "avi", "webm",
        "mp3", "m4a", "wav", "flac", "aac", "aiff", "ogg"
    ]

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "webp", "gif",
        "tiff", "bmp", "psd", "ai", "raw", "cr2", "nef", "arw",
        "dng", "svg", "icns", "photoslibrary"
    ]

    private static let archiveExtensions: Set<String> = [
        "zip", "tar", "gz", "tgz", "txz", "bz2", "xz", "zst", "7z", "rar",
        "iso", "ipsw", "utm", "vmdk", "qcow2", "sparseimage", "sparsebundle", "asif",
        "aea", "img"
    ]

    private static let documentExtensions: Set<String> = [
        "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx",
        "pages", "numbers", "key", "txt", "md", "rtf", "csv", "tsv",
        "json", "jsonl", "xml", "yaml", "yml", "sqlite", "sqlite3", "db", "parquet"
    ]

    private static let cacheLogExtensions: Set<String> = [
        "tmp", "log", "diag", "ips", "crash"
    ]

    private static func fastLowercasedExtension(of name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else {
            return ""
        }
        let next = name.index(after: dot)
        guard next < name.endIndex else { return "" }
        return name[next...].lowercased()
    }

    public static func classify(name: String, path: String, isDirectory: Bool, isPackage: Bool) -> DiskFileCategory {
        let ext = fastLowercasedExtension(of: name)

        if isPackage {
            switch ext {
            case "app", "appex":
                return .applications
            case "photoslibrary":
                return .images
            case "xcarchive", "xcodeproj", "xcworkspace", "framework", "bundle":
                return .developer
            default:
                break
            }
        }

        if isDirectory {
            switch name {
            case "Caches", "Logs", ".cache":
                return .cachesLogs
            case "DerivedData", "node_modules", ".git", "Xcode":
                return .developer
            case "Applications":
                return .applications
            case "Movies", "Music":
                return .videoAudio
            case "Pictures", "Photos":
                return .images
            case "Documents":
                return .documents
            default:
                if path.contains("/Caches/") || path.contains("/Logs/") || path.contains("/.cache/") {
                    return .cachesLogs
                }
                return .other
            }
        }

        if applicationExtensions.contains(ext) {
            return .applications
        }
        if developerExtensions.contains(ext) {
            return .developer
        }
        if videoAudioExtensions.contains(ext) {
            return .videoAudio
        }
        if imageExtensions.contains(ext) {
            return .images
        }
        if archiveExtensions.contains(ext) {
            return .archives
        }
        if documentExtensions.contains(ext) {
            return .documents
        }
        if cacheLogExtensions.contains(ext) {
            return .cachesLogs
        }
        if path.contains("/Caches/") || path.contains("/Logs/") || path.contains("/.cache/") {
            return .cachesLogs
        }
        return .other
    }
}

public struct DiskNode: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let path: String
    public let sizeBytes: Int64
    /// Total files counted under this node (local + cloud-only).
    public let fileCount: Int
    /// Files under this node that are cloud-only placeholders (`UF_DATALESS`: iCloud, OneDrive, etc.).
    /// They occupy ~0 bytes locally and are never downloaded by macintize.
    public let cloudOnlyFileCount: Int
    public let isDirectory: Bool
    public let isPackage: Bool
    public let isAggregatedGroup: Bool
    public let category: DiskFileCategory
    public let children: [DiskNode]

    public var url: URL { URL(fileURLWithPath: path) }

    /// Files whose contents are actually stored on this Mac.
    public var localFileCount: Int { max(0, fileCount - cloudOnlyFileCount) }

    /// True for a single cloud-only (dataless) file leaf.
    public var isCloudOnlyFile: Bool { !isDirectory && !isAggregatedGroup && cloudOnlyFileCount > 0 }

    public init(
        id: String? = nil,
        name: String,
        path: String,
        sizeBytes: Int64,
        fileCount: Int,
        isDirectory: Bool,
        isPackage: Bool,
        isAggregatedGroup: Bool = false,
        category: DiskFileCategory,
        children: [DiskNode] = [],
        cloudOnlyFileCount: Int = 0
    ) {
        self.id = id ?? path
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.fileCount = fileCount
        self.cloudOnlyFileCount = min(max(0, cloudOnlyFileCount), max(0, fileCount))
        self.isDirectory = isDirectory
        self.isPackage = isPackage
        self.isAggregatedGroup = isAggregatedGroup
        self.category = category
        self.children = children
    }

    public func node(atPath targetPath: String) -> DiskNode? {
        if path == targetPath && !isAggregatedGroup {
            return self
        }
        let prefix = (path == "/") ? "/" : (path + "/")
        guard targetPath.hasPrefix(prefix) else {
            return nil
        }
        for child in children where !child.isAggregatedGroup {
            if let match = child.node(atPath: targetPath) {
                return match
            }
        }
        return nil
    }

    public func ancestryChain(to targetPath: String) -> [DiskNode] {
        if path == targetPath && !isAggregatedGroup {
            return [self]
        }
        let prefix = (path == "/") ? "/" : (path + "/")
        guard targetPath.hasPrefix(prefix) else {
            return [self]
        }
        for child in children where !child.isAggregatedGroup {
            if child.path == targetPath || targetPath.hasPrefix((child.path == "/" ? "/" : child.path + "/")) {
                let tail = child.ancestryChain(to: targetPath)
                if tail.last?.path == targetPath {
                    return [self] + tail
                }
            }
        }
        return [self]
    }

    public func removing(paths removedPaths: Set<String>) -> DiskNode? {
        guard !removedPaths.isEmpty else { return self }
        if !isAggregatedGroup && removedPaths.contains(path) {
            return nil
        }
        guard !children.isEmpty else { return self }

        var newChildren: [DiskNode] = []
        newChildren.reserveCapacity(children.count)
        var removedBytesSum: Int64 = 0
        var removedFilesSum = 0
        var removedCloudSum = 0

        for child in children {
            if let updated = child.removing(paths: removedPaths) {
                removedBytesSum += max(0, child.sizeBytes - updated.sizeBytes)
                removedFilesSum += max(0, child.fileCount - updated.fileCount)
                removedCloudSum += max(0, child.cloudOnlyFileCount - updated.cloudOnlyFileCount)
                newChildren.append(updated)
            } else {
                removedBytesSum += child.sizeBytes
                removedFilesSum += child.fileCount
                removedCloudSum += child.cloudOnlyFileCount
            }
        }

        if removedBytesSum == 0 && removedFilesSum == 0 && newChildren.count == children.count {
            return self
        }

        return DiskNode(
            id: id,
            name: name,
            path: path,
            sizeBytes: max(0, sizeBytes - removedBytesSum),
            fileCount: max(0, fileCount - removedFilesSum),
            isDirectory: isDirectory,
            isPackage: isPackage,
            isAggregatedGroup: isAggregatedGroup,
            category: category,
            children: newChildren,
            cloudOnlyFileCount: max(0, cloudOnlyFileCount - removedCloudSum)
        )
    }

    /// Inserts (or replaces) `newNode` inside the directory matching `parentPath`,
    /// propagating byte/file-count deltas up the tree and keeping children sorted largest-first.
    public func inserting(child newNode: DiskNode, intoDirectoryAt parentPath: String) -> DiskNode {
        let normalizedParent = PathSafetyPolicy.normalizePath(parentPath)
        let normalizedSelf = PathSafetyPolicy.normalizePath(path)

        if isDirectory && normalizedSelf == normalizedParent {
            var newChildren: [DiskNode] = []
            newChildren.reserveCapacity(children.count + 1)
            var existingBytes: Int64 = 0
            var existingFiles = 0
            var existingCloud = 0

            for child in children {
                if !child.isAggregatedGroup && PathSafetyPolicy.normalizePath(child.path) == PathSafetyPolicy.normalizePath(newNode.path) {
                    existingBytes += child.sizeBytes
                    existingFiles += child.fileCount
                    existingCloud += child.cloudOnlyFileCount
                } else {
                    newChildren.append(child)
                }
            }

            newChildren.append(newNode)
            newChildren.sort { lhs, rhs in
                if lhs.isAggregatedGroup != rhs.isAggregatedGroup {
                    return !lhs.isAggregatedGroup && rhs.isAggregatedGroup
                }
                return lhs.sizeBytes > rhs.sizeBytes
            }

            let deltaBytes = newNode.sizeBytes - existingBytes
            let deltaFiles = newNode.fileCount - existingFiles
            let deltaCloud = newNode.cloudOnlyFileCount - existingCloud
            return DiskNode(
                id: id,
                name: name,
                path: path,
                sizeBytes: max(0, sizeBytes + deltaBytes),
                fileCount: max(0, fileCount + deltaFiles),
                isDirectory: isDirectory,
                isPackage: isPackage,
                isAggregatedGroup: isAggregatedGroup,
                category: category,
                children: newChildren,
                cloudOnlyFileCount: max(0, cloudOnlyFileCount + deltaCloud)
            )
        }

        guard !children.isEmpty else { return self }
        let parentPrefix = normalizedSelf == "/" ? "/" : normalizedSelf + "/"
        guard normalizedParent.hasPrefix(parentPrefix) else { return self }

        var newChildren: [DiskNode] = []
        newChildren.reserveCapacity(children.count)
        var deltaBytes: Int64 = 0
        var deltaFiles = 0
        var deltaCloud = 0
        var modified = false

        for child in children {
            let childNorm = PathSafetyPolicy.normalizePath(child.path)
            let childPrefix = childNorm == "/" ? "/" : childNorm + "/"
            if child.isDirectory && !child.isAggregatedGroup && (childNorm == normalizedParent || normalizedParent.hasPrefix(childPrefix)) {
                let updated = child.inserting(child: newNode, intoDirectoryAt: normalizedParent)
                deltaBytes += updated.sizeBytes - child.sizeBytes
                deltaFiles += updated.fileCount - child.fileCount
                deltaCloud += updated.cloudOnlyFileCount - child.cloudOnlyFileCount
                newChildren.append(updated)
                modified = true
            } else {
                newChildren.append(child)
            }
        }

        guard modified else { return self }
        newChildren.sort { lhs, rhs in
            if lhs.isAggregatedGroup != rhs.isAggregatedGroup {
                return !lhs.isAggregatedGroup && rhs.isAggregatedGroup
            }
            return lhs.sizeBytes > rhs.sizeBytes
        }

        return DiskNode(
            id: id,
            name: name,
            path: path,
            sizeBytes: max(0, sizeBytes + deltaBytes),
            fileCount: max(0, fileCount + deltaFiles),
            isDirectory: isDirectory,
            isPackage: isPackage,
            isAggregatedGroup: isAggregatedGroup,
            category: category,
            children: newChildren,
            cloudOnlyFileCount: max(0, cloudOnlyFileCount + deltaCloud)
        )
    }
}

public struct DiskLargestFile: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let path: String
    public let sizeBytes: Int64
    public let category: DiskFileCategory
    public let modifiedAt: Date?

    public var url: URL { URL(fileURLWithPath: path) }

    public init(
        name: String,
        path: String,
        sizeBytes: Int64,
        category: DiskFileCategory,
        modifiedAt: Date?
    ) {
        self.id = path
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.category = category
        self.modifiedAt = modifiedAt
    }
}

public struct DiskVolumeCapacity: Codable, Sendable, Equatable {
    public let volumeName: String
    public let totalBytes: Int64
    public let availableBytes: Int64
    public let usedBytes: Int64

    public var usedFraction: Double {
        guard totalBytes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(usedBytes) / Double(totalBytes)))
    }

    public init(volumeName: String, totalBytes: Int64, availableBytes: Int64, usedBytes: Int64) {
        self.volumeName = volumeName
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.usedBytes = usedBytes
    }
}

public struct DiskScanProgress: Sendable {
    public let scannedFiles: Int
    public let scannedDirectories: Int
    public let scannedBytes: Int64
    public let currentPath: String

    public init(scannedFiles: Int, scannedDirectories: Int, scannedBytes: Int64, currentPath: String) {
        self.scannedFiles = scannedFiles
        self.scannedDirectories = scannedDirectories
        self.scannedBytes = scannedBytes
        self.currentPath = currentPath
    }
}

public struct DiskScanResult: Codable, Sendable, Equatable {
    public let root: DiskNode
    public let largestFiles: [DiskLargestFile]
    public let volume: DiskVolumeCapacity
    public let elapsedSeconds: Double
    public let totalFiles: Int
    public let totalDirectories: Int
    public let categoryTotals: [DiskFileCategory: Int64]

    public init(
        root: DiskNode,
        largestFiles: [DiskLargestFile],
        volume: DiskVolumeCapacity,
        elapsedSeconds: Double,
        totalFiles: Int,
        totalDirectories: Int,
        categoryTotals: [DiskFileCategory: Int64] = [:]
    ) {
        self.root = root
        self.largestFiles = largestFiles
        self.volume = volume
        self.elapsedSeconds = elapsedSeconds
        self.totalFiles = totalFiles
        self.totalDirectories = totalDirectories
        self.categoryTotals = categoryTotals
    }
}

public struct TreemapTile: Identifiable, Sendable, Equatable {
    public let id: String
    public let node: DiskNode
    public let rect: CGRect

    public init(node: DiskNode, rect: CGRect) {
        self.id = node.id
        self.node = node
        self.rect = rect
    }
}

/// Bruls–Huizing–van Wijk squarified treemap layout producing balanced aspect ratios.
public enum SquarifiedTreemap {
    public static func layout(nodes: [DiskNode], in bounds: CGRect) -> [TreemapTile] {
        guard bounds.width > 1, bounds.height > 1 else { return [] }
        let positive = nodes.filter { $0.sizeBytes > 0 }.sorted { $0.sizeBytes > $1.sizeBytes }
        guard !positive.isEmpty else { return [] }

        let totalBytes = positive.reduce(0.0) { $0 + Double($1.sizeBytes) }
        guard totalBytes > 0 else { return [] }

        let totalArea = Double(bounds.width * bounds.height)
        let items: [(node: DiskNode, area: Double)] = positive.map {
            ($0, max(0.0, (Double($0.sizeBytes) / totalBytes) * totalArea))
        }

        var result: [TreemapTile] = []
        result.reserveCapacity(items.count)

        var rect = bounds
        var row: [(node: DiskNode, area: Double)] = []
        var index = 0

        while index < items.count {
            let shortSide = Double(min(rect.width, rect.height))
            if shortSide <= 0.5 {
                break
            }

            let candidate = items[index]
            if row.isEmpty {
                row.append(candidate)
                index += 1
                continue
            }

            let currentWorst = worstAspectRatio(row: row, shortSide: shortSide)
            let nextWorst = worstAspectRatio(row: row + [candidate], shortSide: shortSide)

            if nextWorst <= currentWorst {
                row.append(candidate)
                index += 1
            } else {
                rect = placeRow(row, in: rect, into: &result)
                row.removeAll(keepingCapacity: true)
            }
        }

        if !row.isEmpty && rect.width > 0.5 && rect.height > 0.5 {
            _ = placeRow(row, in: rect, into: &result)
        }

        return result
    }

    private static func worstAspectRatio(row: [(node: DiskNode, area: Double)], shortSide: Double) -> Double {
        let sum = row.reduce(0.0) { $0 + $1.area }
        guard sum > 0, shortSide > 0 else { return .infinity }

        let sideSquared = shortSide * shortSide
        let sumSquared = sum * sum
        var worst = 0.0

        for item in row {
            guard item.area > 0 else { continue }
            let r1 = (sideSquared * item.area) / sumSquared
            let r2 = sumSquared / (sideSquared * item.area)
            let ratio = max(r1, r2)
            if ratio > worst {
                worst = ratio
            }
        }
        return worst
    }

    private static func placeRow(
        _ row: [(node: DiskNode, area: Double)],
        in rect: CGRect,
        into output: inout [TreemapTile]
    ) -> CGRect {
        let rowArea = row.reduce(0.0) { $0 + $1.area }
        guard rowArea > 0, rect.width > 0, rect.height > 0 else { return rect }

        let horizontalSplit = rect.width >= rect.height
        if horizontalSplit {
            let rowWidth = min(rect.width, CGFloat(rowArea / Double(rect.height)))
            var y = rect.minY
            for (idx, item) in row.enumerated() {
                let h: CGFloat
                if idx == row.count - 1 {
                    h = max(0, rect.maxY - y)
                } else {
                    h = rowWidth > 0 ? min(max(0, rect.maxY - y), CGFloat(item.area / Double(rowWidth))) : 0
                }
                let tileRect = CGRect(x: rect.minX, y: y, width: max(0, rowWidth), height: h)
                output.append(TreemapTile(node: item.node, rect: tileRect))
                y += h
            }
            return CGRect(
                x: rect.minX + rowWidth,
                y: rect.minY,
                width: max(0, rect.width - rowWidth),
                height: rect.height
            )
        } else {
            let rowHeight = min(rect.height, CGFloat(rowArea / Double(rect.width)))
            var x = rect.minX
            for (idx, item) in row.enumerated() {
                let w: CGFloat
                if idx == row.count - 1 {
                    w = max(0, rect.maxX - x)
                } else {
                    w = rowHeight > 0 ? min(max(0, rect.maxX - x), CGFloat(item.area / Double(rowHeight))) : 0
                }
                let tileRect = CGRect(x: x, y: rect.minY, width: w, height: max(0, rowHeight))
                output.append(TreemapTile(node: item.node, rect: tileRect))
                x += w
            }
            return CGRect(
                x: rect.minX,
                y: rect.minY + rowHeight,
                width: rect.width,
                height: max(0, rect.height - rowHeight)
            )
        }
    }
}

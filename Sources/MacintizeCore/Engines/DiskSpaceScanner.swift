import Darwin
import Foundation

/// High-speed concurrent POSIX disk space scanner.
/// - Uses `open` / `fdopendir` / `readdir` / `fstatat(..., AT_SYMLINK_NOFOLLOW)` with zero ObjC path bridging in the hot loop.
/// - Fans out BOTH depth-0 and depth-1 subdirectories across Apple Silicon cores so huge trees like `~/Library` scan in parallel.
/// - Deduplicates hardlinked regular files (`st_nlink > 1`) via `(st_dev, st_ino)`.
/// - Skips symlinks, mount boundaries, APFS root firmlinks, dataless cloud-only directories (`UF_DATALESS`), and remote `Library/CloudStorage` providers.
/// - Batches progress updates per directory to eliminate lock contention across 2M+ files.
public enum DiskSpaceScanner {
    private static let packageExtensions: Set<String> = [
        "app", "appex", "framework", "bundle", "xcodeproj", "xcworkspace", "xcarchive", "photoslibrary"
    ]

    private static let rootSkippedPaths: Set<String> = [
        "/dev", "/System/Volumes", "/Volumes", "/cores", "/net", "/home"
    ]

    private static let ufDatalessFlag: UInt32 = 0x4000_0000

    public static func scan(
        rootURL: URL,
        maxChildrenPerNode: Int = 48,
        topLargestCount: Int = 50,
        sameFileSystemOnly: Bool = true,
        onProgress: (@Sendable (DiskScanProgress) -> Void)? = nil
    ) async throws -> DiskScanResult {
        let startNanos = DispatchTime.now().uptimeNanoseconds
        let normalizedRoot = PathSafetyPolicy.normalizePath(rootURL.path)
        let resolvedURL = URL(fileURLWithPath: normalizedRoot, isDirectory: true)

        var rootStat = stat()
        guard lstat(normalizedRoot, &rootStat) == 0 else {
            throw NSError(
                domain: NSPOSIXErrorDomain,
                code: Int(errno),
                userInfo: [NSLocalizedDescriptionKey: "Cannot inspect path: \(normalizedRoot)"]
            )
        }
        guard (rootStat.st_mode & S_IFMT) == S_IFDIR else {
            throw NSError(
                domain: NSPOSIXErrorDomain,
                code: Int(ENOTDIR),
                userInfo: [NSLocalizedDescriptionKey: "Path is not a directory: \(normalizedRoot)"]
            )
        }

        let context = ScanContext(
            rootDevice: rootStat.st_dev,
            rootIsFilesystemRoot: normalizedRoot == "/",
            sameFileSystemOnly: sameFileSystemOnly,
            maxChildrenPerNode: max(1, maxChildrenPerNode),
            topFiles: TopFilesCollector(capacity: max(0, topLargestCount)),
            progressTracker: ProgressTracker(callback: onProgress)
        )

        let rootNode = try await scanRootParallel(rootPath: normalizedRoot, context: context)
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - startNanos) / 1_000_000_000.0
        let finalSnapshot = context.progressTracker.snapshot(currentPath: normalizedRoot)
        let volume = volumeCapacity(for: resolvedURL)

        context.progressTracker.forceEmit(currentPath: normalizedRoot)

        return DiskScanResult(
            root: rootNode,
            largestFiles: context.topFiles.sortedItems(),
            volume: volume,
            elapsedSeconds: elapsed,
            totalFiles: finalSnapshot.scannedFiles,
            totalDirectories: finalSnapshot.scannedDirectories,
            categoryTotals: context.categoryTotals.snapshot()
        )
    }

    public static func volumeCapacity(for url: URL) -> DiskVolumeCapacity {
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]
        let values = try? url.resourceValues(forKeys: keys)
        let name = values?.volumeName ?? "Macintosh HD"
        let total = Int64(values?.volumeTotalCapacity ?? 0)
        let available: Int64
        if let important = values?.volumeAvailableCapacityForImportantUsage, important > 0 {
            available = important
        } else {
            available = Int64(values?.volumeAvailableCapacity ?? 0)
        }
        let used = max(0, total - available)
        return DiskVolumeCapacity(
            volumeName: name,
            totalBytes: total,
            availableBytes: available,
            usedBytes: used
        )
    }

    private struct DirEntryInfo: Sendable {
        let path: String
        let name: String
        let isPackage: Bool
    }

    private struct Depth0Plan: Sendable {
        let info: DirEntryInfo
        let directFiles: [DiskNode]
        let childDirs: [DirEntryInfo]
    }

    private struct ScannedWorkItem: Sendable {
        let parentIndex: Int // -1 means direct child of root
        let node: DiskNode
    }

    /// Reads immediate entries of a single directory without recursing.
    private static func listImmediate(
        path: String,
        context: ScanContext
    ) throws -> (files: [DiskNode], subdirs: [DirEntryInfo]) {
        let fd = Darwin.open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else { return ([], []) }
        guard let dir = fdopendir(fd) else {
            Darwin.close(fd)
            return ([], [])
        }
        defer { closedir(dir) }

        var files: [DiskNode] = []
        var subdirs: [DirEntryInfo] = []
        var localFiles = 0
        var localBytes: Int64 = 0
        var localCats: [DiskFileCategory: Int64] = [:]

        while let entry = readdir(dir) {
            try Task.checkCancellation()
            let name = entryName(entry)
            if name == "." || name == ".." { continue }

            let childPath = joinPath(parent: path, child: name)
            if shouldSkipDirectory(path: childPath, context: context) {
                continue
            }

            var st = stat()
            guard fstatat(dirfd(dir), name, &st, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            let fileType = st.st_mode & S_IFMT
            if fileType == S_IFLNK { continue }

            if fileType == S_IFDIR {
                if (st.st_flags & ufDatalessFlag) != 0 { continue }
                if context.sameFileSystemOnly && st.st_dev != context.rootDevice { continue }
                subdirs.append(DirEntryInfo(path: childPath, name: name, isPackage: isPackageDirectory(name: name)))
            } else if fileType == S_IFREG {
                if let fileNode = processRegularFile(
                    name: name,
                    path: childPath,
                    st: st,
                    context: context,
                    localFiles: &localFiles,
                    localBytes: &localBytes,
                    localCats: &localCats
                ) {
                    files.append(fileNode)
                }
            }
        }

        context.progressTracker.addBatch(files: localFiles, directories: 1, bytes: localBytes, path: path)
        if !localCats.isEmpty {
            context.categoryTotals.merge(localCats)
        }
        return (files, subdirs)
    }

    private static func scanRootParallel(rootPath: String, context: ScanContext) async throws -> DiskNode {
        let (rootFiles, depth0Dirs) = try listImmediate(path: rootPath, context: context)

        // Expand non-package depth-0 directories one level so huge trees (e.g. ~/Library)
        // fan out their depth-1 children across all CPU cores instead of running on 1 core.
        var plans: [Depth0Plan] = []
        var workQueue: [(parentIndex: Int, entry: DirEntryInfo)] = []

        for dir in depth0Dirs {
            if dir.isPackage {
                workQueue.append((-1, dir))
            } else {
                let (d0Files, d1Dirs) = try listImmediate(path: dir.path, context: context)
                let planIdx = plans.count
                plans.append(Depth0Plan(info: dir, directFiles: d0Files, childDirs: d1Dirs))
                for d1 in d1Dirs {
                    workQueue.append((planIdx, d1))
                }
            }
        }

        let maxConcurrency = max(8, ProcessInfo.processInfo.activeProcessorCount)
        var rootSubdirNodes: [DiskNode] = []
        var planChildren: [[DiskNode]] = Array(repeating: [], count: plans.count)

        try await withThrowingTaskGroup(of: ScannedWorkItem.self) { group in
            var iterator = workQueue.makeIterator()
            var active = 0

            while active < maxConcurrency, let work = iterator.next() {
                active += 1
                group.addTask {
                    let node = try scanDirectorySync(
                        path: work.entry.path,
                        name: work.entry.name,
                        isPackage: work.entry.isPackage,
                        context: context
                    )
                    return ScannedWorkItem(parentIndex: work.parentIndex, node: node)
                }
            }

            while let result = try await group.next() {
                if result.parentIndex < 0 {
                    rootSubdirNodes.append(result.node)
                } else {
                    planChildren[result.parentIndex].append(result.node)
                }
                if let work = iterator.next() {
                    group.addTask {
                        let node = try scanDirectorySync(
                            path: work.entry.path,
                            name: work.entry.name,
                            isPackage: work.entry.isPackage,
                            context: context
                        )
                        return ScannedWorkItem(parentIndex: work.parentIndex, node: node)
                    }
                }
            }
        }

        for (idx, plan) in plans.enumerated() {
            let combined = plan.directFiles + planChildren[idx]
            let node = makeDirectoryNode(
                path: plan.info.path,
                explicitName: plan.info.name,
                children: combined,
                isPackage: plan.info.isPackage,
                maxChildren: context.maxChildrenPerNode
            )
            rootSubdirNodes.append(node)
        }

        let allChildren = rootFiles + rootSubdirNodes
        return makeDirectoryNode(
            path: rootPath,
            children: allChildren,
            isPackage: isPackageDirectory(name: rootName(rootPath)),
            maxChildren: context.maxChildrenPerNode
        )
    }

    private static func scanDirectorySync(
        path: String,
        name: String,
        isPackage: Bool,
        context: ScanContext
    ) throws -> DiskNode {
        try Task.checkCancellation()

        var localCats: [DiskFileCategory: Int64] = [:]
        let node = try scanDirectoryRecursive(
            path: path,
            name: name,
            isPackage: isPackage,
            context: context,
            localCats: &localCats
        )
        if !localCats.isEmpty {
            context.categoryTotals.merge(localCats)
        }
        return node
    }

    private static func scanDirectoryRecursive(
        path: String,
        name: String,
        isPackage: Bool,
        context: ScanContext,
        localCats: inout [DiskFileCategory: Int64]
    ) throws -> DiskNode {
        try Task.checkCancellation()

        let fd = Darwin.open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else {
            context.progressTracker.addBatch(files: 0, directories: 1, bytes: 0, path: path)
            return DiskNode(
                name: name,
                path: path,
                sizeBytes: 0,
                fileCount: 0,
                isDirectory: true,
                isPackage: isPackage,
                category: DiskFileCategory.classify(name: name, path: path, isDirectory: true, isPackage: isPackage),
                children: []
            )
        }
        guard let dir = fdopendir(fd) else {
            Darwin.close(fd)
            context.progressTracker.addBatch(files: 0, directories: 1, bytes: 0, path: path)
            return DiskNode(
                name: name,
                path: path,
                sizeBytes: 0,
                fileCount: 0,
                isDirectory: true,
                isPackage: isPackage,
                category: DiskFileCategory.classify(name: name, path: path, isDirectory: true, isPackage: isPackage),
                children: []
            )
        }
        defer { closedir(dir) }

        var children: [DiskNode] = []
        var localFiles = 0
        var localBytes: Int64 = 0

        while let entry = readdir(dir) {
            if (localFiles & 0xFF) == 0 {
                try Task.checkCancellation()
            }
            let childName = entryName(entry)
            if childName == "." || childName == ".." { continue }

            let childPath = joinPath(parent: path, child: childName)
            if shouldSkipDirectory(path: childPath, context: context) {
                continue
            }

            var st = stat()
            guard fstatat(dirfd(dir), childName, &st, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            let fileType = st.st_mode & S_IFMT
            if fileType == S_IFLNK { continue }

            if fileType == S_IFDIR {
                if (st.st_flags & ufDatalessFlag) != 0 { continue }
                if context.sameFileSystemOnly && st.st_dev != context.rootDevice { continue }
                let childIsPkg = isPackageDirectory(name: childName)
                let subNode = try scanDirectoryRecursive(
                    path: childPath,
                    name: childName,
                    isPackage: childIsPkg,
                    context: context,
                    localCats: &localCats
                )
                children.append(subNode)
            } else if fileType == S_IFREG {
                if let fileNode = processRegularFile(
                    name: childName,
                    path: childPath,
                    st: st,
                    context: context,
                    localFiles: &localFiles,
                    localBytes: &localBytes,
                    localCats: &localCats
                ) {
                    children.append(fileNode)
                }
            }
        }

        context.progressTracker.addBatch(files: localFiles, directories: 1, bytes: localBytes, path: path)

        return makeDirectoryNode(
            path: path,
            explicitName: name,
            children: children,
            isPackage: isPackage,
            maxChildren: context.maxChildrenPerNode
        )
    }

    private static func shouldSkipDirectory(path: String, context: ScanContext) -> Bool {
        if context.rootIsFilesystemRoot && rootSkippedPaths.contains(path) {
            return true
        }
        // Skip macOS FileProvider CloudStorage mount roots (Google Drive, OneDrive, Dropbox)
        // which can trigger slow network RPCs during recursive readdir.
        if path.hasSuffix("/Library/CloudStorage") {
            return true
        }
        return false
    }

    private static func processRegularFile(
        name: String,
        path: String,
        st: stat,
        context: ScanContext,
        localFiles: inout Int,
        localBytes: inout Int64,
        localCats: inout [DiskFileCategory: Int64]
    ) -> DiskNode? {
        if st.st_nlink > 1 {
            let key = (UInt64(UInt32(bitPattern: st.st_dev)) << 48) ^ st.st_ino
            guard context.seenInodes.insertIfNew(key) else {
                return nil
            }
        }

        // Cloud-only placeholders (UF_DATALESS: iCloud Drive, OneDrive, etc.) hold no local data.
        // Stat never hydrates them; we count them separately and never read their contents.
        let isCloudOnly = (st.st_flags & ufDatalessFlag) != 0

        var size = max(Int64(0), Int64(st.st_blocks) * 512)
        if size == 0 && st.st_size > 0 && !isCloudOnly {
            size = Int64(st.st_size)
        }

        let category = DiskFileCategory.classify(name: name, path: path, isDirectory: false, isPackage: false)
        localFiles += 1
        localBytes += size
        localCats[category, default: 0] += size

        if size > 0 {
            context.topFiles.consider(
                name: name,
                path: path,
                sizeBytes: size,
                category: category,
                mtimeSec: st.st_mtimespec.tv_sec
            )
        }

        return DiskNode(
            name: name,
            path: path,
            sizeBytes: size,
            fileCount: 1,
            isDirectory: false,
            isPackage: false,
            category: category,
            children: [],
            cloudOnlyFileCount: isCloudOnly ? 1 : 0
        )
    }

    private static func makeDirectoryNode(
        path: String,
        explicitName: String? = nil,
        children: [DiskNode],
        isPackage: Bool,
        maxChildren: Int = 48
    ) -> DiskNode {
        let name = explicitName ?? rootName(path)
        let sorted = children.sorted { $0.sizeBytes > $1.sizeBytes }

        var totalBytes: Int64 = 0
        var totalFiles = 0
        var totalCloudOnly = 0
        var categoryTotals: [DiskFileCategory: Int64] = [:]

        for child in sorted {
            totalBytes += child.sizeBytes
            totalFiles += child.fileCount
            totalCloudOnly += child.cloudOnlyFileCount
            if child.category != .other {
                categoryTotals[child.category, default: 0] += child.sizeBytes
            }
        }

        var category = DiskFileCategory.classify(name: name, path: path, isDirectory: true, isPackage: isPackage)
        if !isPackage && category == .other && totalBytes > 0 {
            if let dominant = categoryTotals.max(by: { $0.value < $1.value }),
               Double(dominant.value) / Double(totalBytes) > 0.35 {
                category = dominant.key
            }
        }

        var finalChildren: [DiskNode]
        if sorted.count > maxChildren {
            let head = Array(sorted.prefix(maxChildren))
            let tail = sorted.dropFirst(maxChildren)
            let tailBytes = tail.reduce(Int64(0)) { $0 + $1.sizeBytes }
            let tailFiles = tail.reduce(0) { $0 + $1.fileCount }
            let tailCloud = tail.reduce(0) { $0 + $1.cloudOnlyFileCount }
            finalChildren = head
            if tailBytes > 0 || tailFiles > 0 {
                finalChildren.append(
                    DiskNode(
                        id: "\(path)/__smaller__",
                        name: "Smaller items (\(tail.count))",
                        path: path,
                        sizeBytes: tailBytes,
                        fileCount: tailFiles,
                        isDirectory: false,
                        isPackage: false,
                        isAggregatedGroup: true,
                        category: .other,
                        children: [],
                        cloudOnlyFileCount: tailCloud
                    )
                )
            }
        } else {
            finalChildren = sorted
        }

        return DiskNode(
            name: name,
            path: path,
            sizeBytes: totalBytes,
            fileCount: totalFiles,
            isDirectory: true,
            isPackage: isPackage,
            category: category,
            children: finalChildren,
            cloudOnlyFileCount: totalCloudOnly
        )
    }

    private static func isPackageDirectory(name: String) -> Bool {
        guard let dot = name.lastIndex(of: "."), dot != name.startIndex else { return false }
        let next = name.index(after: dot)
        guard next < name.endIndex else { return false }
        return packageExtensions.contains(name[next...].lowercased())
    }

    private static func rootName(_ path: String) -> String {
        if path == "/" { return "Macintosh HD" }
        guard let slash = path.lastIndex(of: "/") else { return path }
        let next = path.index(after: slash)
        return next < path.endIndex ? String(path[next...]) : path
    }

    private static func joinPath(parent: String, child: String) -> String {
        if parent == "/" { return "/" + child }
        return parent + "/" + child
    }

    private static func entryName(_ entry: UnsafeMutablePointer<dirent>) -> String {
        withUnsafePointer(to: &entry.pointee.d_name) { ptr in
            ptr.withMemoryRebound(to: CChar.self, capacity: Int(entry.pointee.d_namlen) + 1) {
                String(cString: $0)
            }
        }
    }
}

private final class ScanContext: @unchecked Sendable {
    let rootDevice: dev_t
    let rootIsFilesystemRoot: Bool
    let sameFileSystemOnly: Bool
    let maxChildrenPerNode: Int
    let seenInodes = SeenInodes()
    let topFiles: TopFilesCollector
    let progressTracker: ProgressTracker
    let categoryTotals = CategoryTotalsCollector()

    init(
        rootDevice: dev_t,
        rootIsFilesystemRoot: Bool,
        sameFileSystemOnly: Bool,
        maxChildrenPerNode: Int,
        topFiles: TopFilesCollector,
        progressTracker: ProgressTracker
    ) {
        self.rootDevice = rootDevice
        self.rootIsFilesystemRoot = rootIsFilesystemRoot
        self.sameFileSystemOnly = sameFileSystemOnly
        self.maxChildrenPerNode = maxChildrenPerNode
        self.topFiles = topFiles
        self.progressTracker = progressTracker
    }
}

private final class SeenInodes: @unchecked Sendable {
    private let lock = NSLock()
    private var seen = Set<UInt64>()

    func insertIfNew(_ key: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return seen.insert(key).inserted
    }
}

private final class CategoryTotalsCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var totals: [DiskFileCategory: Int64] = [:]

    func merge(_ delta: [DiskFileCategory: Int64]) {
        lock.lock()
        for (k, v) in delta {
            totals[k, default: 0] += v
        }
        lock.unlock()
    }

    func snapshot() -> [DiskFileCategory: Int64] {
        lock.lock()
        defer { lock.unlock() }
        return totals
    }
}

private final class TopFilesCollector: @unchecked Sendable {
    private let capacity: Int
    private let lock = NSLock()
    private var items: [DiskLargestFile] = []
    private var floorBytes: Int64 = 0
    private var isFull = false

    init(capacity: Int) {
        self.capacity = capacity
        if capacity > 0 {
            items.reserveCapacity(capacity + 1)
        }
    }

    func consider(name: String, path: String, sizeBytes: Int64, category: DiskFileCategory, mtimeSec: Int) {
        guard capacity > 0 else { return }
        if isFull && sizeBytes <= floorBytes {
            return
        }

        lock.lock()
        defer { lock.unlock() }
        if items.count >= capacity && sizeBytes <= floorBytes {
            return
        }
        let file = DiskLargestFile(
            name: name,
            path: path,
            sizeBytes: sizeBytes,
            category: category,
            modifiedAt: Date(timeIntervalSince1970: TimeInterval(mtimeSec))
        )
        items.append(file)
        items.sort { $0.sizeBytes > $1.sizeBytes }
        if items.count > capacity {
            items.removeLast(items.count - capacity)
        }
        if items.count >= capacity {
            isFull = true
            floorBytes = items.last?.sizeBytes ?? 0
        }
    }

    func sortedItems() -> [DiskLargestFile] {
        lock.lock()
        defer { lock.unlock() }
        return items
    }
}

private final class ProgressTracker: @unchecked Sendable {
    private let callback: (@Sendable (DiskScanProgress) -> Void)?
    private let lock = NSLock()
    private var files = 0
    private var directories = 0
    private var bytes: Int64 = 0
    private var lastEmitNanos: UInt64 = 0
    private let intervalNanos: UInt64 = 100_000_000 // 100 ms

    init(callback: (@Sendable (DiskScanProgress) -> Void)?) {
        self.callback = callback
    }

    func addBatch(files deltaFiles: Int, directories deltaDirs: Int, bytes deltaBytes: Int64, path: String) {
        let emit: DiskScanProgress?
        lock.lock()
        files += deltaFiles
        directories += deltaDirs
        bytes += deltaBytes
        emit = maybeSnapshotLocked(currentPath: path)
        lock.unlock()
        if let emit { callback?(emit) }
    }

    func snapshot(currentPath: String) -> DiskScanProgress {
        lock.lock()
        defer { lock.unlock() }
        return DiskScanProgress(
            scannedFiles: files,
            scannedDirectories: directories,
            scannedBytes: bytes,
            currentPath: currentPath
        )
    }

    func forceEmit(currentPath: String) {
        guard let callback else { return }
        callback(snapshot(currentPath: currentPath))
    }

    private func maybeSnapshotLocked(currentPath: String) -> DiskScanProgress? {
        guard callback != nil else { return nil }
        let now = DispatchTime.now().uptimeNanoseconds
        guard now - lastEmitNanos >= intervalNanos else { return nil }
        lastEmitNanos = now
        return DiskScanProgress(
            scannedFiles: files,
            scannedDirectories: directories,
            scannedBytes: bytes,
            currentPath: currentPath
        )
    }
}

// MARK: - Legal Built-In Compression Engine

public enum DiskCompressionError: LocalizedError, Sendable {
    case sourceNotFound(String)
    case parentNotWritable(String)
    case commandFailed(String)
    case archiveVerificationFailed(String)
    case cloudOnlyContent(name: String, count: Int)

    public var errorDescription: String? {
        switch self {
        case .sourceNotFound(let path):
            return "The selected item no longer exists: \(path)"
        case .parentNotWritable(let path):
            return "Cannot write the compressed archive into this folder (permission denied): \(path)"
        case .commandFailed(let detail):
            return "Compression failed: \(detail)"
        case .archiveVerificationFailed(let path):
            return "The archive could not be verified at \(path). The original item was left untouched."
        case .cloudOnlyContent(let name, let count):
            let countText = count >= DiskCompressionEngine.cloudScanLimit ? "\(count)+" : "\(count)"
            let what = count == 1 ? "is or contains a cloud-only item" : "contains \(countText) cloud-only items"
            return "\"\(name)\" \(what) (iCloud, OneDrive, Google Drive, Dropbox, etc.) that isn't downloaded to this Mac. Compressing it would force macOS to download everything first, so macintize skipped it. Download it in Finder (or choose Download Now) and try again."
        }
    }
}

/// Compresses files and folders using exclusively Apple's built-in macOS command-line tools
/// (`/usr/bin/ditto`, `/usr/bin/zip`, `/usr/bin/aa`, `/usr/bin/tar`) — zero third-party binaries.
public enum DiskCompressionEngine {
    /// Upper bound when counting cloud-only entries (we only need to know "some", not an exact huge number).
    public static let cloudScanLimit = 1000

    /// Counts cloud-only (`UF_DATALESS`) regular files at or below `url` using `lstat`, which never hydrates them.
    public static func cloudOnlyFileCount(at url: URL, limit: Int = cloudScanLimit) -> Int {
        let datalessFlag: UInt32 = 0x4000_0000
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return 0 }
        if (st.st_mode & S_IFMT) == S_IFREG {
            return (st.st_flags & datalessFlag) != 0 ? 1 : 0
        }
        guard (st.st_mode & S_IFMT) == S_IFDIR else { return 0 }

        guard let enumerator = FileManager.default.enumerator(
            at: url,
            includingPropertiesForKeys: nil,
            options: []
        ) else { return 0 }

        var count = 0
        for case let fileURL as URL in enumerator {
            var child = stat()
            guard lstat(fileURL.path, &child) == 0 else { continue }
            let type = child.st_mode & S_IFMT
            if type == S_IFLNK { enumerator.skipDescendants(); continue }
            if (child.st_flags & datalessFlag) != 0 {
                if type == S_IFDIR { enumerator.skipDescendants() }
                count += 1
                if count >= limit { return count }
            }
        }
        return count
    }

    public static func uniqueArchiveURL(
        for sourceURL: URL,
        method: DiskCompressionMethod,
        fileManager: FileManager = .default
    ) -> URL {
        let standardized = sourceURL.standardizedFileURL
        let parent = standardized.deletingLastPathComponent()
        let baseName = standardized.lastPathComponent
        let ext = method.fileExtension

        let first = parent.appendingPathComponent("\(baseName).\(ext)")
        if !fileManager.fileExists(atPath: first.path) {
            return first
        }

        var counter = 2
        while counter < 10_000 {
            let candidate = parent.appendingPathComponent("\(baseName) \(counter).\(ext)")
            if !fileManager.fileExists(atPath: candidate.path) {
                return candidate
            }
            counter += 1
        }
        return parent.appendingPathComponent("\(baseName)-\(UUID().uuidString.prefix(8)).\(ext)")
    }

    public static func compress(
        itemAt sourceURL: URL,
        settings: DiskCompressionSettings,
        homeDirectory: URL = SystemPaths.homeDirectory,
        trashRoot: URL = SystemPaths.userTrashDirectory,
        ledgerURL: URL = SystemPaths.undoLedgerURL
    ) async throws -> DiskCompressionResult {
        let fm = FileManager.default
        let standardized = sourceURL.standardizedFileURL
        var isDirObjC: ObjCBool = false
        guard fm.fileExists(atPath: standardized.path, isDirectory: &isDirObjC) else {
            throw DiskCompressionError.sourceNotFound(standardized.path)
        }
        let isDirectory = isDirObjC.boolValue
        let parentDir = standardized.deletingLastPathComponent()
        let sourceName = standardized.lastPathComponent

        guard fm.isWritableFile(atPath: parentDir.path) else {
            throw DiskCompressionError.parentNotWritable(parentDir.path)
        }

        // Refuse to compress cloud-only placeholders: reading them would silently download from iCloud/OneDrive/etc.
        let cloudOnly = cloudOnlyFileCount(at: standardized)
        if cloudOnly > 0 {
            throw DiskCompressionError.cloudOnlyContent(name: sourceName, count: cloudOnly)
        }

        let originalBytes = AppInventoryScanner.allocatedSize(of: standardized)
        let archiveURL = uniqueArchiveURL(for: standardized, method: settings.method, fileManager: fm)

        let executable: URL
        let arguments: [String]
        var workingDirectory: URL? = nil

        switch settings.method {
        case .zipDitto:
            executable = URL(fileURLWithPath: "/usr/bin/ditto")
            arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", standardized.path, archiveURL.path]

        case .zipCustom:
            let level = min(9, max(1, settings.zipLevel))
            executable = URL(fileURLWithPath: "/usr/bin/zip")
            workingDirectory = parentDir
            arguments = isDirectory
                ? ["-\(level)", "-r", "-q", archiveURL.path, sourceName]
                : ["-\(level)", "-q", archiveURL.path, sourceName]

        case .appleArchiveLZFSE, .appleArchiveLZMA, .appleArchiveLZ4:
            let alg: String
            switch settings.method {
            case .appleArchiveLZFSE: alg = "lzfse"
            case .appleArchiveLZMA: alg = "lzma"
            case .appleArchiveLZ4: alg = "lz4"
            default: alg = "lzfse"
            }
            executable = URL(fileURLWithPath: "/usr/bin/aa")
            if isDirectory {
                arguments = ["archive", "-a", alg, "-D", standardized.path, "-o", archiveURL.path]
            } else {
                arguments = ["archive", "-a", alg, "-d", parentDir.path, "-include-path", sourceName, "-o", archiveURL.path]
            }

        case .tarXZ:
            executable = URL(fileURLWithPath: "/usr/bin/tar")
            workingDirectory = parentDir
            arguments = ["-cJf", archiveURL.path, sourceName]

        case .tarGZ:
            executable = URL(fileURLWithPath: "/usr/bin/tar")
            workingDirectory = parentDir
            arguments = ["-czf", archiveURL.path, sourceName]
        }

        let runResult: SubprocessResult
        do {
            runResult = try await SubprocessRunner.runAsync(
                executable: executable,
                arguments: arguments,
                currentDirectory: workingDirectory,
                timeoutSeconds: 600
            )
        } catch {
            try? fm.removeItem(at: archiveURL)
            throw DiskCompressionError.commandFailed(error.localizedDescription)
        }

        guard runResult.succeeded else {
            try? fm.removeItem(at: archiveURL)
            let stderr = runResult.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            let stdout = runResult.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            let detail = !stderr.isEmpty ? stderr : (!stdout.isEmpty ? stdout : "exit code \(runResult.exitCode)")
            throw DiskCompressionError.commandFailed(detail)
        }

        // Verify the resulting archive exists and is non-empty before ever touching the original.
        let fileSize = (try? fm.attributesOfItem(atPath: archiveURL.path)[.size] as? Int64) ?? 0
        guard fm.fileExists(atPath: archiveURL.path), fileSize > 0 else {
            try? fm.removeItem(at: archiveURL)
            throw DiskCompressionError.archiveVerificationFailed(archiveURL.path)
        }

        let allocatedArchiveBytes = max(fileSize, AppInventoryScanner.allocatedSize(of: archiveURL))
        var originalTrashed = false
        var trashFailureMessage: String?
        var trashBatch: TrashBatchRecord?

        if settings.postAction == .trashOriginal {
            do {
                _ = try PathSafetyPolicy.validateForRemoval(
                    path: standardized.path,
                    allowSymlinkToProtectedTarget: false,
                    allowUserContentDescendants: true,
                    homeDirectory: homeDirectory
                )
                let trashResult = await TrashAndUndoEngine.trash(
                    urls: [standardized],
                    label: "compress-\(sourceName)",
                    trashRoot: trashRoot,
                    ledgerURL: ledgerURL,
                    homeDirectory: homeDirectory,
                    allowElevation: false,
                    allowUserContentDescendants: true
                )
                originalTrashed = trashResult.movedCount > 0
                trashBatch = trashResult.batch
                if !trashResult.failedMessages.isEmpty {
                    trashFailureMessage = trashResult.failedMessages.joined(separator: " ")
                }
            } catch {
                originalTrashed = false
                trashFailureMessage = "Archive created, but the original item was kept because it is protected by PathSafetyPolicy."
            }
        }

        return DiskCompressionResult(
            sourceURL: standardized,
            archiveURL: archiveURL,
            method: settings.method,
            originalBytes: originalBytes,
            archiveBytes: allocatedArchiveBytes,
            originalTrashed: originalTrashed,
            trashFailureMessage: trashFailureMessage,
            trashBatch: trashBatch
        )
    }
}

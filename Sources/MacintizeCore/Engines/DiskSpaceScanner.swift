import Darwin
import Foundation

/// High-speed concurrent POSIX disk space scanner.
/// - Uses `open` / `fdopendir` / `readdir` / `fstatat(..., AT_SYMLINK_NOFOLLOW)` for low overhead.
/// - Deduplicates hardlinked regular files (`st_nlink > 1`) via `(st_dev, st_ino)`.
/// - Avoids following symlinks, crossing mount boundaries, or double-counting APFS root firmlinks.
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
            totalDirectories: finalSnapshot.scannedDirectories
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

    private static func scanRootParallel(rootPath: String, context: ScanContext) async throws -> DiskNode {
        let fd = Darwin.open(rootPath, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else {
            return makeDirectoryNode(path: rootPath, children: [], isPackage: isPackageDirectory(name: rootName(rootPath)))
        }
        guard let dir = fdopendir(fd) else {
            Darwin.close(fd)
            return makeDirectoryNode(path: rootPath, children: [], isPackage: isPackageDirectory(name: rootName(rootPath)))
        }
        defer { closedir(dir) }

        var subdirs: [(path: String, name: String, isPackage: Bool)] = []
        var directChildren: [DiskNode] = []

        context.progressTracker.incrementDirectory(path: rootPath)

        while let entry = readdir(dir) {
            try Task.checkCancellation()
            let name = entryName(entry)
            if name == "." || name == ".." { continue }

            let childPath = joinPath(parent: rootPath, child: name)
            if context.rootIsFilesystemRoot && rootSkippedPaths.contains(childPath) {
                continue
            }

            var st = stat()
            guard fstatat(dirfd(dir), name, &st, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            let fileType = st.st_mode & S_IFMT
            if fileType == S_IFLNK { continue }

            if fileType == S_IFDIR {
                if context.sameFileSystemOnly && st.st_dev != context.rootDevice { continue }
                subdirs.append((childPath, name, isPackageDirectory(name: name)))
            } else if fileType == S_IFREG {
                if let fileNode = processRegularFile(name: name, path: childPath, st: st, context: context) {
                    directChildren.append(fileNode)
                }
            }
        }

        // Fan out top-level subdirectories across up to 8 concurrent tasks.
        let maxConcurrency = 8
        var scannedSubdirs: [DiskNode] = []
        scannedSubdirs.reserveCapacity(subdirs.count)

        try await withThrowingTaskGroup(of: DiskNode.self) { group in
            var iterator = subdirs.makeIterator()
            var active = 0

            while active < maxConcurrency, let item = iterator.next() {
                active += 1
                group.addTask {
                    try scanDirectorySync(
                        path: item.path,
                        name: item.name,
                        isPackage: item.isPackage,
                        context: context
                    )
                }
            }

            while let node = try await group.next() {
                scannedSubdirs.append(node)
                if let item = iterator.next() {
                    group.addTask {
                        try scanDirectorySync(
                            path: item.path,
                            name: item.name,
                            isPackage: item.isPackage,
                            context: context
                        )
                    }
                }
            }
        }

        let allChildren = directChildren + scannedSubdirs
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
        context.progressTracker.incrementDirectory(path: path)

        let fd = Darwin.open(path, O_RDONLY | O_DIRECTORY | O_CLOEXEC)
        guard fd >= 0 else {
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

        while let entry = readdir(dir) {
            try Task.checkCancellation()
            let childName = entryName(entry)
            if childName == "." || childName == ".." { continue }

            let childPath = joinPath(parent: path, child: childName)
            if context.rootIsFilesystemRoot && rootSkippedPaths.contains(childPath) {
                continue
            }

            var st = stat()
            guard fstatat(dirfd(dir), childName, &st, AT_SYMLINK_NOFOLLOW) == 0 else { continue }
            let fileType = st.st_mode & S_IFMT
            if fileType == S_IFLNK { continue }

            if fileType == S_IFDIR {
                if context.sameFileSystemOnly && st.st_dev != context.rootDevice { continue }
                let childIsPkg = isPackageDirectory(name: childName)
                let subNode = try scanDirectorySync(
                    path: childPath,
                    name: childName,
                    isPackage: childIsPkg,
                    context: context
                )
                children.append(subNode)
            } else if fileType == S_IFREG {
                if let fileNode = processRegularFile(name: childName, path: childPath, st: st, context: context) {
                    children.append(fileNode)
                }
            }
        }

        return makeDirectoryNode(
            path: path,
            explicitName: name,
            children: children,
            isPackage: isPackage,
            maxChildren: context.maxChildrenPerNode
        )
    }

    private static func processRegularFile(
        name: String,
        path: String,
        st: stat,
        context: ScanContext
    ) -> DiskNode? {
        if st.st_nlink > 1 {
            let key = (UInt64(UInt32(bitPattern: st.st_dev)) << 48) ^ st.st_ino
            guard context.seenInodes.insertIfNew(key) else {
                return nil
            }
        }

        var size = max(Int64(0), Int64(st.st_blocks) * 512)
        if size == 0 && st.st_size > 0 && (st.st_flags & ufDatalessFlag) == 0 {
            size = Int64(st.st_size)
        }

        let category = DiskFileCategory.classify(name: name, path: path, isDirectory: false, isPackage: false)
        context.progressTracker.addFile(bytes: size, path: path)

        if size > 0 {
            let modified = Date(timeIntervalSince1970: TimeInterval(st.st_mtimespec.tv_sec))
            context.topFiles.consider(
                DiskLargestFile(
                    name: name,
                    path: path,
                    sizeBytes: size,
                    category: category,
                    modifiedAt: modified
                )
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
            children: []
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
        var categoryTotals: [DiskFileCategory: Int64] = [:]

        for child in sorted {
            totalBytes += child.sizeBytes
            totalFiles += child.fileCount
            if child.category != .other {
                categoryTotals[child.category, default: 0] += child.sizeBytes
            }
        }

        var category = DiskFileCategory.classify(name: name, path: path, isDirectory: true, isPackage: isPackage)
        if !isPackage && category == .other && totalBytes > 0 {
            if let dominant = categoryTotals.max(by: { $0.value < $1.value }),
               Double(dominant.value) / Double(totalBytes) > 0.40 {
                category = dominant.key
            }
        }

        var finalChildren: [DiskNode]
        if sorted.count > maxChildren {
            let head = Array(sorted.prefix(maxChildren))
            let tail = sorted.dropFirst(maxChildren)
            let tailBytes = tail.reduce(Int64(0)) { $0 + $1.sizeBytes }
            let tailFiles = tail.reduce(0) { $0 + $1.fileCount }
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
                        children: []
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
            children: finalChildren
        )
    }

    private static func isPackageDirectory(name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return packageExtensions.contains(ext)
    }

    private static func rootName(_ path: String) -> String {
        if path == "/" { return "Macintosh HD" }
        let last = (path as NSString).lastPathComponent
        return last.isEmpty ? path : last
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

private final class TopFilesCollector: @unchecked Sendable {
    private let capacity: Int
    private let lock = NSLock()
    private var items: [DiskLargestFile] = []
    private var floorBytes: Int64 = 0

    init(capacity: Int) {
        self.capacity = capacity
        if capacity > 0 {
            items.reserveCapacity(capacity + 1)
        }
    }

    func consider(_ file: DiskLargestFile) {
        guard capacity > 0 else { return }
        // Fast check before taking lock (benign race acceptable; re-checked under lock).
        if items.count >= capacity && file.sizeBytes <= floorBytes {
            return
        }

        lock.lock()
        defer { lock.unlock() }
        if items.count >= capacity && file.sizeBytes <= floorBytes {
            return
        }
        items.append(file)
        items.sort { $0.sizeBytes > $1.sizeBytes }
        if items.count > capacity {
            items.removeLast(items.count - capacity)
        }
        if items.count >= capacity {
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

    func incrementDirectory(path: String) {
        let emit: DiskScanProgress?
        lock.lock()
        directories += 1
        emit = maybeSnapshotLocked(currentPath: path)
        lock.unlock()
        if let emit { callback?(emit) }
    }

    func addFile(bytes fileBytes: Int64, path: String) {
        let emit: DiskScanProgress?
        lock.lock()
        files += 1
        bytes += fileBytes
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

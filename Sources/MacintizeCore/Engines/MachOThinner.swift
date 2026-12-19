import Darwin
import Foundation

public enum MachOError: LocalizedError, Sendable {
    case fileTooSmall
    case invalidHeader
    case sliceOutOfBounds
    case targetSliceMissing(MachOArchitecture)
    case resignFailed(String)

    public var errorDescription: String? {
        switch self {
        case .fileTooSmall:
            return "File is too small to be a valid Mach-O binary."
        case .invalidHeader:
            return "Invalid Mach-O or Fat binary header."
        case .sliceOutOfBounds:
            return "Mach-O slice offset/size exceeds file bounds."
        case let .targetSliceMissing(arch):
            return "Binary does not contain a \(arch.displayName) slice."
        case let .resignFailed(reason):
            return "Code re-signing failed: \(reason)"
        }
    }
}

public struct FatSlice: Equatable, Sendable {
    public let architecture: MachOArchitecture
    public let cpuType: UInt32
    public let cpuSubtype: UInt32
    public let offset: UInt64
    public let size: UInt64

    public init(architecture: MachOArchitecture, cpuType: UInt32, cpuSubtype: UInt32, offset: UInt64, size: UInt64) {
        self.architecture = architecture
        self.cpuType = cpuType
        self.cpuSubtype = cpuSubtype
        self.offset = offset
        self.size = size
    }
}

/// Safe, streaming Mach-O universal binary inspector and thinner.
/// - Supports both 32-bit (`0xcafebabe`) and 64-bit (`0xcafebabf`) fat headers.
/// - Validates all slice offsets/sizes with overflow-safe arithmetic.
/// - Streams slice bytes in 1 MB chunks to a temp sibling file and replaces atomically
///   while preserving POSIX permissions.
public enum MachOThinner {
    private static let fatMagic32: UInt32 = 0xCAFE_BABE
    private static let fatMagic64: UInt32 = 0xCAFE_BABF
    private static let mhMagic64: UInt32 = 0xFEED_FACF
    private static let mhCigam64: UInt32 = 0xCF_FA_ED_FE
    private static let mhMagic32: UInt32 = 0xFEED_FACE
    private static let mhCigam32: UInt32 = 0xCE_FA_ED_FE

    private static let cpuTypeARM64: UInt32 = 0x0100_000C
    private static let cpuTypeX86_64: UInt32 = 0x0100_0007
    private static let chunkSize = 1_048_576 // 1 MB

    public static func nativeArchitecture() -> MachOArchitecture {
        #if arch(arm64)
        return .arm64
        #elseif arch(x86_64)
        return .x86_64
        #else
        return .unknown
        #endif
    }

    public static func detectArchitecture(ofExecutable executableURL: URL) -> MachOArchitecture {
        guard let handle = try? FileHandle(forReadingFrom: executableURL) else {
            return .unknown
        }
        defer { try? handle.close() }

        guard let header = try? handle.read(upToCount: 8), header.count == 8 else {
            return .unknown
        }

        let bigMagic = readUInt32BE(header, at: 0)
        if bigMagic == fatMagic32 || bigMagic == fatMagic64 {
            let fileSize = (try? FileManager.default.attributesOfItem(atPath: executableURL.path)[.size] as? UInt64) ?? 0
            guard let slices = try? readFatSlices(from: handle, header: header, fileSize: fileSize), !slices.isEmpty else {
                return .unknown
            }
            let archs = Set(slices.map(\.architecture).filter { $0 == .arm64 || $0 == .x86_64 })
            if archs.count > 1 { return .universal }
            return archs.first ?? .unknown
        }

        let littleMagic = readUInt32LE(header, at: 0)
        if littleMagic == mhMagic64 || littleMagic == mhMagic32 {
            return architecture(forCPUType: readUInt32LE(header, at: 4))
        }
        if littleMagic == mhCigam64 || littleMagic == mhCigam32 {
            return architecture(forCPUType: readUInt32BE(header, at: 4))
        }
        return .unknown
    }

    public static func inspectFatBinary(at fileURL: URL) throws -> (fileSize: UInt64, slices: [FatSlice])? {
        var sb = stat()
        guard lstat(fileURL.path, &sb) == 0,
              (sb.st_mode & S_IFMT) == S_IFREG
        else {
            return nil
        }

        let fileSize = UInt64(max(0, sb.st_size))
        guard fileSize >= 8, let handle = try? FileHandle(forReadingFrom: fileURL) else {
            return nil
        }
        defer { try? handle.close() }

        guard let header = try? handle.read(upToCount: 8), header.count == 8 else {
            return nil
        }
        let magic = readUInt32BE(header, at: 0)
        guard magic == fatMagic32 || magic == fatMagic64 else {
            return nil
        }

        // Guard against Java .class files sharing 0xCAFEBABE magic (class versions >= 45 have nfat_arch >= 45)
        let nArch = readUInt32BE(header, at: 4)
        guard nArch >= 1 && nArch <= 16 else {
            return nil
        }

        let slices = try readFatSlices(from: handle, header: header, fileSize: fileSize)
        return (fileSize, slices)
    }

    public static func thinBinary(
        at fileURL: URL,
        keepArchitecture: MachOArchitecture,
        dryRun: Bool
    ) throws -> UInt64 {
        guard keepArchitecture == .arm64 || keepArchitecture == .x86_64 else {
            throw MachOError.targetSliceMissing(keepArchitecture)
        }
        guard let info = try inspectFatBinary(at: fileURL) else {
            return 0
        }
        guard info.slices.count > 1 else {
            return 0
        }
        guard let target = info.slices.first(where: { $0.architecture == keepArchitecture }) else {
            throw MachOError.targetSliceMissing(keepArchitecture)
        }
        guard info.fileSize > target.size else {
            return 0
        }

        let saved = info.fileSize - target.size
        if dryRun {
            return saved
        }

        var sb = stat()
        guard lstat(fileURL.path, &sb) == 0 else {
            throw MachOError.invalidHeader
        }
        let originalPermissions = Int(sb.st_mode & 0o7777)

        let tempURL = fileURL.deletingLastPathComponent()
            .appendingPathComponent(".macintize-thin-\(UUID().uuidString)")
        let fm = FileManager.default
        defer {
            if fm.fileExists(atPath: tempURL.path) {
                try? fm.removeItem(at: tempURL)
            }
        }

        guard fm.createFile(atPath: tempURL.path, contents: nil, attributes: [.posixPermissions: originalPermissions]) else {
            throw CocoaError(.fileWriteNoPermission)
        }

        let readHandle = try FileHandle(forReadingFrom: fileURL)
        defer { try? readHandle.close() }
        let writeHandle = try FileHandle(forWritingTo: tempURL)
        defer { try? writeHandle.close() }

        try readHandle.seek(toOffset: target.offset)
        var remaining = target.size
        while remaining > 0 {
            let toRead = Int(min(UInt64(chunkSize), remaining))
            guard let chunk = try readHandle.read(upToCount: toRead), !chunk.isEmpty else {
                throw MachOError.sliceOutOfBounds
            }
            try writeHandle.write(contentsOf: chunk)
            remaining -= UInt64(chunk.count)
        }
        try writeHandle.synchronize()
        try writeHandle.close()

        // Preserve ownership when running as root
        if geteuid() == 0 {
            chown(tempURL.path, sb.st_uid, sb.st_gid)
        }

        _ = try fm.replaceItemAt(fileURL, withItemAt: tempURL)
        return saved
    }

    public static func thinBundle(
        at bundleURL: URL,
        keepArchitecture: MachOArchitecture = nativeArchitecture(),
        dryRun: Bool = false,
        resignAdHoc: Bool = false
    ) throws -> ThinningReport {
        let fm = FileManager.default
        guard let fullEnumerator = fm.enumerator(
            at: bundleURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey],
            options: []
        ) else {
            return ThinningReport(
                bundlePath: bundleURL.path,
                targetArchitecture: keepArchitecture.rawValue,
                dryRun: dryRun,
                scannedBinaryCount: 0,
                thinnedBinaryCount: 0,
                bytesBefore: 0,
                bytesSaved: 0,
                failedBinaries: [],
                resigned: false
            )
        }

        let bundleRealPath = PathSafetyPolicy.normalizePath(bundleURL.resolvingSymlinksInPath().path)
        var candidates: [URL] = []
        while let item = fullEnumerator.nextObject() as? URL {
            let values = try? item.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey, .fileSizeKey])
            if values?.isSymbolicLink == true {
                if values?.isDirectory == true {
                    fullEnumerator.skipDescendants()
                }
                continue
            }
            guard values?.isRegularFile == true else {
                continue
            }
            let resolved = PathSafetyPolicy.normalizePath(item.resolvingSymlinksInPath().path)
            guard resolved.hasPrefix(bundleRealPath + "/") else {
                continue
            }
            // Skip tiny files and non-binary data extensions quickly before reading header bytes
            let size = values?.fileSize ?? 0
            guard size >= 4096 else { continue }
            let ext = item.pathExtension.lowercased()
            if ["png", "jpg", "jpeg", "gif", "webp", "icns", "pdf", "svg", "strings", "xcstrings",
                "plist", "json", "xml", "html", "css", "js", "map", "nib", "storyboardc", "car",
                "ttf", "otf", "woff", "woff2", "txt", "md", "mp3", "wav", "m4a", "mp4", "mov",
                "zip", "gz", "asar", "pak", "dat", "db", "sqlite"].contains(ext) {
                continue
            }
            candidates.append(item)
        }

        var scannedCount = 0
        var thinnedCount = 0
        var bytesBefore: UInt64 = 0
        var bytesSaved: UInt64 = 0
        var failures: [String] = []

        for fileURL in candidates {
            do {
                guard let info = try inspectFatBinary(at: fileURL) else {
                    continue
                }
                scannedCount += 1
                bytesBefore += info.fileSize

                if info.slices.count > 1 {
                    let saved = try thinBinary(at: fileURL, keepArchitecture: keepArchitecture, dryRun: dryRun)
                    if saved > 0 {
                        bytesSaved += saved
                        thinnedCount += 1
                    }
                }
            } catch MachOError.targetSliceMissing {
                // Skip binaries lacking the requested slice rather than aborting the whole bundle.
                continue
            } catch {
                failures.append("\(fileURL.lastPathComponent): \(error.localizedDescription)")
            }
        }

        var didResign = false
        if !dryRun && resignAdHoc && thinnedCount > 0 {
            let signResult = try SubprocessRunner.run(
                executable: URL(fileURLWithPath: "/usr/bin/codesign"),
                arguments: ["--force", "--deep", "--sign", "-", bundleURL.path],
                timeoutSeconds: 120
            )
            if signResult.succeeded {
                didResign = true
            } else {
                failures.append("codesign: \(signResult.stderr.trimmingCharacters(in: .whitespacesAndNewlines))")
            }
        }

        if !dryRun && thinnedCount > 0 {
            try? fm.setAttributes([.modificationDate: Date()], ofItemAtPath: bundleURL.path)
        }

        return ThinningReport(
            bundlePath: bundleURL.path,
            targetArchitecture: keepArchitecture.rawValue,
            dryRun: dryRun,
            scannedBinaryCount: scannedCount,
            thinnedBinaryCount: thinnedCount,
            bytesBefore: bytesBefore,
            bytesSaved: bytesSaved,
            failedBinaries: failures,
            resigned: didResign
        )
    }

    private static func readFatSlices(from handle: FileHandle, header: Data, fileSize: UInt64) throws -> [FatSlice] {
        let magic = readUInt32BE(header, at: 0)
        let nArch = Int(readUInt32BE(header, at: 4))
        guard nArch >= 1 && nArch <= 16 else {
            throw MachOError.invalidHeader
        }

        let is64 = (magic == fatMagic64)
        let entrySize = is64 ? 32 : 20
        let totalTableBytes = nArch * entrySize

        try handle.seek(toOffset: 8)
        guard let table = try handle.read(upToCount: totalTableBytes), table.count == totalTableBytes else {
            throw MachOError.invalidHeader
        }

        var slices: [FatSlice] = []
        slices.reserveCapacity(nArch)

        for i in 0..<nArch {
            let base = i * entrySize
            let cpuType = readUInt32BE(table, at: base)
            let cpuSubtype = readUInt32BE(table, at: base + 4)
            let offset: UInt64
            let size: UInt64
            if is64 {
                offset = readUInt64BE(table, at: base + 8)
                size = readUInt64BE(table, at: base + 16)
            } else {
                offset = UInt64(readUInt32BE(table, at: base + 8))
                size = UInt64(readUInt32BE(table, at: base + 12))
            }

            // Overflow-safe bounds check
            let (end, overflow) = offset.addingReportingOverflow(size)
            guard !overflow, size > 0, end <= fileSize else {
                throw MachOError.sliceOutOfBounds
            }

            slices.append(FatSlice(
                architecture: architecture(forCPUType: cpuType),
                cpuType: cpuType,
                cpuSubtype: cpuSubtype,
                offset: offset,
                size: size
            ))
        }

        return slices
    }

    private static func architecture(forCPUType cpuType: UInt32) -> MachOArchitecture {
        switch cpuType {
        case cpuTypeARM64: return .arm64
        case cpuTypeX86_64: return .x86_64
        default: return .unknown
        }
    }

    private static func readUInt32BE(_ data: Data, at offset: Int) -> UInt32 {
        var value: UInt32 = 0
        _ = withUnsafeMutableBytes(of: &value) { dst in
            data.copyBytes(to: dst, from: (data.startIndex + offset)..<(data.startIndex + offset + 4))
        }
        return UInt32(bigEndian: value)
    }

    private static func readUInt32LE(_ data: Data, at offset: Int) -> UInt32 {
        var value: UInt32 = 0
        _ = withUnsafeMutableBytes(of: &value) { dst in
            data.copyBytes(to: dst, from: (data.startIndex + offset)..<(data.startIndex + offset + 4))
        }
        return UInt32(littleEndian: value)
    }

    private static func readUInt64BE(_ data: Data, at offset: Int) -> UInt64 {
        var value: UInt64 = 0
        _ = withUnsafeMutableBytes(of: &value) { dst in
            data.copyBytes(to: dst, from: (data.startIndex + offset)..<(data.startIndex + offset + 8))
        }
        return UInt64(bigEndian: value)
    }
}

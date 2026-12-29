import Darwin
import Foundation

// MARK: - Errors

public enum GrooperError: LocalizedError, Sendable {
    case browserRunning(String)
    case databaseLocked(String)
    case databaseCorrupt(String)
    case profileNotFound(String)
    case invalidBookmarksFile(String)
    case backupFailed(String)
    case restoreFailed(String)

    public var errorDescription: String? {
        switch self {
        case .browserRunning(let name):
            return "\(name) is currently running. Quit \(name) completely before editing Tab Groups, editing Bookmarks, or restoring a backup."
        case .databaseLocked(let message):
            return message
        case .databaseCorrupt(let detail):
            return "Could not parse Chromium Sync LevelDB: \(detail)"
        case .profileNotFound(let path):
            return "Browser profile not found at \(path)."
        case .invalidBookmarksFile(let detail):
            return "Could not parse Chromium Bookmarks file: \(detail)"
        case .backupFailed(let detail):
            return "Backup failed: \(detail)"
        case .restoreFailed(let detail):
            return "Restore failed: \(detail)"
        }
    }
}

// MARK: - Castagnoli CRC32C (LevelDB WAL framing)

public enum LevelDBCRC32C {
    private static let table: [UInt32] = {
        let polynomial: UInt32 = 0x82F6_3B78
        return (0..<256).map { index in
            var crc = UInt32(index)
            for _ in 0..<8 {
                if (crc & 1) != 0 {
                    crc = (crc >> 1) ^ polynomial
                } else {
                    crc >>= 1
                }
            }
            return crc
        }
    }()

    public static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            let idx = Int((crc ^ UInt32(byte)) & 0xFF)
            crc = (crc >> 8) ^ table[idx]
        }
        return crc ^ 0xFFFF_FFFF
    }

    public static func checksum(typeByte: UInt8, payload: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        crc = (crc >> 8) ^ table[Int((crc ^ UInt32(typeByte)) & 0xFF)]
        for byte in payload {
            crc = (crc >> 8) ^ table[Int((crc ^ UInt32(byte)) & 0xFF)]
        }
        return crc ^ 0xFFFF_FFFF
    }

    public static func mask(_ crc: UInt32) -> UInt32 {
        ((crc >> 15) | (crc << 17)) &+ 0xA282_EAD8
    }
}

// MARK: - Pure-Swift Snappy Decompressor

public enum SnappyCodec {
    private static let maxUncompressedBytes = 128 * 1024 * 1024

    public static func decompress(_ src: Data) throws -> Data {
        let bytes = [UInt8](src)
        var pos = 0
        guard let (uncompLen64, afterLen) = readVarint(bytes, from: pos),
              uncompLen64 <= UInt64(maxUncompressedBytes) else {
            throw GrooperError.databaseCorrupt("Invalid Snappy uncompressed length header.")
        }
        pos = afterLen
        let expectedLen = Int(uncompLen64)
        var out: [UInt8] = []
        out.reserveCapacity(expectedLen)

        while pos < bytes.count {
            let tag = bytes[pos]
            pos += 1
            let tagType = tag & 0x03

            if tagType == 0 {
                var litLen = Int(tag >> 2)
                if litLen < 60 {
                    litLen += 1
                } else {
                    let extraBytes = litLen - 59
                    guard pos + extraBytes <= bytes.count else {
                        throw GrooperError.databaseCorrupt("Truncated Snappy literal length.")
                    }
                    var value = 0
                    for i in 0..<extraBytes {
                        value |= Int(bytes[pos + i]) << (8 * i)
                    }
                    pos += extraBytes
                    litLen = value + 1
                }
                guard pos + litLen <= bytes.count else {
                    throw GrooperError.databaseCorrupt("Truncated Snappy literal payload.")
                }
                out.append(contentsOf: bytes[pos..<(pos + litLen)])
                pos += litLen
            } else {
                let length: Int
                let offset: Int
                if tagType == 1 {
                    guard pos < bytes.count else {
                        throw GrooperError.databaseCorrupt("Truncated Snappy 1-byte copy.")
                    }
                    length = Int((tag >> 2) & 0x07) + 4
                    offset = (Int(tag & 0xE0) << 3) | Int(bytes[pos])
                    pos += 1
                } else if tagType == 2 {
                    guard pos + 2 <= bytes.count else {
                        throw GrooperError.databaseCorrupt("Truncated Snappy 2-byte copy.")
                    }
                    length = Int(tag >> 2) + 1
                    offset = Int(bytes[pos]) | (Int(bytes[pos + 1]) << 8)
                    pos += 2
                } else {
                    guard pos + 4 <= bytes.count else {
                        throw GrooperError.databaseCorrupt("Truncated Snappy 4-byte copy.")
                    }
                    length = Int(tag >> 2) + 1
                    offset = Int(bytes[pos])
                        | (Int(bytes[pos + 1]) << 8)
                        | (Int(bytes[pos + 2]) << 16)
                        | (Int(bytes[pos + 3]) << 24)
                    pos += 4
                }
                guard offset > 0, offset <= out.count, out.count + length <= expectedLen + 64 else {
                    throw GrooperError.databaseCorrupt("Invalid Snappy copy offset \(offset) (output size \(out.count)).")
                }
                // Byte-by-byte copy handles overlapping RLE copies (length > offset).
                for _ in 0..<length {
                    out.append(out[out.count - offset])
                }
            }
        }

        guard out.count == expectedLen else {
            throw GrooperError.databaseCorrupt("Snappy output length mismatch (\(out.count) vs expected \(expectedLen)).")
        }
        return Data(out)
    }
}

// MARK: - Varint Helpers

@inline(__always)
func readVarint(_ bytes: [UInt8], from start: Int) -> (UInt64, Int)? {
    var result: UInt64 = 0
    var shift: UInt64 = 0
    var pos = start
    while pos < bytes.count {
        let byte = bytes[pos]
        pos += 1
        result |= UInt64(byte & 0x7F) << shift
        if (byte & 0x80) == 0 {
            return (result, pos)
        }
        shift += 7
        if shift >= 70 { return nil }
    }
    return nil
}

@inline(__always)
func appendVarint(_ value: UInt64, to out: inout [UInt8]) {
    var v = value
    while true {
        if v < 0x80 {
            out.append(UInt8(v))
            return
        }
        out.append(UInt8((v & 0x7F) | 0x80))
        v >>= 7
    }
}

@inline(__always)
private func readUInt32LE(_ bytes: [UInt8], at offset: Int) -> UInt32 {
    UInt32(bytes[offset])
        | (UInt32(bytes[offset + 1]) << 8)
        | (UInt32(bytes[offset + 2]) << 16)
        | (UInt32(bytes[offset + 3]) << 24)
}

@inline(__always)
private func readUInt64LE(_ bytes: [UInt8], at offset: Int) -> UInt64 {
    UInt64(bytes[offset])
        | (UInt64(bytes[offset + 1]) << 8)
        | (UInt64(bytes[offset + 2]) << 16)
        | (UInt64(bytes[offset + 3]) << 24)
        | (UInt64(bytes[offset + 4]) << 32)
        | (UInt64(bytes[offset + 5]) << 40)
        | (UInt64(bytes[offset + 6]) << 48)
        | (UInt64(bytes[offset + 7]) << 56)
}

@inline(__always)
private func appendUInt32LE(_ value: UInt32, to out: inout [UInt8]) {
    out.append(UInt8(value & 0xFF))
    out.append(UInt8((value >> 8) & 0xFF))
    out.append(UInt8((value >> 16) & 0xFF))
    out.append(UInt8((value >> 24) & 0xFF))
}

@inline(__always)
private func appendUInt64LE(_ value: UInt64, to out: inout [UInt8]) {
    for shift in stride(from: 0, through: 56, by: 8) {
        out.append(UInt8((value >> shift) & 0xFF))
    }
}

// MARK: - Chromium LevelDB Reader & WAL Batch Writer

public enum ChromiumLevelDB {
    private static let tableMagicNumber: UInt64 = 0xDB47_7524_8B80_FB57
    private static let walBlockSize = 32_768
    private static let walHeaderSize = 7

    public struct Snapshot: Sendable {
        public let entries: [Data: Data]
        public let maxSequence: UInt64
        public let activeLogNumber: UInt64
        public let nextFileNumber: UInt64

        public init(
            entries: [Data: Data],
            maxSequence: UInt64,
            activeLogNumber: UInt64,
            nextFileNumber: UInt64
        ) {
            self.entries = entries
            self.maxSequence = maxSequence
            self.activeLogNumber = activeLogNumber
            self.nextFileNumber = nextFileNumber
        }
    }

    public enum WriteOp: Sendable {
        case put(key: Data, value: Data)
        case delete(key: Data)
    }

    private struct ManifestInfo {
        var logNumber: UInt64 = 0
        var nextFileNumber: UInt64 = 0
        var lastSequence: UInt64 = 0
        var liveTableNumbers: Set<UInt64> = []
    }

    private struct RecordEntry {
        let sequence: UInt64
        let valueType: UInt8 // 1 = value, 0 = deletion
        let value: Data
    }

    public static func readSnapshot(at directoryURL: URL) throws -> Snapshot {
        let fm = FileManager.default
        guard fm.fileExists(atPath: directoryURL.path) else {
            throw GrooperError.profileNotFound(directoryURL.path)
        }

        // Copy LevelDB files to a private temporary snapshot directory (skipping LOCK/LOG)
        // so read-only inspection is safe even when the browser is open.
        let tempDir = try SystemPaths.makePrivateTempDirectory(prefix: "grooper-ldb")
        defer { try? fm.removeItem(at: tempDir) }

        let dirContents = try fm.contentsOfDirectory(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        for file in dirContents {
            let name = file.lastPathComponent
            if name == "LOCK" || name == "LOG" || name == "LOG.old" { continue }
            let isReg = (try? file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            guard isReg else { continue }
            try fm.copyItem(at: file, to: tempDir.appendingPathComponent(name))
        }

        let manifest = parseManifestIfPresent(in: tempDir)
        let snapshotFiles = (try? fm.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)) ?? []

        var latest: [Data: RecordEntry] = [:]
        var maxSeq = manifest?.lastSequence ?? 0

        func merge(key: Data, sequence: UInt64, valueType: UInt8, value: Data) {
            if sequence > maxSeq { maxSeq = sequence }
            if let existing = latest[key] {
                if sequence > existing.sequence || (sequence == existing.sequence && valueType >= existing.valueType) {
                    latest[key] = RecordEntry(sequence: sequence, valueType: valueType, value: value)
                }
            } else {
                latest[key] = RecordEntry(sequence: sequence, valueType: valueType, value: value)
            }
        }

        // 1. Read live SSTables (`.ldb` / `.sst`)
        let tableFiles = snapshotFiles.filter {
            let ext = $0.pathExtension.lowercased()
            return ext == "ldb" || ext == "sst"
        }.sorted { fileNumber(of: $0) < fileNumber(of: $1) }

        for file in tableFiles {
            if let manifest, !manifest.liveTableNumbers.isEmpty {
                let num = fileNumber(of: file)
                if !manifest.liveTableNumbers.contains(num) { continue }
            }
            let raw = try Data(contentsOf: file)
            let entries = try parseSSTable(raw)
            for (ukey, seq, vtype, val) in entries {
                merge(key: ukey, sequence: seq, valueType: vtype, value: val)
            }
        }

        // 2. Replay WAL `.log` files >= activeLogNumber in numeric order
        let activeLogNum = manifest?.logNumber ?? 0
        let logFiles = snapshotFiles.filter { $0.pathExtension.lowercased() == "log" }
            .sorted { fileNumber(of: $0) < fileNumber(of: $1) }

        var highestObservedLog = activeLogNum
        for logFile in logFiles {
            let num = fileNumber(of: logFile)
            if num > highestObservedLog { highestObservedLog = num }
            if let manifest, num < manifest.logNumber { continue }
            let raw = try Data(contentsOf: logFile)
            let records = parseWALRecords(raw)
            for rec in records {
                let recBytes = [UInt8](rec)
                guard recBytes.count >= 12 else { continue }
                let batchSeq = readUInt64LE(recBytes, at: 0)
                let count = readUInt32LE(recBytes, at: 8)
                var pos = 12
                for idx in 0..<count {
                    guard pos < recBytes.count else { break }
                    let vtype = recBytes[pos]
                    pos += 1
                    guard let (klen64, afterKLen) = readVarint(recBytes, from: pos) else { break }
                    pos = afterKLen
                    let klen = Int(klen64)
                    guard pos + klen <= recBytes.count else { break }
                    let key = Data(recBytes[pos..<(pos + klen)])
                    pos += klen
                    let val: Data
                    if vtype == 1 {
                        guard let (vlen64, afterVLen) = readVarint(recBytes, from: pos) else { break }
                        pos = afterVLen
                        let vlen = Int(vlen64)
                        guard pos + vlen <= recBytes.count else { break }
                        val = Data(recBytes[pos..<(pos + vlen)])
                        pos += vlen
                    } else {
                        val = Data()
                    }
                    merge(key: key, sequence: batchSeq + UInt64(idx), valueType: vtype, value: val)
                }
            }
        }

        var live: [Data: Data] = [:]
        live.reserveCapacity(latest.count)
        for (key, rec) in latest where rec.valueType == 1 {
            live[key] = rec.value
        }

        let resolvedLogNum = activeLogNum > 0 ? activeLogNum : highestObservedLog
        let resolvedNextFile = max(manifest?.nextFileNumber ?? 0, highestObservedLog + 1)
        return Snapshot(
            entries: live,
            maxSequence: maxSeq,
            activeLogNumber: resolvedLogNum,
            nextFileNumber: resolvedNextFile
        )
    }

    public static func applyWriteBatch(at directoryURL: URL, operations: [WriteOp]) throws {
        guard !operations.isEmpty else { return }
        let fm = FileManager.default
        guard fm.fileExists(atPath: directoryURL.path) else {
            throw GrooperError.profileNotFound(directoryURL.path)
        }

        // Acquire exclusive non-blocking flock on LOCK to avoid colliding with a live browser.
        let lockPath = directoryURL.appendingPathComponent("LOCK").path
        let lockFD = open(lockPath, O_CREAT | O_RDWR, 0o600)
        guard lockFD >= 0 else {
            throw GrooperError.databaseLocked("Unable to open LevelDB LOCK file at \(lockPath).")
        }
        defer {
            _ = flock(lockFD, LOCK_UN)
            close(lockFD)
        }
        if flock(lockFD, LOCK_EX | LOCK_NB) != 0 {
            throw GrooperError.databaseLocked(
                "The browser still holds a lock on Sync Data/LevelDB. Quit the browser completely and try again."
            )
        }

        let before = try readSnapshot(at: directoryURL)
        let targetLogNum = before.activeLogNumber > 0 ? before.activeLogNumber : max(1, before.nextFileNumber)
        let logFilename = String(format: "%06llu.log", targetLogNum)
        let logURL = directoryURL.appendingPathComponent(logFilename)

        // Encode LevelDB WriteBatch payload: [seq: u64 LE][count: u32 LE][ops...]
        var batch: [UInt8] = []
        appendUInt64LE(before.maxSequence + 1, to: &batch)
        appendUInt32LE(UInt32(operations.count), to: &batch)
        for op in operations {
            switch op {
            case .put(let key, let value):
                batch.append(1) // kTypeValue
                appendVarint(UInt64(key.count), to: &batch)
                batch.append(contentsOf: key)
                appendVarint(UInt64(value.count), to: &batch)
                batch.append(contentsOf: value)
            case .delete(let key):
                batch.append(0) // kTypeDeletion
                appendVarint(UInt64(key.count), to: &batch)
                batch.append(contentsOf: key)
            }
        }

        // Append framed 32 KB WAL record fragments to the active log file.
        let fd = open(logURL.path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else {
            throw GrooperError.databaseCorrupt("Could not open WAL file \(logURL.lastPathComponent) for writing.")
        }
        defer { close(fd) }

        let endOffset = lseek(fd, 0, SEEK_END)
        guard endOffset >= 0 else {
            throw GrooperError.databaseCorrupt("Could not seek to end of WAL file \(logURL.lastPathComponent).")
        }

        var cursorOffset = Int(endOffset)
        var framed: [UInt8] = []
        var srcOffset = 0
        var isFirst = true

        while srcOffset < batch.count {
            let blockRemainder = walBlockSize - (cursorOffset % walBlockSize)
            if blockRemainder < walHeaderSize {
                framed.append(contentsOf: repeatElement(0, count: blockRemainder))
                cursorOffset += blockRemainder
                continue
            }

            let available = blockRemainder - walHeaderSize
            let chunkLen = min(available, batch.count - srcOffset)
            let isLast = (srcOffset + chunkLen == batch.count)
            let recordType: UInt8
            if isFirst && isLast {
                recordType = 1 // kFullType
            } else if isFirst {
                recordType = 2 // kFirstType
            } else if isLast {
                recordType = 4 // kLastType
            } else {
                recordType = 3 // kMiddleType
            }

            let chunk = Data(batch[srcOffset..<(srcOffset + chunkLen)])
            let maskedCRC = LevelDBCRC32C.mask(LevelDBCRC32C.checksum(typeByte: recordType, payload: chunk))
            appendUInt32LE(maskedCRC, to: &framed)
            framed.append(UInt8(chunkLen & 0xFF))
            framed.append(UInt8((chunkLen >> 8) & 0xFF))
            framed.append(recordType)
            framed.append(contentsOf: chunk)

            cursorOffset += walHeaderSize + chunkLen
            srcOffset += chunkLen
            isFirst = false
        }

        try framed.withUnsafeBytes { rawBuf in
            guard let basePtr = rawBuf.baseAddress else { return }
            var written = 0
            while written < rawBuf.count {
                let n = Darwin.write(fd, basePtr.advanced(by: written), rawBuf.count - written)
                if n <= 0 {
                    throw GrooperError.databaseCorrupt("Failed writing WAL bytes to \(logURL.lastPathComponent).")
                }
                written += n
            }
        }
        guard fsync(fd) == 0 else {
            throw GrooperError.databaseCorrupt("fsync failed for \(logURL.lastPathComponent).")
        }

        // Post-write verification against a fresh snapshot read.
        let after = try readSnapshot(at: directoryURL)
        for op in operations {
            switch op {
            case .put(let key, let value):
                guard after.entries[key] == value else {
                    throw GrooperError.databaseCorrupt("Post-write verification failed for updated metadata key.")
                }
            case .delete(let key):
                guard after.entries[key] == nil else {
                    throw GrooperError.databaseCorrupt("Post-write verification failed: deleted key is still present.")
                }
            }
        }
    }

    // MARK: - Internal LevelDB Parsers

    private static func fileNumber(of url: URL) -> UInt64 {
        let stem = url.deletingPathExtension().lastPathComponent
        return UInt64(stem) ?? 0
    }

    private static func parseManifestIfPresent(in directoryURL: URL) -> ManifestInfo? {
        let currentURL = directoryURL.appendingPathComponent("CURRENT")
        guard let currentNameRaw = try? String(contentsOf: currentURL, encoding: .utf8) else {
            return nil
        }
        let manifestName = currentNameRaw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !manifestName.isEmpty else { return nil }
        let manifestURL = directoryURL.appendingPathComponent(manifestName)
        guard let data = try? Data(contentsOf: manifestURL) else {
            return nil
        }

        var info = ManifestInfo()
        let records = parseWALRecords(data)
        for rec in records {
            let bytes = [UInt8](rec)
            var pos = 0
            while pos < bytes.count {
                guard let (tag, afterTag) = readVarint(bytes, from: pos) else { break }
                pos = afterTag
                switch tag {
                case 1: // comparator name
                    guard let (len, afterLen) = readVarint(bytes, from: pos) else { pos = bytes.count; break }
                    pos = afterLen + Int(len)
                case 2: // log_number
                    guard let (num, afterNum) = readVarint(bytes, from: pos) else { pos = bytes.count; break }
                    info.logNumber = num
                    pos = afterNum
                case 3: // next_file_number
                    guard let (num, afterNum) = readVarint(bytes, from: pos) else { pos = bytes.count; break }
                    info.nextFileNumber = num
                    pos = afterNum
                case 4: // last_sequence
                    guard let (num, afterNum) = readVarint(bytes, from: pos) else { pos = bytes.count; break }
                    info.lastSequence = num
                    pos = afterNum
                case 5: // compact_pointer (level, internal_key)
                    guard let (_, afterLvl) = readVarint(bytes, from: pos),
                          let (klen, afterLen) = readVarint(bytes, from: afterLvl) else { pos = bytes.count; break }
                    pos = afterLen + Int(klen)
                case 6: // deleted_file (level, file_number)
                    guard let (_, afterLvl) = readVarint(bytes, from: pos),
                          let (fnum, afterNum) = readVarint(bytes, from: afterLvl) else { pos = bytes.count; break }
                    info.liveTableNumbers.remove(fnum)
                    pos = afterNum
                case 7: // new_file (level, file_number, file_size, smallest, largest)
                    guard let (_, afterLvl) = readVarint(bytes, from: pos),
                          let (fnum, afterNum) = readVarint(bytes, from: afterLvl),
                          let (_, afterSize) = readVarint(bytes, from: afterSizeSafe(afterNum, bytes: bytes)),
                          let (s1, afterS1) = readVarint(bytes, from: afterSize) else { pos = bytes.count; break }
                    let p2 = afterS1 + Int(s1)
                    guard let (s2, afterS2) = readVarint(bytes, from: p2) else { pos = bytes.count; break }
                    info.liveTableNumbers.insert(fnum)
                    pos = afterS2 + Int(s2)
                case 9: // prev_log_number
                    guard let (_, afterNum) = readVarint(bytes, from: pos) else { pos = bytes.count; break }
                    pos = afterNum
                default:
                    pos = bytes.count
                }
            }
        }
        return info
    }

    private static func afterSizeSafe(_ offset: Int, bytes: [UInt8]) -> Int {
        offset < bytes.count ? offset : bytes.count
    }

    private static func parseWALRecords(_ data: Data) -> [Data] {
        let bytes = [UInt8](data)
        var records: [Data] = []
        var pos = 0
        var current: [UInt8] = []

        while pos + walHeaderSize <= bytes.count {
            let blockRemainder = walBlockSize - (pos % walBlockSize)
            if blockRemainder < walHeaderSize {
                pos += blockRemainder
                continue
            }
            let crc = readUInt32LE(bytes, at: pos)
            let len = Int(bytes[pos + 4]) | (Int(bytes[pos + 5]) << 8)
            let recordType = bytes[pos + 6]
            if recordType == 0 && len == 0 && crc == 0 {
                pos += blockRemainder
                continue
            }
            pos += walHeaderSize
            guard pos + len <= bytes.count else { break }
            let chunk = bytes[pos..<(pos + len)]
            pos += len

            switch recordType {
            case 1: // FULL
                records.append(Data(chunk))
                current.removeAll(keepingCapacity: true)
            case 2: // FIRST
                current = Array(chunk)
            case 3: // MIDDLE
                current.append(contentsOf: chunk)
            case 4: // LAST
                current.append(contentsOf: chunk)
                records.append(Data(current))
                current.removeAll(keepingCapacity: true)
            default:
                break
            }
        }
        return records
    }

    private static func parseSSTable(_ data: Data) throws -> [(Data, UInt64, UInt8, Data)] {
        let bytes = [UInt8](data)
        guard bytes.count >= 48 else { return [] }
        let magic = readUInt64LE(bytes, at: bytes.count - 8)
        guard magic == tableMagicNumber else {
            throw GrooperError.databaseCorrupt("Invalid SSTable footer magic.")
        }

        let footerStart = bytes.count - 48
        guard let (_, p1) = readVarint(bytes, from: footerStart),
              let (_, p2) = readVarint(bytes, from: p1),
              let (indexOff64, p3) = readVarint(bytes, from: p2),
              let (indexSize64, _) = readVarint(bytes, from: p3) else {
            throw GrooperError.databaseCorrupt("Invalid SSTable footer handles.")
        }

        let indexOff = Int(indexOff64)
        let indexSize = Int(indexSize64)
        guard indexOff + indexSize + 5 <= bytes.count else {
            throw GrooperError.databaseCorrupt("SSTable index block out of bounds.")
        }

        let indexEntries = try parseBlock(Array(bytes[indexOff..<(indexOff + indexSize + 5)]))
        var allEntries: [(Data, UInt64, UInt8, Data)] = []

        for (_, handle) in indexEntries {
            let hBytes = [UInt8](handle)
            guard let (off64, hp1) = readVarint(hBytes, from: 0),
                  let (sz64, _) = readVarint(hBytes, from: hp1) else {
                continue
            }
            let off = Int(off64)
            let sz = Int(sz64)
            guard off + sz + 5 <= bytes.count else { continue }
            let blockEntries = try parseBlock(Array(bytes[off..<(off + sz + 5)]))
            for (ikey, val) in blockEntries {
                guard ikey.count >= 8 else { continue }
                let ikBytes = [UInt8](ikey)
                let userKey = Data(ikBytes[0..<(ikBytes.count - 8)])
                let tag = readUInt64LE(ikBytes, at: ikBytes.count - 8)
                let vtype = UInt8(tag & 0xFF)
                let seq = tag >> 8
                allEntries.append((userKey, seq, vtype, val))
            }
        }
        return allEntries
    }

    private static func parseBlock(_ raw: [UInt8]) throws -> [(Data, Data)] {
        guard raw.count >= 5 else { return [] }
        let compressionType = raw[raw.count - 5]
        let payload = Data(raw[0..<(raw.count - 5)])

        let uncompressed: Data
        switch compressionType {
        case 0:
            uncompressed = payload
        case 1:
            uncompressed = try SnappyCodec.decompress(payload)
        default:
            throw GrooperError.databaseCorrupt("Unsupported SSTable block compression type \(compressionType).")
        }

        let bytes = [UInt8](uncompressed)
        guard bytes.count >= 4 else { return [] }
        let numRestarts = Int(readUInt32LE(bytes, at: bytes.count - 4))
        let limit = bytes.count - 4 - (numRestarts * 4)
        guard limit >= 0 else { return [] }

        var pos = 0
        var lastKey: [UInt8] = []
        var entries: [(Data, Data)] = []

        while pos < limit {
            guard let (shared64, p1) = readVarint(bytes, from: pos),
                  let (nonShared64, p2) = readVarint(bytes, from: p1),
                  let (vlen64, p3) = readVarint(bytes, from: p2) else {
                break
            }
            let shared = Int(shared64)
            let nonShared = Int(nonShared64)
            let vlen = Int(vlen64)
            guard shared <= lastKey.count, p3 + nonShared + vlen <= limit else { break }

            var key: [UInt8] = []
            key.reserveCapacity(shared + nonShared)
            key.append(contentsOf: lastKey[0..<shared])
            key.append(contentsOf: bytes[p3..<(p3 + nonShared)])
            let valStart = p3 + nonShared
            let val = Data(bytes[valStart..<(valStart + vlen)])
            pos = valStart + vlen
            lastKey = key
            entries.append((Data(key), val))
        }
        return entries
    }
}

// MARK: - Minimal Round-Trip-Safe Protobuf Wire Codec

public enum ProtobufWire {
    public struct RawField: Sendable {
        public let fieldNumber: UInt32
        public let wireType: UInt8
        public var varint: UInt64
        public var fixed64: UInt64
        public var fixed32: UInt32
        public var bytes: Data

        public init(
            fieldNumber: UInt32,
            wireType: UInt8,
            varint: UInt64 = 0,
            fixed64: UInt64 = 0,
            fixed32: UInt32 = 0,
            bytes: Data = Data()
        ) {
            self.fieldNumber = fieldNumber
            self.wireType = wireType
            self.varint = varint
            self.fixed64 = fixed64
            self.fixed32 = fixed32
            self.bytes = bytes
        }
    }

    public static func parse(_ data: Data) throws -> [RawField] {
        let bytes = [UInt8](data)
        var pos = 0
        var fields: [RawField] = []

        while pos < bytes.count {
            guard let (tag, afterTag) = readVarint(bytes, from: pos) else {
                throw GrooperError.databaseCorrupt("Truncated protobuf field tag.")
            }
            pos = afterTag
            let fieldNumber = UInt32(tag >> 3)
            let wireType = UInt8(tag & 0x07)

            switch wireType {
            case 0: // varint
                guard let (value, afterVal) = readVarint(bytes, from: pos) else {
                    throw GrooperError.databaseCorrupt("Truncated protobuf varint.")
                }
                pos = afterVal
                fields.append(RawField(fieldNumber: fieldNumber, wireType: 0, varint: value))
            case 1: // 64-bit
                guard pos + 8 <= bytes.count else {
                    throw GrooperError.databaseCorrupt("Truncated protobuf fixed64.")
                }
                let value = readUInt64LE(bytes, at: pos)
                pos += 8
                fields.append(RawField(fieldNumber: fieldNumber, wireType: 1, fixed64: value))
            case 2: // length-delimited
                guard let (len64, afterLen) = readVarint(bytes, from: pos) else {
                    throw GrooperError.databaseCorrupt("Truncated protobuf length prefix.")
                }
                pos = afterLen
                let len = Int(len64)
                guard pos + len <= bytes.count else {
                    throw GrooperError.databaseCorrupt("Truncated protobuf length-delimited field.")
                }
                let sub = Data(bytes[pos..<(pos + len)])
                pos += len
                fields.append(RawField(fieldNumber: fieldNumber, wireType: 2, bytes: sub))
            case 5: // 32-bit
                guard pos + 4 <= bytes.count else {
                    throw GrooperError.databaseCorrupt("Truncated protobuf fixed32.")
                }
                let value = readUInt32LE(bytes, at: pos)
                pos += 4
                fields.append(RawField(fieldNumber: fieldNumber, wireType: 5, fixed32: value))
            default:
                throw GrooperError.databaseCorrupt("Unsupported protobuf wire type \(wireType).")
            }
        }
        return fields
    }

    public static func serialize(_ fields: [RawField]) -> Data {
        var out: [UInt8] = []
        for field in fields {
            let tag = (UInt64(field.fieldNumber) << 3) | UInt64(field.wireType & 0x07)
            appendVarint(tag, to: &out)
            switch field.wireType {
            case 0:
                appendVarint(field.varint, to: &out)
            case 1:
                appendUInt64LE(field.fixed64, to: &out)
            case 2:
                appendVarint(UInt64(field.bytes.count), to: &out)
                out.append(contentsOf: field.bytes)
            case 5:
                appendUInt32LE(field.fixed32, to: &out)
            default:
                break
            }
        }
        return Data(out)
    }

    public static func firstVarint(in fields: [RawField], field: UInt32) -> UInt64? {
        fields.first { $0.fieldNumber == field && $0.wireType == 0 }?.varint
    }

    public static func firstBytes(in fields: [RawField], field: UInt32) -> Data? {
        fields.first { $0.fieldNumber == field && $0.wireType == 2 }?.bytes
    }

    public static func firstString(in fields: [RawField], field: UInt32) -> String? {
        guard let data = firstBytes(in: fields, field: field) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func replacingVarint(in fields: inout [RawField], field: UInt32, value: UInt64) {
        if let idx = fields.firstIndex(where: { $0.fieldNumber == field && $0.wireType == 0 }) {
            fields[idx].varint = value
        } else {
            fields.append(RawField(fieldNumber: field, wireType: 0, varint: value))
        }
    }

    public static func removing(field: UInt32, from fields: inout [RawField]) {
        fields.removeAll { $0.fieldNumber == field }
    }

    public static func chromeMicrosToDate(_ micros: UInt64) -> Date? {
        guard micros > 0 else { return nil }
        let seconds = (Double(micros) / 1_000_000.0) - 11_644_473_600.0
        guard seconds.isFinite && seconds > 0 && seconds < 4_102_444_800 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    public static func dateToChromeMicros(_ date: Date) -> Int64 {
        let unix = date.timeIntervalSince1970
        return Int64((unix + 11_644_473_600.0) * 1_000_000.0)
    }

    public enum DecodedSavedTabGroupEntry: Sendable {
        case group(SavedTabGroupItem)
        case tab(SavedTabItem)
    }

    public static func decodeSavedTabGroupData(_ data: Data, hasSyncMetadata: Bool) -> DecodedSavedTabGroupEntry? {
        guard let top = try? parse(data),
              let specificBytes = firstBytes(in: top, field: 2),
              let specifics = try? parse(specificBytes) else {
            return nil
        }

        let guid = firstString(in: specifics, field: 1) ?? ""
        guard !guid.isEmpty else { return nil }
        let createdAt = firstVarint(in: specifics, field: 2).flatMap(chromeMicrosToDate)
        let updatedAt = firstVarint(in: specifics, field: 3).flatMap(chromeMicrosToDate)

        if let groupBytes = firstBytes(in: specifics, field: 4),
           let groupFields = try? parse(groupBytes) {
            let pos = firstVarint(in: groupFields, field: 1).map { Int64(bitPattern: $0) } ?? 0
            let title = firstString(in: groupFields, field: 2) ?? ""
            let rawColor = Int(firstVarint(in: groupFields, field: 3) ?? 0)
            let color = SavedTabGroupColor(rawValue: rawColor) ?? .unspecified
            let pinnedPos = firstVarint(in: groupFields, field: 4).map { Int64(bitPattern: $0) }
            return .group(SavedTabGroupItem(
                guid: guid,
                title: title,
                color: color,
                position: pos,
                pinnedPosition: pinnedPos,
                createdAt: createdAt,
                updatedAt: updatedAt,
                hasSyncMetadata: hasSyncMetadata
            ))
        }

        if let tabBytes = firstBytes(in: specifics, field: 5),
           let tabFields = try? parse(tabBytes) {
            let groupGuid = firstString(in: tabFields, field: 1) ?? ""
            let pos = firstVarint(in: tabFields, field: 2).map { Int64(bitPattern: $0) } ?? 0
            let url = firstString(in: tabFields, field: 3) ?? ""
            let title = firstString(in: tabFields, field: 4) ?? ""
            guard !groupGuid.isEmpty else { return nil }
            return .tab(SavedTabItem(
                guid: guid,
                groupGuid: groupGuid,
                title: title,
                url: url,
                position: pos,
                createdAt: createdAt,
                updatedAt: updatedAt,
                hasSyncMetadata: hasSyncMetadata
            ))
        }

        return nil
    }

    public static func isEntityMetadataDeleted(_ data: Data) -> Bool {
        guard let fields = try? parse(data) else { return false }
        return (firstVarint(in: fields, field: 3) ?? 0) != 0
    }

    /// Creates a Chrome Sync tombstone from an existing `sync_pb.EntityMetadata` message,
    /// preserving all unknown/extra fields so Chrome propagates the deletion cleanly.
    public static func makeTombstoneEntityMetadata(
        from existingData: Data,
        nowMillis: Int64 = Int64(Date().timeIntervalSince1970 * 1000.0)
    ) throws -> Data {
        var fields = try parse(existingData)
        let seq = Int64(bitPattern: firstVarint(in: fields, field: 4) ?? 0)
        let acked = Int64(bitPattern: firstVarint(in: fields, field: 5) ?? 0)
        let nextSeq = max(seq, acked) + 1

        replacingVarint(in: &fields, field: 3, value: 1) // is_deleted = true
        replacingVarint(in: &fields, field: 4, value: UInt64(bitPattern: nextSeq)) // sequence_number
        replacingVarint(in: &fields, field: 8, value: UInt64(bitPattern: nowMillis)) // modification_time
        removing(field: 9, from: &fields) // clear specifics_hash
        return serialize(fields)
    }

    /// Encodes a synthetic `SavedTabGroupData` record (primarily for unit testing).
    public static func encodeSavedTabGroup(
        guid: String,
        title: String,
        color: SavedTabGroupColor = .blue,
        position: Int64 = 0,
        pinnedPosition: Int64? = nil,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) -> Data {
        var groupFields: [RawField] = [
            RawField(fieldNumber: 1, wireType: 0, varint: UInt64(bitPattern: position)),
            RawField(fieldNumber: 2, wireType: 2, bytes: Data(title.utf8)),
            RawField(fieldNumber: 3, wireType: 0, varint: UInt64(color.rawValue))
        ]
        if let pinnedPosition {
            groupFields.append(RawField(fieldNumber: 4, wireType: 0, varint: UInt64(bitPattern: pinnedPosition)))
        }
        let specificsFields: [RawField] = [
            RawField(fieldNumber: 1, wireType: 2, bytes: Data(guid.utf8)),
            RawField(fieldNumber: 2, wireType: 0, varint: UInt64(bitPattern: dateToChromeMicros(createdAt))),
            RawField(fieldNumber: 3, wireType: 0, varint: UInt64(bitPattern: dateToChromeMicros(updatedAt))),
            RawField(fieldNumber: 4, wireType: 2, bytes: serialize(groupFields))
        ]
        let rootFields: [RawField] = [
            RawField(fieldNumber: 1, wireType: 0, varint: 1),
            RawField(fieldNumber: 2, wireType: 2, bytes: serialize(specificsFields))
        ]
        return serialize(rootFields)
    }

    /// Encodes a synthetic `SavedTabGroupData` tab record (primarily for unit testing).
    public static func encodeSavedTab(
        guid: String,
        groupGuid: String,
        url: String,
        title: String,
        position: Int64 = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) -> Data {
        let tabFields: [RawField] = [
            RawField(fieldNumber: 1, wireType: 2, bytes: Data(groupGuid.utf8)),
            RawField(fieldNumber: 2, wireType: 0, varint: UInt64(bitPattern: position)),
            RawField(fieldNumber: 3, wireType: 2, bytes: Data(url.utf8)),
            RawField(fieldNumber: 4, wireType: 2, bytes: Data(title.utf8))
        ]
        let specificsFields: [RawField] = [
            RawField(fieldNumber: 1, wireType: 2, bytes: Data(guid.utf8)),
            RawField(fieldNumber: 2, wireType: 0, varint: UInt64(bitPattern: dateToChromeMicros(createdAt))),
            RawField(fieldNumber: 3, wireType: 0, varint: UInt64(bitPattern: dateToChromeMicros(updatedAt))),
            RawField(fieldNumber: 5, wireType: 2, bytes: serialize(tabFields))
        ]
        let rootFields: [RawField] = [
            RawField(fieldNumber: 1, wireType: 0, varint: 1),
            RawField(fieldNumber: 2, wireType: 2, bytes: serialize(specificsFields))
        ]
        return serialize(rootFields)
    }

    /// Encodes a synthetic `EntityMetadata` record (primarily for unit testing).
    public static func encodeEntityMetadata(
        clientTagHash: String,
        serverID: String,
        isDeleted: Bool = false,
        sequenceNumber: Int64 = 1,
        ackedSequenceNumber: Int64 = 1,
        specificsHash: String = "abc123",
        modificationTimeMillis: Int64 = 1_700_000_000_000,
        unknownFieldNumber: UInt32? = nil,
        unknownFieldBytes: Data? = nil
    ) -> Data {
        var fields: [RawField] = [
            RawField(fieldNumber: 1, wireType: 2, bytes: Data(clientTagHash.utf8)),
            RawField(fieldNumber: 2, wireType: 2, bytes: Data(serverID.utf8)),
            RawField(fieldNumber: 3, wireType: 0, varint: isDeleted ? 1 : 0),
            RawField(fieldNumber: 4, wireType: 0, varint: UInt64(bitPattern: sequenceNumber)),
            RawField(fieldNumber: 5, wireType: 0, varint: UInt64(bitPattern: ackedSequenceNumber)),
            RawField(fieldNumber: 8, wireType: 0, varint: UInt64(bitPattern: modificationTimeMillis)),
            RawField(fieldNumber: 9, wireType: 2, bytes: Data(specificsHash.utf8))
        ]
        if let fn = unknownFieldNumber, let bytes = unknownFieldBytes {
            fields.append(RawField(fieldNumber: fn, wireType: 2, bytes: bytes))
        }
        return serialize(fields)
    }
}

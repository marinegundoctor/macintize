import Foundation

public enum DiagnosticLogVerbosity: String, Codable, CaseIterable, Identifiable, Sendable {
    case off = "Off"
    case brief = "Brief (Default)"
    case verbose = "Verbose (Troubleshooting)"

    public var id: String { rawValue }
}

public enum DiagnosticLogSeverity: String, Codable, CaseIterable, Identifiable, Sendable {
    case info = "INFO"
    case action = "ACTION"
    case warning = "WARN"
    case error = "ERROR"
    case debug = "DEBUG"

    public var id: String { rawValue }
}

public struct DiagnosticLogEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let timestampText: String
    public let severity: DiagnosticLogSeverity
    public let category: String
    public let message: String
    public let rawLine: String

    public init(
        id: UUID = UUID(),
        timestampText: String,
        severity: DiagnosticLogSeverity,
        category: String,
        message: String,
        rawLine: String
    ) {
        self.id = id
        self.timestampText = timestampText
        self.severity = severity
        self.category = category
        self.message = message
        self.rawLine = rawLine
    }
}

/// Thread-safe, PII-aware rotating activity and diagnostic logger writing human-readable text to
/// `~/Library/Logs/macintize/macintize.log` (rotating at 2 MB to `macintize.prev.log`).
public final class DiagnosticLogger: @unchecked Sendable {
    public static let shared = DiagnosticLogger()
    public static let verbosityDefaultsKey = "macintize.diagnosticLogVerbosity"
    public static let maxLogFileBytes: Int64 = 2_097_152 // 2 MB

    private let lock = NSLock()
    private let defaults: UserDefaults
    public let logDirectoryURL: URL
    private let timestampFormatter: DateFormatter

    public var logFileURL: URL {
        logDirectoryURL.appendingPathComponent("macintize.log")
    }

    public var rotatedLogFileURL: URL {
        logDirectoryURL.appendingPathComponent("macintize.prev.log")
    }

    private var activeSessionMarkerURL: URL {
        logDirectoryURL.appendingPathComponent(".active-session")
    }

    public init(
        logDirectoryURL: URL = SystemPaths.logsDirectory,
        defaults: UserDefaults = .standard
    ) {
        self.logDirectoryURL = logDirectoryURL
        self.defaults = defaults
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        self.timestampFormatter = formatter
    }

    public var verbosity: DiagnosticLogVerbosity {
        get {
            lock.lock()
            defer { lock.unlock() }
            return readVerbosityLocked()
        }
        set {
            lock.lock()
            defaults.set(newValue.rawValue, forKey: Self.verbosityDefaultsKey)
            lock.unlock()
        }
    }

    private func readVerbosityLocked() -> DiagnosticLogVerbosity {
        guard let raw = defaults.string(forKey: Self.verbosityDefaultsKey),
              let parsed = DiagnosticLogVerbosity(rawValue: raw) else {
            return .brief
        }
        return parsed
    }

    public func log(
        _ severity: DiagnosticLogSeverity,
        category: String,
        _ message: String,
        redactSecret: String? = nil,
        force: Bool = false
    ) {
        lock.lock()
        defer { lock.unlock() }

        let current = readVerbosityLocked()
        if !force {
            if current == .off { return }
            if severity == .debug && current != .verbose { return }
        }

        writeLineLocked(severity: severity, category: category, message: message, redactSecret: redactSecret)
    }

    public func info(category: String, _ message: String) {
        log(.info, category: category, message)
    }

    public func action(category: String, _ message: String) {
        log(.action, category: category, message)
    }

    public func warning(category: String, _ message: String) {
        log(.warning, category: category, message)
    }

    public func error(category: String, _ message: String, redactSecret: String? = nil) {
        log(.error, category: category, message, redactSecret: redactSecret)
    }

    public func debug(category: String, _ message: String) {
        log(.debug, category: category, message)
    }

    public func recordSessionStart(appVersion: String, macOSVersion: String, architecture: String) {
        lock.lock()
        defer { lock.unlock() }

        let current = readVerbosityLocked()
        guard current != .off else { return }

        try? SystemPaths.ensurePrivateDirectory(at: logDirectoryURL, permissions: 0o700)

        let fm = FileManager.default
        if fm.fileExists(atPath: activeSessionMarkerURL.path) {
            let previous = (try? String(contentsOf: activeSessionMarkerURL, encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? "unknown session"
            writeLineLocked(
                severity: .warning,
                category: "Stability",
                message: "Previous session (\(previous)) did not record a clean exit (possible force-quit or crash). Check ~/Library/Logs/DiagnosticReports for macOS .ips reports.",
                redactSecret: nil
            )
        }

        let marker = "v\(appVersion) started \(ISO8601DateFormatter().string(from: Date()))"
        try? marker.write(to: activeSessionMarkerURL, atomically: true, encoding: .utf8)

        writeLineLocked(
            severity: .info,
            category: "Lifecycle",
            message: "macintize v\(appVersion) launched on macOS \(macOSVersion) (\(architecture)), verbosity=\(current.rawValue).",
            redactSecret: nil
        )
    }

    public func recordCleanShutdown() {
        lock.lock()
        defer { lock.unlock() }

        try? FileManager.default.removeItem(at: activeSessionMarkerURL)
        guard readVerbosityLocked() != .off else { return }
        writeLineLocked(
            severity: .info,
            category: "Lifecycle",
            message: "macintize exited cleanly.",
            redactSecret: nil
        )
    }

    public func recordUncaughtException(name: String, reason: String?, callStack: [String]) {
        let stackSummary = callStack.prefix(8).joined(separator: " <- ")
        log(
            .error,
            category: "Crash",
            "Uncaught exception \(name): \(reason ?? "no reason") | stack: \(stackSummary)",
            force: true
        )
    }

    public func readRawText(redacted: Bool = false) -> String {
        lock.lock()
        let content = (try? String(contentsOf: logFileURL, encoding: .utf8)) ?? ""
        lock.unlock()
        if redacted {
            return AIAdvisorEngine.redactPII(in: content)
        }
        return content
    }

    public func readEntries(limit: Int = 600) -> [DiagnosticLogEntry] {
        let raw = readRawText(redacted: false)
        guard !raw.isEmpty else { return [] }

        let lines = raw.components(separatedBy: .newlines).filter { !$0.isEmpty }
        let tail = limit > 0 && lines.count > limit ? Array(lines.suffix(limit)) : lines
        var parsed: [DiagnosticLogEntry] = []
        parsed.reserveCapacity(tail.count)

        for line in tail.reversed() {
            parsed.append(parseLine(line))
        }
        return parsed
    }

    public func clearLog() {
        lock.lock()
        defer { lock.unlock() }

        let fm = FileManager.default
        try? fm.removeItem(at: logFileURL)
        try? fm.removeItem(at: rotatedLogFileURL)
        if readVerbosityLocked() != .off {
            writeLineLocked(
                severity: .info,
                category: "Lifecycle",
                message: "Diagnostic log cleared by user.",
                redactSecret: nil
            )
        }
    }

    private func writeLineLocked(
        severity: DiagnosticLogSeverity,
        category: String,
        message: String,
        redactSecret: String?
    ) {
        try? SystemPaths.ensurePrivateDirectory(at: logDirectoryURL, permissions: 0o700)

        var sanitized = message
            .replacingOccurrences(of: "\r\n", with: " | ")
            .replacingOccurrences(of: "\n", with: " | ")
            .replacingOccurrences(of: "\r", with: " | ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let secret = redactSecret, !secret.isEmpty {
            sanitized = sanitized.replacingOccurrences(of: secret, with: "[redacted]")
        }

        let ts = timestampFormatter.string(from: Date())
        let cleanCategory = category.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = "\(ts) [\(severity.rawValue)] [\(cleanCategory)] \(sanitized)\n"
        guard let data = line.data(using: .utf8) else { return }

        rotateIfNeededLocked()

        let fm = FileManager.default
        if !fm.fileExists(atPath: logFileURL.path) {
            fm.createFile(
                atPath: logFileURL.path,
                contents: data,
                attributes: [.posixPermissions: 0o600]
            )
            return
        }

        guard let handle = try? FileHandle(forWritingTo: logFileURL) else { return }
        defer { try? handle.close() }
        do {
            try handle.seekToEnd()
            try handle.write(contentsOf: data)
        } catch {
            // Logging must never crash the application.
        }
    }

    private func rotateIfNeededLocked() {
        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: logFileURL.path),
              let size = attrs[.size] as? NSNumber,
              size.int64Value >= Self.maxLogFileBytes else {
            return
        }
        try? fm.removeItem(at: rotatedLogFileURL)
        try? fm.moveItem(at: logFileURL, to: rotatedLogFileURL)
    }

    private func parseLine(_ line: String) -> DiagnosticLogEntry {
        // Expected format: yyyy-MM-dd HH:mm:ss.SSS [SEVERITY] [Category] message
        let parts = line.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count >= 3 else {
            return DiagnosticLogEntry(timestampText: "", severity: .info, category: "General", message: line, rawLine: line)
        }

        let timestamp = "\(parts[0]) \(parts[1])"
        let remainder = String(parts[2])

        guard remainder.hasPrefix("["),
              let sevEnd = remainder.firstIndex(of: "]") else {
            return DiagnosticLogEntry(timestampText: timestamp, severity: .info, category: "General", message: remainder, rawLine: line)
        }

        let sevRaw = String(remainder[remainder.index(after: remainder.startIndex)..<sevEnd])
        let severity = DiagnosticLogSeverity(rawValue: sevRaw) ?? .info
        let afterSev = remainder[remainder.index(after: sevEnd)...].trimmingCharacters(in: .whitespaces)

        if afterSev.hasPrefix("["),
           let catEnd = afterSev.firstIndex(of: "]") {
            let category = String(afterSev[afterSev.index(after: afterSev.startIndex)..<catEnd])
            let msg = afterSev[afterSev.index(after: catEnd)...].trimmingCharacters(in: .whitespaces)
            return DiagnosticLogEntry(timestampText: timestamp, severity: severity, category: category, message: msg, rawLine: line)
        }

        return DiagnosticLogEntry(timestampText: timestamp, severity: severity, category: "General", message: afterSev, rawLine: line)
    }
}

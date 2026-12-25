import Foundation

public struct SubprocessResult: Sendable, Equatable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String

    public var succeeded: Bool { exitCode == 0 }

    public init(exitCode: Int32, stdout: String, stderr: String) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }
}

public enum SubprocessError: LocalizedError, Sendable {
    case launchFailed(executable: String, reason: String)
    case timedOut(executable: String, seconds: TimeInterval)

    public var errorDescription: String? {
        switch self {
        case let .launchFailed(executable, reason):
            return "Failed to run \(executable): \(reason)"
        case let .timedOut(executable, seconds):
            return "Process \(executable) timed out after \(Int(seconds))s"
        }
    }
}

/// Safe process launcher that never invokes a shell interpreter and drains
/// stdout/stderr concurrently before exit to prevent 64 KB pipe-buffer deadlocks.
public enum SubprocessRunner {
    public static func run(
        executable: URL,
        arguments: [String] = [],
        environment: [String: String]? = nil,
        currentDirectory: URL? = nil,
        timeoutSeconds: TimeInterval = 60
    ) throws -> SubprocessResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        if let environment {
            process.environment = environment
        }
        if let currentDirectory {
            process.currentDirectoryURL = currentDirectory
        }

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let stdoutBox = DataBox()
        let stderrBox = DataBox()
        let readGroup = DispatchGroup()

        let exitSemaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            exitSemaphore.signal()
        }

        do {
            try process.run()
        } catch {
            throw SubprocessError.launchFailed(
                executable: executable.path,
                reason: error.localizedDescription
            )
        }

        readGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            stdoutBox.set(stdoutPipe.fileHandleForReading.readDataToEndOfFile())
            readGroup.leave()
        }

        readGroup.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            stderrBox.set(stderrPipe.fileHandleForReading.readDataToEndOfFile())
            readGroup.leave()
        }

        let waitResult = exitSemaphore.wait(timeout: .now() + timeoutSeconds)
        if waitResult == .timedOut {
            process.terminate()
            _ = exitSemaphore.wait(timeout: .now() + 2.0)
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
            _ = readGroup.wait(timeout: .now() + 2.0)
            throw SubprocessError.timedOut(executable: executable.path, seconds: timeoutSeconds)
        }

        readGroup.wait()

        let stdout = String(data: stdoutBox.get(), encoding: .utf8) ?? ""
        let stderr = String(data: stderrBox.get(), encoding: .utf8) ?? ""

        return SubprocessResult(
            exitCode: process.terminationStatus,
            stdout: stdout,
            stderr: stderr
        )
    }

    /// Fully non-blocking async process execution using `withCheckedThrowingContinuation`.
    /// Never blocks Swift's cooperative thread pool.
    public static func runAsync(
        executable: URL,
        arguments: [String] = [],
        environment: [String: String]? = nil,
        currentDirectory: URL? = nil,
        timeoutSeconds: TimeInterval = 60
    ) async throws -> SubprocessResult {
        let startTime = Date()
        return try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            if let environment {
                process.environment = environment
            }
            if let currentDirectory {
                process.currentDirectoryURL = currentDirectory
            }

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            let stdoutBox = DataBox()
            let stderrBox = DataBox()
            let readGroup = DispatchGroup()
            let once = OnceFlag()
            let queue = DispatchQueue(label: "com.margun.macintize.subprocess", attributes: .concurrent)

            process.terminationHandler = { finishedProcess in
                readGroup.notify(queue: queue) {
                    guard once.trySet() else { return }
                    let stdout = String(data: stdoutBox.get(), encoding: .utf8) ?? ""
                    let stderr = String(data: stderrBox.get(), encoding: .utf8) ?? ""
                    let elapsedMs = Int(Date().timeIntervalSince(startTime) * 1000)
                    let exitCode = finishedProcess.terminationStatus
                    if exitCode == 0 {
                        DiagnosticLogger.shared.debug(
                            category: "Process",
                            "\(executable.lastPathComponent) (args: \(arguments.count)) exited 0 in \(elapsedMs)ms."
                        )
                    } else {
                        DiagnosticLogger.shared.debug(
                            category: "Process",
                            "\(executable.lastPathComponent) (args: \(arguments.count)) exited \(exitCode) in \(elapsedMs)ms."
                        )
                    }
                    continuation.resume(returning: SubprocessResult(
                        exitCode: exitCode,
                        stdout: stdout,
                        stderr: stderr
                    ))
                }
            }

            do {
                try process.run()
            } catch {
                if once.trySet() {
                    continuation.resume(throwing: SubprocessError.launchFailed(
                        executable: executable.path,
                        reason: error.localizedDescription
                    ))
                }
                return
            }

            readGroup.enter()
            queue.async {
                stdoutBox.set(stdoutPipe.fileHandleForReading.readDataToEndOfFile())
                readGroup.leave()
            }

            readGroup.enter()
            queue.async {
                stderrBox.set(stderrPipe.fileHandleForReading.readDataToEndOfFile())
                readGroup.leave()
            }

            queue.asyncAfter(deadline: .now() + timeoutSeconds) {
                guard once.trySet() else { return }
                process.terminate()
                queue.asyncAfter(deadline: .now() + 1.0) {
                    if process.isRunning {
                        kill(process.processIdentifier, SIGKILL)
                    }
                }
                DiagnosticLogger.shared.debug(
                    category: "Process",
                    "\(executable.lastPathComponent) timed out after \(Int(timeoutSeconds))s."
                )
                continuation.resume(throwing: SubprocessError.timedOut(
                    executable: executable.path,
                    seconds: timeoutSeconds
                ))
            }
        }
    }
}

private final class DataBox: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func set(_ newData: Data) {
        lock.lock()
        data = newData
        lock.unlock()
    }

    func get() -> Data {
        lock.lock()
        defer { lock.unlock() }
        return data
    }
}

private final class OnceFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var didSet = false

    func trySet() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if didSet { return false }
        didSet = true
        return true
    }
}

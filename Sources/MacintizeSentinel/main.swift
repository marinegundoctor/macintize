import AppKit
import CoreServices
import Foundation
import MacintizeCore

/// Lightweight FSEvents watcher that opens `macintize://inspect?path=...&source=sentinel`
/// when a user drops a third-party `.app` bundle into `~/.Trash`.
final class TrashSentinelWatcher: @unchecked Sendable {
    private var stream: FSEventStreamRef?
    private let queue = DispatchQueue(label: "com.margun.macintize.sentinel.fsevents", qos: .utility)

    func start() {
        stop()

        let trashPath = SystemPaths.userTrashDirectory.path
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )

        let callback: FSEventStreamCallback = { _, _, numEvents, eventPaths, _, _ in
            let paths = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue() as? [String] ?? []
            for idx in 0..<min(numEvents, paths.count) {
                TrashSentinelWatcher.handleEvent(path: paths[idx])
            }
        }

        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes |
            kFSEventStreamCreateFlagFileEvents |
            kFSEventStreamCreateFlagNoDefer
        )

        guard let created = FSEventStreamCreate(
            kCFAllocatorDefault,
            callback,
            &context,
            [trashPath] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.25,
            flags
        ) else {
            return
        }

        stream = created
        FSEventStreamSetDispatchQueue(created, queue)
        FSEventStreamStart(created)
    }

    func stop() {
        guard let existing = stream else { return }
        FSEventStreamStop(existing)
        FSEventStreamInvalidate(existing)
        FSEventStreamRelease(existing)
        stream = nil
    }

    deinit {
        stop()
    }

    private static func handleEvent(path: String) {
        let url = URL(fileURLWithPath: path)
        guard url.pathExtension.lowercased() == "app" else { return }

        // Ignore items already grouped inside macintize's own Trash batches.
        if path.contains("/.Trash/macintize-") { return }

        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) else { return }

        var relationship: FileManager.URLRelationship = .other
        try? fm.getRelationship(&relationship, of: .trashDirectory, in: .userDomainMask, toItemAt: url)
        guard relationship == .contains else { return }

        if let bundle = Bundle(url: url), bundle.bundleIdentifier == MacintizeConstants.bundleID {
            return
        }

        if let deepLink = DeepLinkCodec.inspectURL(forAppAt: url, source: "sentinel") {
            DispatchQueue.main.async {
                NSWorkspace.shared.open(deepLink)
            }
        }
    }
}

let watcher = TrashSentinelWatcher()
watcher.start()
RunLoop.main.run()

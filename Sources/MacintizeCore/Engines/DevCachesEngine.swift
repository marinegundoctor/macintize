import Foundation

public enum DevCachesEngine {
    public static func knownLocations(homeDirectory: URL = SystemPaths.homeDirectory) -> [(tool: String, name: String, relativePath: String)] {
        [
            ("Xcode", "DerivedData", "Library/Developer/Xcode/DerivedData"),
            ("Xcode", "Archives", "Library/Developer/Xcode/Archives"),
            ("Xcode", "iOS DeviceSupport", "Library/Developer/Xcode/iOS DeviceSupport"),
            ("Xcode", "Simulator Caches", "Library/Developer/CoreSimulator/Caches"),
            ("SwiftPM", "Package Cache", "Library/Caches/org.swift.swiftpm"),
            ("CocoaPods", "Pod Cache", "Library/Caches/CocoaPods"),
            ("npm", "npm Cache", ".npm/_cacache"),
            ("pnpm", "pnpm Store", "Library/pnpm/store"),
            ("Yarn", "Yarn Cache", "Library/Caches/Yarn"),
            ("Bun", "Bun Install Cache", ".bun/install/cache"),
            ("Cargo", "Cargo Registry Cache", ".cargo/registry/cache"),
            ("Go", "Go Build Cache", "Library/Caches/go-build"),
            ("Python", "pip Cache", "Library/Caches/pip"),
            ("Python", "uv Cache", ".cache/uv"),
            ("Gradle", "Gradle Caches", ".gradle/caches"),
            ("Homebrew", "Homebrew Downloads", "Library/Caches/Homebrew/downloads")
        ]
    }

    public static func scan(homeDirectory: URL = SystemPaths.homeDirectory) async -> [DevCacheItem] {
        let targets = knownLocations(homeDirectory: homeDirectory)
        let fm = FileManager.default

        let items = await withTaskGroup(of: DevCacheItem?.self, returning: [DevCacheItem].self) { group in
            for target in targets {
                let url = homeDirectory.appendingPathComponent(target.relativePath, isDirectory: true)
                guard fm.fileExists(atPath: url.path) else { continue }
                group.addTask {
                    let size = AppInventoryScanner.allocatedSize(of: url)
                    guard size > 0 else { return nil }
                    return DevCacheItem(name: target.name, tool: target.tool, url: url, sizeBytes: size)
                }
            }

            var results: [DevCacheItem] = []
            for await item in group {
                if let item {
                    results.append(item)
                }
            }
            return results
        }

        return items.sorted { $0.sizeBytes > $1.sizeBytes }
    }
}

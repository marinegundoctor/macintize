// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "macintize",
    platforms: [
        .macOS("26.0")
    ],
    products: [
        .library(
            name: "MacintizeCore",
            targets: ["MacintizeCore"]
        ),
        .executable(
            name: "macintize",
            targets: ["MacintizeCLI"]
        ),
        .executable(
            name: "com.margun.macintize.helper",
            targets: ["MacintizeHelper"]
        ),
        .executable(
            name: "com.margun.macintize.privileged-runner",
            targets: ["MacintizePrivilegedRunner"]
        ),
        .executable(
            name: "com.margun.macintize.sentinel",
            targets: ["MacintizeSentinel"]
        )
    ],
    targets: [
        .target(
            name: "CMacintizeXPC",
            path: "Sources/CMacintizeXPC",
            publicHeadersPath: "include"
        ),
        .target(
            name: "MacintizeCore",
            dependencies: ["CMacintizeXPC"],
            path: "Sources/MacintizeCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreServices"),
                .linkedFramework("Security"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .executableTarget(
            name: "MacintizeCLI",
            dependencies: ["MacintizeCore"],
            path: "Sources/MacintizeCLI"
        ),
        .executableTarget(
            name: "MacintizeHelper",
            dependencies: ["MacintizeCore", "CMacintizeXPC"],
            path: "Sources/MacintizeHelper",
            linkerSettings: [
                .linkedLibrary("bsm")
            ]
        ),
        .executableTarget(
            name: "MacintizePrivilegedRunner",
            dependencies: ["MacintizeCore"],
            path: "Sources/MacintizePrivilegedRunner"
        ),
        .executableTarget(
            name: "MacintizeSentinel",
            dependencies: ["MacintizeCore"],
            path: "Sources/MacintizeSentinel",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("CoreServices")
            ]
        ),
        .testTarget(
            name: "MacintizeCoreTests",
            dependencies: ["MacintizeCore"],
            path: "Tests/MacintizeCoreTests"
        )
    ]
)

import Foundation

public enum DoctorEngine {
    public static func runDiagnostics() async -> DoctorReport {
        let fm = FileManager.default
        let tccPath = "/Library/Application Support/com.apple.TCC/TCC.db"
        let hasFDA = fm.isReadableFile(atPath: tccPath)
        let helperStatus = await PrivilegeBroker.shared.daemonStatusDescription()

        let cliPath = MacintizeConstants.cliSymlinkPath
        let symlinkTarget = try? fm.destinationOfSymbolicLink(atPath: cliPath)
        let cliInstalled = symlinkTarget?.contains("macintize") == true

        return DoctorReport(
            version: MacintizeConstants.version,
            macOSVersion: ProcessInfo.processInfo.operatingSystemVersionString,
            architecture: MachOThinner.nativeArchitecture().displayName,
            hasFullDiskAccess: hasFDA,
            helperStatus: helperStatus,
            cliSymlinkInstalled: cliInstalled,
            cliSymlinkTarget: symlinkTarget,
            homebrewPath: HomebrewEngine.brewExecutable()?.path,
            appSupportDirectory: SystemPaths.appSupportDirectory.path,
            logsDirectory: SystemPaths.logsDirectory.path
        )
    }
}

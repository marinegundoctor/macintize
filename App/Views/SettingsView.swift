import AppKit
import MacintizeCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppViewModel

    var body: some View {
        TabView {
            Form {
                Section("Scanning") {
                    Picker("Default Match Mode", selection: $model.sensitivity) {
                        ForEach(ScanSensitivity.allCases) { s in
                            Text(s.displayName).tag(s)
                        }
                    }
                    Text(model.sensitivity.summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("Updates") {
                    Toggle("Check for updates automatically", isOn: Binding(
                        get: { model.autoCheckUpdates },
                        set: { model.setAutoCheckUpdates($0) }
                    ))
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Current version: v\(MacintizeConstants.version)")
                                .font(.caption)
                            if let last = model.lastUpdateCheckDate {
                                Text("Last checked \(last.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Queries GitHub Releases only when opted in or checked manually.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button(model.isCheckingForUpdates ? "Checking…" : "Check Now") {
                            Task { await model.checkForUpdates(manual: true) }
                        }
                        .disabled(model.isCheckingForUpdates)
                    }
                }

                Section("Integrations") {
                    Toggle("Watch Trash for Removed Apps (Sentinel)", isOn: Binding(
                        get: { model.sentinelEnabled },
                        set: { model.toggleSentinel($0) }
                    ))

                    HStack {
                        VStack(alignment: .leading) {
                            Text("Command-Line Tool")
                            Text(model.doctorReport?.cliSymlinkInstalled == true
                                 ? "Installed at \(MacintizeConstants.cliSymlinkPath)"
                                 : "Links \(MacintizeConstants.cliSymlinkPath) to the bundled CLI.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        if model.doctorReport?.cliSymlinkInstalled == true {
                            Button("Remove") {
                                Task { await model.toggleCLISymlink(install: false) }
                            }
                        } else {
                            Button("Install") {
                                Task { await model.toggleCLISymlink(install: true) }
                            }
                        }
                    }

                    HStack {
                        Text("Finder Context Menu Extension")
                        Spacer()
                        Button("Open System Settings") {
                            if let url = URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension") {
                                NSWorkspace.shared.open(url)
                            }
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("General", systemImage: "gear") }

            Form {
                Section("Permissions") {
                    LabeledContent("Full Disk Access") {
                        Text(model.doctorReport?.hasFullDiskAccess == true ? "Granted" : "Not Granted")
                            .foregroundStyle(model.doctorReport?.hasFullDiskAccess == true ? .green : .orange)
                    }
                    HStack {
                        Button("Open Full Disk Access Settings") {
                            if model.doctorReport?.hasFullDiskAccess != true {
                                model.markExpectingRestartForPermissions()
                            }
                            model.openFullDiskAccessSettings()
                        }
                        Button("Permissions Setup Wizard…") {
                            model.openOnboardingWizard()
                        }
                        Button("Start Guided Tour") {
                            model.startGuidedTour()
                        }
                    }
                }
                Section("Privilege Model") {
                    LabeledContent("Status") {
                        Text(model.doctorReport?.helperStatus ?? "Checking…")
                            .multilineTextAlignment(.trailing)
                    }
                    Text("macintize performs user-writable removals without elevation. Protected items use a structured manifest with no raw shell interpolation.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Security", systemImage: "lock.shield") }

            VStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                Text("macintize")
                    .font(.title2.weight(.semibold))
                Text("Version \(MacintizeConstants.version) · \(MacintizeConstants.bundleID)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("Clean-room Swift 6 macOS app cleaner and maintenance utility.\nLicensed under the MIT License.")
                    .font(.callout)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Link("GitHub Repository", destination: MacintizeConstants.repositoryURL)
            }
            .padding(24)
            .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 520, height: 380)
        .task {
            await model.refreshDoctor()
        }
    }
}

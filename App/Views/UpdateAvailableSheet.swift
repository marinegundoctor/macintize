import AppKit
import MacintizeCore
import SwiftUI

struct UpdateAvailableSheet: View {
    @Bindable var model: AppViewModel
    let release: AppReleaseInfo
    @State private var copiedBrewCommand = false

    private let brewUpgradeCommand = "brew upgrade --cask macintize"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Update Available")
                        .font(.title2.weight(.semibold))
                    HStack(spacing: 6) {
                        Text("v\(MacintizeConstants.version)")
                            .foregroundStyle(.secondary)
                        Image(systemName: "arrow.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("v\(release.version)")
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.accentColor)
                    }
                    .font(.callout.monospacedDigit())
                }
                Spacer()
            }

            if !release.releaseNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("What's New")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    ScrollView {
                        Text(release.releaseNotes)
                            .font(.callout)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(10)
                    .frame(height: 170)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                }
            }

            // Homebrew 1-click copy bar
            HStack(spacing: 8) {
                Text(brewUpgradeCommand)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(1)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(brewUpgradeCommand, forType: .string)
                    copiedBrewCommand = true
                } label: {
                    Label(copiedBrewCommand ? "Copied" : "Copy Brew Command", systemImage: copiedBrewCommand ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.08)))

            Divider()

            HStack(spacing: 10) {
                Button("Skip This Version") {
                    model.skipAvailableUpdate()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)

                Spacer()

                Button("Later") {
                    model.showUpdateSheet = false
                }
                .buttonStyle(.bordered)
                .fixedSize()

                Button("View on GitHub") {
                    NSWorkspace.shared.open(release.htmlURL)
                }
                .buttonStyle(.bordered)
                .fixedSize()

                if let dmgURL = release.dmgDownloadURL {
                    Button("Download DMG") {
                        NSWorkspace.shared.open(dmgURL)
                        model.showUpdateSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .fixedSize()
                }
            }
        }
        .padding(22)
        .frame(width: 540)
    }
}

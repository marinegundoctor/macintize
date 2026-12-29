import AppKit
import MacintizeCore
import SwiftUI

struct WhatsNewSheet: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("What's New in macintize v\(MacintizeConstants.version)")
                        .font(.system(size: round(20 * model.typography.step.scale), weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Layman-friendly Launch Services & built-in Disk Space compression")
                        .font(type.subtitle)
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            Divider()

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    highlightRow(
                        icon: "bolt.circle.fill",
                        color: .blue,
                        title: "Layman-Friendly Background Services (Launch Services)",
                        description: "Redesigned as a split-pane inspector with real app icons, friendly app & vendor names, plain-English role summaries and scope badges (My Account / All Users / System-Wide), Pause & Resume for your own agents, safer Remove confirmations, and collapsible Technical Details."
                    )
                    highlightRow(
                        icon: "archivebox.fill",
                        color: .teal,
                        title: "Built-In Disk Space Compression",
                        description: "Right-click any file or folder in Disk Space (or Top 50 Inspector) to compress using Apple's built-in tools—ZIP (ditto or custom level 1–9), Apple Archive (LZFSE / LZMA / LZ4), or Tar (XZ / Gzip). Keep the original or safely move it to Trash after archive verification, with Undo History & Summary savings tracking."
                    )
                    highlightRow(
                        icon: "gearshape.fill",
                        color: .orange,
                        title: "Remember My Compression Defaults",
                        description: "Check \"Always use these settings\" in the compression dialog (or configure defaults anytime in Settings → General → File Compression) to skip the options popup on repeat archiving."
                    )
                    highlightRow(
                        icon: "sparkles",
                        color: .purple,
                        title: "Recent v3.2 Highlights Included",
                        description: "Split-pane Homebrew Apps inspector & Cask Zap, automatic 1-line app descriptions, improved iOS WrappedBundle orphan detection, local Apple Intelligence AI Advisor on by default, and shared-folder safety guardrails."
                    )
                }
                .padding(.vertical, 2)
                .padding(.trailing, 8)
            }
            .layoutPriority(1)

            Divider()

            HStack {
                Link("View Release Notes on GitHub", destination: URL(string: "https://github.com/marinegundoctor/macintize/releases/tag/v\(MacintizeConstants.version)")!)
                    .font(type.body)
                Spacer()
                Button("Continue") {
                    model.dismissWhatsNew()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 660, height: 560)
        .environment(\.appTypography, model.typography)
    }

    private func highlightRow(icon: String, color: Color, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(color.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(type.rowTitle)
                Text(description)
                    .font(type.subtitle)
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

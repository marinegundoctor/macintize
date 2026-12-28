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
                    Text("Split-pane Homebrew Inspector & Zap, 1-line App Descriptions, Local AI by Default")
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
                        icon: "mug.fill",
                        color: .green,
                        title: "Homebrew Apps Inspector, Cask Zap & Unused Deps",
                        description: "Redesigned as a split-pane master/detail browser with filters, sorting, dependency & dependent warnings, caveats, installed paths, Cask Zap (removes settings/data behind a clear warning), Unused Deps (brew autoremove), and detailed Cleanup space-saved feedback."
                    )
                    highlightRow(
                        icon: "text.alignleft",
                        color: .blue,
                        title: "Automatic One-Line App Descriptions",
                        description: "Installed apps now show a helpful third-line summary sourced from Homebrew cask metadata, Mac App Store lookups, or on-device Apple Intelligence—cached locally by app version—plus an Ask AI button right in the app inspector."
                    )
                    highlightRow(
                        icon: "sparkles",
                        color: .purple,
                        title: "Local AI Advisor On by Default & Larger Guided Tour",
                        description: "On-device Apple Intelligence now starts enabled automatically (100% local, free, zero API keys)—with a full showcase and opt-out switch inside the Setup Wizard, larger 14\"-friendly Guided Tour cards (now including Homebrew Apps), and an optional beta pre-release update channel."
                    )
                    highlightRow(
                        icon: "slider.horizontal.3",
                        color: .teal,
                        title: "Finder Context Menu, Safety Guardrails & Markdown Polish",
                        description: "Finder context menu fix with 16×16 app icon, live toggle & descriptions in Settings → Integrations, shared-folder AI safety guardrails, rendered Markdown in Update Available & AI Advisor, single-line badges/dates, plus everything from v3.1."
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

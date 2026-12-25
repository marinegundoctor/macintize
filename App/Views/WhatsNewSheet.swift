import AppKit
import MacintizeCore
import SwiftUI

struct WhatsNewSheet: View {
    @Bindable var model: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("What's New in macintize v\(MacintizeConstants.version)")
                        .font(.title2.weight(.semibold))
                    Text("Major release — smarter cache cleanup, optional AI Advisor, and faster maintenance")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            VStack(alignment: .leading, spacing: 14) {
                highlightRow(
                    icon: "sparkles",
                    color: .purple,
                    title: "On-Device & BYOK AI Storage Advisor",
                    description: "Strictly opt-in, read-only, and metadata-only. Uses Apple Intelligence on-device (zero key, zero network) or your own API key for Gemini, Perplexity, Claude, ChatGPT, DeepInfra, or local Ollama/LM Studio/MLX servers."
                )
                highlightRow(
                    icon: "hammer.fill",
                    color: .orange,
                    title: "Developer Caches Impact & Subfolder Inspector",
                    description: "See re-download impact badges and detailed popovers on every cache, protect non-rebuildable Xcode Archives with caution warnings, and selectively trash stale subfolders like older iOS DeviceSupport versions."
                )
                highlightRow(
                    icon: "cpu",
                    color: .blue,
                    title: "Single-Prompt Batch Universal Thinning",
                    description: "Thin user-writable Universal apps with zero prompts and batch all protected/root-owned apps into a single administrator prompt—with live progress and Stop support."
                )
                highlightRow(
                    icon: "chart.pie.fill",
                    color: .teal,
                    title: "Cushion-Shaded Disk Visualizer",
                    description: "Explore millions of files across all Apple Silicon cores with interactive Sunburst rings, a 3D cushion-shaded Treemap, and a dedicated Top 50 File Inspector."
                )
            }

            Spacer(minLength: 0)

            Divider()

            HStack {
                Link("View Release Notes on GitHub", destination: URL(string: "https://github.com/marinegundoctor/macintize/releases/tag/v\(MacintizeConstants.version)")!)
                    .font(.callout)
                Spacer()
                Button("Continue") {
                    model.dismissWhatsNew()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 560, height: 470)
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
                    .font(.callout.weight(.semibold))
                Text(description)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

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
                    Text("Smarter AI Advisor, current Dec 2026 models, Help Center, Light Mode polish & logs")
                        .font(type.subtitle)
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    highlightRow(
                        icon: "sparkles",
                        color: .purple,
                        title: "Fixed On-Device AI & Expanded to 12 Providers",
                        description: "Resolved Apple Intelligence guardrail false positives with permissive transforms and clean summaries. Updated Gemini (3.5/3.8/4), OpenAI (GPT-6), Claude (5.x), Perplexity Orchestrator, and DeepInfra—plus first-class OpenRouter, Groq, Together AI, Mistral AI, live Fetch Models, clickable API-key links, Installer Receipts support, and a larger AI modal."
                    )
                    highlightRow(
                        icon: "textformat.size",
                        color: .blue,
                        title: "Light Mode Contrast, Settings Tab & Text Size Slider",
                        description: "Darkened subtle text and card edges in Light Mode, added Settings directly in the sidebar (with a resizable ⌘, window), added Homebrew multi-select with package disk sizes, app Installed / Updated / Last Used dates, and extended the Text Size slider to Settings, info popovers, and AI responses."
                    )
                    highlightRow(
                        icon: "questionmark.circle.fill",
                        color: .teal,
                        title: "Built-In Help Center & Visual GitHub User Guide",
                        description: "Press ⌘? (or open Help → macintize Help) for a searchable reference covering every tool, shortcut, and safety rule—plus a one-click link to the screenshot-illustrated User Guide on GitHub."
                    )
                    highlightRow(
                        icon: "doc.text.magnifyingglass",
                        color: .orange,
                        title: "Activity & Diagnostic Log",
                        description: "Review human-readable file actions, warnings, errors, and unclean-exit stability notices in Help → Activity & Diagnostic Log… (⌥⌘L). Defaults to Brief with Off/Verbose modes and PII-redacted clipboard export."
                    )
                }
                .padding(.vertical, 2)
                .padding(.trailing, 6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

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
        .frame(minWidth: 600, idealWidth: 650, minHeight: 540, idealHeight: 610)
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

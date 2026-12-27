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

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    highlightRow(
                        icon: "mug.fill",
                        color: .green,
                        title: "Homebrew Apps Tab, Nested AI Fix & Match Tooltips",
                        description: "Moved Homebrew Apps right below Applications (⌘3, shortcuts renumbered), fixed Ask AI inside the Developer Caches Subfolders sheet, and added hover tooltips explaining Exact / High / Heuristic match badges."
                    )
                    highlightRow(
                        icon: "sparkles",
                        color: .purple,
                        title: "AI Storage Advisor — 12 Providers & Smart Fallback",
                        description: "Uses on-device Apple Intelligence (fixed guardrails) or your own Keychain-stored API key across Gemini (3.5/3.8/4), OpenAI (GPT-6), Claude (5.x), Perplexity Orchestrator, OpenRouter, Groq, Together AI, Mistral, DeepInfra, and local Ollama/LM Studio/MLX—with live Fetch Models, plain-English error messages, and 1-click fallback."
                    )
                    highlightRow(
                        icon: "textformat.size",
                        color: .blue,
                        title: "Settings Tab, Light Mode Contrast & Text Size Slider",
                        description: "Added Settings right in the sidebar (plus a resizable ⌘, window), darkened Light Mode contrast, added Homebrew multi-select with disk sizes, app Installed / Updated / Last Used dates, and extended Text Size scaling to Settings, info popovers, and AI responses."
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

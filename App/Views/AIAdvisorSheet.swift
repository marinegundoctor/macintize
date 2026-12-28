import MacintizeCore
import SwiftUI

struct AIAdvisorSheet: View {
    @Bindable var model: AppViewModel
    @Environment(\.openSettings) private var openSettings
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    @State private var showPayloadPreview = false
    @State private var draftAPIKey = ""
    @State private var setupError: String?

    private var context: AIAdvisorItemContext? {
        model.activeAIContext
    }

    private var appleStatus: AppleIntelligenceStatus {
        AIAdvisorEngine.appleIntelligenceStatus()
    }

    private var needsSetup: Bool {
        if !model.aiAdvisorEnabled { return true }
        if model.aiAdvisorProvider == .appleIntelligence && !appleStatus.isAvailable { return true }
        if model.aiAdvisorProvider.requiresAPIKey && !AIKeychainStore.hasAPIKey(for: model.aiAdvisorProvider) {
            return true
        }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(.purple)
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI Storage Advisor")
                        .font(.title3.weight(.semibold))
                    Text("\(model.aiAdvisorProvider.displayName) · Read-only & metadata-only")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.openAISettingsFromAdvisor()
                    dismiss()
                } label: {
                    Label("AI Settings…", systemImage: "gearshape")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }

            if let context {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(context.displayName)
                            .font(.callout.weight(.semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        BadgePill(text: context.kind.rawValue, tint: .purple)
                        Spacer()
                        Text(context.sizeDescription)
                            .font(.callout.weight(.medium).monospacedDigit())
                    }
                    Text(context.redactedPath)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))

                DisclosureGroup("Inspect exact metadata sent (zero file contents, username redacted)", isExpanded: $showPayloadPreview) {
                    ScrollView {
                        Text(AIAdvisorEngine.buildPrompts(for: context, provider: model.aiAdvisorProvider).user)
                            .font(.caption.monospaced())
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(8)
                    }
                    .frame(maxHeight: 130)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.04)))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Divider()

            // Main content area
            Group {
                if needsSetup && model.currentAIResponse == nil && !model.isRunningAIAdvisor {
                    setupPromptView
                } else if model.isRunningAIAdvisor {
                    VStack(spacing: 12) {
                        ProgressView()
                            .scaleEffect(1.1)
                        Text("Consulting \(model.aiAdvisorProvider.shortName) (\(model.aiModel(for: model.aiAdvisorProvider)))…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        if model.aiAdvisorProvider == .appleIntelligence {
                            Text("Running 100% locally on your Mac.")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let response = model.currentAIResponse {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            if let context, AIAdvisorEngine.isSharedUmbrellaDirectory(redactedPath: context.redactedPath) {
                                HStack(alignment: .top, spacing: 8) {
                                    Image(systemName: "folder.badge.questionmark")
                                        .font(.callout)
                                        .foregroundStyle(.orange)
                                        .padding(.top, 1)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text("Shared macOS Folder — Drill Down Instead")
                                            .font(type.footnote.weight(.semibold))
                                        Text("This folder is shared by multiple apps. Rather than removing the whole directory, drill into it and clean individual app subfolders selectively.")
                                            .font(type.footnote)
                                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(9)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.11)))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.28), lineWidth: 1))
                            }

                            if let fallbackNote = model.currentAIUsedFallbackNote {
                                HStack(spacing: 6) {
                                    Image(systemName: "arrow.triangle.branch")
                                        .font(.caption)
                                        .foregroundStyle(.orange)
                                    Text(fallbackNote)
                                        .font(type.footnote)
                                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 7).fill(Color.orange.opacity(0.10)))
                            }

                            renderedMarkdown(response.analysisMarkdown)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Divider()

                            HStack(spacing: 6) {
                                Image(systemName: "info.circle")
                                    .font(.caption2)
                                Text("AI-generated advisory via \(response.providerName) (\(response.modelName)) — verify before trashing. macintize never lets AI delete or modify files.")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(12)
                    }
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.03)))
                } else if let err = model.currentAIError {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Could not get analysis", systemImage: "exclamationmark.triangle.fill")
                                .font(type.rowTitle)
                                .foregroundStyle(.orange)
                            Text(err)
                                .font(type.body)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                            HStack(spacing: 8) {
                                Button("Retry") {
                                    Task { await model.runAIAdvisorAnalysis(forceRefresh: true) }
                                }
                                .buttonStyle(.borderedProminent)

                                if let fallback = model.effectiveAIFallbackProvider {
                                    Button {
                                        Task { await model.runAIAdvisorWithFallback() }
                                    } label: {
                                        Label("Retry with \(fallback.shortName)", systemImage: "arrow.triangle.branch")
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(.purple)
                                    .help("Run this analysis using your configured fallback provider (\(fallback.displayName))")
                                }

                                Button("Open AI Settings…") {
                                    model.openAISettingsFromAdvisor()
                                    dismiss()
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 10) {
                        Text("Ready to analyze metadata for this item.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                        Button("Analyze Now") {
                            Task { await model.runAIAdvisorAnalysis(forceRefresh: false) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(minHeight: 220, maxHeight: .infinity)

            Divider()

            HStack {
                if model.currentAIResponse != nil {
                    Button {
                        Task { await model.runAIAdvisorAnalysis(forceRefresh: true) }
                    } label: {
                        Label("Regenerate", systemImage: "arrow.clockwise")
                    }
                    .disabled(model.isRunningAIAdvisor)
                }
                Spacer()
                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(22)
        .frame(minWidth: 680, idealWidth: 740, minHeight: 620, idealHeight: 680)
        .environment(\.appTypography, model.typography)
    }

    private var setupPromptView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("AI Storage Advisor is opt-in")
                    .font(.headline)
                Text("Analyze unfamiliar folders, caches, orphaned Library items, or LaunchAgents using only redacted metadata (never file contents).")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                if appleStatus.isAvailable {
                    HStack(spacing: 10) {
                        Image(systemName: "desktopcomputer")
                            .font(.title3)
                            .foregroundStyle(.green)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple Intelligence (On-Device) is Ready")
                                .font(.callout.weight(.semibold))
                            Text("Private, instant, no API key or internet required.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Enable & Analyze") {
                            model.setAIAdvisorProvider(.appleIntelligence)
                            model.setAIAdvisorEnabled(true)
                            Task { await model.runAIAdvisorAnalysis(forceRefresh: false) }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.green.opacity(0.10)))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.green.opacity(0.28), lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Or configure a BYOK / Local Provider")
                        .font(.callout.weight(.semibold))
                    Picker("Provider", selection: Binding(
                        get: { model.aiAdvisorProvider },
                        set: {
                            model.setAIAdvisorProvider($0)
                            draftAPIKey = ""
                            setupError = nil
                        }
                    )) {
                        ForEach(AIAdvisorProvider.allCases) { p in
                            Text(p.displayName).tag(p)
                        }
                    }

                    ProviderKeyPortalRow(provider: model.aiAdvisorProvider)

                    if let note = model.aiAdvisorProvider.apiKeyHelpNote {
                        Text(note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if model.aiAdvisorProvider.requiresAPIKey {
                        HStack {
                            SecureField("Paste API key (stored in macOS Keychain)", text: $draftAPIKey)
                                .textFieldStyle(.roundedBorder)
                            Button("Save & Analyze") {
                                saveKeyAndAnalyze()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(draftAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    } else if model.aiAdvisorProvider == .localOpenAI {
                        Button("Enable Local Server & Analyze") {
                            model.setAIAdvisorEnabled(true)
                            Task { await model.runAIAdvisorAnalysis(forceRefresh: false) }
                        }
                        .buttonStyle(.bordered)
                    }

                    if let setupError {
                        Text(setupError)
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
            }
            .padding(2)
        }
    }

    private func saveKeyAndAnalyze() {
        do {
            try AIKeychainStore.saveAPIKey(draftAPIKey, for: model.aiAdvisorProvider)
            draftAPIKey = ""
            setupError = nil
            model.setAIAdvisorEnabled(true)
            Task { await model.runAIAdvisorAnalysis(forceRefresh: false) }
        } catch {
            setupError = error.localizedDescription
        }
    }

    @ViewBuilder
    private func renderedMarkdown(_ markdown: String) -> some View {
        let blocks = markdown.components(separatedBy: "\n")
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty {
                    Spacer().frame(height: 2)
                } else if let heading = parseHeading(trimmed) {
                    inlineMarkdownText(heading.text)
                        .font(heading.level <= 2 ? type.rowTitle.weight(.semibold) : type.body.weight(.semibold))
                        .padding(.top, heading.level <= 2 ? 4 : 2)
                        .fixedSize(horizontal: false, vertical: true)
                } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                    HStack(alignment: .top, spacing: 6) {
                        Text("•")
                            .font(type.body.weight(.bold))
                            .foregroundStyle(.secondary)
                        inlineMarkdownText(String(trimmed.dropFirst(2)))
                            .font(type.body)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    inlineMarkdownText(trimmed)
                        .font(type.body)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func parseHeading(_ line: String) -> (level: Int, text: String)? {
        for prefix in ["#### ", "### ", "## ", "# "] {
            if line.hasPrefix(prefix) {
                let text = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
                return (prefix.count - 1, text)
            }
        }
        return nil
    }

    private func inlineMarkdownText(_ text: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(text)
    }
}

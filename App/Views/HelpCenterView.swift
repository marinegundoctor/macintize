import AppKit
import MacintizeCore
import SwiftUI

private struct HelpSection: Hashable {
    let heading: String
    let body: String
}

private struct HelpTopic: Identifiable, Hashable {
    let id: String
    let title: String
    let icon: String
    let keywords: String
    let summary: String
    let sections: [HelpSection]

    init(
        id: String,
        title: String,
        icon: String,
        keywords: String,
        summary: String,
        sections: [(heading: String, body: String)]
    ) {
        self.id = id
        self.title = title
        self.icon = icon
        self.keywords = keywords
        self.summary = summary
        self.sections = sections.map { HelpSection(heading: $0.heading, body: $0.body) }
    }
}

private let allHelpTopics: [HelpTopic] = [
    HelpTopic(
        id: "getting-started",
        title: "Getting Started & Permissions",
        icon: "checkmark.shield",
        keywords: "full disk access limited orange green gatekeeper xattr install setup wizard",
        summary: "Grant optional Full Disk Access so macintize can inspect protected Library folders and sandbox containers accurately.",
        sections: [
            ("Full Disk Access (Recommended)", "Click the bottom-left status indicator (Limited Access / Full Disk Access) or choose Help → Permissions Setup Wizard… to open System Settings → Privacy & Security → Full Disk Access. Toggle macintize ON and accept macOS's Quit & Reopen prompt."),
            ("Ad-Hoc Builds After Updating", "While builds are ad-hoc signed, macOS ties Full Disk Access to each build's hash. If the dot stays orange even when toggled ON, select macintize in Full Disk Access, click − to remove it, click + to add /Applications/macintize.app, and accept Quit & Reopen."),
            ("Gatekeeper First-Launch Note", "If macOS blocks opening an ad-hoc build on first launch, run `xattr -cr /Applications/macintize.app` once in Terminal.")
        ]
    ),
    HelpTopic(
        id: "summary",
        title: "Summary Dashboard",
        icon: "chart.bar.xaxis",
        keywords: "summary home savings today week month all time stats history",
        summary: "Track disk space reclaimed across Today, Last 7 Days, Last 30 Days, and All Time.",
        sections: [
            ("Keyboard Shortcut", "Press ⌘1 anytime to return to Summary."),
            ("Local-Only Storage", "All cleaning statistics stay strictly on your Mac inside ~/Library/Application Support/com.margun.macintize/savings-history.json. Nothing is uploaded.")
        ]
    ),
    HelpTopic(
        id: "applications",
        title: "Applications & Match Modes",
        icon: "square.grid.2x2",
        keywords: "uninstall apps strict balanced deep drag drop universal app store homebrew running",
        summary: "Inspect and remove installed apps along with their related caches, preferences, containers, and helpers.",
        sections: [
            ("Match Modes", "Strict uses exact bundle IDs, sandbox container metadata, and App Group entitlements. Balanced adds exact app name matching (4+ chars) in standard Library folders. Deep adds vendor/product heuristics (unchecked by default)."),
            ("Confidence Badges", "Exact (green) matches a bundle ID, sandbox container, or App Group. High (blue) matches the app name. Heuristic (orange) is a looser product-name guess and stays unchecked by default. Hover any badge to see the exact match reason."),
            ("One-Line App Descriptions", "Each row shows a third-line summary sourced from Homebrew cask metadata, Mac App Store lookups (for App Store apps), or on-device Apple Intelligence (marked with ✦), cached locally by bundle ID and version."),
            ("Filtering & Drag-and-Drop", "Filter by Universal, Apple Silicon, Intel, App Store, Homebrew, Direct, Running, or Not Running. You can also drag any .app bundle straight onto the window."),
            ("Finder Context Menu & Trash Watcher", "Enable Finder Context Menu Extension in Settings → General → Integrations to add \"Uninstall with macintize\" when right-clicking any .app in Finder. Enable Sentinel to watch ~/.Trash for apps you drag to Trash manually.")
        ]
    ),
    HelpTopic(
        id: "disk-space",
        title: "Disk Space Visualizer",
        icon: "chart.pie.fill",
        keywords: "sunburst treemap top 50 largest files hardlink scan cushion color folder",
        summary: "Explore storage visually with interactive Sunburst rings, a cushion-shaded Squarified Treemap, and Top 50 largest files.",
        sections: [
            ("Interactive Views", "Switch between Sunburst, Treemap, and Top 50 Files. Click folders to drill down, use the breadcrumb bar or ↑ button to go back up, and toggle By File Type / By Folder colors."),
            ("Built-In File & Folder Compression", "Right-click any file or folder (or click Compress… in the Top 50 Inspector) to archive it using Apple's built-in tools: ZIP (ditto or custom level 1–9), Apple Archive (LZFSE, LZMA, LZ4), or Tar (XZ, Gzip). Choose Keep Original or Move Original to Trash (only after verifying the archive is non-empty), or check \"Always use these settings\" (changeable in Settings → General)."),
            ("Top 50 File Inspector", "The right-hand pane shows native file icons, full paths, modified dates, Show in Treemap / Sunburst jump buttons, Quick Look, Reveal in Finder, Ask AI Advisor, Compress…, and Storage by File Type filters."),
            ("Safety Policy", "Personal roots like ~/Downloads, ~/.ssh, Keychains, Mail, Messages, and Photos stay strictly protected. Individual user-selected files inside ~/Downloads or ~/Desktop can be staged for Trash from the visualizer.")
        ]
    ),
    HelpTopic(
        id: "dev-caches",
        title: "Developer Caches & Subfolders",
        icon: "hammer",
        keywords: "xcode deriveddata archives ios devicesupport npm pnpm yarn bun cargo go pip uv gradle homebrew impact",
        summary: "Inspect 16 developer cache locations with re-download impact badges and selective subfolder cleanup.",
        sections: [
            ("Impact Badges", "Low Impact (green): minimal rebuild cost. Rebuilds / Re-fetches (blue): safe, triggers re-compile or network fetch. Large Re-download (orange): multi-GB re-extraction or download. Caution — Not Rebuildable (red): cannot be automatically regenerated."),
            ("Xcode — Archives Warning", "Signed .xcarchive bundles and crash-symbolication dSYMs are marked Caution — Not Rebuildable. Always inspect Subfolders first before removing old archives."),
            ("Subfolders Inspector", "Click Subfolders on any row to see individual entry sizes and modified dates. Use Select > 90 Days Old to clean stale iOS DeviceSupport versions while keeping your active device version.")
        ]
    ),
    HelpTopic(
        id: "thinner",
        title: "Universal Binary Thinner",
        icon: "cpu",
        keywords: "thin universal arm64 x86_64 intel dry run batch prompt resign codesign",
        summary: "Strip unused Intel x86_64 slices from Universal apps on Apple Silicon to save gigabytes safely.",
        sections: [
            ("Dry Run First", "Click Dry Run (or Dry Run All) to measure projected savings without modifying files. Multi-select checkboxes unlock only after a dry run estimates savings > 0."),
            ("Single-Prompt Batch Thinning", "User-writable apps thin first with zero password prompts. All protected/root-owned apps are batched into a single administrator prompt—no password caching and clean Stop support."),
            ("Ad-Hoc Re-signing", "Leave Ad-hoc re-sign off unless an app fails to launch after thinning, since re-signing replaces Developer ID notarization with a local ad-hoc seal.")
        ]
    ),
    HelpTopic(
        id: "system-tools",
        title: "Orphans, Launch Services, Receipts & Homebrew",
        icon: "wrench.and.screwdriver",
        keywords: "orphaned files launchagents launchdaemons pkgutil receipts homebrew brew cleanup autoupdate",
        summary: "Clean leftovers from uninstalled apps and manage macOS background services, installer receipts, and Homebrew.",
        sections: [
            ("Orphaned Files (⌘5)", "Scans user Library folders against your complete installed app inventory (including system apps, embedded helpers, and modern TLDs like company.* and ai.*). Enable Deep scan (named folders) to also catch plain app-named leftovers from dragged-to-Trash apps. Includes Select All / Select None."),
            ("Launch Services (⌘8)", "Split-pane Background Services inspector showing friendly app/vendor names, real app icons, plain-English role summaries, scopes (My Account, All Users, System-Wide), Pause/Resume for your own agents, broken-target filtering, and collapsible Technical Details."),
            ("Installer Receipts (⌘9)", "Reads /private/var/db/receipts via pkgutil. Forgetting a receipt removes its database record without deleting installed files."),
            ("Homebrew Apps (⌘3)", "Split-pane inspector for formulae and casks showing disk usage, dependencies, what depends on each package, caveats, installed paths, Unused Deps (brew autoremove), detailed Cleanup space-saved feedback, optional Cask Zap uninstall, and a daily LaunchAgent."),
            ("Grooper — Tab Groups & Bookmarks (⌥⌘G)", "Manage Chromium Saved Tab Groups directly via Sync Data/LevelDB (bulk delete, duplicate groups, intra-group & optional scoped cross-group dedupe with Sync tombstones) and Bookmarks (edit, move, dedupe, empty folders) with automatic timestamped backups and 1-click restore. Toggleable in Settings → General.")
        ]
    ),
    HelpTopic(
        id: "undo-history",
        title: "Safe Trash & Undo History",
        icon: "arrow.uturn.backward.circle",
        keywords: "trash undo restore batch ledger launchdaemon security",
        summary: "Removals are grouped safely inside ~/.Trash so entire batches can be restored in one click.",
        sections: [
            ("How Batches Work", "Every removal creates ~/.Trash/macintize-<Name>-<Timestamp>/ and logs it in undo-ledger.json. As long as Trash has not been emptied, click Restore Batch in Undo History (⌘0)."),
            ("Security Exception", "For security, privileged restores cannot write back into system autostart directories like /Library/LaunchDaemons/ or /Library/PrivilegedHelperTools/. Restore those manually if ever needed.")
        ]
    ),
    HelpTopic(
        id: "ai-advisor",
        title: "AI Storage Advisor",
        icon: "sparkles",
        keywords: "ai advisor apple intelligence foundationmodels gemini openai claude perplexity openrouter groq together mistral deepinfra ollama mlx keychain",
        summary: "Ask an on-device or BYOK AI model what an unfamiliar file, folder, cache, LaunchAgent, or app does.",
        sections: [
            ("Enabled Locally by Default", "When Apple Intelligence is available on your Mac, macintize enables the AI Storage Advisor locally by default (free, zero API keys, zero network requests). You can turn it off anytime in the Setup Wizard or Settings → AI Advisor."),
            ("Privacy & Security", "Strictly on-demand, read-only, and metadata-only. File contents are never read, /Users/<name> is automatically redacted to ~, API keys live exclusively in macOS Keychain, and you can inspect the exact payload before sending."),
            ("Supported Providers", "Apple Intelligence (on-device via FoundationModels, zero key/network), Google Gemini, OpenAI (GPT-6), Anthropic (Claude 5.x), Perplexity Orchestrator API, OpenRouter, Groq, Together AI, Mistral AI, DeepInfra, Local Server (Ollama / LM Studio / MLX), and Custom OpenAI-Compatible HTTPS endpoints."),
            ("Live Model Discovery", "Open Settings → AI Advisor, save your API key, and click Fetch Models to populate the dropdown directly from your provider's live /models endpoint.")
        ]
    ),
    HelpTopic(
        id: "diagnostics-cli",
        title: "Diagnostic Logs & CLI",
        icon: "terminal",
        keywords: "log diagnostic crash verbose troubleshooting cli command line shortcuts",
        summary: "Inspect human-readable activity logs, adjust verbosity, copy redacted bug reports, and automate with the macintize CLI.",
        sections: [
            ("Activity & Diagnostic Log (⌥⌘L)", "Choose Help → Activity & Diagnostic Log… to inspect actions, warnings, errors, and unclean-exit notices stored at ~/Library/Logs/macintize/macintize.log. Verbosity defaults to Brief and can be set to Off or Verbose (Troubleshooting)."),
            ("Keyboard Shortcuts", "⌘1 Summary · ⌘2 Applications · ⌘3 Homebrew Apps · ⌘4 Disk Space · ⌘5 Orphaned Files · ⌘6 Universal Thinner · ⌘7 Developer Caches · ⌘8 Launch Services · ⌘9 Installer Receipts · ⌘0 Undo History · ⌘R Refresh · ⌘, Settings · ⌘? Help · ⌥⌘L Logs."),
            ("CLI Commands", "Run `macintize --help` in Terminal for scriptable commands including `apps`, `inspect`, `uninstall`, `orphans`, `thin`, `caches`, `services`, `receipts`, `undo`, `space`, and `doctor` (all supporting `--json`).")
        ]
    )
]

struct HelpCenterView: View {
    @Bindable var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    @State private var searchText = ""
    @State private var selectedTopicID: String = allHelpTopics.first?.id ?? "getting-started"

    private var filteredTopics: [HelpTopic] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return allHelpTopics }
        return allHelpTopics.filter { topic in
            topic.title.lowercased().contains(q)
                || topic.keywords.lowercased().contains(q)
                || topic.summary.lowercased().contains(q)
                || topic.sections.contains { $0.heading.lowercased().contains(q) || $0.body.lowercased().contains(q) }
        }
    }

    private var selectedTopic: HelpTopic? {
        filteredTopics.first(where: { $0.id == selectedTopicID }) ?? filteredTopics.first
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "questionmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("macintize Help")
                        .font(type.sectionTitle)
                    Text("Built-in reference guide · v\(MacintizeConstants.version)")
                        .font(type.footnote)
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                }
                Spacer()
                Button {
                    NSWorkspace.shared.open(MacintizeConstants.userGuideURL)
                } label: {
                    Label("Online Guide & Screenshots (GitHub)", systemImage: "arrow.up.right.square")
                        .font(type.subtitle)
                }
                .buttonStyle(.bordered)
                .help("Open docs/USER_GUIDE.md on GitHub with full screenshots")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            HSplitView {
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(AppTheme.mutedText(colorScheme))
                        TextField("Search help topics…", text: $searchText)
                            .textFieldStyle(.plain)
                            .font(type.subtitle)
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.caption)
                                    .foregroundStyle(AppTheme.mutedText(colorScheme))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(8)
                    .background(AppTheme.cardBackground(colorScheme))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                    .padding(10)

                    Divider()

                    List(filteredTopics, selection: $selectedTopicID) { topic in
                        Label(topic.title, systemImage: topic.icon)
                            .font(type.body)
                            .tag(topic.id)
                            .padding(.vertical, 2)
                    }
                    .listStyle(.sidebar)
                }
                .frame(minWidth: 230, idealWidth: 255, maxWidth: 290)

                if let topic = selectedTopic {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            HStack(spacing: 10) {
                                Image(systemName: topic.icon)
                                    .font(.title2)
                                    .foregroundStyle(Color.accentColor)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(topic.title)
                                        .font(.system(size: round(19 * model.typography.step.scale), weight: .semibold))
                                    Text(topic.summary)
                                        .font(type.subtitle)
                                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                }
                            }

                            Divider()

                            ForEach(Array(topic.sections.enumerated()), id: \.offset) { _, section in
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(section.heading)
                                        .font(type.rowTitle)
                                    Text(section.body)
                                        .font(type.body)
                                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                        .fixedSize(horizontal: false, vertical: true)
                                        .textSelection(.enabled)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 9)
                                        .fill(AppTheme.cardBackground(colorScheme))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9)
                                        .stroke(AppTheme.cardBorder(colorScheme), lineWidth: 1)
                                )
                            }
                        }
                        .padding(20)
                    }
                    .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ContentUnavailableView("No Matching Topics", systemImage: "magnifyingglass")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            Divider()

            HStack(spacing: 10) {
                Button("Activity & Diagnostic Log…") {
                    model.refreshDiagnosticLog()
                    dismiss()
                    model.showDiagnosticLog = true
                }
                .buttonStyle(.bordered)

                Button("Start Guided Tour") {
                    dismiss()
                    model.startGuidedTour()
                }
                .buttonStyle(.bordered)

                Button("Report an Issue ↗") {
                    NSWorkspace.shared.open(MacintizeConstants.issuesURL)
                }
                .buttonStyle(.link)
                .font(type.subtitle)

                Spacer()

                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .frame(width: 820, height: 580)
        .environment(\.appTypography, model.typography)
    }
}

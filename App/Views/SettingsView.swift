import AppKit
import MacintizeCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppViewModel
    var embeddedInMainWindow: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @State private var draftAPIKey = ""
    @State private var draftModel = ""
    @State private var draftEndpoint = ""
    @State private var hasStoredKey = false
    @State private var keyStatusMessage: String?
    @State private var keyStatusIsError = false

    private var type: AppTypography { model.typography }

    private var appleStatus: AppleIntelligenceStatus {
        AIAdvisorEngine.appleIntelligenceStatus()
    }

    var body: some View {
        Group {
            if embeddedInMainWindow {
                VStack(spacing: 0) {
                    SectionHeaderView(
                        title: "Settings",
                        subtitle: "Configure scanning, appearance, updates, AI Storage Advisor, security, and integrations.",
                        helpText: "All preferences are stored locally on your Mac. BYOK AI API keys are saved exclusively in your local macOS Keychain."
                    ) {
                        Picker("", selection: $model.selectedSettingsTab) {
                            Text("General").tag(SettingsTab.general)
                            Text("AI Advisor").tag(SettingsTab.aiAdvisor)
                            Text("Security").tag(SettingsTab.security)
                            Text("About").tag(SettingsTab.about)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 340)
                    }
                    Divider()

                    Group {
                        switch model.selectedSettingsTab {
                        case .general:
                            generalTab
                        case .aiAdvisor:
                            aiAdvisorTab
                        case .security:
                            securityTab
                        case .about:
                            aboutTab
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            } else {
                TabView(selection: $model.selectedSettingsTab) {
                    generalTab
                        .tabItem { Label("General", systemImage: "gear") }
                        .tag(SettingsTab.general)
                    aiAdvisorTab
                        .tabItem { Label("AI Advisor", systemImage: "sparkles") }
                        .tag(SettingsTab.aiAdvisor)
                    securityTab
                        .tabItem { Label("Security", systemImage: "lock.shield") }
                        .tag(SettingsTab.security)
                    aboutTab
                        .tabItem { Label("About", systemImage: "info.circle") }
                        .tag(SettingsTab.about)
                }
                .frame(minWidth: 620, idealWidth: 700, maxWidth: .infinity, minHeight: 540, idealHeight: 680, maxHeight: .infinity)
            }
        }
        .environment(\.appTypography, model.typography)
        .task {
            await model.refreshDoctor()
        }
    }

    private var generalTab: some View {
        Form {
                Section("Scanning") {
                    Picker("Default Match Mode", selection: $model.sensitivity) {
                        ForEach(ScanSensitivity.allCases) { s in
                            Text(s.displayName).tag(s)
                        }
                    }
                    Text(model.sensitivity.summary)
                        .font(type.subtitle)
                        .foregroundStyle(.secondary)
                }

                Section("Appearance") {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Text Size")
                            Spacer()
                            Text("\(model.textSizeStep.label) (\(Int(round(model.textSizeStep.scale * 100)))%)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            if model.textSizeStep != .standard {
                                Button("Reset") {
                                    model.setTextSizeStep(.standard)
                                }
                                .buttonStyle(.borderless)
                                .font(type.subtitle)
                            }
                        }
                        HStack(spacing: 8) {
                            Text("A")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            Slider(
                                value: Binding(
                                    get: { Double(model.textSizeStep.rawValue) },
                                    set: { val in
                                        let rounded = Int(val.rounded())
                                        if let step = AppTextSizeStep(rawValue: rounded) {
                                            model.setTextSizeStep(step)
                                        }
                                    }
                                ),
                                in: Double(AppTextSizeStep.compact.rawValue)...Double(AppTextSizeStep.extraLarge.rawValue),
                                step: 1
                            )
                            Text("A")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(.secondary)
                        }
                        Text("Adjusts text legibility across Summary, Applications, caches, and maintenance lists without crowding disk charts.")
                            .font(type.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Updates") {
                    Toggle("Check for updates automatically", isOn: Binding(
                        get: { model.autoCheckUpdates },
                        set: { model.setAutoCheckUpdates($0) }
                    ))
                    Toggle("Include beta pre-releases when checking for updates", isOn: Binding(
                        get: { model.includeBetaUpdates },
                        set: { model.setIncludeBetaUpdates($0) }
                    ))
                    Text("Beta builds carry pre-release tags like v3.2.0-beta.1 and are separate from the stable release channel.")
                        .font(type.footnote)
                        .foregroundStyle(.secondary)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Current version: v\(MacintizeConstants.version)")
                                .font(type.subtitle)
                            if let last = model.lastUpdateCheckDate {
                                Text("Last checked \(last.formatted(date: .abbreviated, time: .shortened))")
                                    .font(type.footnote)
                                    .foregroundStyle(.secondary)
                            } else {
                                Text("Queries GitHub Releases only when opted in or checked manually. Never auto-downloads.")
                                    .font(type.footnote)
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

                Section("File Compression (Disk Space)") {
                    Picker("Default Format", selection: Binding(
                        get: { model.diskCompressionSettings.method },
                        set: { newMethod in
                            var updated = model.diskCompressionSettings
                            updated.method = newMethod
                            model.setDiskCompressionSettings(updated)
                        }
                    )) {
                        ForEach(DiskCompressionMethod.allCases) { method in
                            Text(method.displayName).tag(method)
                        }
                    }
                    Text(model.diskCompressionSettings.method.summary)
                        .font(type.footnote)
                        .foregroundStyle(.secondary)

                    if model.diskCompressionSettings.method.supportsCompressionLevel {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("ZIP Compression Level")
                                Spacer()
                                Text("Level \(model.diskCompressionSettings.zipLevel)")
                                    .font(type.footnote)
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            }
                            Slider(
                                value: Binding(
                                    get: { Double(model.diskCompressionSettings.zipLevel) },
                                    set: { newLevel in
                                        var updated = model.diskCompressionSettings
                                        updated.zipLevel = Int(newLevel)
                                        model.setDiskCompressionSettings(updated)
                                    }
                                ),
                                in: 1...9,
                                step: 1
                            )
                        }
                    }

                    Picker("After Compressing", selection: Binding(
                        get: { model.diskCompressionSettings.postAction },
                        set: { newAction in
                            var updated = model.diskCompressionSettings
                            updated.postAction = newAction
                            model.setDiskCompressionSettings(updated)
                        }
                    )) {
                        ForEach(DiskCompressionPostAction.allCases) { action in
                            Text(action.displayName).tag(action)
                        }
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Toggle("Always use these settings (skip options dialog)", isOn: Binding(
                            get: { model.diskCompressionSettings.alwaysUseWithoutPrompt },
                            set: { alwaysUse in
                                var updated = model.diskCompressionSettings
                                updated.alwaysUseWithoutPrompt = alwaysUse
                                model.setDiskCompressionSettings(updated)
                            }
                        ))
                        Text("When enabled, right-clicking Compress… in Disk Space runs immediately using these defaults. You can still choose Keep or Trash directly from the submenu.")
                            .font(type.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Grooper (Browser Tools)") {
                    VStack(alignment: .leading, spacing: 3) {
                        Toggle("Show Grooper tab in sidebar", isOn: Binding(
                            get: { model.showGrooperTab },
                            set: { model.setShowGrooperTab($0) }
                        ))
                        Text("Bulk-manage Chromium Saved Tab Groups (via Sync LevelDB) and Bookmarks with automatic timestamped backups and one-click restore.")
                            .font(type.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Sidebar Brand Icon") {
                    Picker("Click Action", selection: Binding(
                        get: { model.sidebarIconAction },
                        set: { model.setSidebarIconAction($0) }
                    )) {
                        ForEach(SidebarIconAction.allCases) { action in
                            Text(action.rawValue).tag(action)
                        }
                    }
                    if model.sidebarIconAction == .customURL {
                        TextField("Custom URL (https://…)", text: Binding(
                            get: { model.sidebarIconCustomURL },
                            set: { model.setSidebarIconCustomURL($0) }
                        ))
                        .textFieldStyle(.roundedBorder)
                    }
                }

                Section("Integrations") {
                    VStack(alignment: .leading, spacing: 3) {
                        Toggle("Watch Trash for Removed Apps (Sentinel)", isOn: Binding(
                            get: { model.sentinelEnabled },
                            set: { model.toggleSentinel($0) }
                        ))
                        Text("Runs a lightweight background agent that watches ~/.Trash and offers to inspect leftover Library files when you drag an app to the Trash manually.")
                            .font(type.footnote)
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Command-Line Tool")
                            Text(model.doctorReport?.cliSymlinkInstalled == true
                                 ? "Installed at \(MacintizeConstants.cliSymlinkPath)"
                                 : "Links \(MacintizeConstants.cliSymlinkPath) to the bundled CLI.")
                                .font(type.footnote)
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

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Toggle("Finder Context Menu Extension", isOn: Binding(
                                get: { model.finderExtensionEnabled },
                                set: { enabled in
                                    Task { await model.toggleFinderExtension(enabled) }
                                }
                            ))
                            Button("System Settings…") {
                                if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
                                    NSWorkspace.shared.open(url)
                                }
                            }
                            .controlSize(.small)
                            .help("Open macOS Extensions settings (General → Login Items & Extensions → Extensions)")
                        }
                        Text("Adds \"Uninstall with macintize\" to Finder's right-click menu for any .app bundle so you can jump straight to its related-file inspector.")
                            .font(type.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .formStyle(.grouped)
            .font(type.body)
    }

    private var aiAdvisorTab: some View {
        Form {
                Section("AI Storage Advisor") {
                    Toggle("Enable Ask AI buttons across macintize", isOn: Binding(
                        get: { model.aiAdvisorEnabled },
                        set: { model.setAIAdvisorEnabled($0) }
                    ))
                    Text("Strictly on-demand and read-only. Never reads file contents, automatically redacts /Users/<you> to ~, and stores API keys exclusively in your local macOS Keychain.")
                        .font(type.subtitle)
                        .foregroundStyle(.secondary)

                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "apple.intelligence")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.purple)
                            .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("Recommended: Apple Intelligence (On-Device)")
                                    .font(type.body.weight(.semibold))
                                if model.aiAdvisorProvider == .appleIntelligence && appleStatus.isAvailable {
                                    Text("Active")
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.green.opacity(0.18), in: Capsule())
                                        .foregroundStyle(.green)
                                }
                            }

                            HStack(spacing: 6) {
                                Label("Free", systemImage: "dollarsign.circle")
                                Text("·")
                                Label("100% Local", systemImage: "lock.shield")
                                Text("·")
                                Label("No Account or API Key", systemImage: "bolt.fill")
                            }
                            .font(type.footnote.weight(.medium))
                            .foregroundStyle(.purple)

                            Text("Fast, private, and requires zero setup—everything stays on your Mac.")
                                .font(type.footnote)
                                .foregroundStyle(.secondary)
                        }

                        Spacer(minLength: 8)

                        if model.aiAdvisorProvider != .appleIntelligence && appleStatus.isAvailable {
                            Button("Use On-Device") {
                                model.setAIAdvisorProvider(.appleIntelligence)
                                syncAIEditorFields(for: .appleIntelligence)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.purple)
                            .controlSize(.small)
                        }
                    }
                    .padding(10)
                    .background(Color.purple.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.purple.opacity(0.22), lineWidth: 1)
                    )
                }

                Section("Provider & Model") {
                    Picker("Provider", selection: Binding(
                        get: { model.aiAdvisorProvider },
                        set: { newProvider in
                            model.setAIAdvisorProvider(newProvider)
                            syncAIEditorFields(for: newProvider)
                        }
                    )) {
                        ForEach(AIAdvisorProvider.allCases) { p in
                            Text(p.displayName).tag(p)
                        }
                    }

                    if model.aiAdvisorProvider == .appleIntelligence {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(appleStatus.isAvailable ? Color.green : Color.orange)
                                .frame(width: 8, height: 8)
                            switch appleStatus {
                            case .available:
                                Text("Available on this Mac — runs 100% locally via FoundationModels.")
                                    .font(type.subtitle)
                                    .foregroundStyle(.secondary)
                            case let .unavailable(reason):
                                Text(reason)
                                    .font(type.subtitle)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        HStack(spacing: 8) {
                            TextField("Model ID", text: $draftModel)
                                .textFieldStyle(.roundedBorder)
                                .onChange(of: draftModel) { _, newValue in
                                    model.setAIModel(newValue, for: model.aiAdvisorProvider)
                                }

                            let curated = model.fetchedAIModels[model.aiAdvisorProvider]
                            Menu("Presets") {
                                if let curated, curated.totalKeptCount > 0 {
                                    if !curated.recommended.isEmpty {
                                        Section("Recommended for Advisor (\(curated.recommended.count))") {
                                            ForEach(curated.recommended, id: \.self) { rec in
                                                let tier = curated.costTier(for: rec, provider: model.aiAdvisorProvider)
                                                Button("\(rec)  (\(tier.badge))") {
                                                    draftModel = rec
                                                    model.setAIModel(rec, for: model.aiAdvisorProvider)
                                                }
                                            }
                                        }
                                    }
                                    if !curated.otherTextModels.isEmpty {
                                        Section("Other Compatible Text Models (\(curated.otherTextModels.count))") {
                                            ForEach(curated.otherTextModels, id: \.self) { other in
                                                let tier = curated.costTier(for: other, provider: model.aiAdvisorProvider)
                                                Button("\(other)  (\(tier.badge))") {
                                                    draftModel = other
                                                    model.setAIModel(other, for: model.aiAdvisorProvider)
                                                }
                                            }
                                        }
                                    }
                                } else if !model.aiAdvisorProvider.suggestedModels.isEmpty {
                                    let sortedSuggested = model.aiAdvisorProvider.suggestedModels.sorted { lhs, rhs in
                                        let t0 = AIAdvisorEngine.estimatedCostTier(for: lhs, provider: model.aiAdvisorProvider)
                                        let t1 = AIAdvisorEngine.estimatedCostTier(for: rhs, provider: model.aiAdvisorProvider)
                                        return t0 < t1
                                    }
                                    Section("Recommended Fast Models") {
                                        ForEach(sortedSuggested, id: \.self) { suggested in
                                            let tier = AIAdvisorEngine.estimatedCostTier(for: suggested, provider: model.aiAdvisorProvider)
                                            Button("\(suggested)  (\(tier.badge))") {
                                                draftModel = suggested
                                                model.setAIModel(suggested, for: model.aiAdvisorProvider)
                                            }
                                        }
                                    }
                                }
                            }
                            .fixedSize()

                            Button(model.isFetchingAIModels ? "Curating…" : "Fetch Models") {
                                Task {
                                    await model.fetchLiveAIModels(draftAPIKey: draftAPIKey)
                                }
                            }
                            .disabled(model.isFetchingAIModels)
                            .help("Fetch live models and filter out image/video/audio/embedding/frontier overkill using on-device Apple Intelligence")
                        }

                        if let fetchMsg = model.aiFetchModelsMessage {
                            Text(fetchMsg)
                                .font(type.footnote)
                                .foregroundStyle(model.aiFetchModelsSucceeded == true ? .green : .orange)
                        }

                        if model.aiAdvisorProvider.supportsCustomEndpoint {
                            HStack {
                                TextField("Chat Completions Endpoint URL", text: $draftEndpoint)
                                    .textFieldStyle(.roundedBorder)
                                    .onChange(of: draftEndpoint) { _, newValue in
                                        model.setAIEndpoint(newValue, for: model.aiAdvisorProvider)
                                    }
                                if model.aiAdvisorProvider == .localOpenAI {
                                    Menu("Local") {
                                        Button("Ollama (:11434)") {
                                            draftEndpoint = "http://127.0.0.1:11434/v1/chat/completions"
                                            model.setAIEndpoint(draftEndpoint, for: .localOpenAI)
                                        }
                                        Button("LM Studio (:1234)") {
                                            draftEndpoint = "http://127.0.0.1:1234/v1/chat/completions"
                                            model.setAIEndpoint(draftEndpoint, for: .localOpenAI)
                                        }
                                        Button("MLX Server (:8080)") {
                                            draftEndpoint = "http://127.0.0.1:8080/v1/chat/completions"
                                            model.setAIEndpoint(draftEndpoint, for: .localOpenAI)
                                        }
                                    }
                                    .fixedSize()
                                }
                            }
                        }
                    }

                    ProviderKeyPortalRow(provider: model.aiAdvisorProvider)

                    if let note = model.aiAdvisorProvider.apiKeyHelpNote {
                        Text(note)
                            .font(type.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if model.aiAdvisorProvider != .appleIntelligence && model.aiAdvisorProvider != .localOpenAI {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "info.circle")
                                .font(type.subtitle)
                                .foregroundStyle(.secondary)
                                .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("About Model Choice & Cost ($ – $$$$$)")
                                    .font(type.footnote.weight(.semibold))
                                Text("Any modern small or flash model ($–$$) is just as capable as a larger one for explaining macOS files—though you're free to pick any model you prefer. Each lookup uses only ~500–800 tokens total, so $ models cost pennies per thousand clicks and even $$ models are a tiny fraction of a cent.")
                                    .font(type.footnote)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(9)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                    }
                }

                if model.aiAdvisorProvider.requiresAPIKey {
                    Section("API Key (macOS Keychain)") {
                        HStack(spacing: 8) {
                            SecureField(hasStoredKey ? "Key saved — paste to replace" : "Paste API key", text: $draftAPIKey)
                                .textFieldStyle(.roundedBorder)
                            Button("Save") {
                                saveAPIKey()
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(draftAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            if hasStoredKey {
                                Button("Remove", role: .destructive) {
                                    removeAPIKey()
                                }
                            }
                        }

                        HStack(spacing: 6) {
                            Image(systemName: hasStoredKey ? "checkmark.shield.fill" : "key")
                                .font(type.subtitle)
                                .foregroundStyle(hasStoredKey ? .green : .secondary)
                            Text(hasStoredKey
                                 ? "Stored securely in local macOS Keychain for \(model.aiAdvisorProvider.shortName)."
                                 : "No key stored for \(model.aiAdvisorProvider.shortName).")
                                .font(type.subtitle)
                                .foregroundStyle(.secondary)
                        }

                        if let keyStatusMessage {
                            Text(keyStatusMessage)
                                .font(type.subtitle)
                                .foregroundStyle(keyStatusIsError ? .red : .green)
                        }
                    }
                }

                Section("Fallback Provider") {
                    Picker("Fallback", selection: Binding<String>(
                        get: { model.aiFallbackProvider?.rawValue ?? "none" },
                        set: { raw in
                            model.setAIFallbackProvider(raw == "none" ? nil : AIAdvisorProvider(rawValue: raw))
                        }
                    )) {
                        Text("None").tag("none")
                        ForEach(AIAdvisorProvider.allCases) { p in
                            Text(p.displayName).tag(p.rawValue)
                        }
                    }

                    Toggle("Automatically retry with fallback on overload or errors", isOn: Binding(
                        get: { model.aiAutoFallbackOnError },
                        set: { model.setAIAutoFallbackOnError($0) }
                    ))
                    .disabled(model.aiFallbackProvider == nil || model.aiFallbackProvider == model.aiAdvisorProvider)

                    Text("When your primary model is overloaded (HTTP 503) or rate-limited (HTTP 429), macintize offers a 1-click Retry with Fallback button—or switches automatically when enabled above. Defaults to Apple Intelligence (On-Device) when available.")
                        .font(type.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Verify") {
                    HStack(spacing: 10) {
                        Button(model.isTestingAIConnection ? "Testing…" : "Test Connection") {
                            Task {
                                await model.testAIAdvisorConnection(draftAPIKey: draftAPIKey)
                            }
                        }
                        .disabled(model.isTestingAIConnection)

                        if let status = model.aiTestConnectionStatus {
                            Text(status)
                                .font(type.subtitle)
                                .foregroundStyle(model.aiTestConnectionSucceeded == true ? .green : .red)
                                .lineLimit(2)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .font(type.body)
            .onAppear {
                syncAIEditorFields(for: model.aiAdvisorProvider)
            }
    }

    private var securityTab: some View {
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
                        .font(type.subtitle)
                        .foregroundStyle(.secondary)
                }
                Section("Diagnostics & Activity Log") {
                    Picker("Log Verbosity", selection: Binding(
                        get: { model.diagnosticLogVerbosity },
                        set: { model.setDiagnosticLogVerbosity($0) }
                    )) {
                        ForEach(DiagnosticLogVerbosity.allCases) { v in
                            Text(v.rawValue).tag(v)
                        }
                    }
                    HStack {
                        Text("Logs actions, warnings, errors, and unclean exits locally in ~/Library/Logs/macintize/macintize.log.")
                            .font(type.footnote)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("View Log…") {
                            model.refreshDiagnosticLog()
                            model.showDiagnosticLog = true
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .font(type.body)
    }

    private var aboutTab: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 72, height: 72)
                Text("macintize")
                    .font(type.cardValue)
                Text("Version \(MacintizeConstants.version) · \(MacintizeConstants.bundleID)")
                    .font(type.subtitle)
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                Text("Clean-room Swift 6 macOS app cleaner and maintenance utility.\nLicensed under the MIT License.")
                    .font(type.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                Link("GitHub Repository", destination: MacintizeConstants.repositoryURL)
                    .font(type.body)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
    }

    private func syncAIEditorFields(for provider: AIAdvisorProvider) {
        draftAPIKey = ""
        draftModel = model.aiModel(for: provider)
        draftEndpoint = model.aiEndpoint(for: provider)
        hasStoredKey = provider.requiresAPIKey ? AIKeychainStore.hasAPIKey(for: provider) : false
        keyStatusMessage = nil
        keyStatusIsError = false
    }

    private func saveAPIKey() {
        do {
            try AIKeychainStore.saveAPIKey(draftAPIKey, for: model.aiAdvisorProvider)
            draftAPIKey = ""
            hasStoredKey = AIKeychainStore.hasAPIKey(for: model.aiAdvisorProvider)
            keyStatusIsError = false
            keyStatusMessage = "Saved API key to macOS Keychain."
        } catch {
            keyStatusIsError = true
            keyStatusMessage = error.localizedDescription
        }
    }

    private func removeAPIKey() {
        do {
            try AIKeychainStore.deleteAPIKey(for: model.aiAdvisorProvider)
            hasStoredKey = false
            keyStatusIsError = false
            keyStatusMessage = "Removed API key from macOS Keychain."
        } catch {
            keyStatusIsError = true
            keyStatusMessage = error.localizedDescription
        }
    }
}

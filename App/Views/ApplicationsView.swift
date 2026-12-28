import AppKit
import MacintizeCore
import SwiftUI
import UniformTypeIdentifiers

struct ApplicationsView: View {
    @Bindable var model: AppViewModel
    @State private var confirmUninstall = false
    @State private var isDropTargeted = false

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Installed Applications",
                subtitle: "Select an app or drag any .app bundle here to inspect its preferences, caches, containers, and launch helpers.",
                helpText: "macintize scans /Applications, /Applications/Setapp, and ~/Applications, then matches related files using bundle IDs, App Group entitlements, and sandbox container metadata."
            ) {
                Button {
                    model.showGridView.toggle()
                } label: {
                    Image(systemName: model.showGridView ? "list.bullet" : "square.grid.2x2")
                }
                .help("Switch between list and grid views")

                Button {
                    Task { await model.refreshApps() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Re-scan installed applications")
            }

            Divider()

            HSplitView {
                // Left: App catalog
                VStack(spacing: 0) {
                    HStack(spacing: 8) {
                        Picker("Filter", selection: $model.appFilter) {
                            ForEach(AppFilter.allCases) { f in
                                Text(f.rawValue).tag(f)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 135)
                        .help("Filter applications by architecture, install source, or running state")

                        Picker("Sort", selection: $model.appSort) {
                            ForEach(AppSort.allCases) { s in
                                Text(s.rawValue).tag(s)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 120)
                        .help("Sort applications by name, disk size, or architecture")

                        Spacer()

                        Text("\(model.filteredApps.count) apps")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .fixedSize()
                            .help("Number of matching applications")
                    }
                    .padding(10)

                    Divider()

                    if model.isLoadingApps && model.apps.isEmpty {
                        ProgressView("Scanning installed applications…")
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if model.showGridView {
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 12)], spacing: 12) {
                                ForEach(model.filteredApps) { app in
                                    AppGridTile(app: app, isSelected: model.selectedApp?.id == app.id)
                                        .onTapGesture {
                                            model.inspectApp(app)
                                        }
                                }
                            }
                            .padding(12)
                        }
                    } else {
                        List(model.filteredApps, selection: Binding(
                            get: { model.selectedApp?.id },
                            set: { id in
                                if let id, let app = model.apps.first(where: { $0.id == id }) {
                                    model.inspectApp(app)
                                }
                            }
                        )) { app in
                            AppRowView(app: app, model: model)
                                .tag(app.id)
                        }
                        .listStyle(.inset)
                    }
                }
                .frame(minWidth: 350, idealWidth: 400, maxWidth: 520)
                .searchable(text: $model.appSearchText, prompt: "Filter apps or bundle IDs")
                .overlay {
                    if isDropTargeted {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [6]))
                            .background(Color.accentColor.opacity(0.08))
                            .overlay {
                                Label("Drop .app to Inspect", systemImage: "arrow.down.app")
                                    .font(.headline)
                            }
                            .padding(8)
                    }
                }
                .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
                    handleDrop(providers)
                }

                // Right: Inspector
                Group {
                    if let app = model.selectedApp {
                        AppInspectorView(app: app, model: model, confirmUninstall: $confirmUninstall)
                    } else {
                        ContentUnavailableView(
                            "Select an Application",
                            systemImage: "app.badge.checkmark",
                            description: Text("Choose an installed app or drag any .app bundle here to inspect its related files.")
                        )
                    }
                }
                .frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .confirmationDialog(
            "Move \(model.selectedArtifactIDs.count) item(s) to Trash?",
            isPresented: $confirmUninstall,
            titleVisibility: .visible
        ) {
            Button("Move to Trash (\(Formatting.byteString(model.selectedArtifactsSize)))", role: .destructive) {
                Task { await model.trashSelectedArtifacts() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Files will be grouped safely in your Trash and recorded in Undo History.")
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                guard let url, url.pathExtension.lowercased() == "app" else { return }
                Task { @MainActor in
                    model.inspectExternalApp(at: url)
                }
            }
        }
        return true
    }
}

private struct AppRowView: View {
    let app: InstalledApp
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    var body: some View {
        let descEntry = model.descriptionEntry(for: app)
        HStack(spacing: 10) {
            AppIconImage(bundleURL: app.bundleURL, size: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(app.name)
                        .font(type.rowTitle)
                        .lineLimit(1)
                    if app.isRunning {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 6, height: 6)
                            .help("Currently running")
                    }
                }
                Text(app.bundleIdentifier.isEmpty ? app.bundleURL.lastPathComponent : app.bundleIdentifier)
                    .font(type.subtitle)
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    .lineLimit(1)
                if let descEntry {
                    HStack(spacing: 4) {
                        if descEntry.source == .appleIntelligence {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.purple.opacity(0.85))
                        }
                        Text(descEntry.summary)
                            .font(type.footnote)
                            .foregroundStyle(AppTheme.mutedText(colorScheme))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    .help("\(descEntry.summary)\n\nSource: \(descEntry.source.label)")
                } else if let category = app.appCategory {
                    Text(category)
                        .font(type.footnote)
                        .foregroundStyle(AppTheme.mutedText(colorScheme).opacity(0.75))
                        .lineLimit(1)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(Formatting.byteString(app.sizeBytes))
                    .font(type.subtitle)
                    .monospacedDigit()
                Text(app.architecture.displayName)
                    .font(type.footnote)
                    .foregroundStyle(app.architecture == .universal ? .blue : AppTheme.mutedText(colorScheme))
            }
        }
        .padding(.vertical, 3)
        .onAppear {
            model.requestAppDescriptionIfNeeded(for: app)
        }
    }
}

private struct AppGridTile: View {
    let app: InstalledApp
    let isSelected: Bool

    var body: some View {
        VStack(spacing: 6) {
            AppIconImage(bundleURL: app.bundleURL, size: 48)
            Text(app.name)
                .font(.caption)
                .fontWeight(.medium)
                .lineLimit(1)
            Text(Formatting.byteString(app.sizeBytes))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(10)
        .background(isSelected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.06))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 1.5)
        )
    }
}

private struct AppInspectorView: View {
    let app: InstalledApp
    @Bindable var model: AppViewModel
    @Binding var confirmUninstall: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .center, spacing: 14) {
                AppIconImage(bundleURL: app.bundleURL, size: 56)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(app.name)
                            .font(.title2.weight(.semibold))
                        Text(app.version)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    Text(app.bundleIdentifier)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let descEntry = model.descriptionEntry(for: app) {
                        HStack(spacing: 5) {
                            if descEntry.source == .appleIntelligence {
                                Image(systemName: "sparkles")
                                    .font(.caption2)
                                    .foregroundStyle(.purple)
                            }
                            Text(descEntry.summary)
                                .font(type.subtitle)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .lineLimit(2)
                        }
                        .help("Source: \(descEntry.source.label)")
                    }
                    HStack(spacing: 8) {
                        BadgePill(text: app.architecture.displayName, tint: app.architecture == .universal ? .blue : .gray)
                        BadgePill(text: app.source.displayName, tint: app.source == .homebrew ? .orange : (app.source == .appStore ? .purple : .secondary))
                        if app.isRunning {
                            BadgePill(text: "Running", tint: .green)
                        }
                    }

                    HStack(spacing: 12) {
                        HStack(spacing: 4) {
                            Text("Installed:")
                                .foregroundStyle(AppTheme.mutedText(colorScheme))
                            Text(app.installedDate.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "Unknown")
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .help("Date this app bundle was added to its Applications folder (re-installing from scratch resets this date).")

                        HStack(spacing: 4) {
                            Text("Updated:")
                                .foregroundStyle(AppTheme.mutedText(colorScheme))
                            Text(app.lastModified.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "Unknown")
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .help("Last modified date of the app's Info.plist / bundle.")

                        HStack(spacing: 4) {
                            Text("Last Used:")
                                .foregroundStyle(AppTheme.mutedText(colorScheme))
                            if app.isRunning {
                                Text("Running now")
                                    .foregroundStyle(.green)
                            } else if let used = app.lastUsedDate {
                                Text(used.formatted(date: .abbreviated, time: .omitted))
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                            } else {
                                Text("Not recorded")
                                    .foregroundStyle(AppTheme.mutedText(colorScheme))
                            }
                        }
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .help("From macOS Spotlight (kMDItemLastUsedDate). Background utilities, login items, and extensions aren't explicitly launched via Finder/Dock and often show 'Not recorded' even when active.")
                    }
                    .font(type.footnote)
                    .padding(.top, 2)
                }

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        let ctx = AIAdvisorItemContext.build(
                            kind: .relatedAppArtifact,
                            displayName: app.name,
                            url: app.bundleURL,
                            sizeBytes: app.sizeBytes,
                            isDirectory: true,
                            ownerOrToolHint: "\(app.bundleIdentifier) · \(app.source.displayName) · \(app.appCategory ?? "macOS Application")"
                        )
                        model.askAIAdvisor(context: ctx)
                    } label: {
                        Label("Ask AI", systemImage: "sparkles")
                            .foregroundStyle(.purple)
                    }
                    .help("Ask AI Advisor what \(app.name) is and what removing it affects")

                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([app.bundleURL])
                    } label: {
                        Label("Finder", systemImage: "folder")
                    }
                    .help("Reveal application bundle in Finder")
                }
            }
            .padding(16)
            .onAppear {
                model.requestAppDescriptionIfNeeded(for: app)
            }
            .onChange(of: app.id) { _, _ in
                model.requestAppDescriptionIfNeeded(for: app)
            }

            // Match mode controls
            HStack(spacing: 8) {
                Text("Match mode:")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize()

                HelpInfoButton(text: """
                Strict: Exact bundle ID, sandbox container metadata, and App Group entitlements only.
                Balanced: Also matches exact app names (4+ chars) in standard Library folders.
                Deep: Adds vendor/product prefix heuristics (unchecked by default for safety).
                """)

                Picker("", selection: $model.sensitivity) {
                    ForEach(ScanSensitivity.allCases) { s in
                        Text(s.displayName).tag(s)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 220)
                .help(model.sensitivity.summary)
                .onChange(of: model.sensitivity) { _, _ in
                    model.inspectApp(app)
                }

                Spacer()

                Button("Select All") {
                    model.selectedArtifactIDs = Set(model.relatedArtifacts.map(\.id))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
                .help("Select every discovered file and folder")

                Button("Select None") {
                    model.selectedArtifactIDs.removeAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
                .help("Deselect all discovered items")
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)

            Divider()

            // Related files table
            if model.isInspecting {
                ProgressView("Scanning related files…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.relatedArtifacts) { item in
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { model.selectedArtifactIDs.contains(item.id) },
                            set: { checked in
                                if checked {
                                    model.selectedArtifactIDs.insert(item.id)
                                } else {
                                    model.selectedArtifactIDs.remove(item.id)
                                }
                            }
                        ))
                        .labelsHidden()

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.category.rawValue)
                                    .font(.caption.weight(.semibold))
                                BadgePill(
                                    text: item.confidence.rawValue.capitalized,
                                    tint: item.confidence == .exact ? .green : (item.confidence == .high ? .blue : .orange)
                                )
                                .help("\(item.confidence.rawValue.capitalized) match — \(item.reason)")
                                if item.requiresElevation {
                                    Image(systemName: "lock.fill")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .help("Requires administrator permission")
                                }
                            }
                            Text(item.url.path)
                                .font(type.subtitle)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Text(Formatting.byteString(item.sizeBytes))
                            .font(.callout)
                            .monospacedDigit()

                        Button {
                            var isDir: ObjCBool = false
                            let existsDir = FileManager.default.fileExists(atPath: item.url.path, isDirectory: &isDir) && isDir.boolValue
                            let ctx = AIAdvisorItemContext.build(
                                kind: .relatedAppArtifact,
                                displayName: item.url.lastPathComponent,
                                url: item.url,
                                sizeBytes: item.sizeBytes,
                                isDirectory: existsDir,
                                ownerOrToolHint: "\(app.name) (\(app.bundleIdentifier)) · \(item.category.rawValue)"
                            )
                            model.askAIAdvisor(context: ctx)
                        } label: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.purple)
                        }
                        .buttonStyle(.borderless)
                        .help("Ask AI Advisor what this related file stores")

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([item.url])
                        } label: {
                            Image(systemName: "magnifyingglass.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Reveal in Finder")
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)
            }

            Divider()

            // Action bar
            HStack {
                Text("\(model.selectedArtifactIDs.count) of \(model.relatedArtifacts.count) selected · \(Formatting.byteString(model.selectedArtifactsSize))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                if app.architecture == .universal {
                    Button {
                        Task { _ = await model.thinApp(app) }
                    } label: {
                        Label("Thin to Apple Silicon", systemImage: "cpu")
                    }
                    .help("Strip Intel x86_64 slices from this app bundle")
                }
                Button(role: .destructive) {
                    confirmUninstall = true
                } label: {
                    Label("Move to Trash", systemImage: "trash")
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(model.selectedArtifactIDs.isEmpty)
                .help("Move selected items to Trash (recorded in Undo History)")
            }
            .padding(14)
        }
    }
}

struct AppIconImage: View {
    let bundleURL: URL
    let size: CGFloat

    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: bundleURL.path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

struct BadgePill: View {
    let text: String
    let tint: Color
    @Environment(\.appTypography) private var type

    var body: some View {
        Text(text)
            .font(type.badge)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(tint.opacity(0.16))
            .foregroundStyle(tint)
            .clipShape(Capsule())
    }
}

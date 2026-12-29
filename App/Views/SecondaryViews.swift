import AppKit
import MacintizeCore
import SwiftUI

struct OrphansView: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var confirmTrash = false

    private var selectedBytes: Int64 {
        model.orphans.filter { model.selectedOrphanIDs.contains($0.id) }.reduce(0) { $0 + $1.sizeBytes }
    }

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Orphaned Library Files",
                subtitle: "Compares user Library folders against all installed system and user apps before listing leftovers.",
                helpText: "Standard scan checks Application Support, Caches, Containers, Preferences, Saved Application State, HTTPStorages, and LaunchAgents for reverse-DNS entries with no matching installed app. Enable Deep scan to also check plain app-named folders in Application Support and Caches (like leftover 'Arc' folders from dragged-to-Trash apps)."
            ) {
                HStack(spacing: 8) {
                    Toggle("Deep scan (named folders)", isOn: $model.deepOrphanScan)
                        .help("Also scan plain app-named folders in Application Support and Caches. Review items tagged 'Named Folder · Verify' before trashing.")
                        .onChange(of: model.deepOrphanScan) { _, _ in
                            Task { await model.scanOrphans() }
                        }
                    HelpInfoButton(text: "Standard mode only flags reverse-DNS bundle IDs to minimize false positives. Deep scan also catches plain app-named folders (such as ~/Library/Application Support/Arc) left behind when an app is dragged to Trash.")
                }
                Button("Scan Now") {
                    Task { await model.scanOrphans() }
                }
                .disabled(model.isScanningOrphans)
                .help("Scan user Library directories for orphaned app files")
            }
            Divider()

            if model.isScanningOrphans {
                ProgressView("Scanning installed apps and checking Library leftovers…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.orphans.isEmpty {
                ContentUnavailableView(
                    "No Orphans Listed",
                    systemImage: "sparkles",
                    description: Text("Click Scan Now to check for leftover files from uninstalled apps.")
                )
            } else {
                List(model.orphans) { item in
                    HStack {
                        Toggle("", isOn: Binding(
                            get: { model.selectedOrphanIDs.contains(item.id) },
                            set: { on in
                                if on { model.selectedOrphanIDs.insert(item.id) } else { model.selectedOrphanIDs.remove(item.id) }
                            }
                        ))
                        .labelsHidden()

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.inferredIdentifier)
                                    .font(type.rowTitle)
                                if item.isNamedFolderMatch {
                                    BadgePill(text: "Named Folder · Verify", tint: .orange)
                                }
                            }
                            Text("\(item.category.rawValue) · \(item.url.path)")
                                .font(type.subtitle)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button {
                            let ctx = AIAdvisorItemContext.build(
                                kind: .orphanItem,
                                displayName: item.inferredIdentifier,
                                url: item.url,
                                sizeBytes: item.sizeBytes,
                                isDirectory: true,
                                ownerOrToolHint: item.category.rawValue
                            )
                            model.askAIAdvisor(context: ctx)
                        } label: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.purple)
                        }
                        .buttonStyle(.borderless)
                        .help("Ask AI Advisor what this orphaned Library item is")

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([item.url])
                        } label: {
                            Image(systemName: "magnifyingglass.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Reveal in Finder")

                        Text(Formatting.byteString(item.sizeBytes))
                            .monospacedDigit()
                    }
                    .contextMenu {
                        Button("Ask AI Advisor") {
                            let ctx = AIAdvisorItemContext.build(
                                kind: .orphanItem,
                                displayName: item.inferredIdentifier,
                                url: item.url,
                                sizeBytes: item.sizeBytes,
                                isDirectory: true,
                                ownerOrToolHint: item.category.rawValue
                            )
                            model.askAIAdvisor(context: ctx)
                        }
                        Button("Reveal in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting([item.url])
                        }
                    }
                }
                .listStyle(.inset)
            }

            Divider()
            HStack(spacing: 10) {
                Text("\(model.selectedOrphanIDs.count) of \(model.orphans.count) selected · \(Formatting.byteString(selectedBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button("Select All") {
                    model.selectedOrphanIDs = Set(model.orphans.map(\.id))
                }
                .buttonStyle(.bordered)
                .fixedSize()
                .disabled(model.orphans.isEmpty || model.selectedOrphanIDs.count == model.orphans.count || model.isScanningOrphans)
                .help("Select every detected orphaned item")

                Button("Select None") {
                    model.selectedOrphanIDs.removeAll()
                }
                .buttonStyle(.bordered)
                .fixedSize()
                .disabled(model.selectedOrphanIDs.isEmpty)
                .help("Deselect all orphaned items")

                Button(role: .destructive) {
                    confirmTrash = true
                } label: {
                    Label("Move Selected to Trash", systemImage: "trash")
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .fixedSize()
                .disabled(model.selectedOrphanIDs.isEmpty)
                .help("Move checked orphaned items to Trash")
            }
            .padding(14)
        }
        .confirmationDialog("Move \(model.selectedOrphanIDs.count) orphaned item(s) to Trash?", isPresented: $confirmTrash) {
            Button("Move to Trash", role: .destructive) {
                Task { await model.trashSelectedOrphans() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct ThinnerView: View {
    @Bindable var model: AppViewModel
    @State private var showBatchConfirmSheet = false

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Universal Binary Thinner",
                subtitle: "Streams out unused architecture slices and keeps \(MachOThinner.nativeArchitecture().displayName) only. Run Dry Run first to unlock multi-select.",
                helpText: "Universal apps contain both Apple Silicon (arm64) and Intel (x86_64) machine code. Dry Run safely measures potential space savings without modifying any files, and unlocks batch selection."
            ) {
                HStack(spacing: 8) {
                    Toggle("Ad-hoc re-sign after thinning", isOn: $model.resignAfterThin)
                        .help("Re-applies an ad-hoc code signature (`codesign --force --deep --sign -`) after stripping slices. Useful for apps that validate their bundle seal locally.")
                    HelpInfoButton(text: "Re-signing strips Apple/Developer ID notarization and replaces it with a local ad-hoc signature. Leave off unless an app refuses to launch after thinning.")
                }

                Button("Dry Run All") {
                    Task { await model.dryRunAllUniversalApps() }
                }
                .disabled(model.isThinning || model.isDryRunningAll || model.universalApps.isEmpty)
                .help("Estimate savings for every Universal app without modifying any files")
            }
            Divider()

            if model.isDryRunningAll {
                ProgressView("Calculating projected savings across Universal apps…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.universalApps.isEmpty {
                ContentUnavailableView(
                    "No Universal Apps Found",
                    systemImage: "cpu",
                    description: Text("All scanned applications are already single-architecture.")
                )
            } else {
                List(model.universalApps) { app in
                    let report = model.thinnerReports[app.id]
                    let canSelect = (report != nil && (report?.bytesSaved ?? 0) > 0)
                    HStack(spacing: 12) {
                        Toggle("", isOn: Binding(
                            get: { model.selectedThinnerIDs.contains(app.id) },
                            set: { on in
                                if on {
                                    model.selectedThinnerIDs.insert(app.id)
                                } else {
                                    model.selectedThinnerIDs.remove(app.id)
                                }
                            }
                        ))
                        .labelsHidden()
                        .disabled(!canSelect || model.isThinning)
                        .help(canSelect
                              ? "Include \(app.name) in batch thinning"
                              : "Run Dry Run first to unlock selection for \(app.name)")

                        AppIconImage(bundleURL: app.bundleURL, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name).fontWeight(.medium)
                            if let report {
                                Text("\(report.dryRun ? "Estimated savings" : "Saved"): \(Formatting.byteString(report.bytesSaved)) (\(report.thinnedBinaryCount) binary(s))")
                                    .font(.caption)
                                    .foregroundStyle(report.bytesSaved > 0 ? .green : .secondary)
                            } else {
                                Text("\(Formatting.byteString(app.sizeBytes)) · Run Dry Run to enable batch select")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button("Dry Run") {
                            Task { await model.dryRunThin(app) }
                        }
                        .disabled(model.isThinning)
                        .help("Measure potential savings without changing files")

                        Button("Thin") {
                            Task { _ = await model.thinApp(app) }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.isThinning)
                        .help("Strip unused slices from \(app.name) now")
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }

            Divider()
            HStack(spacing: 10) {
                if model.isThinning {
                    ProgressView()
                        .controlSize(.small)
                    Text(model.thinningProgressText ?? "Thinning selected applications…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button("Stop") {
                        model.cancelBatchThinning()
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.cancelThinningRequested)
                    .help("Stop after the current user-writable application finishes")
                } else {
                    Text("\(model.selectedThinnerApps.count) selected · Projected savings: \(Formatting.byteString(model.projectedSelectedThinSavings))")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Button("Unselect All") {
                        model.unselectAllThinner()
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.selectedThinnerIDs.isEmpty || model.isThinning)
                    .help("Deselect all checked apps without clearing dry-run estimates")

                    Button("Reset Dry Runs") {
                        model.resetThinnerDryRuns()
                    }
                    .buttonStyle(.bordered)
                    .disabled(model.thinnerReports.isEmpty || model.isThinning || model.isDryRunningAll)
                    .help("Clear all dry-run estimates and reset selection")

                    Button {
                        showBatchConfirmSheet = true
                    } label: {
                        Label("Thin Selected (\(model.selectedThinnerApps.count))", systemImage: "cpu")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.selectedThinnerApps.isEmpty || model.isThinning)
                    .help("Review and thin all checked Universal apps")
                }
            }
            .padding(14)
        }
        .sheet(isPresented: $showBatchConfirmSheet) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Confirm Batch Thinning")
                    .font(.title3.weight(.semibold))
                Text("The following \(model.selectedThinnerApps.count) application(s) will be thinned to \(MachOThinner.nativeArchitecture().displayName), freeing an estimated \(Formatting.byteString(model.projectedSelectedThinSavings)):")
                    .font(.callout)
                    .foregroundStyle(.secondary)

                if model.selectedProtectedThinnerCount > 0 {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield")
                            .foregroundStyle(Color.accentColor)
                        Text("\(model.selectedProtectedThinnerCount) protected app(s) are batched into a single administrator prompt—you will only be asked for your password once.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.08)))
                }

                List(model.selectedThinnerApps) { app in
                    HStack {
                        AppIconImage(bundleURL: app.bundleURL, size: 22)
                        Text(app.name)
                        Spacer()
                        Text(Formatting.byteString(model.thinnerReports[app.id]?.bytesSaved ?? 0))
                            .foregroundStyle(.green)
                            .monospacedDigit()
                    }
                }
                .frame(minHeight: 200)

                HStack {
                    Spacer()
                    Button("Cancel") { showBatchConfirmSheet = false }
                        .keyboardShortcut(.cancelAction)
                    Button("Thin \(model.selectedThinnerApps.count) App(s)") {
                        showBatchConfirmSheet = false
                        Task { await model.thinSelectedApps() }
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(18)
            .frame(minWidth: 480, minHeight: 360)
        }
    }
}

struct DevCachesView: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var confirmTrashCaches = false

    private var selectedItems: [DevCacheItem] {
        model.devCaches.filter { model.selectedCacheIDs.contains($0.id) }
    }

    private var selectedBytes: Int64 {
        selectedItems.reduce(0) { $0 + $1.sizeBytes }
    }

    private var hasCautionSelected: Bool {
        selectedItems.contains { $0.impactLevel == .caution }
    }

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Developer & Build Caches",
                subtitle: "Inspects caches and build artifacts for Xcode, SwiftPM, CocoaPods, npm, pnpm, Yarn, Bun, Cargo, Go, pip, uv, Gradle, and Homebrew.",
                helpText: "Each row shows the expected re-download or rebuild impact before you delete anything. Click ⓘ for details, Subfolders to selectively remove old versions (like legacy iOS DeviceSupport), or Ask AI for deeper context."
            ) {
                Button("Scan") {
                    Task { await model.scanDevCaches() }
                }
                .disabled(model.isScanningCaches)
                .help("Re-measure developer cache directories")
            }
            Divider()

            if model.isScanningCaches {
                ProgressView("Measuring developer caches…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.devCaches.isEmpty {
                ContentUnavailableView("No Caches Found", systemImage: "hammer")
            } else {
                List(model.devCaches) { item in
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { model.selectedCacheIDs.contains(item.id) },
                            set: { on in
                                if on { model.selectedCacheIDs.insert(item.id) } else { model.selectedCacheIDs.remove(item.id) }
                            }
                        ))
                        .labelsHidden()

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("\(item.tool) — \(item.name)")
                                    .font(type.rowTitle)
                                BadgePill(text: item.impactLevel.rawValue, tint: impactColor(item.impactLevel))
                            }
                            Text(item.url.path)
                                .font(type.subtitle)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        DevCacheInfoPopoverButton(item: item)

                        Button {
                            model.showDevCacheSubfoldersSheet = true
                            Task { await model.inspectDevCacheSubfolders(item) }
                        } label: {
                            Label("Subfolders", systemImage: "folder.badge.gearshape")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Inspect sizes and ages of subfolders inside \(item.tool) — \(item.name)")

                        Button {
                            let ctx = AIAdvisorItemContext.build(
                                kind: .developerCache,
                                displayName: "\(item.tool) — \(item.name)",
                                url: item.url,
                                sizeBytes: item.sizeBytes,
                                isDirectory: true,
                                ownerOrToolHint: "\(item.tool) (\(item.impactLevel.rawValue))"
                            )
                            model.askAIAdvisor(context: ctx)
                        } label: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.purple)
                        }
                        .buttonStyle(.borderless)
                        .help("Ask AI Advisor about this cache")

                        Text(Formatting.byteString(item.sizeBytes))
                            .monospacedDigit()
                            .frame(minWidth: 74, alignment: .trailing)
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)
            }

            Divider()
            HStack {
                Text("\(model.selectedCacheIDs.count) selected · \(Formatting.byteString(selectedBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                if hasCautionSelected {
                    Label("Includes non-rebuildable Archives", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Spacer()
                Button("Move Selected to Trash", role: .destructive) {
                    confirmTrashCaches = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(model.selectedCacheIDs.isEmpty)
                .help("Move selected developer caches to Trash")
            }
            .padding(14)
        }
        .sheet(isPresented: $model.showDevCacheSubfoldersSheet) {
            DevCacheSubfoldersSheet(model: model)
        }
        .confirmationDialog(
            "Move \(model.selectedCacheIDs.count) developer cache folder(s) (\(Formatting.byteString(selectedBytes))) to Trash?",
            isPresented: $confirmTrashCaches,
            titleVisibility: .visible
        ) {
            Button("Move to Trash", role: .destructive) {
                Task { await model.trashSelectedCaches() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(hasCautionSelected
                 ? "WARNING: Your selection includes Xcode — Archives, which contains signed builds and crash-symbolication dSYMs that cannot be automatically redownloaded once deleted. Items will be moved to ~/.Trash and logged in Undo History."
                 : "Items will be moved safely to ~/.Trash and recorded in Undo History so you can restore them if needed.")
        }
        .task {
            if model.devCaches.isEmpty {
                await model.scanDevCaches()
            }
        }
    }
}

private func impactColor(_ level: DevCacheImpactLevel) -> Color {
    switch level {
    case .low: return .green
    case .medium: return .blue
    case .highRedownload: return .orange
    case .caution: return .red
    }
}

private struct DevCacheInfoPopoverButton: View {
    let item: DevCacheItem
    @State private var showPopover = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    var body: some View {
        Button {
            showPopover.toggle()
        } label: {
            Image(systemName: "info.circle")
                .foregroundStyle(impactColor(item.impactLevel))
        }
        .buttonStyle(.borderless)
        .help("Inspect what is inside and the impact of removing it")
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("\(item.tool) — \(item.name)")
                        .font(type.sectionTitle)
                    Spacer()
                    BadgePill(text: item.impactLevel.rawValue, tint: impactColor(item.impactLevel))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("What's Inside")
                        .font(type.footnote.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    Text(item.contentsSummary)
                        .font(type.subtitle)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Impact of Removing")
                        .font(type.footnote.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    Text(item.removalImpact)
                        .font(type.subtitle)
                        .fixedSize(horizontal: false, vertical: true)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Recommendation")
                        .font(type.footnote.weight(.semibold))
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    Text(item.recommendation)
                        .font(type.subtitle)
                        .foregroundStyle(item.impactLevel == .caution ? .orange : .primary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider()
                HStack {
                    Spacer()
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([item.url])
                        showPopover = false
                    } label: {
                        Label("Reveal in Finder", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .padding(14)
            .frame(width: 390)
        }
    }
}

private struct DevCacheSubfoldersSheet: View {
    @Bindable var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var confirmTrash = false

    private var selectedSubBytes: Int64 {
        model.inspectedDevCacheSubItems
            .filter { model.selectedDevCacheSubItemIDs.contains($0.id) }
            .reduce(0) { $0 + $1.sizeBytes }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let cache = model.inspectedDevCache {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            Text("\(cache.tool) — \(cache.name)")
                                .font(.title3.weight(.semibold))
                            BadgePill(text: cache.impactLevel.rawValue, tint: impactColor(cache.impactLevel))
                        }
                        Text(cache.url.path)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([cache.url])
                    } label: {
                        Label("Finder", systemImage: "folder")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                if cache.impactLevel == .caution || cache.impactLevel == .highRedownload {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: cache.impactLevel == .caution ? "exclamationmark.triangle.fill" : "arrow.down.circle.fill")
                            .foregroundStyle(impactColor(cache.impactLevel))
                        Text(cache.removalImpact)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 8).fill(impactColor(cache.impactLevel).opacity(0.10)))
                }
            }

            Divider()

            if model.isInspectingDevCacheSubItems {
                ProgressView("Measuring subfolders and ages…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.inspectedDevCacheSubItems.isEmpty {
                ContentUnavailableView("No Subfolders Measured", systemImage: "folder")
            } else {
                List(model.inspectedDevCacheSubItems) { sub in
                    HStack(spacing: 10) {
                        Toggle("", isOn: Binding(
                            get: { model.selectedDevCacheSubItemIDs.contains(sub.id) },
                            set: { on in
                                if on {
                                    model.selectedDevCacheSubItemIDs.insert(sub.id)
                                } else {
                                    model.selectedDevCacheSubItemIDs.remove(sub.id)
                                }
                            }
                        ))
                        .labelsHidden()

                        Image(systemName: sub.isDirectory ? "folder.fill" : "doc")
                            .foregroundStyle(.secondary)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(sub.name)
                                .font(.callout.weight(.medium))
                                .lineLimit(1)
                                .truncationMode(.middle)
                            if let modified = sub.modifiedAt {
                                Text("Modified \(modified.formatted(date: .abbreviated, time: .omitted)) (\(modified.formatted(.relative(presentation: .named))))")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        Button {
                            if let cache = model.inspectedDevCache {
                                let ctx = AIAdvisorItemContext.build(
                                    kind: .developerCacheSubfolder,
                                    displayName: sub.name,
                                    url: sub.url,
                                    sizeBytes: sub.sizeBytes,
                                    isDirectory: sub.isDirectory,
                                    ownerOrToolHint: "\(cache.tool) — \(cache.name)",
                                    modifiedAt: sub.modifiedAt
                                )
                                model.askAIAdvisor(context: ctx)
                            }
                        } label: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.purple)
                        }
                        .buttonStyle(.borderless)
                        .help("Ask AI Advisor about \(sub.name)")

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([sub.url])
                        } label: {
                            Image(systemName: "magnifyingglass.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Reveal in Finder")

                        Text(Formatting.byteString(sub.sizeBytes))
                            .font(.callout.monospacedDigit())
                            .frame(minWidth: 74, alignment: .trailing)
                    }
                    .padding(.vertical, 2)
                }
                .listStyle(.inset)
            }

            Divider()

            HStack(spacing: 8) {
                Text("\(model.selectedDevCacheSubItemIDs.count) selected · \(Formatting.byteString(selectedSubBytes))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Select > 90 Days Old") {
                    model.selectDevCacheSubfoldersOlderThan(days: 90)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(model.inspectedDevCacheSubItems.isEmpty)

                Button("Select All") {
                    model.selectedDevCacheSubItemIDs = Set(model.inspectedDevCacheSubItems.map(\.id))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(model.inspectedDevCacheSubItems.isEmpty)

                Button("Select None") {
                    model.selectedDevCacheSubItemIDs.removeAll()
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(model.selectedDevCacheSubItemIDs.isEmpty)

                Button("Move Selected to Trash", role: .destructive) {
                    confirmTrash = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.small)
                .disabled(model.selectedDevCacheSubItemIDs.isEmpty)

                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(width: 680, height: 480)
        .onAppear {
            model.nestedAIAdvisorHostCount += 1
        }
        .onDisappear {
            model.nestedAIAdvisorHostCount = max(0, model.nestedAIAdvisorHostCount - 1)
            model.showNestedAIAdvisorSheet = false
        }
        .sheet(isPresented: $model.showNestedAIAdvisorSheet) {
            AIAdvisorSheet(model: model)
        }
        .confirmationDialog(
            "Move \(model.selectedDevCacheSubItemIDs.count) subfolder item(s) (\(Formatting.byteString(selectedSubBytes))) to Trash?",
            isPresented: $confirmTrash
        ) {
            Button("Move to Trash", role: .destructive) {
                Task { await model.trashSelectedDevCacheSubfolders() }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

struct LaunchServicesView: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var servicePendingRemoval: LaunchServiceItem?

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Background Services",
                subtitle: "Apps and helpers that start automatically at login or run quietly in the background.",
                helpText: "Scopes: 'My Account' runs only when you log in (you can pause, resume, or remove it without a password). 'All Users' runs for every user account. 'System-Wide' runs for the entire Mac even before login. Services marked 'Broken' point to an app or file that is no longer installed."
            ) {
                Button("Refresh") {
                    Task { await model.scanLaunchServices() }
                }
                .disabled(model.isScanningServices || model.isUpdatingLaunchService)
                .help("Re-scan background services")
            }
            Divider()

            if model.isScanningServices && model.launchServices.isEmpty {
                ProgressView("Scanning background services…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    launchServicesListPane
                        .frame(minWidth: 330, idealWidth: 390, maxWidth: 480, maxHeight: .infinity)

                    LaunchServiceInspectorView(
                        model: model,
                        item: model.selectedLaunchService,
                        onRequestRemove: { item in
                            servicePendingRemoval = item
                        }
                    )
                    .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .task {
            if model.launchServices.isEmpty {
                await model.scanLaunchServices()
            }
        }
        .confirmationDialog(
            servicePendingRemoval.map { "Remove \"\($0.friendlyName)\"?" } ?? "Remove Service?",
            isPresented: Binding(
                get: { servicePendingRemoval != nil },
                set: { if !$0 { servicePendingRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let item = servicePendingRemoval {
                Button("Remove Service", role: .destructive) {
                    servicePendingRemoval = nil
                    Task { await model.removeLaunchService(item) }
                }
            }
            Button("Cancel", role: .cancel) {
                servicePendingRemoval = nil
            }
        } message: {
            if let item = servicePendingRemoval {
                if item.domain == .globalDaemon {
                    Text("This is a System-Wide service in /Library/LaunchDaemons. Removing it stops the service and moves its config file to Trash using an administrator prompt. For security, restoring a System-Wide daemon from Trash must be done manually.")
                } else if item.domain == .globalAgent {
                    Text("This service runs for All Users on this Mac. Removing it stops the service and moves its config file to Trash (you may be asked for an administrator password).")
                } else {
                    Text("Stops the service and moves its config file to ~/.Trash so you can restore it from Undo History if needed.")
                }
            }
        }
    }

    private var launchServicesListPane: some View {
        let filtered = model.filteredLaunchServices
        let selectedID = model.selectedLaunchService?.id

        return VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("Search apps, vendors, or labels…", text: $model.launchServiceSearchText)
                        .textFieldStyle(.plain)
                        .font(type.body)
                    if !model.launchServiceSearchText.isEmpty {
                        Button {
                            model.launchServiceSearchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))

                HStack(spacing: 8) {
                    Picker("Filter", selection: $model.launchServiceFilter) {
                        ForEach(LaunchServiceFilter.allCases) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)

                    Spacer()

                    Text("\(filtered.count) of \(model.launchServices.count)")
                        .font(type.footnote)
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        .monospacedDigit()
                        .fixedSize()
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.02))

            Divider()

            if filtered.isEmpty {
                ContentUnavailableView(
                    "No Matching Services",
                    systemImage: "bolt.slash",
                    description: Text("Try clearing the search box or switching the filter to All.")
                )
            } else {
                List(filtered) { item in
                    let isSelected = selectedID == item.id
                    Button {
                        model.selectedLaunchServiceID = item.id
                    } label: {
                        HStack(spacing: 10) {
                            launchServiceIcon(for: item, size: 30)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(item.friendlyName)
                                        .font(type.rowTitle)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                    Spacer(minLength: 4)
                                    if item.isExecutableMissing {
                                        BadgePill(text: "Broken", tint: .red)
                                    } else if item.isDisabled {
                                        BadgePill(text: "Paused", tint: .orange)
                                    } else if item.isLoaded {
                                        BadgePill(text: "Running", tint: .green)
                                    }
                                }

                                Text(item.vendorName.map { "\($0) · \(item.domain.plainEnglishScope)" } ?? item.domain.plainEnglishScope)
                                    .font(type.footnote)
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    .lineLimit(1)

                                if !item.roleSummary.isEmpty {
                                    Text(item.roleSummary)
                                        .font(type.subtitle)
                                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        .padding(.horizontal, 6)
                        .contentShape(Rectangle())
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6))
                    .listRowSeparator(.hidden)
                }
                .listStyle(.plain)
            }
        }
    }
}

@ViewBuilder
private func launchServiceIcon(for item: LaunchServiceItem, size: CGFloat) -> some View {
    if let appPath = item.associatedAppPath {
        Image(nsImage: NSWorkspace.shared.icon(forFile: appPath))
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    } else {
        let style: (symbol: String, tint: Color) = {
            switch item.domain {
            case .userAgent: return ("person.crop.circle.fill", .blue)
            case .globalAgent: return ("person.2.circle.fill", .teal)
            case .globalDaemon: return ("gearshape.2.fill", .indigo)
            }
        }()
        Image(systemName: style.symbol)
            .font(.system(size: size * 0.56))
            .foregroundStyle(style.tint)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.24).fill(style.tint.opacity(0.14)))
    }
}

private struct LaunchServiceInspectorView: View {
    @Bindable var model: AppViewModel
    let item: LaunchServiceItem?
    let onRequestRemove: (LaunchServiceItem) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var showTechnicalDetails = false

    var body: some View {
        if let item {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Header Card
                    HStack(alignment: .top, spacing: 14) {
                        launchServiceIcon(for: item, size: 52)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.friendlyName)
                                .font(.system(size: round(18 * model.typography.step.scale), weight: .semibold))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)

                            if let vendor = item.vendorName {
                                Text("Provided by \(vendor)")
                                    .font(type.subtitle)
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                            }

                            HStack(spacing: 6) {
                                if item.isExecutableMissing {
                                    BadgePill(text: "Broken — App Missing", tint: .red)
                                } else if item.isDisabled {
                                    BadgePill(text: "Paused", tint: .orange)
                                } else if item.isLoaded {
                                    BadgePill(text: "Running Now", tint: .green)
                                } else {
                                    BadgePill(text: "Idle", tint: .secondary)
                                }
                                BadgePill(text: item.domain.plainEnglishScope, tint: .blue)
                                if item.runAtLoad {
                                    BadgePill(text: "Starts at Login", tint: .teal)
                                }
                                if item.keepAlive {
                                    BadgePill(text: "Always Running", tint: .purple)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }

                    // Broken Service Warning Banner
                    if item.isExecutableMissing {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.red)
                                .font(.title3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("App or Executable Missing")
                                    .font(type.rowTitle)
                                Text("The program this background service tries to launch is no longer on your Mac. Removing it is almost always safe.")
                                    .font(type.subtitle)
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.red.opacity(0.10)))
                    }

                    // Plain-English Summary Card
                    VStack(alignment: .leading, spacing: 8) {
                        Text("What This Service Does")
                            .font(type.footnote.weight(.semibold))
                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                            .textCase(.uppercase)

                        Text(item.roleSummary.isEmpty ? "Background service registered with macOS." : item.roleSummary)
                            .font(type.body)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(item.domain.plainEnglishExplanation)
                            .font(type.subtitle)
                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))

                    // Behavior & Schedule Card
                    VStack(alignment: .leading, spacing: 10) {
                        Text("How & When It Runs")
                            .font(type.footnote.weight(.semibold))
                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                            .textCase(.uppercase)

                        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                            GridRow {
                                Text("Scope").foregroundStyle(AppTheme.secondaryText(colorScheme))
                                Text("\(item.domain.plainEnglishScope) (\(item.domain.rawValue))")
                            }
                            GridRow {
                                Text("Status").foregroundStyle(AppTheme.secondaryText(colorScheme))
                                Text(item.isExecutableMissing ? "Broken (target missing)" : (item.isDisabled ? "Paused" : (item.isLoaded ? "Running now" : "Loaded on demand / idle")))
                            }
                            GridRow {
                                Text("Startup").foregroundStyle(AppTheme.secondaryText(colorScheme))
                                Text(item.runAtLoad ? "Starts automatically at login / boot" : "Triggered on demand or schedule")
                            }
                            if item.keepAlive {
                                GridRow {
                                    Text("Persistence").foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    Text("Keeps itself running (restarts if quit)")
                                }
                            }
                            if let schedule = item.scheduleDescription {
                                GridRow {
                                    Text("Schedule").foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    Text(schedule)
                                }
                            }
                            if let appURL = item.associatedAppURL {
                                GridRow {
                                    Text("App").foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    HStack(spacing: 8) {
                                        Text(appURL.lastPathComponent)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        Button("Reveal") {
                                            NSWorkspace.shared.activateFileViewerSelecting([appURL])
                                        }
                                        .buttonStyle(.borderless)
                                        .font(type.footnote)
                                    }
                                }
                            }
                        }
                        .font(type.subtitle)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))

                    // Actions
                    HStack(spacing: 10) {
                        if item.domain == .userAgent && !item.isExecutableMissing {
                            Button {
                                Task { await model.toggleLaunchServiceEnabled(item) }
                            } label: {
                                Label(item.isDisabled ? "Resume Service" : "Pause Service", systemImage: item.isDisabled ? "play.circle" : "pause.circle")
                            }
                            .buttonStyle(.bordered)
                            .disabled(model.isUpdatingLaunchService)
                            .help(item.isDisabled ? "Re-enable this service so it runs automatically again" : "Temporarily disable this service without removing its file")
                        }

                        Button {
                            let hint = "\(item.friendlyName) (\(item.domain.plainEnglishScope)) → \(item.fullCommandString)"
                            let ctx = AIAdvisorItemContext.build(
                                kind: .launchService,
                                displayName: item.label,
                                url: item.plistURL,
                                sizeBytes: 0,
                                isDirectory: false,
                                ownerOrToolHint: hint
                            )
                            model.askAIAdvisor(context: ctx)
                        } label: {
                            Label("Ask AI Advisor", systemImage: "sparkles")
                        }
                        .buttonStyle(.bordered)
                        .tint(.purple)

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([item.plistURL])
                        } label: {
                            Label("Reveal File", systemImage: "magnifyingglass.circle")
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Button(role: .destructive) {
                            onRequestRemove(item)
                        } label: {
                            Label("Remove…", systemImage: "trash")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    }

                    // Collapsible Technical Details
                    DisclosureGroup("Technical Details", isExpanded: $showTechnicalDetails) {
                        VStack(alignment: .leading, spacing: 10) {
                            detailRow(title: "Service Label", value: item.label)
                            detailRow(title: "Config File (.plist)", value: item.plistURL.path)
                            detailRow(title: "Full Command", value: item.fullCommandString)
                        }
                        .padding(.top, 8)
                    }
                    .font(type.subtitle.weight(.medium))
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.03)))
                }
                .padding(18)
            }
        } else {
            ContentUnavailableView(
                "Select a Service",
                systemImage: "bolt.circle",
                description: Text("Choose a background service on the left to see what it does in plain English.")
            )
        }
    }

    private func detailRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(type.footnote.weight(.semibold))
                .foregroundStyle(AppTheme.secondaryText(colorScheme))
            Text(value)
                .font(.system(size: max(11, round(11.5 * model.typography.step.scale)), design: .monospaced))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ReceiptsView: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var showSheet = false

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Third-Party Installer Receipts",
                subtitle: "Records saved by macOS whenever you install a .pkg package. View Files to see what an installer placed on your Mac, or Forget stale records from apps you already removed.",
                helpText: "What are Installer Receipts?\nWhen you run a .pkg installer (such as audio drivers, printer software, or developer tools), macOS saves a tiny receipt listing every file it installed—even after you later uninstall the app.\n\n• Why click Files? It shows the exact locations where that installer placed drivers, helpers, or tools so you can check if leftovers remain.\n• What does Forget do? It deletes ONLY the receipt entry from macOS's database. It does NOT uninstall the app or delete its files, and frees negligible disk space. Use Forget only to tidy up stale records from removed software or when a re-installer mistakenly thinks an older version is still present."
            ) {
                Button("Refresh") {
                    Task { await model.scanReceipts() }
                }
                .disabled(model.isScanningReceipts)
                .help("Reload third-party installer receipts")
            }
            Divider()

            if model.isScanningReceipts {
                ProgressView("Reading package receipts…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.receipts.isEmpty {
                ContentUnavailableView("No Receipts Found", systemImage: "shippingbox")
            } else {
                List(model.receipts) { receipt in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(receipt.packageID).font(type.rowTitle)
                            Text("Version \(receipt.version) · \(receipt.installLocation)")
                                .font(type.subtitle)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        }
                        Spacer()
                        Button {
                            let ctx = AIAdvisorItemContext.build(
                                kind: .installerReceipt,
                                displayName: receipt.packageID,
                                url: URL(fileURLWithPath: "/private/var/db/receipts/\(receipt.packageID).plist"),
                                sizeBytes: 0,
                                isDirectory: false,
                                ownerOrToolHint: "Version \(receipt.version) · Install location: \(receipt.installLocation)"
                            )
                            model.askAIAdvisor(context: ctx)
                        } label: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.purple)
                        }
                        .buttonStyle(.borderless)
                        .help("Ask AI Advisor what software created this installer receipt")

                        Button("Files") {
                            Task {
                                await model.inspectReceipt(receipt)
                                showSheet = true
                            }
                        }
                        .help("See every file path placed on your Mac by this .pkg installer")
                        Button("Forget", role: .destructive) {
                            Task { await model.forgetReceipt(receipt) }
                        }
                        .help("Remove only this receipt from macOS's pkgutil database (does NOT delete installed files)")
                    }
                }
                .listStyle(.inset)
            }
        }
        .sheet(isPresented: $showSheet) {
            VStack(alignment: .leading, spacing: 12) {
                Text(model.inspectedReceipt?.packageID ?? "Package Files")
                    .font(.headline)
                List(model.inspectedReceiptFiles, id: \.self) { path in
                    Text(path).font(.caption.monospaced())
                }
                HStack {
                    Spacer()
                    Button("Close") { showSheet = false }
                        .keyboardShortcut(.cancelAction)
                }
            }
            .padding(16)
            .frame(minWidth: 560, minHeight: 400)
        }
        .task {
            if model.receipts.isEmpty {
                await model.scanReceipts()
            }
        }
    }
}

struct HomebrewView: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var confirmBatchUninstall = false

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Homebrew Apps",
                subtitle: "Inspect installed formulae and casks with dependencies, disk usage, Unused Deps autoremove, Cask Zap, and cache cleanup.",
                helpText: "Uses your local Homebrew installation directly (`brew info --json=v2 --installed`) without shell interpolation. Sizes measure Cellar folders for formulae and Caskroom + installed .app bundles for casks."
            ) {
                Toggle("Daily Auto-Update Agent", isOn: Binding(
                    get: { model.brewAutoUpdateEnabled },
                    set: { on in Task { await model.toggleBrewAutoUpdate(on) } }
                ))
                .help("Installs a user LaunchAgent (com.margun.macintize.brew-autoupdate) to run `brew upgrade` daily at 09:00 and log to ~/Library/Logs/macintize/brew-autoupdate.log.")

                Button {
                    Task { await model.checkUnusedBrewDependencies() }
                } label: {
                    if model.isCheckingUnusedBrewDeps {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Unused Deps…", systemImage: "leaf")
                    }
                }
                .disabled(model.isLoadingBrew || model.isCheckingUnusedBrewDeps)
                .help("Preview dependency formulae that are no longer needed by any installed package (`brew autoremove --dry-run`)")

                Button("Cleanup") {
                    Task { await model.runBrewCleanup() }
                }
                .disabled(model.isLoadingBrew)
                .help("Run `brew cleanup --prune=all` and report exactly how many items and bytes were freed")

                Button("Refresh") {
                    Task { await model.loadBrewPackages() }
                }
                .disabled(model.isLoadingBrew)
                .help("Reload installed Homebrew packages and disk sizes")
            }
            Divider()

            if HomebrewEngine.brewExecutable() == nil {
                ContentUnavailableView("Homebrew Not Detected", systemImage: "mug")
            } else if model.isLoadingBrew && model.brewPackages.isEmpty {
                ProgressView("Loading Homebrew packages and measuring sizes…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HSplitView {
                    // Left: Package catalog
                    VStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Picker("Filter", selection: $model.brewFilter) {
                                ForEach(BrewFilter.allCases) { f in
                                    Text(f.rawValue).tag(f)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 145)
                            .help("Filter Homebrew packages by type, update status, or install source")

                            Picker("Sort", selection: $model.brewSort) {
                                ForEach(BrewSort.allCases) { s in
                                    Text(s.rawValue).tag(s)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 105)
                            .help("Sort Homebrew packages by name, disk size, or install date")

                            Spacer()

                            Text("\(model.filteredBrewPackages.count) pkgs")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                        .padding(10)

                        Divider()

                        List(model.filteredBrewPackages, selection: $model.selectedBrewInspectorPackageID) { pkg in
                            HStack(spacing: 9) {
                                Toggle("", isOn: Binding(
                                    get: { model.selectedBrewPackageIDs.contains(pkg.id) },
                                    set: { on in
                                        if on {
                                            model.selectedBrewPackageIDs.insert(pkg.id)
                                        } else {
                                            model.selectedBrewPackageIDs.remove(pkg.id)
                                        }
                                    }
                                ))
                                .labelsHidden()
                                .disabled(model.isLoadingBrew)

                                BrewPackageIcon(pkg: pkg, size: 28)

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 5) {
                                        Text(pkg.name)
                                            .font(type.rowTitle)
                                            .lineLimit(1)
                                        BadgePill(text: pkg.isCask ? "Cask" : "Formula", tint: pkg.isCask ? .orange : .blue)
                                        if pkg.isOutdated {
                                            BadgePill(text: "→ \(pkg.latestVersion ?? "update")", tint: .green)
                                        } else if !pkg.installedOnRequest {
                                            BadgePill(text: "Dep", tint: .secondary)
                                        }
                                    }
                                    if !pkg.descriptionText.isEmpty {
                                        Text(pkg.descriptionText)
                                            .font(type.footnote)
                                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                    }
                                }

                                Spacer(minLength: 4)

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(pkg.sizeBytes > 0 ? Formatting.byteString(pkg.sizeBytes) : "—")
                                        .font(type.subtitle.monospacedDigit())
                                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    Text(pkg.version)
                                        .font(type.footnote.monospacedDigit())
                                        .foregroundStyle(AppTheme.mutedText(colorScheme))
                                        .lineLimit(1)
                                }
                            }
                            .padding(.vertical, 2)
                            .tag(pkg.id)
                        }
                        .listStyle(.inset)
                    }
                    .frame(minWidth: 360, idealWidth: 430, maxWidth: 540)
                    .searchable(text: $model.brewSearchText, prompt: "Filter Homebrew apps or descriptions")

                    // Right: Details inspector
                    Group {
                        if let pkg = model.selectedBrewInspectorPackage {
                            BrewPackageInspectorView(pkg: pkg, model: model)
                        } else {
                            ContentUnavailableView(
                                "Select a Homebrew Package",
                                systemImage: "mug",
                                description: Text("Choose a cask or formula on the left to inspect its dependencies, installed paths, caveats, and Zap rules.")
                            )
                        }
                    }
                    .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
                }
            }

            Divider()
            HStack(spacing: 10) {
                Text("\(model.selectedBrewPackageIDs.count) of \(model.filteredBrewPackages.count) selected · \(Formatting.byteString(model.selectedBrewBytes))")
                    .font(type.body)
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    .lineLimit(1)
                Spacer()
                Button("Select All") {
                    model.selectedBrewPackageIDs = Set(model.filteredBrewPackages.map(\.id))
                }
                .buttonStyle(.bordered)
                .fixedSize()
                .disabled(model.filteredBrewPackages.isEmpty || model.selectedBrewPackageIDs.count == model.filteredBrewPackages.count || model.isLoadingBrew)

                Button("Select None") {
                    model.selectedBrewPackageIDs.removeAll()
                }
                .buttonStyle(.bordered)
                .fixedSize()
                .disabled(model.selectedBrewPackageIDs.isEmpty || model.isLoadingBrew)

                if !model.selectedBrewOutdatedPackages.isEmpty {
                    Button("Upgrade Selected (\(model.selectedBrewOutdatedPackages.count))") {
                        Task { await model.upgradeSelectedBrewPackages() }
                    }
                    .buttonStyle(.borderedProminent)
                    .fixedSize()
                    .disabled(model.isLoadingBrew)
                }

                Button("Uninstall Selected (\(model.selectedBrewPackageIDs.count))", role: .destructive) {
                    confirmBatchUninstall = true
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .fixedSize()
                .disabled(model.selectedBrewPackageIDs.isEmpty || model.isLoadingBrew)
                .help("Uninstall all checked Homebrew packages and casks")
            }
            .padding(14)
        }
        .sheet(isPresented: $model.showUnusedBrewDepsSheet) {
            UnusedBrewDepsSheet(model: model)
        }
        .confirmationDialog(
            "Uninstall \(model.selectedBrewPackageIDs.count) Homebrew package(s) (\(Formatting.byteString(model.selectedBrewBytes)))?",
            isPresented: $confirmBatchUninstall,
            titleVisibility: .visible
        ) {
            Button("Uninstall Selected", role: .destructive) {
                Task { await model.uninstallSelectedBrewPackages() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Runs `brew uninstall` on all checked formulae and casks. Formulae removed via Homebrew are uninstalled directly (not moved to macOS Trash).")
        }
        .task {
            if model.brewPackages.isEmpty {
                await model.loadBrewPackages()
            }
        }
    }
}

private struct BrewPackageIcon: View {
    let pkg: BrewPackage
    let size: CGFloat

    var body: some View {
        if let appURL = pkg.linkedAppURL, FileManager.default.fileExists(atPath: appURL.path) {
            AppIconImage(bundleURL: appURL, size: size)
        } else {
            Image(systemName: pkg.isCask ? "shippingbox.fill" : "terminal.fill")
                .font(.system(size: round(size * 0.48), weight: .semibold))
                .foregroundStyle(pkg.isCask ? .orange : .blue)
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: round(size * 0.22), style: .continuous)
                        .fill((pkg.isCask ? Color.orange : Color.blue).opacity(0.14))
                )
        }
    }
}

private struct BrewPackageInspectorView: View {
    let pkg: BrewPackage
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var confirmUninstall = false
    @State private var confirmZap = false

    private var homepageURL: URL? {
        guard let raw = pkg.homepage,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }
        return url
    }

    private var primaryRevealURL: URL? {
        if let appURL = pkg.linkedAppURL, FileManager.default.fileExists(atPath: appURL.path) {
            return appURL
        }
        return pkg.installPaths.first.map { URL(fileURLWithPath: $0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack(alignment: .center, spacing: 14) {
                BrewPackageIcon(pkg: pkg, size: 52)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(pkg.displayName)
                            .font(.title2.weight(.semibold))
                            .lineLimit(1)
                        Text(pkg.version)
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                        if pkg.isOutdated, let latest = pkg.latestVersion {
                            BadgePill(text: "→ \(latest)", tint: .green)
                        }
                    }

                    if pkg.displayName.lowercased() != pkg.name.lowercased() {
                        Text(pkg.name)
                            .font(type.subtitle.monospaced())
                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    }

                    HStack(spacing: 6) {
                        BadgePill(text: pkg.isCask ? "Cask" : "Formula", tint: pkg.isCask ? .orange : .blue)
                        if !pkg.tap.isEmpty {
                            BadgePill(text: pkg.tap, tint: .secondary)
                        }
                        BadgePill(
                            text: pkg.installedOnRequest ? "Installed by You" : "Dependency",
                            tint: pkg.installedOnRequest ? .teal : .gray
                        )
                        if pkg.autoUpdates {
                            BadgePill(text: "Auto-Updates", tint: .purple)
                        }
                        if pkg.isDeprecated {
                            BadgePill(text: "Deprecated", tint: .red)
                        }
                    }

                    HStack(spacing: 14) {
                        HStack(spacing: 4) {
                            Text("Installed:")
                                .foregroundStyle(AppTheme.mutedText(colorScheme))
                            Text(pkg.installedDate.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "Unknown")
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        }
                        HStack(spacing: 4) {
                            Text("Disk Size:")
                                .foregroundStyle(AppTheme.mutedText(colorScheme))
                            Text(pkg.sizeBytes > 0 ? Formatting.byteString(pkg.sizeBytes) : "—")
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .monospacedDigit()
                        }
                        if let license = pkg.license, !license.isEmpty {
                            HStack(spacing: 4) {
                                Text("License:")
                                    .foregroundStyle(AppTheme.mutedText(colorScheme))
                                Text(license)
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                            }
                        }
                    }
                    .font(type.footnote)
                    .padding(.top, 1)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 6) {
                    HStack(spacing: 6) {
                        Button {
                            let targetURL = primaryRevealURL ?? URL(fileURLWithPath: "/opt/homebrew")
                            let ctx = AIAdvisorItemContext.build(
                                kind: .relatedAppArtifact,
                                displayName: pkg.displayName,
                                url: targetURL,
                                sizeBytes: pkg.sizeBytes,
                                isDirectory: true,
                                ownerOrToolHint: "Homebrew \(pkg.isCask ? "Cask" : "Formula") (\(pkg.name)) · \(pkg.tap)"
                            )
                            model.askAIAdvisor(context: ctx)
                        } label: {
                            Label("Ask AI", systemImage: "sparkles")
                                .foregroundStyle(.purple)
                        }
                        .help("Ask AI Advisor about \(pkg.displayName)")

                        if let revealURL = primaryRevealURL {
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([revealURL])
                            } label: {
                                Label("Finder", systemImage: "folder")
                            }
                            .help("Reveal in Finder")
                        }
                    }

                    HStack(spacing: 6) {
                        if let homepageURL {
                            Button {
                                NSWorkspace.shared.open(homepageURL)
                            } label: {
                                Label("Homepage", systemImage: "arrow.up.right.square")
                            }
                            .controlSize(.small)
                            .help(homepageURL.absoluteString)
                        }
                        if pkg.linkedAppPath != nil {
                            Button {
                                model.revealCaskInApplications(pkg)
                            } label: {
                                Label("Applications", systemImage: "square.grid.2x2")
                            }
                            .controlSize(.small)
                            .help("Open \(pkg.displayName) in the Applications tab to inspect Library files")
                        }
                    }
                }
            }
            .padding(16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Description
                    inspectorCard(title: "About") {
                        Text(pkg.descriptionText.isEmpty ? "No description provided by Homebrew." : pkg.descriptionText)
                            .font(type.body)
                            .foregroundStyle(pkg.descriptionText.isEmpty ? .secondary : .primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    // Dependents warning
                    if !pkg.dependents.isEmpty {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .padding(.top, 1)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Required by \(pkg.dependents.count) installed package(s)")
                                    .font(type.body.weight(.semibold))
                                Text("Uninstalling \(pkg.name) may break the package(s) listed below.")
                                    .font(type.footnote)
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                dependencyChips(pkg.dependents)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.orange.opacity(0.10)))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.orange.opacity(0.28), lineWidth: 1))
                    }

                    // Dependencies
                    if !pkg.dependencies.isEmpty {
                        inspectorCard(title: "Dependencies (\(pkg.dependencies.count))") {
                            dependencyChips(pkg.dependencies)
                        }
                    }

                    // Caveats
                    if let caveats = pkg.caveats, !caveats.isEmpty {
                        inspectorCard(title: "Caveats") {
                            Text(caveats)
                                .font(type.monoDetail)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    // Install paths
                    if !pkg.installPaths.isEmpty {
                        inspectorCard(title: "Installed Locations") {
                            VStack(alignment: .leading, spacing: 6) {
                                ForEach(pkg.installPaths, id: \.self) { path in
                                    HStack(spacing: 8) {
                                        Text(path)
                                            .font(type.monoDetail)
                                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                            .textSelection(.enabled)
                                        Spacer()
                                        Button {
                                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                                        } label: {
                                            Image(systemName: "magnifyingglass.circle")
                                        }
                                        .buttonStyle(.borderless)
                                        .help("Reveal in Finder")
                                    }
                                }
                            }
                        }
                    }

                    // Zap targets
                    if pkg.isCask && !pkg.zapTargets.isEmpty {
                        inspectorCard(title: "Cask Zap Targets — Settings & User Data (\(pkg.zapTargets.count))") {
                            VStack(alignment: .leading, spacing: 5) {
                                Text("Removed only if you click Uninstall & Zap below. Standard Uninstall leaves these files untouched.")
                                    .font(type.footnote)
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    .padding(.bottom, 2)
                                ForEach(pkg.zapTargets, id: \.self) { target in
                                    Text(target)
                                        .font(type.monoDetail)
                                        .foregroundStyle(AppTheme.mutedText(colorScheme))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }

            Divider()

            // Action bar
            HStack(spacing: 10) {
                if pkg.isOutdated {
                    Button {
                        Task { await model.upgradeBrewPackage(pkg) }
                    } label: {
                        Label("Upgrade to \(pkg.latestVersion ?? "Latest")", systemImage: "arrow.up.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isLoadingBrew)
                }

                Spacer()

                Button("Uninstall", role: .destructive) {
                    if !pkg.dependents.isEmpty {
                        confirmUninstall = true
                    } else {
                        Task { await model.uninstallBrewPackage(pkg) }
                    }
                }
                .buttonStyle(.bordered)
                .disabled(model.isLoadingBrew)
                .help("Run standard `brew uninstall` (keeps app preferences/data for casks)")

                if pkg.isCask {
                    Button(role: .destructive) {
                        confirmZap = true
                    } label: {
                        Label("Uninstall & Zap…", systemImage: "bolt.shield.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                    .disabled(model.isLoadingBrew)
                    .help("Run `brew uninstall --cask --zap` to remove the app AND its Homebrew-declared settings and data")
                }
            }
            .padding(14)
        }
        .confirmationDialog(
            "Uninstall \(pkg.name) even though \(pkg.dependents.count) package(s) depend on it?",
            isPresented: $confirmUninstall,
            titleVisibility: .visible
        ) {
            Button("Uninstall Anyway", role: .destructive) {
                Task { await model.uninstallBrewPackage(pkg) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Required by: \(pkg.dependents.joined(separator: ", ")).")
        }
        .confirmationDialog(
            "Permanently uninstall & zap \(pkg.displayName)?",
            isPresented: $confirmZap,
            titleVisibility: .visible
        ) {
            Button("Uninstall & Zap", role: .destructive) {
                Task { await model.zapBrewCask(pkg) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(pkg.zapTargets.isEmpty
                 ? "Runs `brew uninstall --cask --zap \(pkg.name)`. Any declared app settings or support data are deleted directly by Homebrew and cannot be restored from Undo History."
                 : "Runs `brew uninstall --cask --zap \(pkg.name)`, removing the app and \(pkg.zapTargets.count) settings/data target(s). These are deleted directly by Homebrew and cannot be restored from Undo History.")
        }
    }

    private func inspectorCard<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(type.cardTitle)
                .foregroundStyle(AppTheme.secondaryText(colorScheme))
            content()
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(AppTheme.cardBackground(colorScheme)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(AppTheme.cardBorder(colorScheme), lineWidth: 1))
    }

    private func dependencyChips(_ names: [String]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(names, id: \.self) { dep in
                    let shortName = dep.split(separator: "/").last.map(String.init) ?? dep
                    let match = model.brewPackages.first { $0.name == dep || $0.name == shortName }
                    Button {
                        if let match {
                            model.selectedBrewInspectorPackageID = match.id
                        }
                    } label: {
                        Text(shortName)
                            .font(type.footnote.weight(.medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(match != nil ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.12)))
                            .foregroundStyle(match != nil ? Color.accentColor : AppTheme.secondaryText(colorScheme))
                    }
                    .buttonStyle(.plain)
                    .help(match != nil ? "Inspect \(match!.name)" : "\(dep) (not currently listed)")
                }
            }
        }
    }
}

private struct UnusedBrewDepsSheet: View {
    @Bindable var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appTypography) private var type

    private var totalBytes: Int64 {
        let nameSet = Set(model.unusedBrewDependencyNames)
        return model.brewPackages
            .filter { !$0.isCask && nameSet.contains($0.name) }
            .reduce(0) { $0 + $1.sizeBytes }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "leaf.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Unused Homebrew Dependencies")
                        .font(.title3.weight(.semibold))
                    Text("Preview of `brew autoremove` — formulae installed only as dependencies that nothing needs anymore.")
                        .font(type.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            Divider()

            if model.unusedBrewDependencyNames.isEmpty {
                ContentUnavailableView(
                    "All Clean",
                    systemImage: "checkmark.circle.fill",
                    description: Text("No unused dependency formulae were found.")
                )
                .frame(maxWidth: .infinity, minHeight: 160)
            } else {
                List(model.unusedBrewDependencyNames, id: \.self) { name in
                    let pkg = model.brewPackages.first(where: { !$0.isCask && $0.name == name })
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(type.rowTitle)
                            if let desc = pkg?.descriptionText, !desc.isEmpty {
                                Text(desc).font(type.footnote).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        Text(pkg.flatMap { $0.sizeBytes > 0 ? Formatting.byteString($0.sizeBytes) : nil } ?? "—")
                            .font(type.subtitle.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                .listStyle(.inset)
                .frame(minHeight: 160, maxHeight: 280)
            }

            Divider()

            HStack {
                if !model.unusedBrewDependencyNames.isEmpty {
                    Text("\(model.unusedBrewDependencyNames.count) formula(e) · ~\(Formatting.byteString(totalBytes))")
                        .font(type.body)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                if !model.unusedBrewDependencyNames.isEmpty {
                    Button("Remove Unused Dependencies", role: .destructive) {
                        Task { await model.removeUnusedBrewDependencies() }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
            }
        }
        .padding(20)
        .frame(width: 540)
        .environment(\.appTypography, model.typography)
    }
}

struct UndoHistoryView: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Trash & Restore Ledger",
                subtitle: "Every batch moved to Trash by macintize is logged here so you can restore files to their original paths.",
                helpText: "Batches remain restorable as long as the files have not been emptied from your macOS Trash."
            )
            Divider()

            if model.undoLedger.isEmpty {
                ContentUnavailableView(
                    "Undo History Is Empty",
                    systemImage: "arrow.uturn.backward.circle",
                    description: Text("Items moved to Trash by macintize appear here so you can restore an entire batch in one click.")
                )
            } else {
                List(model.undoLedger) { batch in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(batch.label).font(type.rowTitle)
                            Text("\(batch.items.count) item(s) · \(Formatting.byteString(batch.totalBytes)) · \(batch.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(type.subtitle)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        }
                        Spacer()
                        Button("Restore Batch") {
                            Task { await model.restoreBatch(batch) }
                        }
                        .buttonStyle(.borderedProminent)
                        .help("Move all items in this batch back to their original locations")
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }
        }
        .onAppear {
            model.reloadUndoLedger()
        }
    }
}

struct StatisticsView: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var confirmClear = false

    private var summary: SavingsSummary { model.savingsSummary }

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Summary & Space Savings",
                subtitle: "Tracks disk space freed across app uninstalls, orphan sweeps, developer caches, and Universal binary thinning.",
                helpText: "Stored locally in ~/Library/Application Support/com.margun.macintize/savings-history.json."
            ) {
                Button("Clear History", role: .destructive) {
                    confirmClear = true
                }
                .disabled(model.savingsEvents.isEmpty)
                .help("Delete all recorded historical savings entries")
            }
            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 12)], spacing: 12) {
                        StatSummaryCard(title: "Today", value: Formatting.byteString(summary.todayBytes), subtitle: "Session: \(Formatting.byteString(model.sessionBytesSaved))")
                        StatSummaryCard(title: "Last 7 Days", value: Formatting.byteString(summary.weekBytes), subtitle: "Rolling week")
                        StatSummaryCard(title: "Last 30 Days", value: Formatting.byteString(summary.monthBytes), subtitle: "Rolling month")
                        StatSummaryCard(title: "All Time", value: Formatting.byteString(summary.allTimeBytes), subtitle: "\(summary.totalEvents) action(s)")
                    }

                    if !summary.byKind.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("By Category")
                                .font(type.sectionTitle)
                            ForEach(SavingsEventKind.allCases, id: \.self) { kind in
                                if let bytes = summary.byKind[kind], bytes > 0 {
                                    HStack {
                                        Text(kind.rawValue)
                                            .font(type.body)
                                        Spacer()
                                        Text(Formatting.byteString(bytes))
                                            .font(type.body.monospacedDigit())
                                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    }
                                    .padding(.vertical, 4)
                                    Divider()
                                }
                            }
                        }
                        .padding(14)
                        .background(AppTheme.cardBackground(colorScheme))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(AppTheme.cardBorder(colorScheme), lineWidth: 1)
                        )
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Recent Activity")
                            .font(type.sectionTitle)
                        if model.savingsEvents.isEmpty {
                            Text("No cleanups recorded yet. Uninstall an app, clean caches, or thin a Universal binary to start tracking.")
                                .font(type.body)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        } else {
                            ForEach(model.savingsEvents.prefix(50)) { event in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(event.label)
                                            .font(type.rowTitle)
                                        Text("\(event.kind.rawValue) · \(event.itemCount) item(s) · \(event.timestamp.formatted(date: .abbreviated, time: .shortened))")
                                            .font(type.subtitle)
                                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    }
                                    Spacer()
                                    Text(Formatting.byteString(event.bytesSaved))
                                        .font(type.body.monospacedDigit())
                                        .foregroundStyle(.green)
                                }
                                .padding(.vertical, 4)
                                Divider()
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .onAppear {
            model.reloadSavingsHistory()
        }
        .confirmationDialog("Clear all cleaning statistics?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) {
                model.clearSavingsHistory()
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct StatSummaryCard: View {
    let title: String
    let value: String
    let subtitle: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(type.cardTitle)
                .foregroundStyle(AppTheme.secondaryText(colorScheme))
            Text(value)
                .font(type.cardValue)
                .monospacedDigit()
            Text(subtitle)
                .font(type.footnote)
                .foregroundStyle(AppTheme.mutedText(colorScheme))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AppTheme.cardBackground(colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(AppTheme.cardBorder(colorScheme), lineWidth: 1)
        )
    }
}

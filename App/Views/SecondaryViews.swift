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
                helpText: "Orphaned Files checks Application Support, Caches, Containers, Preferences, Saved Application State, HTTPStorages, and LaunchAgents for reverse-DNS entries with no matching installed app."
            ) {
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
                            Text(item.inferredIdentifier)
                                .font(type.rowTitle)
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

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Launch Agents & Daemons",
                subtitle: "Inspects background services in ~/Library/LaunchAgents, /Library/LaunchAgents, and /Library/LaunchDaemons.",
                helpText: "Background plists marked 'Missing Binary' point to an executable that no longer exists on disk and can usually be safely unloaded and trashed."
            ) {
                HStack(spacing: 8) {
                    Toggle("Missing target only", isOn: $model.showBrokenServicesOnly)
                        .help("Show only launch plists whose target executable path no longer exists on disk.")
                    HelpInfoButton(text: "Filters the list to broken background services left behind by deleted apps.")
                }
                Button("Refresh") {
                    Task { await model.scanLaunchServices() }
                }
                .disabled(model.isScanningServices)
                .help("Re-scan LaunchAgents and LaunchDaemons")
            }
            Divider()

            if model.isScanningServices {
                ProgressView("Scanning LaunchAgents and LaunchDaemons…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.filteredLaunchServices) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.label).font(type.rowTitle)
                                BadgePill(text: item.domain.rawValue, tint: .secondary)
                                if item.isExecutableMissing {
                                    BadgePill(text: "Missing Binary", tint: .red)
                                } else if item.isLoaded {
                                    BadgePill(text: "Loaded", tint: .green)
                                }
                            }
                            Text(item.executablePath ?? item.plistURL.path)
                                .font(type.subtitle)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button {
                            let ctx = AIAdvisorItemContext.build(
                                kind: .launchService,
                                displayName: item.label,
                                url: item.plistURL,
                                sizeBytes: 0,
                                isDirectory: false,
                                ownerOrToolHint: "\(item.domain.rawValue)\(item.executablePath.map { " → \($0)" } ?? "")"
                            )
                            model.askAIAdvisor(context: ctx)
                        } label: {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.purple)
                        }
                        .buttonStyle(.borderless)
                        .help("Ask AI Advisor what this background service does")

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([item.plistURL])
                        } label: {
                            Image(systemName: "magnifyingglass.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Reveal plist in Finder")

                        Button("Remove", role: .destructive) {
                            Task { await model.removeLaunchService(item) }
                        }
                        .help("Boot out this service via launchctl and move its plist to Trash")
                    }
                    .padding(.vertical, 2)
                }
                .listStyle(.inset)
            }
        }
        .task {
            if model.launchServices.isEmpty {
                await model.scanLaunchServices()
            }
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
                subtitle: "Manage installed formulae and casks with disk usage, batch upgrade or uninstall selected packages, clean caches, or schedule daily updates.",
                helpText: "Uses your local Homebrew installation directly (`brew info --json=v2 --installed`) without shell interpolation. Sizes measure Cellar folders for formulae and Caskroom + installed .app bundles for casks."
            ) {
                HStack(spacing: 12) {
                    Toggle("Outdated only", isOn: $model.brewOutdatedOnly)
                        .help("Show only Homebrew packages that have a newer version available.")
                    Toggle("Daily Auto-Update Agent", isOn: Binding(
                        get: { model.brewAutoUpdateEnabled },
                        set: { on in Task { await model.toggleBrewAutoUpdate(on) } }
                    ))
                    .help("Installs a user LaunchAgent (com.margun.macintize.brew-autoupdate) to run `brew upgrade` daily at 09:00 and log to ~/Library/Logs/macintize/brew-autoupdate.log.")
                }

                Button("Cleanup") {
                    Task { await model.runBrewCleanup() }
                }
                .disabled(model.isLoadingBrew)
                .help("Run `brew cleanup --prune=all` to remove old downloads and versions")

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
                List(model.filteredBrewPackages) { pkg in
                    HStack(spacing: 10) {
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

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(pkg.name).font(type.rowTitle)
                                BadgePill(text: pkg.isCask ? "Cask" : "Formula", tint: pkg.isCask ? .orange : .blue)
                                if pkg.isOutdated {
                                    BadgePill(text: "→ \(pkg.latestVersion ?? "update")", tint: .green)
                                }
                            }
                            if !pkg.descriptionText.isEmpty {
                                Text(pkg.descriptionText)
                                    .font(type.subtitle)
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                        Text(pkg.sizeBytes > 0 ? Formatting.byteString(pkg.sizeBytes) : "—")
                            .font(type.subtitle.monospacedDigit())
                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                            .frame(minWidth: 72, alignment: .trailing)
                        Text(pkg.version)
                            .font(type.subtitle.monospacedDigit())
                            .foregroundStyle(AppTheme.mutedText(colorScheme))
                            .lineLimit(1)
                            .frame(minWidth: 68, alignment: .trailing)
                        if pkg.isOutdated {
                            Button("Upgrade") {
                                Task { await model.upgradeBrewPackage(pkg) }
                            }
                            .disabled(model.isLoadingBrew)
                            .help("Upgrade \(pkg.name) via Homebrew")
                        }
                        Button("Uninstall", role: .destructive) {
                            Task { await model.uninstallBrewPackage(pkg) }
                        }
                        .disabled(model.isLoadingBrew)
                        .help("Uninstall \(pkg.name) via Homebrew")
                    }
                }
                .listStyle(.inset)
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

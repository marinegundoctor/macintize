import AppKit
import MacintizeCore
import SwiftUI

struct OrphansView: View {
    @Bindable var model: AppViewModel
    @State private var confirmTrash = false

    private var selectedBytes: Int64 {
        model.orphans.filter { model.selectedOrphanIDs.contains($0.id) }.reduce(0) { $0 + $1.sizeBytes }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Orphaned Library Files")
                        .font(.headline)
                    Text("Compares user Library folders against all installed system and user apps before listing leftovers.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Scan Now") {
                    Task { await model.scanOrphans() }
                }
                .disabled(model.isScanningOrphans)
            }
            .padding(16)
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
                                .fontWeight(.medium)
                            Text("\(item.category.rawValue) · \(item.url.path)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Text(Formatting.byteString(item.sizeBytes))
                            .monospacedDigit()
                    }
                }
                .listStyle(.inset)
            }

            Divider()
            HStack {
                Text("\(model.selectedOrphanIDs.count) selected · \(Formatting.byteString(selectedBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                    confirmTrash = true
                } label: {
                    Label("Move Selected to Trash", systemImage: "trash")
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(model.selectedOrphanIDs.isEmpty)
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

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading) {
                    Text("Universal Binary Thinner")
                        .font(.headline)
                    Text("Streams out unused architecture slices and keeps \(MachOThinner.nativeArchitecture().displayName) only.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Ad-hoc re-sign after thinning", isOn: $model.resignAfterThin)
            }
            .padding(16)
            Divider()

            if model.universalApps.isEmpty {
                ContentUnavailableView(
                    "No Universal Apps Found",
                    systemImage: "cpu",
                    description: Text("All scanned applications are already single-architecture.")
                )
            } else {
                List(model.universalApps) { app in
                    HStack(spacing: 12) {
                        AppIconImage(bundleURL: app.bundleURL, size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.name).fontWeight(.medium)
                            if let report = model.thinnerReports[app.id] {
                                Text("\(report.dryRun ? "Estimated savings" : "Saved"): \(Formatting.byteString(report.bytesSaved)) (\(report.thinnedBinaryCount) binary(s))")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                            } else {
                                Text(Formatting.byteString(app.sizeBytes))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button("Dry Run") {
                            Task { await model.dryRunThin(app) }
                        }
                        .disabled(model.isThinning)
                        Button("Thin") {
                            Task { await model.thinApp(app) }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(model.isThinning)
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }
        }
    }
}

struct DevCachesView: View {
    @Bindable var model: AppViewModel

    private var selectedBytes: Int64 {
        model.devCaches.filter { model.selectedCacheIDs.contains($0.id) }.reduce(0) { $0 + $1.sizeBytes }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Developer Caches")
                    .font(.headline)
                Spacer()
                Button("Scan") {
                    Task { await model.scanDevCaches() }
                }
                .disabled(model.isScanningCaches)
            }
            .padding(16)
            Divider()

            if model.isScanningCaches {
                ProgressView("Measuring developer caches…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.devCaches.isEmpty {
                ContentUnavailableView("No Caches Found", systemImage: "hammer")
            } else {
                List(model.devCaches) { item in
                    HStack {
                        Toggle("", isOn: Binding(
                            get: { model.selectedCacheIDs.contains(item.id) },
                            set: { on in
                                if on { model.selectedCacheIDs.insert(item.id) } else { model.selectedCacheIDs.remove(item.id) }
                            }
                        ))
                        .labelsHidden()
                        VStack(alignment: .leading) {
                            Text("\(item.tool) — \(item.name)").fontWeight(.medium)
                            Text(item.url.path).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer()
                        Text(Formatting.byteString(item.sizeBytes)).monospacedDigit()
                    }
                }
                .listStyle(.inset)
            }

            Divider()
            HStack {
                Text("\(model.selectedCacheIDs.count) selected · \(Formatting.byteString(selectedBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Move Selected to Trash", role: .destructive) {
                    Task { await model.trashSelectedCaches() }
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .disabled(model.selectedCacheIDs.isEmpty)
            }
            .padding(14)
        }
        .task {
            if model.devCaches.isEmpty {
                await model.scanDevCaches()
            }
        }
    }
}

struct LaunchServicesView: View {
    @Bindable var model: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle("Missing target only", isOn: $model.showBrokenServicesOnly)
                Spacer()
                Button("Refresh") {
                    Task { await model.scanLaunchServices() }
                }
            }
            .padding(16)
            Divider()

            if model.isScanningServices {
                ProgressView("Scanning LaunchAgents and LaunchDaemons…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.filteredLaunchServices) { item in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(item.label).fontWeight(.medium)
                                BadgePill(text: item.domain.rawValue, tint: .secondary)
                                if item.isExecutableMissing {
                                    BadgePill(text: "Missing Binary", tint: .red)
                                } else if item.isLoaded {
                                    BadgePill(text: "Loaded", tint: .green)
                                }
                            }
                            Text(item.executablePath ?? item.plistURL.path)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                        Button("Remove", role: .destructive) {
                            Task { await model.removeLaunchService(item) }
                        }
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
    @State private var showSheet = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Third-Party Installer Receipts (pkgutil)")
                    .font(.headline)
                Spacer()
                Button("Refresh") {
                    Task { await model.scanReceipts() }
                }
            }
            .padding(16)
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
                            Text(receipt.packageID).fontWeight(.medium)
                            Text("Version \(receipt.version) · \(receipt.installLocation)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Files") {
                            Task {
                                await model.inspectReceipt(receipt)
                                showSheet = true
                            }
                        }
                        Button("Forget", role: .destructive) {
                            Task { await model.forgetReceipt(receipt) }
                        }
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

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle("Outdated only", isOn: $model.brewOutdatedOnly)
                Toggle("Daily Auto-Update Agent", isOn: Binding(
                    get: { model.brewAutoUpdateEnabled },
                    set: { on in Task { await model.toggleBrewAutoUpdate(on) } }
                ))
                Spacer()
                Button("Cleanup") {
                    Task { await model.runBrewCleanup() }
                }
                Button("Refresh") {
                    Task { await model.loadBrewPackages() }
                }
            }
            .padding(16)
            Divider()

            if HomebrewEngine.brewExecutable() == nil {
                ContentUnavailableView("Homebrew Not Detected", systemImage: "mug")
            } else if model.isLoadingBrew && model.brewPackages.isEmpty {
                ProgressView("Loading Homebrew packages…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(model.filteredBrewPackages) { pkg in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(pkg.name).fontWeight(.medium)
                                BadgePill(text: pkg.isCask ? "Cask" : "Formula", tint: pkg.isCask ? .orange : .blue)
                                if pkg.isOutdated {
                                    BadgePill(text: "→ \(pkg.latestVersion ?? "update")", tint: .green)
                                }
                            }
                            if !pkg.descriptionText.isEmpty {
                                Text(pkg.descriptionText).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer()
                        Text(pkg.version).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        if pkg.isOutdated {
                            Button("Upgrade") {
                                Task { await model.upgradeBrewPackage(pkg) }
                            }
                        }
                        Button("Uninstall", role: .destructive) {
                            Task { await model.uninstallBrewPackage(pkg) }
                        }
                    }
                }
                .listStyle(.inset)
            }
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

    var body: some View {
        Group {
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
                            Text(batch.label).fontWeight(.medium)
                            Text("\(batch.items.count) item(s) · \(Formatting.byteString(batch.totalBytes)) · \(batch.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Restore Batch") {
                            Task { await model.restoreBatch(batch) }
                        }
                        .buttonStyle(.borderedProminent)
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

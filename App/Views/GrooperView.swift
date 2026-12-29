import AppKit
import MacintizeCore
import SwiftUI

private extension SavedTabGroupColor {
    var swiftUIColor: Color {
        switch self {
        case .unspecified: return .secondary
        case .grey: return .gray
        case .blue: return .blue
        case .red: return .red
        case .yellow: return .yellow
        case .green: return .green
        case .pink: return .pink
        case .purple: return .purple
        case .cyan: return .cyan
        case .orange: return .orange
        }
    }
}

private enum GrooperPendingConfirmation: Identifiable {
    case deleteGroups(count: Int, tabCount: Int)
    case deleteTabs(count: Int)
    case dedupeIntra(scoped: Bool, count: Int)
    case dedupeCross(scoped: Bool, count: Int, strategy: GrooperCrossGroupKeepStrategy)
    case deleteBookmarks(count: Int)
    case removeEmptyFolders(count: Int)
    case restoreBackup(record: GrooperBackupRecord, scope: GrooperBackupScope)
    case deleteBackup(record: GrooperBackupRecord)

    var id: String {
        switch self {
        case .deleteGroups(let c, let t): return "dg-\(c)-\(t)"
        case .deleteTabs(let c): return "dt-\(c)"
        case .dedupeIntra(let s, let c): return "di-\(s)-\(c)"
        case .dedupeCross(let s, let c, let st): return "dc-\(s)-\(c)-\(st.rawValue)"
        case .deleteBookmarks(let c): return "db-\(c)"
        case .removeEmptyFolders(let c): return "ef-\(c)"
        case .restoreBackup(let r, let sc): return "rb-\(r.id)-\(sc.rawValue)"
        case .deleteBackup(let r): return "dlb-\(r.id)"
        }
    }

    var title: String {
        switch self {
        case .deleteGroups(let c, let t):
            return "Delete \(c) saved tab group(s) (\(t) tab(s))?"
        case .deleteTabs(let c):
            return "Delete \(c) selected tab(s)?"
        case .dedupeIntra(let scoped, let c):
            return "Remove \(c) duplicate tab(s) within \(scoped ? "selected groups" : "all groups")?"
        case .dedupeCross(let scoped, let c, _):
            return "Remove \(c) duplicate tab(s) across \(scoped ? "selected groups" : "all groups")?"
        case .deleteBookmarks(let c):
            return "Delete \(c) selected bookmark item(s)?"
        case .removeEmptyFolders(let c):
            return "Remove \(c) empty bookmark folder(s)?"
        case .restoreBackup(let r, let scope):
            return "Restore \(scope.rawValue) from \(r.createdAt.formatted(date: .abbreviated, time: .shortened))?"
        case .deleteBackup:
            return "Delete this backup snapshot?"
        }
    }

    var message: String {
        switch self {
        case .deleteGroups, .deleteTabs, .dedupeIntra:
            return "An automatic timestamped backup is created first. Deletions write proper Chrome Sync tombstones into Sync Data/LevelDB so they propagate cleanly."
        case .dedupeCross(_, _, let strategy):
            return "Strategy: \(strategy.rawValue). An automatic timestamped backup is created first so you can undo anytime in Backups."
        case .deleteBookmarks, .removeEmptyFolders:
            return "An automatic timestamped backup is created first, and the Chromium Bookmarks MD5 checksum is recomputed atomically."
        case .restoreBackup(let r, _):
            return "A pre-restore safety backup of your current \(r.browserName) — \(r.profileDisplayName) profile will be saved before restoring."
        case .deleteBackup(let r):
            return "Deletes the local snapshot folder for \(r.browserName) — \(r.profileDisplayName) (\(Formatting.byteString(r.sizeBytes)))."
        }
    }

    var confirmButtonTitle: String {
        switch self {
        case .restoreBackup: return "Restore Backup"
        case .dedupeIntra, .dedupeCross: return "Remove Duplicates"
        default: return "Delete"
        }
    }

    var isDestructive: Bool {
        if case .restoreBackup = self { return false }
        return true
    }
}

struct GrooperView: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    @State private var confirmation: GrooperPendingConfirmation?
    @State private var blockedBrowserAlert: ChromiumBrowserKind?
    @State private var editingBookmark: GrooperBookmarkItem?
    @State private var editBookmarkName = ""
    @State private var editBookmarkURL = ""
    @State private var showMoveBookmarksSheet = false
    @State private var moveDestinationFolderID = ""

    private var isSelectedBrowserRunning: Bool {
        guard let profile = model.selectedGrooperProfile, profile.browser != .custom else { return false }
        return profile.isBrowserRunning
    }

    private func runIfBrowserClosed(for browser: ChromiumBrowserKind, action: () -> Void) {
        if browser == .custom {
            action()
            return
        }
        let stillRunning = model.refreshGrooperRunningState(for: browser)
        if stillRunning {
            blockedBrowserAlert = browser
        } else {
            action()
        }
    }

    private func runIfSelectedBrowserClosed(action: () -> Void) {
        guard let profile = model.selectedGrooperProfile else { return }
        runIfBrowserClosed(for: profile.browser, action: action)
    }

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Grooper — Browser Tab Groups & Bookmarks",
                subtitle: "Inspect, deduplicate, and bulk-manage Chromium Saved Tab Groups (LevelDB) and Bookmarks with automatic backups.",
                helpText: "Because Chrome and Chromium-based browsers do not expose Saved Tab Groups to extensions, Grooper reads and writes Sync Data/LevelDB directly (with proper Chrome Sync tombstones). Reading works anytime; editing requires the browser to be closed first and always creates a timestamped backup beforehand."
            ) {
                HStack(spacing: 8) {
                    Button {
                        Task { await model.createManualGrooperBackup() }
                    } label: {
                        Label("Backup Now", systemImage: "archivebox")
                    }
                    .disabled(model.selectedGrooperProfile == nil || model.isMutatingGrooper)
                    .help("Save a full timestamped backup of this profile's Tab Groups LevelDB and Bookmarks")

                    Button("Custom Folder…") {
                        chooseCustomProfileFolder()
                    }
                    .help("Open any Chromium profile folder or Sync Data/LevelDB folder")

                    Button("Refresh") {
                        Task { await model.refreshGrooperProfiles() }
                    }
                    .disabled(model.isLoadingGrooper || model.isMutatingGrooper)
                }
            }

            Divider()
            profileAndTabsBar
            Divider()

            if model.isLoadingGrooper && model.grooperProfiles.isEmpty {
                ProgressView("Discovering Chromium browser profiles…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.grooperProfiles.isEmpty {
                ContentUnavailableView(
                    "No Chromium Profiles Found",
                    systemImage: "square.stack.3d.up.slash",
                    description: Text("Install a Chromium-based browser (Chrome, Brave, Edge, Arc, Comet, Vivaldi) or click Custom Folder… to open a profile directory.")
                )
            } else {
                switch model.grooperSubTab {
                case .tabGroups:
                    tabGroupsWorkspace
                case .bookmarks:
                    bookmarksWorkspace
                case .backups:
                    backupsWorkspace
                }
            }
        }
        .task {
            if model.grooperProfiles.isEmpty {
                await model.refreshGrooperProfiles()
            } else {
                model.refreshGrooperRunningState()
                await model.loadSelectedGrooperProfileData()
            }
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didLaunchApplicationNotification)) { _ in
            model.refreshGrooperRunningState()
        }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didTerminateApplicationNotification)) { _ in
            model.refreshGrooperRunningState()
        }
        .alert(
            blockedBrowserAlert.map { "\($0.displayName) Is Currently Running" } ?? "Browser Running",
            isPresented: Binding(
                get: { blockedBrowserAlert != nil },
                set: { if !$0 { blockedBrowserAlert = nil } }
            )
        ) {
            if let browser = blockedBrowserAlert {
                Button("Quit \(browser.displayName)") {
                    blockedBrowserAlert = nil
                    Task { await model.quitSelectedGrooperBrowser(browser) }
                }
            }
            Button("Cancel", role: .cancel) {
                blockedBrowserAlert = nil
            }
        } message: {
            if let browser = blockedBrowserAlert {
                Text("Grooper cannot safely edit Saved Tab Groups, Bookmarks, or restore backups while \(browser.displayName) is open because Chromium locks Sync Data/LevelDB and caches data in memory.\n\nQuit \(browser.displayName) first, then try again.")
            }
        }
        .confirmationDialog(
            confirmation?.title ?? "",
            isPresented: Binding(
                get: { confirmation != nil },
                set: { if !$0 { confirmation = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let pending = confirmation {
                Button(pending.confirmButtonTitle, role: pending.isDestructive ? .destructive : nil) {
                    let action = pending
                    confirmation = nil
                    executeConfirmation(action)
                }
            }
            Button("Cancel", role: .cancel) {
                confirmation = nil
            }
        } message: {
            Text(confirmation?.message ?? "")
        }
        .sheet(item: $editingBookmark) { item in
            editBookmarkSheet(for: item)
        }
        .sheet(isPresented: $showMoveBookmarksSheet) {
            moveBookmarksSheet
        }
    }

    // MARK: - Profile Selector & Sub-Tab Bar

    private var profileAndTabsBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Text("Profile:")
                    .font(type.subtitle.weight(.medium))
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))

                Picker("Browser Profile", selection: Binding(
                    get: { model.selectedGrooperProfileID ?? "" },
                    set: { newID in
                        if let prof = model.grooperProfiles.first(where: { $0.id == newID }) {
                            Task { await model.selectGrooperProfile(prof) }
                        }
                    }
                )) {
                    ForEach(model.grooperProfiles) { profile in
                        Text(profile.fullLabel).tag(profile.id)
                    }
                }
                .labelsHidden()
                .frame(minWidth: 165, idealWidth: 230, maxWidth: 280)

                if let profile = model.selectedGrooperProfile {
                    if profile.browser == .custom {
                        BadgePill(text: "Custom Folder", tint: .blue)
                            .fixedSize()
                    } else if !profile.isBrowserInstalled {
                        BadgePill(text: "App Not Installed · Leftover Data", tint: .secondary)
                            .fixedSize()
                    } else if profile.isBrowserRunning {
                        HStack(spacing: 6) {
                            BadgePill(text: "\(profile.browser.displayName) Running · Read-Only", tint: .orange)
                                .fixedSize()
                            Button("Quit \(profile.browser.displayName)") {
                                Task { await model.quitSelectedGrooperBrowser(profile.browser) }
                            }
                            .controlSize(.small)
                            .buttonStyle(.bordered)
                            .fixedSize()
                        }
                    } else {
                        BadgePill(text: "\(profile.browser.displayName) Closed · Ready to Edit", tint: .green)
                            .fixedSize()
                    }
                }

                Spacer(minLength: 8)

                if model.hiddenUninstalledGrooperProfileCount > 0 || model.showUninstalledGrooperProfiles {
                    Toggle("Uninstalled leftovers (\(model.hiddenUninstalledGrooperProfileCount))", isOn: Binding(
                        get: { model.showUninstalledGrooperProfiles },
                        set: { show in
                            model.showUninstalledGrooperProfiles = show
                            Task { await model.refreshGrooperProfiles() }
                        }
                    ))
                    .font(type.footnote)
                    .fixedSize()
                    .help("Show leftover profile folders from Chromium browsers that are no longer installed on this Mac.")
                }

                if model.isMutatingGrooper {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("Saving…")
                            .font(type.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            HStack {
                Picker("Section", selection: $model.grooperSubTab) {
                    Text("Saved Tab Groups (\(model.grooperTabGroups.count))")
                        .tag(GrooperSubTab.tabGroups)
                    Text("Bookmarks (\(model.grooperBookmarksSnapshot.items.count))")
                        .tag(GrooperSubTab.bookmarks)
                    Text("Backups (\(model.grooperBackups.count))")
                        .tag(GrooperSubTab.backups)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 540)

                Spacer()

                if model.grooperSubTab == .tabGroups || model.grooperSubTab == .bookmarks {
                    Picker("URL Matching", selection: Binding(
                        get: { model.grooperURLMatchMode },
                        set: { newMode in
                            model.grooperURLMatchMode = newMode
                            model.recomputeGrooperDuplicates()
                        }
                    )) {
                        ForEach(GrooperURLMatchMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .controlSize(.small)
                    .fixedSize()
                    .help("Normalized ignores trailing slashes, host casing, and #fragments when detecting duplicate URLs.")
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.primary.opacity(0.025))
    }

    // MARK: - Sub-Tab 1: Saved Tab Groups

    private var tabGroupsWorkspace: some View {
        Group {
            if model.selectedGrooperProfile?.hasLevelDB == false {
                ContentUnavailableView(
                    "No Sync Data/LevelDB Found",
                    systemImage: "tray",
                    description: Text("This profile does not have a Chromium Sync Data/LevelDB folder. Try another profile or switch to the Bookmarks tab.")
                )
            } else if model.isLoadingGrooper && model.grooperTabGroups.isEmpty {
                ProgressView("Reading Saved Tab Groups from LevelDB…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.grooperTabGroups.isEmpty {
                ContentUnavailableView(
                    "No Saved Tab Groups",
                    systemImage: "square.stack.3d.up",
                    description: Text("No active saved tab groups were found in this profile's Sync Data/LevelDB.")
                )
            } else {
                HSplitView {
                    tabGroupsListPane
                        .frame(minWidth: 360, idealWidth: 420, maxWidth: 520, maxHeight: .infinity)

                    tabGroupDetailPane
                        .frame(minWidth: 470, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var tabGroupsListPane: some View {
        let filtered = model.filteredGrooperTabGroups
        let analysis = model.grooperDuplicateAnalysis
        let selectedIntraCount = model.intraGroupDuplicateTabIDs(scopedToSelectedGroups: true).count
        let allIntraCount = model.intraGroupDuplicateTabIDs(scopedToSelectedGroups: false).count
        let selectedCrossCount = model.crossGroupDuplicateTabIDs(scopedToSelectedGroups: true).count
        let allCrossCount = model.crossGroupDuplicateTabIDs(scopedToSelectedGroups: false).count

        return VStack(spacing: 0) {
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField("Search group name, tab title, or URL…", text: $model.grooperTabGroupSearchText)
                        .textFieldStyle(.plain)
                        .font(type.body)
                    if !model.grooperTabGroupSearchText.isEmpty {
                        Button { model.grooperTabGroupSearchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))

                HStack(spacing: 6) {
                    Picker("Filter", selection: $model.grooperTabGroupFilter) {
                        ForEach(GrooperTabGroupFilter.allCases) { f in
                            Text(f.rawValue).tag(f)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)

                    Spacer()

                    Text("\(filtered.count) of \(model.grooperTabGroups.count)")
                        .font(type.footnote)
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        .monospacedDigit()
                }

                HStack(spacing: 6) {
                    Button("Select All") {
                        model.selectedGrooperGroupIDs.formUnion(filtered.map(\.guid))
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                    .fixedSize()

                    Button("None") {
                        model.selectedGrooperGroupIDs.removeAll()
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                    .fixedSize()
                    .disabled(model.selectedGrooperGroupIDs.isEmpty)

                    Button("Dupes (\(analysis.redundantDuplicateGroupIDs.count))") {
                        model.selectedGrooperGroupIDs = analysis.redundantDuplicateGroupIDs
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                    .fixedSize()
                    .disabled(analysis.redundantDuplicateGroupIDs.isEmpty)
                    .help("Select redundant duplicate groups while keeping the largest/newest copy of each cluster")

                    Button("Empty (\(analysis.emptyGroupIDs.count))") {
                        model.selectedGrooperGroupIDs = analysis.emptyGroupIDs
                    }
                    .controlSize(.small)
                    .buttonStyle(.bordered)
                    .fixedSize()
                    .disabled(analysis.emptyGroupIDs.isEmpty)

                    Spacer(minLength: 0)
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.02))

            Divider()

            List(filtered) { group in
                let isChecked = model.selectedGrooperGroupIDs.contains(group.guid)
                let isInspected = model.inspectedGrooperGroup?.guid == group.guid
                let isDupGroup = analysis.duplicateGroupIDs.contains(group.guid)
                let intraCount = group.tabs.filter { analysis.intraGroupDuplicateTabIDs.contains($0.guid) }.count
                let crossCount = analysis.crossGroupDuplicateTabIDsByGroup[group.guid]?.count ?? 0

                HStack(spacing: 8) {
                    Toggle("", isOn: Binding(
                        get: { isChecked },
                        set: { checked in
                            if checked {
                                model.selectedGrooperGroupIDs.insert(group.guid)
                            } else {
                                model.selectedGrooperGroupIDs.remove(group.guid)
                            }
                        }
                    ))
                    .labelsHidden()

                    Circle()
                        .fill(group.color.swiftUIColor)
                        .frame(width: 10, height: 10)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(group.displayTitle)
                                .font(type.rowTitle)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Text("\(group.tabs.count)")
                                .font(type.footnote.weight(.semibold))
                                .monospacedDigit()
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                        }
                        HStack(spacing: 4) {
                            if isDupGroup {
                                BadgePill(text: "Duplicate Group", tint: .orange)
                            }
                            if intraCount > 0 {
                                BadgePill(text: "\(intraCount) Intra", tint: .red)
                            }
                            if crossCount > 0 {
                                BadgePill(text: "\(crossCount) Shared", tint: .blue)
                            }
                            if group.tabs.isEmpty {
                                BadgePill(text: "Empty", tint: .secondary)
                            }
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.inspectedGrooperGroupID = group.guid
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(isInspected ? Color.accentColor.opacity(0.15) : Color.clear)
                )
                .listRowInsets(EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6))
                .listRowSeparator(.hidden)
            }
            .listStyle(.plain)

            Divider()

            // Bottom Batch Action Bar
            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Menu("Dedupe Within…") {
                        Button("Selected Groups (\(selectedIntraCount) extra tabs)") {
                            runIfSelectedBrowserClosed {
                                confirmation = .dedupeIntra(scoped: true, count: selectedIntraCount)
                            }
                        }
                        .disabled(model.selectedGrooperGroupIDs.isEmpty || selectedIntraCount == 0)

                        Button("All Groups (\(allIntraCount) extra tabs)") {
                            runIfSelectedBrowserClosed {
                                confirmation = .dedupeIntra(scoped: false, count: allIntraCount)
                            }
                        }
                        .disabled(allIntraCount == 0)
                    }
                    .controlSize(.small)
                    .fixedSize()
                    .disabled(model.isMutatingGrooper)
                    .help("Removes duplicate URLs inside the same group while keeping cross-group tabs untouched.")

                    Menu("Dedupe Across…") {
                        Picker("Keep Strategy", selection: $model.grooperCrossGroupKeepStrategy) {
                            ForEach(GrooperCrossGroupKeepStrategy.allCases) { st in
                                Text(st.rawValue).tag(st)
                            }
                        }
                        Divider()
                        Button("Selected Groups Only (\(selectedCrossCount) extra tabs)") {
                            runIfSelectedBrowserClosed {
                                confirmation = .dedupeCross(scoped: true, count: selectedCrossCount, strategy: model.grooperCrossGroupKeepStrategy)
                            }
                        }
                        .disabled(model.selectedGrooperGroupIDs.count < 2 || selectedCrossCount == 0)

                        Button("All Groups (\(allCrossCount) extra tabs)") {
                            runIfSelectedBrowserClosed {
                                confirmation = .dedupeCross(scoped: false, count: allCrossCount, strategy: model.grooperCrossGroupKeepStrategy)
                            }
                        }
                        .disabled(allCrossCount == 0)
                    }
                    .controlSize(.small)
                    .fixedSize()
                    .disabled(model.isMutatingGrooper)
                    .help("Optionally removes tabs shared across multiple groups using your chosen keep strategy.")

                    Spacer(minLength: 4)

                    Button(role: isSelectedBrowserRunning ? nil : .destructive) {
                        runIfSelectedBrowserClosed {
                            let tabCount = model.grooperTabGroups
                                .filter { model.selectedGrooperGroupIDs.contains($0.guid) }
                                .reduce(0) { $0 + $1.tabs.count }
                            confirmation = .deleteGroups(count: model.selectedGrooperGroupIDs.count, tabCount: tabCount)
                        }
                    } label: {
                        Label(
                            "Delete (\(model.selectedGrooperGroupIDs.count))",
                            systemImage: isSelectedBrowserRunning ? "lock.fill" : "trash"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(isSelectedBrowserRunning ? .orange : .red)
                    .controlSize(.small)
                    .fixedSize()
                    .disabled(model.isMutatingGrooper || model.selectedGrooperGroupIDs.isEmpty)
                    .help(isSelectedBrowserRunning ? "Browser is running — click for details" : "Delete selected saved tab groups (creates automatic backup first)")
                }
            }
            .padding(10)
            .background(Color.primary.opacity(0.02))
        }
    }

    private var tabGroupDetailPane: some View {
        let analysis = model.grooperDuplicateAnalysis
        guard let group = model.inspectedGrooperGroup else {
            return AnyView(
                ContentUnavailableView(
                    "Select a Tab Group",
                    systemImage: "square.stack.3d.up",
                    description: Text("Click any group on the left to inspect its tabs and duplicates.")
                )
            )
        }

        let intraInGroup = group.tabs.filter { analysis.intraGroupDuplicateTabIDs.contains($0.guid) }
        let selectedTabsInGroup = group.tabs.filter { model.selectedGrooperTabIDs.contains($0.guid) }
        let peerClusterNames = analysis.duplicateGroupClusters
            .first(where: { $0.contains(group.guid) })?
            .filter { $0 != group.guid }
            .compactMap { id in model.grooperTabGroups.first(where: { $0.guid == id })?.displayTitle } ?? []

        return AnyView(
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(group.color.swiftUIColor)
                            .frame(width: 14, height: 14)
                        Text(group.displayTitle)
                            .font(.system(size: round(17 * model.typography.step.scale), weight: .semibold))
                            .textSelection(.enabled)
                        BadgePill(text: "\(group.tabs.count) tab(s)", tint: .secondary)
                        BadgePill(text: group.hasSyncMetadata ? "Sync Tombstone Ready" : "Local Only", tint: group.hasSyncMetadata ? .green : .secondary)
                        Spacer()
                    }

                    if let updated = group.updatedAt ?? group.createdAt {
                        Text("Last updated \(updated.formatted(date: .abbreviated, time: .shortened))")
                            .font(type.footnote)
                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    }

                    if !peerClusterNames.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.on.doc")
                                .foregroundStyle(.orange)
                            Text("Duplicate group match with: \(peerClusterNames.joined(separator: ", "))")
                                .font(type.footnote)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.12)))
                    }

                    HStack(spacing: 6) {
                        Button("Select All Tabs") {
                            model.selectedGrooperTabIDs.formUnion(group.tabs.map(\.guid))
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                        .fixedSize()
                        .disabled(group.tabs.isEmpty)

                        Button("Select Intra Dupes (\(intraInGroup.count))") {
                            model.selectedGrooperTabIDs.formUnion(intraInGroup.map(\.guid))
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                        .fixedSize()
                        .disabled(intraInGroup.isEmpty)

                        Button("Clear") {
                            model.selectedGrooperTabIDs.subtract(group.tabs.map(\.guid))
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                        .fixedSize()
                        .disabled(selectedTabsInGroup.isEmpty)

                        Spacer(minLength: 4)

                        Button(role: isSelectedBrowserRunning ? nil : .destructive) {
                            runIfSelectedBrowserClosed {
                                confirmation = .deleteTabs(count: model.selectedGrooperTabIDs.count)
                            }
                        } label: {
                            Label(
                                "Delete Selected Tabs (\(model.selectedGrooperTabIDs.count))",
                                systemImage: isSelectedBrowserRunning ? "lock.fill" : "trash"
                            )
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(isSelectedBrowserRunning ? .orange : .red)
                        .controlSize(.small)
                        .fixedSize()
                        .disabled(model.isMutatingGrooper || model.selectedGrooperTabIDs.isEmpty)
                        .help(isSelectedBrowserRunning ? "Browser is running — click for details" : "Delete selected tabs (creates automatic backup first)")
                    }
                }
                .padding(12)
                .background(Color.primary.opacity(0.02))

                Divider()

                if group.tabs.isEmpty {
                    ContentUnavailableView(
                        "Empty Group",
                        systemImage: "rectangle.stack",
                        description: Text("This saved tab group has no tabs.")
                    )
                } else {
                    List(group.tabs) { tab in
                        let isChecked = model.selectedGrooperTabIDs.contains(tab.guid)
                        let isIntra = analysis.intraGroupDuplicateTabIDs.contains(tab.guid)
                        let otherGroups = analysis.tabOtherGroupNames[tab.guid] ?? []

                        HStack(spacing: 8) {
                            Toggle("", isOn: Binding(
                                get: { isChecked },
                                set: { checked in
                                    if checked {
                                        model.selectedGrooperTabIDs.insert(tab.guid)
                                    } else {
                                        model.selectedGrooperTabIDs.remove(tab.guid)
                                    }
                                }
                            ))
                            .labelsHidden()

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(tab.displayTitle)
                                        .font(type.rowTitle)
                                        .lineLimit(1)
                                    if isIntra {
                                        BadgePill(text: "Dup in Group", tint: .red)
                                    }
                                    if !otherGroups.isEmpty {
                                        BadgePill(text: "Also in: \(otherGroups.prefix(2).joined(separator: ", "))", tint: .blue)
                                    }
                                }
                                Text(tab.url)
                                    .font(type.footnote)
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer()

                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(tab.url, forType: .string)
                                model.setStatus("Copied URL to clipboard.", section: .grooper)
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                            .help("Copy URL")

                            if let url = URL(string: tab.url), url.scheme?.hasPrefix("http") == true {
                                Button {
                                    NSWorkspace.shared.open(url)
                                } label: {
                                    Image(systemName: "arrow.up.right.square")
                                        .font(.caption)
                                }
                                .buttonStyle(.borderless)
                                .help("Open URL in default browser")
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .listStyle(.inset)
                }
            }
        )
    }

    // MARK: - Sub-Tab 2: Bookmarks

    private var bookmarksWorkspace: some View {
        let snap = model.grooperBookmarksSnapshot
        let filtered = model.filteredGrooperBookmarks

        return Group {
            if model.selectedGrooperProfile?.hasBookmarks == false {
                ContentUnavailableView(
                    "No Bookmarks File Found",
                    systemImage: "bookmark.slash",
                    description: Text("This profile does not have a Chromium Bookmarks JSON file.")
                )
            } else {
                HSplitView {
                    // Left Folder / Smart Filter Pane
                    List {
                        Section("Views") {
                            ForEach(GrooperBookmarkFilter.allCases) { f in
                                let badgeCount: Int = {
                                    switch f {
                                    case .all: return snap.items.count
                                    case .bookmarkBar: return snap.items.filter { $0.rootKey == "bookmark_bar" }.count
                                    case .other: return snap.items.filter { $0.rootKey == "other" }.count
                                    case .synced: return snap.items.filter { $0.rootKey == "synced" }.count
                                    case .duplicates: return snap.duplicateBookmarkIDs.count
                                    case .emptyFolders: return snap.emptyFolderIDs.count
                                    }
                                }()
                                Button {
                                    model.grooperBookmarkFolderFilterID = nil
                                    model.grooperBookmarkFilter = f
                                } label: {
                                    HStack {
                                        Text(f.rawValue).font(type.body)
                                        Spacer()
                                        Text("\(badgeCount)")
                                            .font(type.footnote)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                    .padding(.vertical, 2)
                                    .padding(.horizontal, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(model.grooperBookmarkFolderFilterID == nil && model.grooperBookmarkFilter == f ? Color.accentColor.opacity(0.16) : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Section("Folders") {
                            ForEach(snap.folders) { folder in
                                Button {
                                    model.grooperBookmarkFolderFilterID = folder.id
                                } label: {
                                    HStack {
                                        Image(systemName: folder.isEmptyFolder ? "folder" : "folder.fill")
                                            .foregroundStyle(folder.isEmptyFolder ? .orange : .blue)
                                            .font(.caption)
                                        Text(folder.folderPath)
                                            .font(type.subtitle)
                                            .lineLimit(1)
                                            .truncationMode(.head)
                                        Spacer()
                                        Text("\(folder.childCount)")
                                            .font(type.footnote)
                                            .foregroundStyle(.secondary)
                                            .monospacedDigit()
                                    }
                                    .padding(.vertical, 2)
                                    .padding(.horizontal, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6)
                                            .fill(model.grooperBookmarkFolderFilterID == folder.id ? Color.accentColor.opacity(0.16) : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .listStyle(.sidebar)
                    .frame(minWidth: 230, idealWidth: 260, maxWidth: 340, maxHeight: .infinity)

                    // Right Bookmark Items Pane
                    VStack(spacing: 0) {
                        VStack(spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "magnifyingglass")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                TextField("Search bookmark title, URL, or folder…", text: $model.grooperBookmarkSearchText)
                                    .textFieldStyle(.plain)
                                    .font(type.body)
                                if !model.grooperBookmarkSearchText.isEmpty {
                                    Button { model.grooperBookmarkSearchText = "" } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(0.06)))

                            HStack(spacing: 6) {
                                Button("Select All") {
                                    model.selectedGrooperBookmarkIDs.formUnion(filtered.map(\.id))
                                }
                                .controlSize(.small)
                                .buttonStyle(.bordered)

                                Button("None") {
                                    model.selectedGrooperBookmarkIDs.removeAll()
                                }
                                .controlSize(.small)
                                .buttonStyle(.bordered)
                                .disabled(model.selectedGrooperBookmarkIDs.isEmpty)

                                Button("Select Dupes Keep First (\(snap.redundantDuplicateBookmarkIDs.count))") {
                                    model.selectedGrooperBookmarkIDs = snap.redundantDuplicateBookmarkIDs
                                }
                                .controlSize(.small)
                                .buttonStyle(.bordered)
                                .disabled(snap.redundantDuplicateBookmarkIDs.isEmpty)

                                Spacer()
                                Text("\(filtered.count) item(s)")
                                    .font(type.footnote)
                                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                    .monospacedDigit()
                            }
                        }
                        .padding(10)
                        .background(Color.primary.opacity(0.02))

                        Divider()

                        if filtered.isEmpty {
                            ContentUnavailableView(
                                "No Matching Bookmarks",
                                systemImage: "bookmark",
                                description: Text("Try clearing the search box or switching to All Bookmarks.")
                            )
                        } else {
                            List(filtered) { item in
                                let isChecked = model.selectedGrooperBookmarkIDs.contains(item.id)
                                let isDup = snap.duplicateBookmarkIDs.contains(item.id)

                                HStack(spacing: 8) {
                                    Toggle("", isOn: Binding(
                                        get: { isChecked },
                                        set: { checked in
                                            if checked {
                                                model.selectedGrooperBookmarkIDs.insert(item.id)
                                            } else {
                                                model.selectedGrooperBookmarkIDs.remove(item.id)
                                            }
                                        }
                                    ))
                                    .labelsHidden()

                                    Image(systemName: item.kind == .folder ? "folder" : "bookmark")
                                        .foregroundStyle(item.kind == .folder ? .orange : .accentColor)
                                        .font(.caption)

                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 6) {
                                            Text(item.displayName)
                                                .font(type.rowTitle)
                                                .lineLimit(1)
                                            if isDup {
                                                BadgePill(text: "Duplicate", tint: .orange)
                                            }
                                            if item.isEmptyFolder {
                                                BadgePill(text: "Empty Folder", tint: .secondary)
                                            }
                                        }
                                        Text(item.url.map { "\(item.folderPath) · \($0)" } ?? item.folderPath)
                                            .font(type.footnote)
                                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }

                                    Spacer()

                                    Button("Edit") {
                                        runIfSelectedBrowserClosed {
                                            editingBookmark = item
                                            editBookmarkName = item.name
                                            editBookmarkURL = item.url ?? ""
                                        }
                                    }
                                    .buttonStyle(.borderless)
                                    .controlSize(.small)
                                    .disabled(model.isMutatingGrooper)

                                    if let urlStr = item.url, let url = URL(string: urlStr), url.scheme?.hasPrefix("http") == true {
                                        Button {
                                            NSWorkspace.shared.open(url)
                                        } label: {
                                            Image(systemName: "arrow.up.right.square")
                                                .font(.caption)
                                        }
                                        .buttonStyle(.borderless)
                                        .help("Open URL")
                                    }
                                }
                                .padding(.vertical, 3)
                            }
                            .listStyle(.inset)
                        }

                        Divider()

                        HStack(spacing: 8) {
                            Button("Move Selected…") {
                                runIfSelectedBrowserClosed {
                                    moveDestinationFolderID = snap.folders.first?.id ?? ""
                                    showMoveBookmarksSheet = true
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .fixedSize()
                            .disabled(model.isMutatingGrooper || model.selectedGrooperBookmarkIDs.isEmpty || snap.folders.isEmpty)

                            Button("Remove Empty Folders (\(snap.emptyFolderIDs.count))") {
                                runIfSelectedBrowserClosed {
                                    confirmation = .removeEmptyFolders(count: snap.emptyFolderIDs.count)
                                }
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .fixedSize()
                            .disabled(model.isMutatingGrooper || snap.emptyFolderIDs.isEmpty)

                            Spacer(minLength: 4)

                            Button(role: isSelectedBrowserRunning ? nil : .destructive) {
                                runIfSelectedBrowserClosed {
                                    confirmation = .deleteBookmarks(count: model.selectedGrooperBookmarkIDs.count)
                                }
                            } label: {
                                Label(
                                    "Delete (\(model.selectedGrooperBookmarkIDs.count))",
                                    systemImage: isSelectedBrowserRunning ? "lock.fill" : "trash"
                                )
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(isSelectedBrowserRunning ? .orange : .red)
                            .controlSize(.small)
                            .fixedSize()
                            .disabled(model.isMutatingGrooper || model.selectedGrooperBookmarkIDs.isEmpty)
                            .help(isSelectedBrowserRunning ? "Browser is running — click for details" : "Delete selected bookmarks (creates automatic backup first)")
                        }
                        .padding(10)
                        .background(Color.primary.opacity(0.02))
                    }
                    .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    // MARK: - Sub-Tab 3: Backups & Restore

    private var backupsWorkspace: some View {
        VStack(spacing: 0) {
            HStack {
                Toggle("Show backups across all profiles", isOn: Binding(
                    get: { model.showAllGrooperBackups },
                    set: { showAll in
                        model.showAllGrooperBackups = showAll
                        model.grooperBackups = GrooperEngine.listBackups(for: showAll ? nil : model.selectedGrooperProfile)
                    }
                ))
                .font(type.subtitle)

                Spacer()

                Button("Open Backups Folder") {
                    try? SystemPaths.ensurePrivateDirectory(at: SystemPaths.grooperBackupsDirectory)
                    NSWorkspace.shared.activateFileViewerSelecting([SystemPaths.grooperBackupsDirectory])
                }
                .controlSize(.small)
                .buttonStyle(.bordered)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.02))

            Divider()

            if model.grooperBackups.isEmpty {
                ContentUnavailableView(
                    "No Backups Yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Grooper automatically backs up your profile before every edit, or click Backup Now anytime.")
                )
            } else {
                List(model.grooperBackups) { record in
                    let isRunning = record.browser != .custom && GrooperEngine.isBrowserRunning(record.browser)
                    HStack(spacing: 12) {
                        Image(systemName: "archivebox.fill")
                            .font(.title3)
                            .foregroundStyle(.teal)
                            .frame(width: 30)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("\(record.browserName) — \(record.profileDisplayName)")
                                    .font(type.rowTitle)
                                BadgePill(text: record.reason, tint: record.reason == "manual" ? .blue : .secondary)
                            }
                            Text("\(record.createdAt.formatted(date: .abbreviated, time: .shortened)) · \(record.groupCount) group(s), \(record.tabCount) tab(s), \(record.bookmarkCount) bookmark(s) · \(Formatting.byteString(record.sizeBytes))")
                                .font(type.footnote)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .monospacedDigit()
                        }

                        Spacer()

                        Menu("Restore") {
                            if record.includesTabGroups && record.includesBookmarks {
                                Button("Restore Both") {
                                    runIfBrowserClosed(for: record.browser) {
                                        confirmation = .restoreBackup(record: record, scope: .both)
                                    }
                                }
                            }
                            if record.includesTabGroups {
                                Button("Restore Tab Groups Only") {
                                    runIfBrowserClosed(for: record.browser) {
                                        confirmation = .restoreBackup(record: record, scope: .tabGroupsOnly)
                                    }
                                }
                            }
                            if record.includesBookmarks {
                                Button("Restore Bookmarks Only") {
                                    runIfBrowserClosed(for: record.browser) {
                                        confirmation = .restoreBackup(record: record, scope: .bookmarksOnly)
                                    }
                                }
                            }
                        }
                        .controlSize(.small)
                        .disabled(model.isMutatingGrooper)
                        .help(isRunning ? "\(record.browserName) is running — click an option for details" : "Restore this snapshot (creates a safety backup first)")

                        Button {
                            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: record.backupDirectoryPath)])
                        } label: {
                            Image(systemName: "magnifyingglass.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Reveal backup snapshot in Finder")

                        Button(role: .destructive) {
                            confirmation = .deleteBackup(record: record)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .help("Delete this backup snapshot")
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.inset)
            }
        }
    }

    // MARK: - Sheets & Helpers

    private func editBookmarkSheet(for item: GrooperBookmarkItem) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(item.kind == .folder ? "Edit Bookmark Folder" : "Edit Bookmark")
                .font(.headline)

            TextField("Title", text: $editBookmarkName)
                .textFieldStyle(.roundedBorder)

            if item.kind == .url {
                TextField("URL", text: $editBookmarkURL)
                    .textFieldStyle(.roundedBorder)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { editingBookmark = nil }
                Button("Save") {
                    let id = item.id
                    let name = editBookmarkName
                    let url = item.kind == .url ? editBookmarkURL : nil
                    editingBookmark = nil
                    Task { await model.editGrooperBookmark(id: id, name: name, url: url) }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 440)
    }

    private var moveBookmarksSheet: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Move \(model.selectedGrooperBookmarkIDs.count) Bookmark(s)")
                .font(.headline)

            Picker("Destination Folder", selection: $moveDestinationFolderID) {
                ForEach(model.grooperBookmarksSnapshot.folders) { folder in
                    Text(folder.folderPath).tag(folder.id)
                }
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { showMoveBookmarksSheet = false }
                Button("Move") {
                    let dest = moveDestinationFolderID
                    showMoveBookmarksSheet = false
                    Task { await model.moveSelectedGrooperBookmarks(toFolderID: dest) }
                }
                .buttonStyle(.borderedProminent)
                .disabled(moveDestinationFolderID.isEmpty)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private func executeConfirmation(_ pending: GrooperPendingConfirmation) {
        switch pending {
        case .deleteGroups:
            Task { await model.deleteSelectedGrooperGroups() }
        case .deleteTabs:
            Task { await model.deleteSelectedGrooperTabs() }
        case .dedupeIntra(let scoped, _):
            Task { await model.deduplicateIntraGroupTabs(scopedToSelectedGroups: scoped) }
        case .dedupeCross(let scoped, _, _):
            Task { await model.deduplicateCrossGroupTabs(scopedToSelectedGroups: scoped) }
        case .deleteBookmarks:
            Task { await model.deleteSelectedGrooperBookmarks() }
        case .removeEmptyFolders:
            Task { await model.removeEmptyGrooperBookmarkFolders() }
        case .restoreBackup(let record, let scope):
            Task { await model.restoreGrooperBackup(record, scope: scope) }
        case .deleteBackup(let record):
            model.deleteGrooperBackup(record)
        }
    }

    private func chooseCustomProfileFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.message = "Select a Chromium profile folder (containing Sync Data/LevelDB or Bookmarks)."
        panel.prompt = "Open Profile"
        if panel.runModal() == .OK, let url = panel.url {
            Task { await model.addCustomGrooperProfile(url: url) }
        }
    }
}

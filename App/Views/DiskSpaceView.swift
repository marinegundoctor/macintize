import AppKit
import MacintizeCore
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

extension DiskFileCategory {
    var color: Color {
        switch self {
        case .applications: return Color(red: 0.20, green: 0.56, blue: 0.98)
        case .developer: return Color(red: 0.45, green: 0.38, blue: 0.96)
        case .videoAudio: return Color(red: 0.96, green: 0.52, blue: 0.16)
        case .images: return Color(red: 0.92, green: 0.28, blue: 0.56)
        case .archives: return Color(red: 0.92, green: 0.72, blue: 0.12)
        case .documents: return Color(red: 0.16, green: 0.74, blue: 0.56)
        case .cachesLogs: return Color(red: 0.14, green: 0.76, blue: 0.88)
        case .other: return Color(red: 0.46, green: 0.50, blue: 0.62)
        }
    }

    var systemImage: String {
        switch self {
        case .applications: return "app.badge"
        case .developer: return "hammer"
        case .videoAudio: return "film"
        case .images: return "photo"
        case .archives: return "archivebox"
        case .documents: return "doc.text"
        case .cachesLogs: return "clock.arrow.circlepath"
        case .other: return "doc"
        }
    }
}

private enum DiskFolderPalette {
    static let hues: [Color] = [
        Color(red: 0.16, green: 0.72, blue: 0.92), // Cyan
        Color(red: 0.94, green: 0.45, blue: 0.24), // Coral
        Color(red: 0.90, green: 0.72, blue: 0.14), // Gold
        Color(red: 0.22, green: 0.76, blue: 0.52), // Emerald
        Color(red: 0.54, green: 0.40, blue: 0.96), // Violet
        Color(red: 0.92, green: 0.30, blue: 0.58), // Rose
        Color(red: 0.24, green: 0.56, blue: 0.98), // Sky Blue
        Color(red: 0.64, green: 0.78, blue: 0.20), // Lime
        Color(red: 0.96, green: 0.58, blue: 0.18), // Amber
        Color(red: 0.30, green: 0.68, blue: 0.78), // Teal
    ]

    static func color(forBranchIndex index: Int) -> Color {
        hues[abs(index) % hues.count]
    }
}

struct DiskSpaceView: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var quickLookURL: URL?
    @State private var confirmTrash = false
    @State private var isDropTargeted = false

    private var activeVolume: DiskVolumeCapacity {
        model.diskScanResult?.volume ?? DiskSpaceScanner.volumeCapacity(for: model.diskScanTargetURL)
    }

    private var hoveredNode: DiskNode? {
        guard let hoveredID = model.diskHoveredNodeID, let focus = model.diskFocusNode else {
            return nil
        }
        return findNode(id: hoveredID, in: focus)
    }

    var body: some View {
        VStack(spacing: 0) {
            SectionHeaderView(
                title: "Disk Space Visualizer",
                subtitle: "Explore storage visually with interactive Sunburst rings, a cushion-shaded Squarified Treemap, and Top 50 largest files.",
                helpText: "Uses a fast multi-core POSIX scanner that deduplicates hardlinks, skips symlinks, mount boundaries, and remote CloudStorage mounts, and integrates directly with PathSafetyPolicy, Move to Trash, Undo History, and Summary savings tracking. Drag any folder onto this view to scan it."
            ) {
                HStack(spacing: 8) {
                    targetMenu
                    if model.isScanningDiskSpace {
                        Button("Stop", role: .cancel) {
                            model.cancelDiskScan()
                        }
                        .buttonStyle(.bordered)
                        .fixedSize()
                    } else {
                        Button(model.diskScanResult == nil ? "Scan Now" : "Rescan") {
                            model.startDiskScan()
                        }
                        .buttonStyle(.borderedProminent)
                        .fixedSize()
                    }
                }
            }

            Divider()

            volumeCapacityBar
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.025))

            Divider()

            if model.isScanningDiskSpace {
                scanningView
            } else if let result = model.diskScanResult, let focus = model.diskFocusNode {
                navigationBar(focus: focus)
                Divider()

                if model.diskVisualizerMode == .largestFiles {
                    largestFilesWorkspace(result: result)
                } else {
                    HSplitView {
                        leftVisualizationPane(focus: focus)
                            .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)

                        rightDetailListPane(focus: focus)
                            .frame(minWidth: 330, idealWidth: 380, maxWidth: 520, maxHeight: .infinity)
                    }
                }
            } else {
                emptyLaunchView
            }

            Divider()
            bottomActionFooter
        }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12)
                    .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                    .background(Color.accentColor.opacity(0.08))
                    .padding(10)
                    .overlay {
                        VStack(spacing: 8) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 38))
                                .foregroundStyle(Color.accentColor)
                            Text("Drop folder to visualize disk space")
                                .font(.headline)
                        }
                    }
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: [.fileURL], isTargeted: $isDropTargeted) { providers in
            handleDrop(providers)
        }
        .quickLookPreview($quickLookURL)
        .sheet(isPresented: $model.showCompressionOptionsSheet) {
            DiskCompressionOptionsSheet(model: model)
        }
        .confirmationDialog(
            "Move \(model.selectedDiskItems.count) item(s) (\(Formatting.byteString(model.selectedDiskTotalBytes))) to Trash?",
            isPresented: $confirmTrash
        ) {
            Button("Move to Trash", role: .destructive) {
                Task { await model.trashSelectedDiskItems() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Items will be moved into ~/.Trash and logged in Undo History so you can restore them later.")
        }
    }

    /// "1,231 local · 12 cloud-only" when cloud placeholders exist, else "1,243 files".
    static func fileCountText(for node: DiskNode) -> String {
        if node.cloudOnlyFileCount > 0 {
            return "\(node.localFileCount.formatted()) local · \(node.cloudOnlyFileCount.formatted()) cloud-only"
        }
        return "\(node.fileCount.formatted()) files"
    }

    private var targetMenu: some View {
        Menu {
            presetButton(title: "Home (~)", url: SystemPaths.homeDirectory, icon: "house")
            presetButton(title: "Applications (/Applications)", url: URL(fileURLWithPath: "/Applications", isDirectory: true), icon: "square.grid.2x2")
            presetButton(title: "User Library (~/Library)", url: SystemPaths.homeDirectory.appendingPathComponent("Library", isDirectory: true), icon: "books.vertical")
            presetButton(title: "Downloads (~/Downloads)", url: SystemPaths.homeDirectory.appendingPathComponent("Downloads", isDirectory: true), icon: "arrow.down.circle")
            presetButton(title: "Developer (~/Library/Developer)", url: SystemPaths.homeDirectory.appendingPathComponent("Library/Developer", isDirectory: true), icon: "hammer")
            presetButton(title: "Macintosh HD (/)", url: URL(fileURLWithPath: "/", isDirectory: true), icon: "internaldrive")
            Divider()
            Button {
                chooseFolder()
            } label: {
                Label("Choose Folder…", systemImage: "folder")
            }
        } label: {
            Label(targetDisplayName, systemImage: model.diskScanTargetURL.path == "/" ? "internaldrive" : "folder")
        }
        .fixedSize()
        .help("Select a preset folder or volume to visualize")
    }

    private var targetDisplayName: String {
        if model.diskScanTargetURL.path == "/" {
            return "Macintosh HD"
        }
        if model.diskScanTargetURL.path == PathSafetyPolicy.normalizePath(SystemPaths.homeDirectory.path) {
            return "Home"
        }
        return model.diskScanTargetURL.lastPathComponent
    }

    private func presetButton(title: String, url: URL, icon: String) -> some View {
        Button {
            model.startDiskScan(at: url)
        } label: {
            Label(title, systemImage: icon)
        }
        .disabled(!FileManager.default.fileExists(atPath: url.path))
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Scan Folder"
        panel.message = "Choose a folder or volume to analyze in Disk Space Visualizer."
        if panel.runModal() == .OK, let url = panel.url {
            model.startDiskScan(at: url)
        }
    }

    private var volumeCapacityBar: some View {
        let volume = activeVolume
        return HStack(spacing: 12) {
            Image(systemName: "internaldrive.fill")
                .foregroundStyle(.secondary)
            Text(volume.volumeName)
                .font(.caption.weight(.semibold))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: volume.usedFraction > 0.88 ? [.orange, .red] : [.blue, .indigo],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, geo.size.width * CGFloat(volume.usedFraction)))
                }
            }
            .frame(height: 8)
            .frame(maxWidth: 260)

            Text("\(Formatting.byteString(volume.usedBytes)) used · \(Formatting.byteString(volume.availableBytes)) available of \(Formatting.byteString(volume.totalBytes))")
                .font(.caption)
                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                .monospacedDigit()
                .lineLimit(1)

            Spacer()

            if let result = model.diskScanResult {
                Text("\(DiskSpaceView.fileCountText(for: result.root)) · \(String(format: "%.1fs", result.elapsedSeconds))")
                    .font(.caption)
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    .monospacedDigit()
            }
        }
    }

    private func navigationBar(focus: DiskNode) -> some View {
        HStack(spacing: 10) {
            if model.diskVisualizerMode != .largestFiles {
                Button {
                    model.navigateDiskUp()
                } label: {
                    Image(systemName: "arrow.up")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(model.diskBreadcrumbs.count <= 1)
                .help("Go up to parent folder")

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(model.diskBreadcrumbs.enumerated()), id: \.element.id) { idx, crumb in
                            if idx > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            Button(crumb.name) {
                                model.drillIntoDiskNode(crumb)
                            }
                            .buttonStyle(.plain)
                            .font(.caption.weight(idx == model.diskBreadcrumbs.count - 1 ? .semibold : .regular))
                            .foregroundStyle(idx == model.diskBreadcrumbs.count - 1 ? .primary : .secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(idx == model.diskBreadcrumbs.count - 1 ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.05))
                            )
                        }
                    }
                }
            } else {
                Label("Largest individual files in \(model.diskScanResult?.root.name ?? targetDisplayName)", systemImage: "doc.text.magnifyingglass")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            if model.diskVisualizerMode != .largestFiles {
                Picker("Color", selection: $model.diskColorScheme) {
                    ForEach(DiskColorScheme.allCases) { scheme in
                        Text(scheme.rawValue).tag(scheme)
                    }
                }
                .labelsHidden()
                .frame(width: 118)
                .help("Color tiles and rings by file type or by top-level folder")
            }

            Picker("", selection: $model.diskVisualizerMode) {
                ForEach(DiskVisualizerMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var scanningView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.3)
            Text("Scanning \(targetDisplayName)…")
                .font(.title3.weight(.semibold))
            if let progress = model.diskScanProgress {
                HStack(spacing: 18) {
                    Label("\(progress.scannedFiles.formatted()) files", systemImage: "doc")
                    Label("\(progress.scannedDirectories.formatted()) folders", systemImage: "folder")
                    Label(Formatting.byteString(progress.scannedBytes), systemImage: "internaldrive")
                }
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)

                Text(progress.currentPath)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: 560)
            }
            Button("Stop Scan", role: .cancel) {
                model.cancelDiskScan()
            }
            .buttonStyle(.bordered)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyLaunchView: some View {
        VStack(spacing: 22) {
            Image(systemName: "chart.pie.fill")
                .font(.system(size: 46))
                .foregroundStyle(Color.accentColor)
            VStack(spacing: 6) {
                Text("Visualize Your Disk Space")
                    .font(.title2.weight(.semibold))
                Text("Pick a starting location below or drag any folder onto this window to see what is taking up space.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 12)], spacing: 12) {
                quickLaunchCard(
                    title: "Home Folder",
                    subtitle: "~ (User files & Library)",
                    icon: "house.fill",
                    color: .blue,
                    url: SystemPaths.homeDirectory
                )
                quickLaunchCard(
                    title: "User Library",
                    subtitle: "Caches, Containers, Support",
                    icon: "books.vertical.fill",
                    color: .indigo,
                    url: SystemPaths.homeDirectory.appendingPathComponent("Library", isDirectory: true)
                )
                quickLaunchCard(
                    title: "Applications",
                    subtitle: "/Applications bundles",
                    icon: "square.grid.2x2.fill",
                    color: .orange,
                    url: URL(fileURLWithPath: "/Applications", isDirectory: true)
                )
                Button {
                    chooseFolder()
                } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "folder.badge.plus")
                            .font(.title2)
                            .foregroundStyle(.teal)
                        Text("Custom Folder…")
                            .font(.callout.weight(.semibold))
                        Text("Any folder or volume")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.10), lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: 740)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func quickLaunchCard(title: String, subtitle: String, icon: String, color: Color, url: URL) -> some View {
        Button {
            model.startDiskScan(at: url)
        } label: {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(color)
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.10), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func leftVisualizationPane(focus: DiskNode) -> some View {
        VStack(spacing: 0) {
            switch model.diskVisualizerMode {
            case .sunburst:
                SunburstChartView(
                    focusNode: focus,
                    canGoUp: model.diskBreadcrumbs.count > 1,
                    colorScheme: model.diskColorScheme,
                    hoveredNodeID: $model.diskHoveredNodeID,
                    onGoUp: { model.navigateDiskUp() },
                    onSelectNode: { node in
                        if node.isDirectory && !node.isAggregatedGroup {
                            model.drillIntoDiskNode(node)
                        } else if model.isDiskPathSelectable(node.path, isAggregated: node.isAggregatedGroup) {
                            model.toggleDiskSelection(path: node.path, sizeBytes: node.sizeBytes, isAggregated: node.isAggregatedGroup)
                        }
                    }
                )
                .padding(14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()
                chartLegendAndHoverStrip(focus: focus)

            case .treemap:
                TreemapChartView(
                    focusNode: focus,
                    colorScheme: model.diskColorScheme,
                    hoveredNodeID: $model.diskHoveredNodeID,
                    onSelectNode: { node in
                        if node.isDirectory && !node.isAggregatedGroup {
                            model.drillIntoDiskNode(node)
                        } else if model.isDiskPathSelectable(node.path, isAggregated: node.isAggregatedGroup) {
                            model.toggleDiskSelection(path: node.path, sizeBytes: node.sizeBytes, isAggregated: node.isAggregatedGroup)
                        }
                    }
                )
                .padding(10)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()
                chartLegendAndHoverStrip(focus: focus)

            case .largestFiles:
                EmptyView()
            }
        }
    }

    private func chartLegendAndHoverStrip(focus: DiskNode) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                if let hovered = hoveredNode {
                    Circle()
                        .fill(hovered.category.color)
                        .frame(width: 8, height: 8)
                    Text(hovered.name)
                        .font(.caption.weight(.semibold))
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text(hovered.isAggregatedGroup ? "Combined smaller entries" : hovered.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text(Formatting.byteString(hovered.sizeBytes))
                        .font(.caption.weight(.semibold).monospacedDigit())
                } else {
                    Text("Hover an arc or tile to inspect · Click any folder to drill down")
                        .font(.caption)
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    Spacer()
                    Text(DiskSpaceView.fileCountText(for: focus))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        .help("Cloud-only files (iCloud, OneDrive, etc.) are placeholders that use no local space. macintize never downloads them.")
                }
            }

            if model.diskColorScheme == .byCategory {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 138), spacing: 10, alignment: .leading)],
                    alignment: .leading,
                    spacing: 5
                ) {
                    ForEach(DiskFileCategory.allCases, id: \.self) { category in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(category.color)
                                .frame(width: 7, height: 7)
                            Text(category.rawValue)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 120), spacing: 10, alignment: .leading)],
                    alignment: .leading,
                    spacing: 5
                ) {
                    ForEach(Array(focus.children.prefix(8).enumerated()), id: \.element.id) { idx, child in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(DiskFolderPalette.color(forBranchIndex: idx))
                                .frame(width: 7, height: 7)
                            Text(child.name)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.primary.opacity(0.02))
    }

    private func rightDetailListPane(focus: DiskNode) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(focus.name)
                    .font(.callout.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(Formatting.byteString(focus.sizeBytes))
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.03))
            Divider()

            if focus.children.isEmpty {
                ContentUnavailableView(
                    "Folder is Empty",
                    systemImage: "folder",
                    description: Text("No local files were measured in this folder.")
                )
            } else {
                List(Array(focus.children.enumerated()), id: \.element.id) { idx, child in
                    let accentColor = model.diskColorScheme == .byFolder
                        ? DiskFolderPalette.color(forBranchIndex: idx)
                        : child.category.color
                    diskChildRow(child: child, parentTotal: max(1, focus.sizeBytes), accentColor: accentColor)
                        .onHover { hovering in
                            if hovering {
                                model.diskHoveredNodeID = child.id
                            } else if model.diskHoveredNodeID == child.id {
                                model.diskHoveredNodeID = nil
                            }
                        }
                }
                .listStyle(.inset)
            }
        }
    }

    private func diskChildRow(child: DiskNode, parentTotal: Int64, accentColor: Color) -> some View {
        let fraction = min(1.0, max(0.0, Double(child.sizeBytes) / Double(parentTotal)))
        let selectable = model.isDiskPathSelectable(child.path, isAggregated: child.isAggregatedGroup)
        let isDirectlySelected = model.selectedDiskItems[child.path] != nil
        let isCoveredByParent = !isDirectlySelected && model.isDiskPathSelectedOrCovered(child.path)
        let isHovered = model.diskHoveredNodeID == child.id

        return HStack(spacing: 8) {
            if selectable {
                Toggle("", isOn: Binding(
                    get: { isDirectlySelected || isCoveredByParent },
                    set: { _ in
                        model.toggleDiskSelection(path: child.path, sizeBytes: child.sizeBytes, isAggregated: child.isAggregatedGroup)
                    }
                ))
                .labelsHidden()
                .disabled(isCoveredByParent)
                .help(isCoveredByParent ? "Included because a parent folder is staged for Trash." : "Stage for Move to Trash")
            } else {
                Image(systemName: child.isAggregatedGroup ? "ellipsis.circle" : "lock.fill")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .frame(width: 18)
                    .help(child.isAggregatedGroup ? "Grouped smaller items; drill into specific files in Finder if needed." : "Protected system or root personal folder (drill inside to select individual files).")
            }

            Image(systemName: child.isAggregatedGroup ? "square.stack.3d.down.right" : (child.isDirectory ? (child.isPackage ? "shippingbox.fill" : "folder.fill") : child.category.systemImage))
                .font(.callout)
                .foregroundStyle(accentColor)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(child.name)
                        .font(.callout.weight(isHovered ? .semibold : .regular))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if child.isCloudOnlyFile {
                        BadgePill(text: "Cloud Only", tint: .cyan)
                            .fixedSize()
                            .help("Stored in the cloud (iCloud, OneDrive, etc.) and not downloaded to this Mac. Uses no local space; macintize never downloads it.")
                    } else if child.cloudOnlyFileCount > 0 && !child.isAggregatedGroup {
                        Label("\(child.cloudOnlyFileCount.formatted()) cloud-only", systemImage: "icloud")
                            .font(.caption2)
                            .foregroundStyle(.cyan)
                            .labelStyle(.titleAndIcon)
                            .fixedSize()
                            .help("\(child.cloudOnlyFileCount.formatted()) of the \(child.fileCount.formatted()) files in this folder are cloud-only placeholders that use no local space.")
                    }
                    Spacer(minLength: 4)
                    Text(child.isCloudOnlyFile ? "Cloud only" : Formatting.byteString(child.sizeBytes))
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(child.isCloudOnlyFile ? .secondary : .primary)
                }
                HStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(accentColor.opacity(0.85))
                                .frame(width: max(2, geo.size.width * CGFloat(fraction)))
                        }
                    }
                    .frame(height: 4)
                    Text(String(format: "%.1f%%", fraction * 100))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: 40, alignment: .trailing)
                }
            }

            if !child.isAggregatedGroup {
                HStack(spacing: 4) {
                    if child.isDirectory {
                        Button {
                            model.drillIntoDiskNode(child)
                        } label: {
                            Image(systemName: "chevron.right.circle")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .help("Drill into \(child.name)")
                    }
                    Button {
                        let ctx = AIAdvisorItemContext.build(
                            kind: .diskSpaceItem,
                            displayName: child.name,
                            url: child.url,
                            sizeBytes: child.sizeBytes,
                            isDirectory: child.isDirectory,
                            ownerOrToolHint: child.category.rawValue
                        )
                        model.askAIAdvisor(context: ctx)
                    } label: {
                        Image(systemName: "sparkles")
                            .font(.caption)
                            .foregroundStyle(.purple)
                    }
                    .buttonStyle(.borderless)
                    .help("Ask AI Advisor about \(child.name)")

                    Button {
                        quickLookURL = child.url
                    } label: {
                        Image(systemName: "eye")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .disabled(child.isCloudOnlyFile)
                    .help(child.isCloudOnlyFile ? "Quick Look is disabled for cloud-only files (it would download the file)." : "Quick Look preview")

                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([child.url])
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .help("Reveal in Finder")
                }
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill(isHovered ? Color.accentColor.opacity(0.12) : Color.clear)
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            if child.isDirectory && !child.isAggregatedGroup {
                model.drillIntoDiskNode(child)
            } else if !child.isAggregatedGroup && !child.isCloudOnlyFile {
                quickLookURL = child.url
            }
        }
        .contextMenu {
            if child.isDirectory && !child.isAggregatedGroup {
                Button("Drill Into Folder") { model.drillIntoDiskNode(child) }
            }
            if !child.isAggregatedGroup {
                Button("Ask AI Advisor") {
                    let ctx = AIAdvisorItemContext.build(
                        kind: .diskSpaceItem,
                        displayName: child.name,
                        url: child.url,
                        sizeBytes: child.sizeBytes,
                        isDirectory: child.isDirectory,
                        ownerOrToolHint: child.category.rawValue
                    )
                    model.askAIAdvisor(context: ctx)
                }
                Button("Quick Look") { quickLookURL = child.url }
                    .disabled(child.isCloudOnlyFile)
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([child.url]) }
                Divider()
                Menu("Compress") {
                    Button("Compress…") {
                        model.requestCompressDiskItem(
                            url: child.url,
                            name: child.name,
                            sizeBytes: child.sizeBytes,
                            isDirectory: child.isDirectory
                        )
                    }
                    .disabled(model.isCompressingDiskItem)

                    Button("Compress & Keep Original") {
                        model.requestCompressDiskItem(
                            url: child.url,
                            name: child.name,
                            sizeBytes: child.sizeBytes,
                            isDirectory: child.isDirectory,
                            forcedPostAction: .keepOriginal
                        )
                    }
                    .disabled(model.isCompressingDiskItem)

                    if selectable {
                        Button("Compress & Move Original to Trash") {
                            model.requestCompressDiskItem(
                                url: child.url,
                                name: child.name,
                                sizeBytes: child.sizeBytes,
                                isDirectory: child.isDirectory,
                                forcedPostAction: .trashOriginal
                            )
                        }
                        .disabled(model.isCompressingDiskItem)
                    }
                }
            }
            if selectable {
                Divider()
                Button(isDirectlySelected ? "Unstage from Trash" : "Stage for Trash") {
                    model.toggleDiskSelection(path: child.path, sizeBytes: child.sizeBytes, isAggregated: child.isAggregatedGroup)
                }
            }
        }
    }

    // MARK: - Top 50 Files Dedicated Workspace (List + File Inspector & Category Breakdown)

    private func filteredLargestFiles(in result: DiskScanResult) -> [DiskLargestFile] {
        var list = result.largestFiles
        if let cat = model.largestFilesCategoryFilter {
            list = list.filter { $0.category == cat }
        }
        let q = model.largestFilesSearchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter {
                $0.name.lowercased().contains(q) || $0.path.lowercased().contains(q)
            }
        }
        return list
    }

    private func largestFilesWorkspace(result: DiskScanResult) -> some View {
        let visibleFiles = filteredLargestFiles(in: result)
        let inspectedFile = visibleFiles.first(where: { $0.id == model.selectedLargestFileID }) ?? visibleFiles.first

        return HSplitView {
            VStack(spacing: 0) {
                // Filter bar: search + category chips
                HStack(spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("Filter filename or path…", text: $model.largestFilesSearchText)
                            .textFieldStyle(.plain)
                            .font(.callout)
                        if !model.largestFilesSearchText.isEmpty {
                            Button {
                                model.largestFilesSearchText = ""
                            } label: {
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
                    .frame(width: 210)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            categoryFilterChip(
                                title: "All (\(result.largestFiles.count))",
                                color: .accentColor,
                                isSelected: model.largestFilesCategoryFilter == nil
                            ) {
                                model.largestFilesCategoryFilter = nil
                            }
                            ForEach(DiskFileCategory.allCases, id: \.self) { category in
                                let count = result.largestFiles.filter { $0.category == category }.count
                                if count > 0 {
                                    categoryFilterChip(
                                        title: "\(category.rawValue) (\(count))",
                                        color: category.color,
                                        isSelected: model.largestFilesCategoryFilter == category
                                    ) {
                                        model.largestFilesCategoryFilter = (model.largestFilesCategoryFilter == category) ? nil : category
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.primary.opacity(0.02))

                Divider()

                if visibleFiles.isEmpty {
                    ContentUnavailableView(
                        "No Matching Files",
                        systemImage: "doc.text.magnifyingglass",
                        description: Text("Try clearing the search or category filter.")
                    )
                } else {
                    List(visibleFiles) { file in
                        let selectable = model.isDiskPathSelectable(file.path)
                        let isStaged = model.selectedDiskItems[file.path] != nil
                        let isCovered = !isStaged && model.isDiskPathSelectedOrCovered(file.path)
                        let isInspected = inspectedFile?.id == file.id

                        HStack(spacing: 10) {
                            if selectable {
                                Toggle("", isOn: Binding(
                                    get: { isStaged || isCovered },
                                    set: { _ in
                                        model.toggleDiskSelection(path: file.path, sizeBytes: file.sizeBytes)
                                    }
                                ))
                                .labelsHidden()
                                .disabled(isCovered)
                            } else {
                                Image(systemName: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                                    .frame(width: 18)
                                    .help("Protected system or sensitive personal path (blocked by PathSafetyPolicy).")
                            }

                            Image(systemName: file.category.systemImage)
                                .foregroundStyle(file.category.color)
                                .frame(width: 18)

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(file.name)
                                        .font(.callout.weight(.medium))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Text(file.category.rawValue)
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(file.category.color.opacity(0.16)))
                                        .foregroundStyle(file.category.color)
                                        .fixedSize()
                                }
                                Text(file.url.deletingLastPathComponent().path)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }

                            Spacer(minLength: 8)

                            Text(Formatting.byteString(file.sizeBytes))
                                .font(.callout.weight(.semibold).monospacedDigit())
                                .fixedSize()

                            Button {
                                quickLookURL = file.url
                            } label: {
                                Image(systemName: "eye")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                            .help("Quick Look preview")

                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([file.url])
                            } label: {
                                Image(systemName: "magnifyingglass")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                            .help("Reveal in Finder")
                        }
                        .padding(.vertical, 3)
                        .padding(.horizontal, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 6)
                                .fill(isInspected ? Color.accentColor.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                        .onTapGesture {
                            model.selectedLargestFileID = file.id
                        }
                        .onTapGesture(count: 2) {
                            quickLookURL = file.url
                        }
                        .contextMenu {
                            Button("Ask AI Advisor") {
                                let ctx = AIAdvisorItemContext.build(
                                    kind: .diskSpaceItem,
                                    displayName: file.name,
                                    url: file.url,
                                    sizeBytes: file.sizeBytes,
                                    isDirectory: false,
                                    ownerOrToolHint: file.category.rawValue,
                                    modifiedAt: file.modifiedAt
                                )
                                model.askAIAdvisor(context: ctx)
                            }
                            Button("Quick Look") { quickLookURL = file.url }
                            Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file.url]) }
                            Divider()
                            Menu("Compress") {
                                Button("Compress…") {
                                    model.requestCompressDiskItem(
                                        url: file.url,
                                        name: file.name,
                                        sizeBytes: file.sizeBytes,
                                        isDirectory: false
                                    )
                                }
                                .disabled(model.isCompressingDiskItem)

                                Button("Compress & Keep Original") {
                                    model.requestCompressDiskItem(
                                        url: file.url,
                                        name: file.name,
                                        sizeBytes: file.sizeBytes,
                                        isDirectory: false,
                                        forcedPostAction: .keepOriginal
                                    )
                                }
                                .disabled(model.isCompressingDiskItem)

                                if selectable {
                                    Button("Compress & Move Original to Trash") {
                                        model.requestCompressDiskItem(
                                            url: file.url,
                                            name: file.name,
                                            sizeBytes: file.sizeBytes,
                                            isDirectory: false,
                                            forcedPostAction: .trashOriginal
                                        )
                                    }
                                    .disabled(model.isCompressingDiskItem)
                                }
                            }
                            if selectable {
                                Divider()
                                Button(isStaged ? "Unstage from Trash" : "Stage for Trash") {
                                    model.toggleDiskSelection(path: file.path, sizeBytes: file.sizeBytes)
                                }
                            }
                        }
                    }
                    .listStyle(.inset)
                }
            }
            .frame(minWidth: 500, maxWidth: .infinity, maxHeight: .infinity)

            largestFileInspectorPane(file: inspectedFile, result: result)
                .frame(minWidth: 300, idealWidth: 330, maxWidth: 420, maxHeight: .infinity)
        }
    }

    private func categoryFilterChip(title: String, color: Color, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption2.weight(isSelected ? .semibold : .regular))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(isSelected ? color.opacity(0.24) : Color.primary.opacity(0.06))
                )
                .overlay(
                    Capsule().stroke(isSelected ? color : Color.clear, lineWidth: 1)
                )
                .foregroundStyle(isSelected ? color : .secondary)
        }
        .buttonStyle(.plain)
        .fixedSize()
    }

    private func largestFileInspectorPane(file: DiskLargestFile?, result: DiskScanResult) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let file {
                    let selectable = model.isDiskPathSelectable(file.path)
                    let isStaged = model.selectedDiskItems[file.path] != nil

                    VStack(alignment: .leading, spacing: 12) {
                        Text("File Inspector")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .textCase(.uppercase)

                        HStack(alignment: .top, spacing: 12) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: file.path))
                                .resizable()
                                .frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(file.name)
                                    .font(.headline)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack(spacing: 6) {
                                    Text(Formatting.byteString(file.sizeBytes))
                                        .font(.callout.weight(.semibold).monospacedDigit())
                                    Text(file.category.rawValue)
                                        .font(.caption2)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(file.category.color.opacity(0.18)))
                                        .foregroundStyle(file.category.color)
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Location")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text(file.url.deletingLastPathComponent().path)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)

                            if let modified = file.modifiedAt {
                                Text("Modified: \(modified.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }

                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Button {
                                    model.locateInChart(filePath: file.path, mode: .treemap)
                                } label: {
                                    Label("Show in Treemap", systemImage: "square.grid.3x3.topleft.filled")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button {
                                    model.locateInChart(filePath: file.path, mode: .sunburst)
                                } label: {
                                    Label("Sunburst", systemImage: "chart.pie")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }

                            HStack(spacing: 8) {
                                Button {
                                    quickLookURL = file.url
                                } label: {
                                    Label("Quick Look", systemImage: "eye")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)

                                Button {
                                    NSWorkspace.shared.activateFileViewerSelecting([file.url])
                                } label: {
                                    Label("Finder", systemImage: "magnifyingglass")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }

                            HStack(spacing: 8) {
                                Button {
                                    let ctx = AIAdvisorItemContext.build(
                                        kind: .diskSpaceItem,
                                        displayName: file.name,
                                        url: file.url,
                                        sizeBytes: file.sizeBytes,
                                        isDirectory: false,
                                        ownerOrToolHint: file.category.rawValue,
                                        modifiedAt: file.modifiedAt
                                    )
                                    model.askAIAdvisor(context: ctx)
                                } label: {
                                    Label("Ask AI", systemImage: "sparkles")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .tint(.purple)
                                .controlSize(.small)

                                Button {
                                    model.requestCompressDiskItem(
                                        url: file.url,
                                        name: file.name,
                                        sizeBytes: file.sizeBytes,
                                        isDirectory: false
                                    )
                                } label: {
                                    Label("Compress…", systemImage: "archivebox")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                .disabled(model.isCompressingDiskItem)
                            }

                            if selectable {
                                Button {
                                    model.toggleDiskSelection(path: file.path, sizeBytes: file.sizeBytes)
                                } label: {
                                    Label(
                                        isStaged ? "Unstage from Trash" : "Stage for Trash",
                                        systemImage: isStaged ? "checkmark.circle.fill" : "trash"
                                    )
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(isStaged ? .secondary : .red)
                                .controlSize(.small)
                            } else {
                                Label("Protected by PathSafetyPolicy", systemImage: "lock.fill")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
                }

                // Category breakdown of the full scan
                let sortedCats = DiskFileCategory.allCases
                    .map { ($0, result.categoryTotals[$0] ?? 0) }
                    .filter { $0.1 > 0 }
                    .sorted { $0.1 > $1.1 }
                let totalCatBytes = max(Int64(1), sortedCats.reduce(0) { $0 + $1.1 })

                if !sortedCats.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Storage by File Type")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .textCase(.uppercase)
                            Spacer()
                            if model.largestFilesCategoryFilter != nil {
                                Button("Reset") {
                                    model.largestFilesCategoryFilter = nil
                                }
                                .buttonStyle(.borderless)
                                .font(.caption2)
                            }
                        }

                        ForEach(sortedCats, id: \.0) { category, bytes in
                            let fraction = Double(bytes) / Double(totalCatBytes)
                            let active = model.largestFilesCategoryFilter == category
                            Button {
                                model.largestFilesCategoryFilter = active ? nil : category
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(category.color)
                                            .frame(width: 8, height: 8)
                                        Text(category.rawValue)
                                            .font(.caption.weight(active ? .semibold : .regular))
                                            .lineLimit(1)
                                        Spacer()
                                        Text(Formatting.byteString(bytes))
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.secondary)
                                    }
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(Color.primary.opacity(0.08))
                                            Capsule()
                                                .fill(category.color.opacity(active ? 1.0 : 0.8))
                                                .frame(width: max(3, geo.size.width * CGFloat(fraction)))
                                        }
                                    }
                                    .frame(height: 5)
                                }
                                .padding(.vertical, 3)
                                .padding(.horizontal, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(active ? category.color.opacity(0.12) : Color.clear)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
                }
            }
            .padding(12)
        }
    }

    private var bottomActionFooter: some View {
        HStack(spacing: 10) {
            if model.isCompressingDiskItem {
                ProgressView()
                    .controlSize(.small)
                Text(model.compressionProgressText)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text("\(model.selectedDiskItems.count) selected · \(Formatting.byteString(model.selectedDiskTotalBytes))")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .monospacedDigit()
            }
            Spacer()
            Button("Clear Selection") {
                model.clearDiskSelection()
            }
            .buttonStyle(.bordered)
            .fixedSize()
            .disabled(model.selectedDiskItems.isEmpty)

            Button(role: .destructive) {
                confirmTrash = true
            } label: {
                Label("Move Selected to Trash", systemImage: "trash")
            }
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .fixedSize()
            .disabled(model.selectedDiskItems.isEmpty)
            .help("Move staged items to ~/.Trash (restorable from Undo History)")
        }
        .padding(14)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
            return false
        }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else if let direct = item as? URL {
                url = direct
            } else {
                url = nil
            }
            guard let url else { return }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue else {
                return
            }
            Task { @MainActor in
                model.startDiskScan(at: url)
            }
        }
        return true
    }

    private func findNode(id: String, in root: DiskNode) -> DiskNode? {
        if root.id == id { return root }
        for child in root.children {
            if let match = findNode(id: id, in: child) {
                return match
            }
        }
        return nil
    }
}

// MARK: - Sunburst Chart

private struct SunburstArc: Identifiable {
    let id: String
    let node: DiskNode
    let depth: Int
    let branchIndex: Int
    let startAngle: Double
    let endAngle: Double
}

private struct SunburstChartView: View {
    let focusNode: DiskNode
    let canGoUp: Bool
    let colorScheme: DiskColorScheme
    @Binding var hoveredNodeID: String?
    let onGoUp: () -> Void
    let onSelectNode: (DiskNode) -> Void

    private let maxDepth = 4
    private let minArcRadians = 0.012

    private var arcs: [SunburstArc] {
        var result: [SunburstArc] = []
        buildArcs(
            parent: focusNode,
            depth: 1,
            branchIndex: nil,
            startAngle: -.pi / 2,
            endAngle: 1.5 * .pi,
            into: &result
        )
        return result
    }

    private var hoveredArc: SunburstArc? {
        guard let hoveredNodeID else { return nil }
        return arcs.first { $0.node.id == hoveredNodeID }
    }

    private func buildArcs(
        parent: DiskNode,
        depth: Int,
        branchIndex: Int?,
        startAngle: Double,
        endAngle: Double,
        into output: inout [SunburstArc]
    ) {
        guard depth <= maxDepth, parent.sizeBytes > 0 else { return }
        let span = endAngle - startAngle
        guard span > minArcRadians else { return }

        var cursor = startAngle
        let total = Double(parent.sizeBytes)

        for (idx, child) in parent.children.enumerated() where child.sizeBytes > 0 {
            let childSpan = span * (Double(child.sizeBytes) / total)
            if childSpan < minArcRadians { continue }
            let childEnd = cursor + childSpan
            let resolvedBranch = branchIndex ?? idx
            output.append(
                SunburstArc(
                    id: child.id,
                    node: child,
                    depth: depth,
                    branchIndex: resolvedBranch,
                    startAngle: cursor,
                    endAngle: childEnd
                )
            )
            if child.isDirectory && !child.isAggregatedGroup && depth < maxDepth {
                buildArcs(
                    parent: child,
                    depth: depth + 1,
                    branchIndex: resolvedBranch,
                    startAngle: cursor,
                    endAngle: childEnd,
                    into: &output
                )
            }
            cursor = childEnd
        }
    }

    private func color(for arc: SunburstArc) -> Color {
        switch colorScheme {
        case .byCategory:
            return arc.node.category.color
        case .byFolder:
            return DiskFolderPalette.color(forBranchIndex: arc.branchIndex)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let currentArcs = arcs
            let effectiveDepth = max(1, currentArcs.map(\.depth).max() ?? 1)
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let outerRadius = max(48, side * 0.485)
            let innerRatio: CGFloat = effectiveDepth == 1 ? 0.44 : (effectiveDepth == 2 ? 0.36 : 0.30)
            let innerRadius = outerRadius * innerRatio
            let ringWidth = (outerRadius - innerRadius) / CGFloat(effectiveDepth)

            ZStack {
                Canvas { context, _ in
                    for arc in currentArcs {
                        let r0 = innerRadius + CGFloat(arc.depth - 1) * ringWidth + 1.2
                        let r1 = innerRadius + CGFloat(arc.depth) * ringWidth - 1.2
                        guard r1 > r0 else { continue }

                        var path = Path()
                        path.addArc(
                            center: center,
                            radius: r1,
                            startAngle: .radians(arc.startAngle),
                            endAngle: .radians(arc.endAngle),
                            clockwise: false
                        )
                        path.addArc(
                            center: center,
                            radius: r0,
                            startAngle: .radians(arc.endAngle),
                            endAngle: .radians(arc.startAngle),
                            clockwise: true
                        )
                        path.closeSubpath()

                        let isHovered = hoveredNodeID == arc.node.id
                        let depthFade = 1.0 - Double(arc.depth - 1) * 0.13
                        let opacity = isHovered ? 0.98 : max(0.48, depthFade * (arc.node.isAggregatedGroup ? 0.55 : 0.88))
                        context.fill(path, with: .color(color(for: arc).opacity(opacity)))
                        context.stroke(
                            path,
                            with: .color(isHovered ? Color.white : Color.black.opacity(0.28)),
                            lineWidth: isHovered ? 2.0 : 0.75
                        )
                    }
                }
                .onContinuousHover { phase in
                    switch phase {
                    case let .active(location):
                        hoveredNodeID = hitTestArc(
                            at: location,
                            center: center,
                            innerRadius: innerRadius,
                            ringWidth: ringWidth,
                            arcs: currentArcs
                        )?.node.id
                    case .ended:
                        hoveredNodeID = nil
                    }
                }
                .onTapGesture { location in
                    let dist = hypot(location.x - center.x, location.y - center.y)
                    if dist < innerRadius {
                        if canGoUp { onGoUp() }
                        return
                    }
                    if let hit = hitTestArc(
                        at: location,
                        center: center,
                        innerRadius: innerRadius,
                        ringWidth: ringWidth,
                        arcs: currentArcs
                    ) {
                        onSelectNode(hit.node)
                    }
                }

                // Center hub
                let activeNode = hoveredArc?.node ?? focusNode
                let activeColor = hoveredArc.map { color(for: $0) } ?? focusNode.category.color
                let pct: Double = focusNode.sizeBytes > 0
                    ? min(100, (Double(activeNode.sizeBytes) / Double(focusNode.sizeBytes)) * 100)
                    : 0

                VStack(spacing: 3) {
                    Circle()
                        .fill(activeColor)
                        .frame(width: 8, height: 8)
                    Text(activeNode.name)
                        .font(.callout.weight(.semibold))
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                    Text(Formatting.byteString(activeNode.sizeBytes))
                        .font(.headline.monospacedDigit())
                    if hoveredArc != nil {
                        Text(String(format: "%.1f%% of view", pct))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else if canGoUp {
                        Label("Up", systemImage: "arrow.up")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)
                    } else {
                        Text(focusNode.cloudOnlyFileCount > 0
                             ? "\(focusNode.localFileCount.formatted()) local · \(focusNode.cloudOnlyFileCount.formatted()) cloud"
                             : "\(focusNode.fileCount.formatted()) files")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(width: max(80, innerRadius * 1.65))
                .allowsHitTesting(false)
            }
        }
    }

    private func hitTestArc(
        at point: CGPoint,
        center: CGPoint,
        innerRadius: CGFloat,
        ringWidth: CGFloat,
        arcs: [SunburstArc]
    ) -> SunburstArc? {
        let dx = point.x - center.x
        let dy = point.y - center.y
        let dist = hypot(dx, dy)
        guard dist >= innerRadius else { return nil }
        let depth = Int((dist - innerRadius) / ringWidth) + 1
        guard depth >= 1 && depth <= maxDepth else { return nil }

        var angle = atan2(dy, dx)
        if angle < -.pi / 2 {
            angle += 2 * .pi
        }
        return arcs.first { $0.depth == depth && angle >= $0.startAngle && angle <= $0.endAngle }
    }
}

// MARK: - Recursive Cushion-Shaded Colorful Treemap

private struct RenderedTreemapCell {
    let node: DiskNode
    let rect: CGRect
    let depth: Int
    let branchIndex: Int
    let isContainerHeader: Bool
}

private struct TreemapChartView: View {
    let focusNode: DiskNode
    let colorScheme: DiskColorScheme
    @Binding var hoveredNodeID: String?
    let onSelectNode: (DiskNode) -> Void

    private let maxDepth = 4
    private let headerHeight: CGFloat = 17

    private func buildCells(in bounds: CGRect) -> (containers: [RenderedTreemapCell], leaves: [RenderedTreemapCell]) {
        var containers: [RenderedTreemapCell] = []
        var leaves: [RenderedTreemapCell] = []

        let topTiles = SquarifiedTreemap.layout(nodes: focusNode.children, in: bounds)
        for (idx, tile) in topTiles.enumerated() {
            let inset = tile.rect.insetBy(dx: 1.5, dy: 1.5)
            guard inset.width > 2, inset.height > 2 else { continue }

            if tile.node.isDirectory && !tile.node.children.isEmpty && inset.width > 56 && inset.height > 44 {
                containers.append(
                    RenderedTreemapCell(
                        node: tile.node,
                        rect: inset,
                        depth: 1,
                        branchIndex: idx,
                        isContainerHeader: true
                    )
                )
                let bodyRect = CGRect(
                    x: inset.minX + 2,
                    y: inset.minY + headerHeight,
                    width: max(0, inset.width - 4),
                    height: max(0, inset.height - headerHeight - 2)
                )
                layoutNested(
                    children: tile.node.children,
                    in: bodyRect,
                    depth: 2,
                    branchIndex: idx,
                    into: &leaves
                )
            } else {
                leaves.append(
                    RenderedTreemapCell(
                        node: tile.node,
                        rect: inset,
                        depth: 1,
                        branchIndex: idx,
                        isContainerHeader: false
                    )
                )
            }
        }
        return (containers, leaves)
    }

    private func layoutNested(
        children: [DiskNode],
        in rect: CGRect,
        depth: Int,
        branchIndex: Int,
        into leaves: inout [RenderedTreemapCell]
    ) {
        guard rect.width > 4, rect.height > 4 else { return }
        let tiles = SquarifiedTreemap.layout(nodes: children, in: rect)
        for tile in tiles {
            let inset = tile.rect.insetBy(dx: 0.75, dy: 0.75)
            guard inset.width > 2.5, inset.height > 2.5 else { continue }

            if depth < maxDepth && tile.node.isDirectory && !tile.node.children.isEmpty && inset.width > 24 && inset.height > 20 {
                layoutNested(
                    children: tile.node.children,
                    in: inset,
                    depth: depth + 1,
                    branchIndex: branchIndex,
                    into: &leaves
                )
            } else {
                leaves.append(
                    RenderedTreemapCell(
                        node: tile.node,
                        rect: inset,
                        depth: depth,
                        branchIndex: branchIndex,
                        isContainerHeader: false
                    )
                )
            }
        }
    }

    private func baseColor(for cell: RenderedTreemapCell) -> Color {
        switch colorScheme {
        case .byCategory:
            return cell.node.category.color
        case .byFolder:
            return DiskFolderPalette.color(forBranchIndex: cell.branchIndex)
        }
    }

    private func drawCushionTile(
        context: inout GraphicsContext,
        rect: CGRect,
        baseColor: Color,
        depth: Int,
        isHovered: Bool,
        isAggregated: Bool
    ) {
        let radius = min(4.0, rect.width / 5, rect.height / 5)
        let path = Path(roundedRect: rect, cornerRadius: radius)
        let depthOpacity = isHovered ? 0.98 : max(0.58, (1.0 - Double(depth - 1) * 0.08) * (isAggregated ? 0.58 : 0.90))

        // Base vibrant color fill
        context.fill(path, with: .color(baseColor.opacity(depthOpacity)))

        // GrandPerspective-inspired diagonal 3D cushion gradient (specular top-left -> shadow bottom-right)
        let cushion = Gradient(stops: [
            .init(color: .white.opacity(isHovered ? 0.36 : 0.24), location: 0.0),
            .init(color: .white.opacity(0.03), location: 0.35),
            .init(color: .black.opacity(0.04), location: 0.62),
            .init(color: .black.opacity(isHovered ? 0.24 : 0.36), location: 1.0),
        ])
        context.fill(
            path,
            with: .linearGradient(
                cushion,
                startPoint: CGPoint(x: rect.minX, y: rect.minY),
                endPoint: CGPoint(x: rect.maxX, y: rect.maxY)
            )
        )

        context.stroke(
            path,
            with: .color(isHovered ? .white : .black.opacity(0.45)),
            lineWidth: isHovered ? 2.0 : 0.75
        )
    }

    var body: some View {
        GeometryReader { geo in
            let bounds = CGRect(origin: .zero, size: geo.size)
            let layout = buildCells(in: bounds)

            Canvas { context, _ in
                // 1. Draw top-level directory frames & headers
                for container in layout.containers {
                    let framePath = Path(roundedRect: container.rect, cornerRadius: 6)
                    let isHovered = hoveredNodeID == container.node.id
                    let accent = baseColor(for: container)

                    context.fill(framePath, with: .color(Color(white: 0.11)))
                    context.fill(framePath, with: .color(accent.opacity(isHovered ? 0.24 : 0.12)))

                    // Header strip clipped safely via drawLayer (never mutates main context clip!)
                    let headerRect = CGRect(
                        x: container.rect.minX,
                        y: container.rect.minY,
                        width: container.rect.width,
                        height: headerHeight
                    )
                    context.drawLayer { layer in
                        layer.clip(to: Path(roundedRect: headerRect, cornerRadius: 4))
                        let labelText = "\(container.node.name) · \(Formatting.byteString(container.node.sizeBytes))"
                        let title = Text(labelText)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.white.opacity(0.92))
                        layer.draw(
                            layer.resolve(title),
                            at: CGPoint(x: headerRect.minX + 6, y: headerRect.midY),
                            anchor: .leading
                        )
                    }

                    context.stroke(
                        framePath,
                        with: .color(isHovered ? .white : accent.opacity(0.55)),
                        lineWidth: isHovered ? 2.0 : 1.0
                    )
                }

                // 2. Draw all cushion-shaded leaf & nested tiles
                for cell in layout.leaves {
                    let isHovered = hoveredNodeID == cell.node.id
                    let color = baseColor(for: cell)
                    drawCushionTile(
                        context: &context,
                        rect: cell.rect,
                        baseColor: color,
                        depth: cell.depth,
                        isHovered: isHovered,
                        isAggregated: cell.node.isAggregatedGroup
                    )

                    if cell.rect.width > 58 && cell.rect.height > 28 {
                        let clipPath = Path(roundedRect: cell.rect.insetBy(dx: 2, dy: 2), cornerRadius: 3)
                        context.drawLayer { layer in
                            layer.clip(to: clipPath)
                            let title = Text(cell.node.name)
                                .font(.system(size: cell.depth == 1 ? 11 : 10, weight: .semibold))
                                .foregroundColor(.white)
                            layer.draw(
                                layer.resolve(title),
                                at: CGPoint(x: cell.rect.minX + 5, y: cell.rect.minY + 4),
                                anchor: .topLeading
                            )
                            if cell.rect.height > 34 {
                                let sizeLabel = Text(Formatting.byteString(cell.node.sizeBytes))
                                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                    .foregroundColor(.white.opacity(0.88))
                                layer.draw(
                                    layer.resolve(sizeLabel),
                                    at: CGPoint(x: cell.rect.minX + 5, y: cell.rect.minY + 18),
                                    anchor: .topLeading
                                )
                            }
                        }
                    }
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case let .active(location):
                    hoveredNodeID = hitTest(at: location, layout: layout)?.node.id
                case .ended:
                    hoveredNodeID = nil
                }
            }
            .onTapGesture { location in
                if let hit = hitTest(at: location, layout: layout) {
                    if hit.node.isDirectory && !hit.node.isAggregatedGroup {
                        onSelectNode(hit.node)
                    } else if let container = layout.containers.first(where: { $0.rect.contains(location) }) {
                        // Clicking a nested leaf inside a top-level folder drills into that folder
                        onSelectNode(container.node)
                    } else {
                        onSelectNode(hit.node)
                    }
                }
            }
        }
    }

    private func hitTest(
        at point: CGPoint,
        layout: (containers: [RenderedTreemapCell], leaves: [RenderedTreemapCell])
    ) -> RenderedTreemapCell? {
        // Check header strip first so clicking/hovering a container header always targets that folder
        for container in layout.containers {
            let headerRect = CGRect(
                x: container.rect.minX,
                y: container.rect.minY,
                width: container.rect.width,
                height: headerHeight
            )
            if headerRect.contains(point) {
                return container
            }
        }
        // Check deepest leaf/nested tiles
        if let leaf = layout.leaves.first(where: { $0.rect.contains(point) }) {
            return leaf
        }
        return layout.containers.first(where: { $0.rect.contains(point) })
    }
}

private struct DiskCompressionOptionsSheet: View {
    @Bindable var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    @State private var selectedMethod: DiskCompressionMethod = .zipDitto
    @State private var zipLevel: Double = 6
    @State private var postAction: DiskCompressionPostAction = .keepOriginal
    @State private var alwaysUse = false

    var body: some View {
        let target = model.pendingCompressionTarget
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                if let target {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: target.url.path))
                        .resizable()
                        .frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Compress \"\(target.name)\"")
                            .font(.system(size: round(17 * model.typography.step.scale), weight: .semibold))
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("\(target.isDirectory ? "Folder" : "File") · \(Formatting.byteString(target.sizeBytes))")
                            .font(type.subtitle)
                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    }
                }
                Spacer(minLength: 0)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("Compression Format")
                    .font(type.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    .textCase(.uppercase)

                Picker("Format", selection: $selectedMethod) {
                    ForEach(DiskCompressionMethod.allCases) { method in
                        Text(method.displayName).tag(method)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(selectedMethod.summary)
                    .font(type.footnote)
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    .fixedSize(horizontal: false, vertical: true)

                if selectedMethod.supportsCompressionLevel {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("ZIP Compression Level")
                                .font(type.subtitle)
                            Spacer()
                            Text("Level \(Int(zipLevel)) (\(zipLevel <= 3 ? "Faster" : (zipLevel >= 8 ? "Smallest" : "Balanced")))")
                                .font(type.footnote)
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                                .monospacedDigit()
                        }
                        Slider(value: $zipLevel, in: 1...9, step: 1)
                    }
                    .padding(.top, 4)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("After Compressing")
                    .font(type.footnote.weight(.semibold))
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    .textCase(.uppercase)

                Picker("After Compressing", selection: $postAction) {
                    Text("Keep Original").tag(DiskCompressionPostAction.keepOriginal)
                    Text("Move Original to Trash").tag(DiskCompressionPostAction.trashOriginal)
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                .disabled(target?.canTrashOriginal == false)

                if target?.canTrashOriginal == false {
                    Label("This item is protected by PathSafetyPolicy, so only 'Keep Original' is available.", systemImage: "lock.fill")
                        .font(type.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if postAction == .trashOriginal {
                    Text("The original is only moved to ~/.Trash after the archive finishes and is verified non-empty. You can restore it from Undo History.")
                        .font(type.footnote)
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Toggle("Always use these settings (can change in Settings → General)", isOn: $alwaysUse)
                .font(type.subtitle)

            Divider()

            HStack {
                Text("Uses built-in macOS tools only")
                    .font(type.footnote)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Cancel", role: .cancel) {
                    dismiss()
                }
                Button("Compress") {
                    guard let target else {
                        dismiss()
                        return
                    }
                    let chosen = DiskCompressionSettings(
                        method: selectedMethod,
                        zipLevel: Int(zipLevel),
                        postAction: target.canTrashOriginal ? postAction : .keepOriginal,
                        alwaysUseWithoutPrompt: alwaysUse
                    )
                    model.setDiskCompressionSettings(chosen)
                    dismiss()
                    Task { await model.executeDiskCompression(target: target, settings: chosen) }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 500)
        .environment(\.appTypography, model.typography)
        .onAppear {
            let current = model.diskCompressionSettings
            selectedMethod = current.method
            zipLevel = Double(current.zipLevel)
            if model.pendingCompressionTarget?.canTrashOriginal == false {
                postAction = .keepOriginal
            } else {
                postAction = current.postAction
            }
            alwaysUse = current.alwaysUseWithoutPrompt
        }
    }
}

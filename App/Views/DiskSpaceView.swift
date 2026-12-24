import AppKit
import MacintizeCore
import QuickLook
import SwiftUI
import UniformTypeIdentifiers

extension DiskFileCategory {
    var color: Color {
        switch self {
        case .applications: return .blue
        case .developer: return .indigo
        case .videoAudio: return .orange
        case .images: return .pink
        case .archives: return .yellow
        case .documents: return .teal
        case .cachesLogs: return .cyan
        case .other: return .gray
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

struct DiskSpaceView: View {
    @Bindable var model: AppViewModel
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
                subtitle: "Explore storage visually with interactive Sunburst rings, a Squarified Treemap, and Top 50 largest files.",
                helpText: "Uses a fast concurrent POSIX scanner that deduplicates hardlinks, skips symlinks and mount boundaries, and integrates directly with PathSafetyPolicy, Move to Trash, Undo History, and Summary savings tracking. Drag any folder onto this view to scan it."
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

                HSplitView {
                    leftVisualizationPane(result: result, focus: focus)
                        .frame(minWidth: 460, maxWidth: .infinity, maxHeight: .infinity)

                    rightDetailListPane(focus: focus)
                        .frame(minWidth: 330, idealWidth: 380, maxWidth: 520, maxHeight: .infinity)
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
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .lineLimit(1)

            Spacer()

            if let result = model.diskScanResult {
                Text(String(format: "%d files · %.1fs", result.totalFiles, result.elapsedSeconds))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
        }
    }

    private func navigationBar(focus: DiskNode) -> some View {
        HStack(spacing: 10) {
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

            Spacer(minLength: 8)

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

    private func leftVisualizationPane(result: DiskScanResult, focus: DiskNode) -> some View {
        VStack(spacing: 0) {
            switch model.diskVisualizerMode {
            case .sunburst:
                SunburstChartView(
                    focusNode: focus,
                    canGoUp: model.diskBreadcrumbs.count > 1,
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
                    hoveredNodeID: $model.diskHoveredNodeID,
                    onSelectNode: { node in
                        if node.isDirectory && !node.isAggregatedGroup {
                            model.drillIntoDiskNode(node)
                        } else if model.isDiskPathSelectable(node.path, isAggregated: node.isAggregatedGroup) {
                            model.toggleDiskSelection(path: node.path, sizeBytes: node.sizeBytes, isAggregated: node.isAggregatedGroup)
                        }
                    }
                )
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()
                chartLegendAndHoverStrip(focus: focus)

            case .largestFiles:
                largestFilesList(result.largestFiles)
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
                    Text(hovered.isAggregatedGroup ? "Combined tail entries" : hovered.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text(Formatting.byteString(hovered.sizeBytes))
                        .font(.caption.weight(.semibold).monospacedDigit())
                } else {
                    Text(focus.isDirectory ? "Hover an arc or tile to inspect · Click a folder to drill down" : focus.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(focus.fileCount.formatted()) files")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(DiskFileCategory.allCases, id: \.self) { category in
                        HStack(spacing: 4) {
                            Circle()
                                .fill(category.color)
                                .frame(width: 7, height: 7)
                            Text(category.rawValue)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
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
                List(focus.children) { child in
                    diskChildRow(child: child, parentTotal: max(1, focus.sizeBytes))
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

    private func diskChildRow(child: DiskNode, parentTotal: Int64) -> some View {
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
                    .help(child.isAggregatedGroup ? "Grouped smaller items; drill into specific files in Finder if needed." : "Protected system or personal path (blocked by PathSafetyPolicy).")
            }

            Image(systemName: child.isAggregatedGroup ? "square.stack.3d.down.right" : (child.isDirectory ? (child.isPackage ? "shippingbox.fill" : "folder.fill") : child.category.systemImage))
                .font(.callout)
                .foregroundStyle(child.category.color)
                .frame(width: 18)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(child.name)
                        .font(.callout.weight(isHovered ? .semibold : .regular))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    Text(Formatting.byteString(child.sizeBytes))
                        .font(.caption.weight(.medium).monospacedDigit())
                }
                HStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.primary.opacity(0.08))
                            Capsule()
                                .fill(child.category.color.opacity(0.85))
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
                        quickLookURL = child.url
                    } label: {
                        Image(systemName: "eye")
                            .font(.caption)
                    }
                    .buttonStyle(.borderless)
                    .help("Quick Look preview")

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
            } else if !child.isAggregatedGroup {
                quickLookURL = child.url
            }
        }
        .contextMenu {
            if child.isDirectory && !child.isAggregatedGroup {
                Button("Drill Into Folder") { model.drillIntoDiskNode(child) }
            }
            if !child.isAggregatedGroup {
                Button("Quick Look") { quickLookURL = child.url }
                Button("Reveal in Finder") { NSWorkspace.shared.activateFileViewerSelecting([child.url]) }
            }
            if selectable {
                Divider()
                Button(isDirectlySelected ? "Unstage from Trash" : "Stage for Trash") {
                    model.toggleDiskSelection(path: child.path, sizeBytes: child.sizeBytes, isAggregated: child.isAggregatedGroup)
                }
            }
        }
    }

    private func largestFilesList(_ files: [DiskLargestFile]) -> some View {
        VStack(spacing: 0) {
            if files.isEmpty {
                ContentUnavailableView(
                    "No Files Found",
                    systemImage: "doc",
                    description: Text("No individual local files were recorded in this scan.")
                )
            } else {
                List(files) { file in
                    let selectable = model.isDiskPathSelectable(file.path)
                    let isSelected = model.selectedDiskItems[file.path] != nil
                    let isCovered = !isSelected && model.isDiskPathSelectedOrCovered(file.path)

                    HStack(spacing: 10) {
                        if selectable {
                            Toggle("", isOn: Binding(
                                get: { isSelected || isCovered },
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
                                .help("Protected system or personal path (blocked by PathSafetyPolicy).")
                        }

                        Image(systemName: file.category.systemImage)
                            .foregroundStyle(file.category.color)
                            .frame(width: 18)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(file.name)
                                    .font(.callout.weight(.medium))
                                    .lineLimit(1)
                                Text(file.category.rawValue)
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(file.category.color.opacity(0.16)))
                                    .foregroundStyle(file.category.color)
                            }
                            Text(file.url.deletingLastPathComponent().path)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Text(Formatting.byteString(file.sizeBytes))
                            .font(.callout.weight(.medium).monospacedDigit())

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
                    .padding(.vertical, 2)
                }
                .listStyle(.inset)
            }
        }
    }

    private var bottomActionFooter: some View {
        HStack(spacing: 10) {
            Text("\(model.selectedDiskItems.count) selected · \(Formatting.byteString(model.selectedDiskTotalBytes))")
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .monospacedDigit()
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

private struct SunburstArc: Identifiable {
    let id: String
    let node: DiskNode
    let depth: Int
    let startAngle: Double
    let endAngle: Double
}

private struct SunburstChartView: View {
    let focusNode: DiskNode
    let canGoUp: Bool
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
        startAngle: Double,
        endAngle: Double,
        into output: inout [SunburstArc]
    ) {
        guard depth <= maxDepth, parent.sizeBytes > 0 else { return }
        let span = endAngle - startAngle
        guard span > minArcRadians else { return }

        var cursor = startAngle
        let total = Double(parent.sizeBytes)

        for child in parent.children where child.sizeBytes > 0 {
            let childSpan = span * (Double(child.sizeBytes) / total)
            if childSpan < minArcRadians { continue }
            let childEnd = cursor + childSpan
            output.append(
                SunburstArc(
                    id: child.id,
                    node: child,
                    depth: depth,
                    startAngle: cursor,
                    endAngle: childEnd
                )
            )
            if child.isDirectory && !child.isAggregatedGroup && depth < maxDepth {
                buildArcs(parent: child, depth: depth + 1, startAngle: cursor, endAngle: childEnd, into: &output)
            }
            cursor = childEnd
        }
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let outerRadius = max(40, side * 0.47)
            let innerRadius = outerRadius * 0.31
            let ringWidth = (outerRadius - innerRadius) / CGFloat(maxDepth)
            let currentArcs = arcs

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
                        let depthFade = 1.0 - Double(arc.depth - 1) * 0.14
                        let opacity = isHovered ? 0.98 : max(0.45, depthFade * (arc.node.isAggregatedGroup ? 0.55 : 0.85))
                        context.fill(path, with: .color(arc.node.category.color.opacity(opacity)))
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
                let pct: Double = focusNode.sizeBytes > 0
                    ? min(100, (Double(activeNode.sizeBytes) / Double(focusNode.sizeBytes)) * 100)
                    : 0

                VStack(spacing: 3) {
                    Circle()
                        .fill(activeNode.category.color)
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
                        Text("\(focusNode.fileCount.formatted()) files")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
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

private struct TreemapChartView: View {
    let focusNode: DiskNode
    @Binding var hoveredNodeID: String?
    let onSelectNode: (DiskNode) -> Void

    var body: some View {
        GeometryReader { geo in
            let bounds = CGRect(origin: .zero, size: geo.size)
            let tiles = SquarifiedTreemap.layout(nodes: focusNode.children, in: bounds)

            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for tile in tiles {
                        let inset = tile.rect.insetBy(dx: 1.5, dy: 1.5)
                        guard inset.width > 1, inset.height > 1 else { continue }
                        let path = Path(roundedRect: inset, cornerRadius: min(5, inset.width / 4, inset.height / 4))
                        let isHovered = hoveredNodeID == tile.node.id

                        context.fill(
                            path,
                            with: .color(tile.node.category.color.opacity(isHovered ? 0.96 : (tile.node.isAggregatedGroup ? 0.45 : 0.78)))
                        )

                        // Subtle nested child partition lines inside large directory tiles
                        if tile.node.isDirectory && !tile.node.children.isEmpty && inset.width > 72 && inset.height > 48 {
                            let subTiles = SquarifiedTreemap.layout(
                                nodes: Array(tile.node.children.prefix(12)),
                                in: inset.insetBy(dx: 2, dy: 2)
                            )
                            for sub in subTiles {
                                let subRect = sub.rect.insetBy(dx: 0.75, dy: 0.75)
                                guard subRect.width > 4, subRect.height > 4 else { continue }
                                let subPath = Path(roundedRect: subRect, cornerRadius: 2)
                                context.stroke(subPath, with: .color(.white.opacity(0.16)), lineWidth: 0.6)
                            }
                        }

                        context.stroke(
                            path,
                            with: .color(isHovered ? .white : .black.opacity(0.28)),
                            lineWidth: isHovered ? 2.0 : 0.8
                        )

                        if inset.width > 64 && inset.height > 34 {
                            let title = Text(tile.node.name)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white)
                            let sizeLabel = Text(Formatting.byteString(tile.node.sizeBytes))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.white.opacity(0.88))

                            let resolvedTitle = context.resolve(title)
                            let resolvedSize = context.resolve(sizeLabel)
                            context.clipToLayer { layer in
                                layer.clip(to: path)
                                layer.draw(resolvedTitle, at: CGPoint(x: inset.minX + 7, y: inset.minY + 6), anchor: .topLeading)
                                layer.draw(resolvedSize, at: CGPoint(x: inset.minX + 7, y: inset.minY + 21), anchor: .topLeading)
                            }
                        }
                    }
                }
            }
            .onContinuousHover { phase in
                switch phase {
                case let .active(location):
                    hoveredNodeID = tiles.first { $0.rect.contains(location) }?.node.id
                case .ended:
                    hoveredNodeID = nil
                }
            }
            .onTapGesture { location in
                if let hit = tiles.first(where: { $0.rect.contains(location) }) {
                    onSelectNode(hit.node)
                }
            }
        }
    }
}

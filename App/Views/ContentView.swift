import AppKit
import MacintizeCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: AppViewModel
    @State private var showPermissionsPopover = false

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $model.selectedSection) { section in
                Label(section.rawValue, systemImage: section.systemImage)
                    .padding(.vertical, 2)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(
                                (model.activeTourStep != nil && model.activeTourStep != .permissionsFooter && section == model.selectedSection)
                                    ? Color.accentColor
                                    : Color.clear,
                                lineWidth: 2
                            )
                    )
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 205, ideal: 225, max: 260)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Divider()

                    HStack(spacing: 6) {
                        Image(systemName: "externaldrive.badge.checkmark")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("Saved today:")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(Formatting.byteString(model.savingsSummary.todayBytes))
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                    }
                    .help("Total disk space cleared or thinned today across GUI and CLI (\(Formatting.byteString(model.sessionBytesSaved)) this session).")

                    HStack(spacing: 6) {
                        Button {
                            showPermissionsPopover.toggle()
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(model.doctorReport?.hasFullDiskAccess == true ? Color.green : Color.orange)
                                    .frame(width: 8, height: 8)
                                Text(model.doctorReport?.hasFullDiskAccess == true ? "Full Disk Access" : "Limited Access")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .help("Click to inspect Full Disk Access permissions.")
                        .popover(isPresented: $showPermissionsPopover, arrowEdge: .top) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(model.doctorReport?.hasFullDiskAccess == true ? "Full Disk Access Granted" : "Full Disk Access Not Granted")
                                    .font(.headline)
                                Text(
                                    model.doctorReport?.hasFullDiskAccess == true
                                        ? "macintize has full visibility into protected Library folders and sandbox containers."
                                        : "Enable macintize in System Settings → Privacy & Security → Full Disk Access, then accept macOS's Quit & Reopen prompt so the indicator should turn green.\n\nIf the dot fails to turn green (especially after an update) and macintize is already listed and ON, select it, click − to remove the old entry, click + to add /Applications/macintize.app, then reopen."
                                )
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                HStack {
                                    Button("Setup Wizard…") {
                                        showPermissionsPopover = false
                                        model.openOnboardingWizard()
                                    }
                                    .buttonStyle(.bordered)
                                    Spacer()
                                    Button("Open Settings") {
                                        if model.doctorReport?.hasFullDiskAccess != true {
                                            model.markExpectingRestartForPermissions()
                                        }
                                        model.openFullDiskAccessSettings()
                                        showPermissionsPopover = false
                                    }
                                    .buttonStyle(.borderedProminent)
                                }
                            }
                            .padding(14)
                            .frame(width: 340)
                        }

                        Spacer()

                        if let update = model.availableUpdate {
                            Button {
                                model.showUpdateSheet = true
                            } label: {
                                Text("v\(update.version) ↑")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.accentColor.opacity(0.20)))
                                    .foregroundStyle(Color.accentColor)
                            }
                            .buttonStyle(.plain)
                            .help("New release v\(update.version) is available — click to view details")
                        } else {
                            Text("v\(MacintizeConstants.version)")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(
                            model.activeTourStep == .permissionsFooter ? Color.accentColor : Color.clear,
                            lineWidth: 2
                        )
                        .padding(4)
                )
            }
        } detail: {
            VStack(spacing: 0) {
                if let banner = model.activeBannerForCurrentSection {
                    HStack(spacing: 8) {
                        Image(systemName: banner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(banner.isError ? .orange : .green)
                        Text(banner.message)
                            .font(.callout)
                            .lineLimit(2)
                        Spacer()
                        Button {
                            model.statusBanner = nil
                        } label: {
                            Image(systemName: "xmark")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .help("Dismiss notification")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(.bar)
                    Divider()
                }

                Group {
                    switch model.selectedSection {
                    case .applications:
                        ApplicationsView(model: model)
                    case .diskSpace:
                        DiskSpaceView(model: model)
                    case .orphans:
                        OrphansView(model: model)
                    case .thinner:
                        ThinnerView(model: model)
                    case .devCaches:
                        DevCachesView(model: model)
                    case .launchServices:
                        LaunchServicesView(model: model)
                    case .receipts:
                        ReceiptsView(model: model)
                    case .homebrew:
                        HomebrewView(model: model)
                    case .undoHistory:
                        UndoHistoryView(model: model)
                    case .statistics:
                        StatisticsView(model: model)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .overlay(alignment: model.activeTourStep == .permissionsFooter ? .bottomLeading : .bottomTrailing) {
                if let step = model.activeTourStep {
                    GuidedTourOverlayCard(
                        step: step,
                        totalSteps: GuidedTourStep.allCases.count,
                        onPrevious: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                model.previousGuidedTourStep()
                            }
                        },
                        onNext: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                model.advanceGuidedTour()
                            }
                        },
                        onSkip: {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                model.finishGuidedTour()
                            }
                        }
                    )
                    .padding(20)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
            .navigationTitle(model.selectedSection.rawValue)
        }
        .sheet(isPresented: $model.showOnboardingWizard) {
            OnboardingWizardView(model: model)
        }
        .sheet(isPresented: $model.showUpdateSheet) {
            if let release = model.availableUpdate {
                UpdateAvailableSheet(model: model, release: release)
            }
        }
        .alert(
            "Software Update",
            isPresented: Binding(
                get: { model.manualUpdateAlertMessage != nil },
                set: { if !$0 { model.manualUpdateAlertMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                model.manualUpdateAlertMessage = nil
            }
        } message: {
            Text(model.manualUpdateAlertMessage ?? "")
        }
    }
}

struct SectionHeaderView<Trailing: View>: View {
    let title: String
    let subtitle: String
    let helpText: String
    @ViewBuilder let trailing: () -> Trailing

    @State private var showHelp = false

    init(
        title: String,
        subtitle: String,
        helpText: String,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.title = title
        self.subtitle = subtitle
        self.helpText = helpText
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.headline)
                    Button {
                        showHelp.toggle()
                    } label: {
                        Image(systemName: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(helpText)
                    .popover(isPresented: $showHelp, arrowEdge: .bottom) {
                        Text(helpText)
                            .font(.caption)
                            .padding(12)
                            .frame(width: 300, alignment: .leading)
                    }
                }
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            trailing()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

struct HelpInfoButton: View {
    let text: String
    @State private var showPopover = false

    var body: some View {
        Button {
            showPopover.toggle()
        } label: {
            Image(systemName: "questionmark.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help(text)
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            Text(text)
                .font(.caption)
                .padding(12)
                .frame(width: 290, alignment: .leading)
        }
    }
}

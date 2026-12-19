import MacintizeCore
import SwiftUI

struct ContentView: View {
    @Bindable var model: AppViewModel

    var body: some View {
        NavigationSplitView {
            List(SidebarSection.allCases, selection: $model.selectedSection) { section in
                Label(section.rawValue, systemImage: section.systemImage)
                    .tag(section)
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220, max: 260)
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(model.doctorReport?.hasFullDiskAccess == true ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    Text(model.doctorReport?.hasFullDiskAccess == true ? "Full Disk Access" : "Limited Access")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("v\(MacintizeConstants.version)")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
        } detail: {
            VStack(spacing: 0) {
                if let banner = model.statusBanner {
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
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .navigationTitle(model.selectedSection.rawValue)
        }
    }
}

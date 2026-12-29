import AppKit
import MacintizeCore
import SwiftUI

struct WhatsNewSheet: View {
    @Bindable var model: AppViewModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 52, height: 52)
                VStack(alignment: .leading, spacing: 3) {
                    Text("What's New in macintize v\(MacintizeConstants.version)")
                        .font(.system(size: round(20 * model.typography.step.scale), weight: .semibold))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Grooper — Browser Tab Groups & Bookmarks Manager + Deep Orphan Scan")
                        .font(type.subtitle)
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            Divider()

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    highlightRow(
                        icon: "square.stack.3d.up.fill",
                        color: .blue,
                        title: "Grooper: Saved Tab Groups (LevelDB) Manager",
                        description: "Bulk-inspect, search, filter, and delete Chromium Saved Tab Groups directly from Sync Data/LevelDB across Chrome, Brave, Edge, Arc, Comet, Vivaldi, and Chromium—writing proper Chrome Sync tombstones, with live browser-state tracking and smart Quit alerts."
                    )
                    highlightRow(
                        icon: "doc.on.doc.fill",
                        color: .purple,
                        title: "Duplicate Groups, Intra-Group & Scoped Cross-Group Dedupe",
                        description: "Spot duplicate groups, duplicate tabs within the same group, and tabs shared across groups. Run batch deduplication on either Selected Groups or All Groups, choosing your keep strategy (Newest, Oldest, or Largest Group)."
                    )
                    highlightRow(
                        icon: "bookmark.fill",
                        color: .orange,
                        title: "Enhanced Bookmarks & Automatic Backups",
                        description: "Browse folders, filter duplicate URLs and empty folders, edit titles/URLs, move bookmarks, and bulk-delete with Chromium MD5 checksum updates. Every edit takes an automatic timestamped backup with 1-click Restore."
                    )
                    highlightRow(
                        icon: "sparkles.magnifyingglass",
                        color: .teal,
                        title: "Expanded Orphan Scan & Deep Named-Folder Mode",
                        description: "Standard orphan detection now catches modern reverse-DNS TLDs like company.* and ai.*, and an opt-in Deep scan toggle finds leftover plain app-named folders (e.g., dragged-to-Trash browser folders) flagged 'Named Folder · Verify'."
                    )
                }
                .padding(.vertical, 2)
                .padding(.trailing, 8)
            }
            .layoutPriority(1)

            Divider()

            HStack {
                Link("View Release Notes on GitHub", destination: URL(string: "https://github.com/marinegundoctor/macintize/releases/tag/v\(MacintizeConstants.version)")!)
                    .font(type.body)
                Spacer()
                Button("Continue") {
                    model.dismissWhatsNew()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 660, height: 560)
        .environment(\.appTypography, model.typography)
    }

    private func highlightRow(icon: String, color: Color, title: String, description: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 34, height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(color.opacity(0.14)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(type.rowTitle)
                Text(description)
                    .font(type.subtitle)
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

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
                    Text("Beta Pre-Release: Introducing Grooper — Browser Tab Groups & Bookmarks Manager")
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
                        title: "Grooper: Saved Tab Groups (LevelDB) Manager (Beta)",
                        description: "Bulk-inspect, search, filter, and delete Chromium Saved Tab Groups directly from Sync Data/LevelDB across Chrome, Brave, Edge, Arc, Comet, Vivaldi, and Chromium—writing proper Chrome Sync tombstones so deletions propagate cleanly."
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
                        title: "Enhanced Bookmarks Manager",
                        description: "Browse folders, filter duplicate URLs and empty folders, edit titles/URLs, move bookmarks between folders, and bulk-delete—automatically recomputing Chromium's Bookmarks MD5 checksum."
                    )
                    highlightRow(
                        icon: "archivebox.fill",
                        color: .teal,
                        title: "Automatic Backups, 1-Click Restore & Sidebar Toggle",
                        description: "Grooper requires the target browser to be closed before writing (with a polite Quit button), always saves a timestamped snapshot first, lets you restore Tab Groups, Bookmarks, or Both anytime, and can be toggled off in Settings → General."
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

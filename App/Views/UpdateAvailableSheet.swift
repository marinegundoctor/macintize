import AppKit
import MacintizeCore
import SwiftUI

struct UpdateAvailableSheet: View {
    @Bindable var model: AppViewModel
    let release: AppReleaseInfo
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var copiedBrewCommand = false

    private var brewUpgradeCommand: String {
        release.version.contains("-")
            ? "brew update && brew upgrade --cask macintize@beta"
            : "brew update && brew upgrade --cask macintize"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text("Update Available")
                            .font(.title2.weight(.semibold))
                        if release.version.contains("-") {
                            BadgePill(text: "Beta", tint: .purple)
                        }
                    }
                    HStack(spacing: 6) {
                        Text("v\(MacintizeConstants.version)")
                            .foregroundStyle(.secondary)
                        Image(systemName: "arrow.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("v\(release.version)")
                            .fontWeight(.semibold)
                            .foregroundStyle(Color.accentColor)
                    }
                    .font(.callout.monospacedDigit())
                }
                Spacer()
            }

            if !release.releaseNotes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("What's New")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    ScrollView {
                        ReleaseNotesMarkdownView(markdown: release.releaseNotes)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                    }
                    .frame(height: 230)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                }
            }

            // Homebrew 1-click copy bar
            HStack(spacing: 8) {
                Text(brewUpgradeCommand)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(brewUpgradeCommand, forType: .string)
                    copiedBrewCommand = true
                } label: {
                    Label(copiedBrewCommand ? "Copied" : "Copy Brew Command", systemImage: copiedBrewCommand ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .fixedSize()
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.08)))

            Divider()

            HStack(spacing: 10) {
                Button("Skip This Version") {
                    model.skipAvailableUpdate()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)

                Spacer()

                Button("Later") {
                    model.showUpdateSheet = false
                }
                .buttonStyle(.bordered)
                .fixedSize()

                Button("View on GitHub") {
                    NSWorkspace.shared.open(release.htmlURL)
                }
                .buttonStyle(.bordered)
                .fixedSize()

                if let dmgURL = release.dmgDownloadURL {
                    Button("Download DMG") {
                        NSWorkspace.shared.open(dmgURL)
                        model.showUpdateSheet = false
                    }
                    .buttonStyle(.borderedProminent)
                    .fixedSize()
                }
            }
        }
        .padding(22)
        .frame(width: 580)
        .environment(\.appTypography, model.typography)
    }
}

private struct ReleaseNotesMarkdownView: View {
    let markdown: String
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    private enum Block: Identifiable {
        case heading(id: Int, level: Int, text: String)
        case quote(id: Int, text: String)
        case bullet(id: Int, text: String)
        case codeBlock(id: Int, code: String)
        case paragraph(id: Int, text: String)

        var id: Int {
            switch self {
            case let .heading(id, _, _),
                 let .quote(id, _),
                 let .bullet(id, _),
                 let .codeBlock(id, _),
                 let .paragraph(id, _):
                return id
            }
        }
    }

    private var blocks: [Block] {
        var result: [Block] = []
        var inCodeBlock = false
        var codeLines: [String] = []
        var nextID = 0

        let rawLines = markdown
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n")

        for raw in rawLines {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if inCodeBlock {
                    let joined = codeLines.joined(separator: "\n")
                    if !joined.isEmpty {
                        result.append(.codeBlock(id: nextID, code: joined))
                        nextID += 1
                    }
                    codeLines.removeAll()
                    inCodeBlock = false
                } else {
                    inCodeBlock = true
                }
                continue
            }

            if inCodeBlock {
                codeLines.append(raw)
                continue
            }

            if trimmed.isEmpty { continue }

            if trimmed.hasPrefix("### ") {
                result.append(.heading(id: nextID, level: 3, text: String(trimmed.dropFirst(4))))
            } else if trimmed.hasPrefix("## ") {
                result.append(.heading(id: nextID, level: 2, text: String(trimmed.dropFirst(3))))
            } else if trimmed.hasPrefix("# ") {
                result.append(.heading(id: nextID, level: 1, text: String(trimmed.dropFirst(2))))
            } else if trimmed.hasPrefix("> ") {
                result.append(.quote(id: nextID, text: String(trimmed.dropFirst(2))))
            } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                result.append(.bullet(id: nextID, text: String(trimmed.dropFirst(2))))
            } else {
                result.append(.paragraph(id: nextID, text: trimmed))
            }
            nextID += 1
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(blocks) { block in
                switch block {
                case let .heading(_, level, text):
                    inlineText(text)
                        .font(level <= 2 ? type.rowTitle.weight(.semibold) : type.body.weight(.semibold))
                        .padding(.top, level <= 2 ? 4 : 2)
                case let .quote(_, text):
                    HStack(alignment: .top, spacing: 8) {
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(Color.accentColor.opacity(0.7))
                            .frame(width: 3)
                        inlineText(text)
                            .font(type.subtitle)
                            .foregroundStyle(AppTheme.secondaryText(colorScheme))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.accentColor.opacity(0.08)))
                case let .bullet(_, text):
                    HStack(alignment: .top, spacing: 6) {
                        Text("•")
                            .font(type.subtitle.weight(.bold))
                            .foregroundStyle(.secondary)
                        inlineText(text)
                            .font(type.subtitle)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                case let .codeBlock(_, code):
                    Text(code)
                        .font(type.monoDetail)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.06)))
                case let .paragraph(_, text):
                    inlineText(text)
                        .font(type.subtitle)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func inlineText(_ text: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        if let attr = try? AttributedString(markdown: text, options: options) {
            return Text(attr)
        }
        return Text(text)
    }
}

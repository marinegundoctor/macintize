import AppKit
import MacintizeCore
import SwiftUI

private enum DiagnosticSeverityFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case actions = "Actions"
    case warningsAndErrors = "Warnings & Errors"
    case debug = "Debug"

    var id: String { rawValue }
}

struct DiagnosticLogView: View {
    @Bindable var model: AppViewModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type

    @State private var severityFilter: DiagnosticSeverityFilter = .all
    @State private var searchText = ""
    @State private var showCopiedToast = false
    @State private var confirmClear = false

    private var filteredEntries: [DiagnosticLogEntry] {
        var list = model.diagnosticLogEntries
        switch severityFilter {
        case .all:
            break
        case .actions:
            list = list.filter { $0.severity == .action }
        case .warningsAndErrors:
            list = list.filter { $0.severity == .warning || $0.severity == .error }
        case .debug:
            list = list.filter { $0.severity == .debug }
        }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !q.isEmpty {
            list = list.filter {
                $0.category.lowercased().contains(q)
                    || $0.message.lowercased().contains(q)
                    || $0.severity.rawValue.lowercased().contains(q)
            }
        }
        return list
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Activity & Diagnostic Log")
                        .font(type.sectionTitle)
                    Text(DiagnosticLogger.shared.logFileURL.path)
                        .font(type.footnote.monospaced())
                        .foregroundStyle(AppTheme.secondaryText(colorScheme))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                Picker("Verbosity", selection: Binding(
                    get: { model.diagnosticLogVerbosity },
                    set: { model.setDiagnosticLogVerbosity($0) }
                )) {
                    ForEach(DiagnosticLogVerbosity.allCases) { v in
                        Text(v.rawValue).tag(v)
                    }
                }
                .frame(width: 240)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)

            Divider()

            HStack(spacing: 10) {
                Picker("Filter", selection: $severityFilter) {
                    ForEach(DiagnosticSeverityFilter.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 340)

                HStack(spacing: 5) {
                    Image(systemName: "magnifyingglass")
                        .font(.caption)
                        .foregroundStyle(AppTheme.mutedText(colorScheme))
                    TextField("Search category or message…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(type.subtitle)
                    if !searchText.isEmpty {
                        Button {
                            searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(AppTheme.mutedText(colorScheme))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(RoundedRectangle(cornerRadius: 7).fill(AppTheme.cardBackground(colorScheme)))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(AppTheme.cardBorder(colorScheme), lineWidth: 1))

                Button {
                    model.refreshDiagnosticLog()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .help("Reload log entries")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 8)

            Divider()

            if filteredEntries.isEmpty {
                ContentUnavailableView(
                    model.diagnosticLogVerbosity == .off ? "Logging Is Turned Off" : "No Matching Log Entries",
                    systemImage: "doc.text",
                    description: Text(model.diagnosticLogVerbosity == .off
                                      ? "Switch Verbosity to Brief or Verbose to start recording actions and diagnostics."
                                      : "Actions, warnings, errors, and lifecycle events will appear here automatically.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(filteredEntries) { entry in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 8) {
                            BadgePill(text: entry.severity.rawValue, tint: severityColor(entry.severity))
                            Text(entry.category)
                                .font(type.footnote.weight(.semibold))
                                .foregroundStyle(AppTheme.secondaryText(colorScheme))
                            Spacer()
                            Text(entry.timestampText)
                                .font(type.footnote.monospacedDigit())
                                .foregroundStyle(AppTheme.mutedText(colorScheme))
                        }
                        Text(entry.message)
                            .font(type.monoDetail)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)
            }

            Divider()

            HStack(spacing: 8) {
                Text("\(filteredEntries.count) entr\(filteredEntries.count == 1 ? "y" : "ies")")
                    .font(type.subtitle)
                    .foregroundStyle(AppTheme.secondaryText(colorScheme))

                if showCopiedToast {
                    Label("Copied redacted log!", systemImage: "checkmark.circle.fill")
                        .font(type.footnote.weight(.medium))
                        .foregroundStyle(.green)
                        .transition(.opacity)
                }

                Spacer()

                Button("Copy Redacted Log") {
                    let redacted = DiagnosticLogger.shared.readRawText(redacted: true)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(redacted.isEmpty ? "(log is empty)" : redacted, forType: .string)
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showCopiedToast = true
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(2))
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showCopiedToast = false
                        }
                    }
                }
                .buttonStyle(.bordered)
                .help("Copy log with /Users/<username> and full name automatically redacted for sharing")

                Button("Reveal in Finder") {
                    let target = FileManager.default.fileExists(atPath: DiagnosticLogger.shared.logFileURL.path)
                        ? DiagnosticLogger.shared.logFileURL
                        : DiagnosticLogger.shared.logDirectoryURL
                    NSWorkspace.shared.activateFileViewerSelecting([target])
                }
                .buttonStyle(.bordered)

                Button("Crash Reports") {
                    let reportsDir = SystemPaths.homeDirectory.appendingPathComponent("Library/Logs/DiagnosticReports", isDirectory: true)
                    NSWorkspace.shared.open(reportsDir)
                }
                .buttonStyle(.bordered)
                .help("Open ~/Library/Logs/DiagnosticReports for macOS .ips crash logs")

                Button("Clear", role: .destructive) {
                    confirmClear = true
                }
                .buttonStyle(.bordered)
                .disabled(model.diagnosticLogEntries.isEmpty)

                Button("Done") {
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
        }
        .frame(width: 820, height: 540)
        .environment(\.appTypography, model.typography)
        .onAppear {
            model.refreshDiagnosticLog()
        }
        .confirmationDialog("Clear diagnostic log?", isPresented: $confirmClear) {
            Button("Clear Log", role: .destructive) {
                model.clearDiagnosticLog()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func severityColor(_ severity: DiagnosticLogSeverity) -> Color {
        switch severity {
        case .info: return .secondary
        case .action: return .blue
        case .warning: return .orange
        case .error: return .red
        case .debug: return .purple
        }
    }
}

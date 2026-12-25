import AppKit
import MacintizeCore
import SwiftUI

enum AppTextSizeStep: Int, CaseIterable, Identifiable, Sendable {
    case compact = -1
    case standard = 0
    case comfortable = 1
    case large = 2
    case extraLarge = 3

    var id: Int { rawValue }

    var label: String {
        switch self {
        case .compact: return "Compact"
        case .standard: return "Default"
        case .comfortable: return "Comfortable"
        case .large: return "Large"
        case .extraLarge: return "Extra Large"
        }
    }

    var scale: CGFloat {
        switch self {
        case .compact: return 0.93
        case .standard: return 1.00
        case .comfortable: return 1.08
        case .large: return 1.15
        case .extraLarge: return 1.22
        }
    }
}

struct AppTypography: Sendable, Equatable {
    let step: AppTextSizeStep

    init(step: AppTextSizeStep = .standard) {
        self.step = step
    }

    private var s: CGFloat { step.scale }

    var sidebarItem: Font { .system(size: round(13.5 * s)) }
    var sectionTitle: Font { .system(size: round(15.0 * s), weight: .semibold) }
    var cardTitle: Font { .system(size: round(12.0 * s), weight: .medium) }
    var cardValue: Font { .system(size: round(22.0 * s), weight: .semibold) }
    var rowTitle: Font { .system(size: round(13.5 * s), weight: .medium) }
    var body: Font { .system(size: round(13.0 * s)) }
    var subtitle: Font { .system(size: round(12.0 * s)) }
    var footnote: Font { .system(size: round(11.0 * s)) }
    var badge: Font { .system(size: round(10.5 * s), weight: .medium) }
    var monoDetail: Font { .system(size: round(11.5 * s), design: .monospaced) }
}

private struct AppTypographyKey: EnvironmentKey {
    static let defaultValue = AppTypography(step: .standard)
}

extension EnvironmentValues {
    var appTypography: AppTypography {
        get { self[AppTypographyKey.self] }
        set { self[AppTypographyKey.self] = newValue }
    }
}

/// Adaptive contrast tokens that deepen subtle text and add crisp borders in Light Mode
/// without altering macintize's Dark Mode appearance.
enum AppTheme {
    static func secondaryText(_ scheme: ColorScheme) -> Color {
        scheme == .light ? Color.black.opacity(0.74) : Color.secondary
    }

    static func mutedText(_ scheme: ColorScheme) -> Color {
        scheme == .light ? Color.black.opacity(0.58) : Color.secondary.opacity(0.78)
    }

    static func cardBackground(_ scheme: ColorScheme) -> Color {
        scheme == .light ? Color.black.opacity(0.045) : Color.secondary.opacity(0.08)
    }

    static func cardBorder(_ scheme: ColorScheme) -> Color {
        scheme == .light ? Color.black.opacity(0.11) : Color.clear
    }
}

/// Reusable clickable API-key portal link + Copy URL button with an inline toast confirmation.
struct ProviderKeyPortalRow: View {
    let provider: AIAdvisorProvider
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.appTypography) private var type
    @State private var showCopiedToast = false

    var body: some View {
        if let url = provider.apiKeyPortalURL, let host = provider.apiKeyPortalHost {
            HStack(spacing: 8) {
                Button {
                    NSWorkspace.shared.open(url)
                } label: {
                    Label("Get API Key (\(host))", systemImage: "arrow.up.right.square")
                        .font(type.footnote)
                }
                .buttonStyle(.link)
                .help("Open \(url.absoluteString) in your default browser")

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(url.absoluteString, forType: .string)
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showCopiedToast = true
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .seconds(2))
                        withAnimation(.easeInOut(duration: 0.15)) {
                            showCopiedToast = false
                        }
                    }
                } label: {
                    Label("Copy URL", systemImage: "doc.on.doc")
                        .font(type.footnote)
                }
                .buttonStyle(.bordered)
                .controlSize(.mini)
                .help("Copy \(url.absoluteString) to clipboard")

                if showCopiedToast {
                    Label("Copied!", systemImage: "checkmark.circle.fill")
                        .font(type.footnote.weight(.medium))
                        .foregroundStyle(.green)
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }

                Spacer(minLength: 0)
            }
            .foregroundStyle(AppTheme.secondaryText(colorScheme))
        }
    }
}

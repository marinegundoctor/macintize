import SwiftUI

struct GuidedTourOverlayCard: View {
    let step: GuidedTourStep
    let totalSteps: Int
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onSkip: () -> Void
    @Environment(\.appTypography) private var type

    private var isFirst: Bool { step.rawValue == 0 }
    private var isLast: Bool { step.rawValue == totalSteps - 1 }
    private var scale: CGFloat { type.step.scale }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: step.icon)
                    .font(.system(size: round(17 * scale), weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(step.title)
                    .font(.system(size: round(17 * scale), weight: .semibold))
                    .lineLimit(2)
                Spacer(minLength: 8)
                Text("Step \(step.rawValue + 1) of \(totalSteps)")
                    .font(.system(size: round(12.5 * scale), weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                    .fixedSize()
            }

            Text(step.message)
                .font(.system(size: round(14.5 * scale)))
                .lineSpacing(3)
                .foregroundStyle(.primary.opacity(0.92))
                .fixedSize(horizontal: false, vertical: true)

            if let hint = step.shortcutHint {
                HStack(spacing: 6) {
                    Image(systemName: "keyboard")
                        .font(.system(size: round(12 * scale)))
                    Text(hint)
                        .font(.system(size: round(12.5 * scale), weight: .medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color.primary.opacity(0.06))
                )
            }

            Divider()

            HStack(spacing: 10) {
                Button("Skip Tour") {
                    onSkip()
                }
                .buttonStyle(.borderless)
                .font(.system(size: round(13.5 * scale)))
                .foregroundStyle(.secondary)

                Spacer()

                if !isFirst {
                    Button("Back") {
                        onPrevious()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
                    .font(.system(size: round(13.5 * scale), weight: .medium))
                }

                Button(isLast ? "Done" : "Next") {
                    onNext()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
                .font(.system(size: round(13.5 * scale), weight: .medium))
            }
        }
        .padding(20)
        .frame(width: 480)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.accentColor.opacity(0.45), lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(0.26), radius: 20, x: 0, y: 10)
    }
}

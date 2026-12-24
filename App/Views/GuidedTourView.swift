import SwiftUI

struct GuidedTourOverlayCard: View {
    let step: GuidedTourStep
    let totalSteps: Int
    let onPrevious: () -> Void
    let onNext: () -> Void
    let onSkip: () -> Void

    private var isFirst: Bool { step.rawValue == 0 }
    private var isLast: Bool { step.rawValue == totalSteps - 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: step.icon)
                    .font(.headline)
                    .foregroundStyle(Color.accentColor)
                Text(step.title)
                    .font(.headline)
                Spacer()
                Text("Step \(step.rawValue + 1) of \(totalSteps)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
            }

            Text(step.message)
                .font(.callout)
                .foregroundStyle(.primary.opacity(0.9))
                .fixedSize(horizontal: false, vertical: true)

            if let hint = step.shortcutHint {
                HStack(spacing: 4) {
                    Image(systemName: "keyboard")
                        .font(.caption2)
                    Text(hint)
                        .font(.caption2.weight(.medium))
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.primary.opacity(0.06))
                )
            }

            Divider()

            HStack(spacing: 8) {
                Button("Skip Tour") {
                    onSkip()
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)

                Spacer()

                if !isFirst {
                    Button("Back") {
                        onPrevious()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }

                Button(isLast ? "Done" : "Next") {
                    onNext()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(16)
        .frame(width: 390)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.regularMaterial)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(Color.accentColor.opacity(0.45), lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(0.24), radius: 18, x: 0, y: 8)
    }
}

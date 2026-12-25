import MacintizeCore
import SwiftUI

struct UpdateReminderSheet: View {
    @Bindable var model: AppViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                    .font(.system(size: 36))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Stay Notified About Updates?")
                        .font(.title3.weight(.semibold))
                    Text("Automatic checks are currently turned off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Text("macintize can check GitHub Releases once a day and let you know when a new version is out. It never downloads or installs updates automatically, and sends zero telemetry.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Image(systemName: "lock.shield")
                    .foregroundStyle(.green)
                    .font(.caption)
                Text("You can toggle this anytime in Settings → General → Updates.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))

            Divider()

            HStack(spacing: 8) {
                Button("Stop Bugging Me") {
                    model.suppressUpdateReminderForever()
                }
                .buttonStyle(.bordered)
                .fixedSize()

                Spacer()

                Button("Remind Me in 30 Days") {
                    model.snoozeUpdateReminderThirtyDays()
                }
                .buttonStyle(.bordered)
                .fixedSize()

                Button("Enable Update Checks") {
                    model.enableAutoUpdatesFromReminder()
                }
                .buttonStyle(.borderedProminent)
                .fixedSize()
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 520)
    }
}

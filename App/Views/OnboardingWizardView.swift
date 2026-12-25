import AppKit
import MacintizeCore
import SwiftUI

struct OnboardingWizardView: View {
    @Bindable var model: AppViewModel
    @State private var startTourAfterClose = true
    @State private var isChecking = false

    private var hasFullDiskAccess: Bool {
        model.doctorReport?.hasFullDiskAccess == true
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome to macintize")
                        .font(.title2.weight(.semibold))
                    Text("Permissions & Setup Wizard")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            // Live Full Disk Access status banner
            HStack(spacing: 10) {
                Circle()
                    .fill(hasFullDiskAccess ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hasFullDiskAccess ? "Full Disk Access Granted" : "Limited Access (Full Disk Access Not Granted)")
                        .font(.callout.weight(.semibold))
                    Text(hasFullDiskAccess
                         ? "macintize has full visibility into app containers, Library folders, and leftover files."
                         : "You can still use macintize now, though some sandbox containers and protected Library folders will be skipped.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill((hasFullDiskAccess ? Color.green : Color.orange).opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke((hasFullDiskAccess ? Color.green : Color.orange).opacity(0.30), lineWidth: 1)
            )

            if hasFullDiskAccess {
                VStack(alignment: .leading, spacing: 8) {
                    Text("You're all set!")
                        .font(.headline)
                    Text("Full Disk Access is active (notice the green dot in the bottom-left corner). Take the quick guided tour to see where every tool lives and how the safety options work.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 3) {
                        Toggle("Check for updates automatically (opt-in)", isOn: Binding(
                            get: { model.autoCheckUpdates },
                            set: { model.setAutoCheckUpdates($0) }
                        ))
                        .font(.callout)
                        Text("Queries GitHub Releases at most once per day. No telemetry or tracking.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 6)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("How to grant Full Disk Access (recommended)")
                        .font(.headline)
                    Text("Full Disk Access is optional, but strongly recommended for the best accuracy and ease of use when finding related app files, orphaned Library items, and containers.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 8) {
                        wizardStepRow(
                            number: "1",
                            text: "Click Open System Settings below (or click the orange Limited Access dot in the bottom-left corner anytime)."
                        )
                        wizardStepRow(
                            number: "2",
                            text: "In System Settings → Privacy & Security → Full Disk Access, toggle macintize ON."
                        )
                        wizardStepRow(
                            number: "3",
                            text: "Accept macOS's Quit & Reopen prompt. When macintize reopens, the bottom-left dot should turn green and the guided tour should launch automatically."
                        )
                    }
                    .padding(.top, 2)

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(.top, 1)
                        Text("If the dot fails to turn green (especially after an update): macOS ties permissions to each ad-hoc build. If macintize is already listed and ON, select it, click − to remove the old entry, click + to add /Applications/macintize.app, then accept Quit & Reopen.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.05)))
                }

                Toggle("Start Guided Tour after closing", isOn: $startTourAfterClose)
                    .font(.callout)

                VStack(alignment: .leading, spacing: 2) {
                    Toggle("Check for updates automatically (opt-in)", isOn: Binding(
                        get: { model.autoCheckUpdates },
                        set: { model.setAutoCheckUpdates($0) }
                    ))
                    .font(.callout)
                    Text("Queries GitHub Releases at most once per day. No telemetry or tracking.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 0)

            Divider()

            HStack(spacing: 10) {
                if hasFullDiskAccess {
                    Button("Skip Tour") {
                        model.completeOnboarding(startTour: false)
                    }
                    .buttonStyle(.bordered)
                    .fixedSize()
                    Spacer()
                    Button("Start Guided Tour") {
                        model.completeOnboarding(startTour: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .fixedSize()
                } else {
                    Button("Continue in Limited Mode") {
                        model.completeOnboarding(startTour: startTourAfterClose)
                    }
                    .buttonStyle(.bordered)
                    .fixedSize()
                    Spacer()
                    Button {
                        isChecking = true
                        Task {
                            await model.refreshDoctor()
                            isChecking = false
                        }
                    } label: {
                        if isChecking {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text("Check Again")
                        }
                    }
                    .buttonStyle(.bordered)
                    .fixedSize()
                    .disabled(isChecking)

                    Button("Open System Settings") {
                        model.markExpectingRestartForPermissions()
                        model.openFullDiskAccessSettings()
                    }
                    .buttonStyle(.borderedProminent)
                    .fixedSize()
                }
            }
        }
        .padding(24)
        .frame(width: 560, height: 565)
        .task {
            await model.refreshDoctor()
        }
    }

    private func wizardStepRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.accentColor))
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

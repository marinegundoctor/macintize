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
        VStack(alignment: .leading, spacing: 18) {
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
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Why Full Disk Access is recommended")
                        .font(.headline)
                    Text("Granting Full Disk Access is optional, but strongly recommended for the best accuracy and ease of use when finding related app files, orphaned Library items, and containers.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    VStack(alignment: .leading, spacing: 8) {
                        wizardStepRow(number: "1", text: "Click Open Full Disk Access Settings below (or click the orange Limited Access dot anytime).")
                        wizardStepRow(number: "2", text: "Toggle macintize ON inside System Settings → Privacy & Security → Full Disk Access.")
                        wizardStepRow(number: "3", text: "Accept macOS's Quit & Reopen prompt. When macintize reopens, the status dot turns green and the guided tour launches automatically.")
                    }
                    .padding(.top, 2)
                }

                Toggle("Start Guided Tour after closing", isOn: $startTourAfterClose)
                    .font(.callout)
                    .padding(.top, 2)
            }

            Spacer(minLength: 0)

            Divider()

            HStack(spacing: 10) {
                if hasFullDiskAccess {
                    Button("Skip Tour") {
                        model.completeOnboarding(startTour: false)
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                    Button("Start Guided Tour") {
                        model.completeOnboarding(startTour: true)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    Button("Continue in Limited Mode") {
                        model.completeOnboarding(startTour: startTourAfterClose)
                    }
                    .buttonStyle(.bordered)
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
                    .disabled(isChecking)

                    Button("Open Full Disk Access Settings") {
                        model.markExpectingRestartForPermissions()
                        model.openFullDiskAccessSettings()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(24)
        .frame(width: 540, height: 470)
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

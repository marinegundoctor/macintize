import AppKit
import MacintizeCore
import SwiftUI

struct OnboardingWizardView: View {
    @Bindable var model: AppViewModel
    @Environment(\.appTypography) private var type
    @State private var wizardPage: Int = 0
    @State private var startTourAfterClose = true
    @State private var isChecking = false

    private var hasFullDiskAccess: Bool {
        model.doctorReport?.hasFullDiskAccess == true
    }

    private var appleStatus: AppleIntelligenceStatus {
        AIAdvisorEngine.appleIntelligenceStatus()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 54, height: 54)
                VStack(alignment: .leading, spacing: 3) {
                    Text(wizardPage == 0 ? "Welcome to macintize" : "Meet Your Local AI Storage Advisor")
                        .font(.title2.weight(.semibold))
                    Text(wizardPage == 0 ? "Step 1 of 2 · Permissions & Updates" : "Step 2 of 2 · On-Device Apple Intelligence")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 6) {
                    Circle()
                        .fill(wizardPage == 0 ? Color.accentColor : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                    Circle()
                        .fill(wizardPage == 1 ? Color.purple : Color.secondary.opacity(0.3))
                        .frame(width: 7, height: 7)
                }
            }

            Divider()

            ScrollView(.vertical, showsIndicators: true) {
                if wizardPage == 0 {
                    permissionsPage
                } else {
                    aiShowcasePage
                }
            }
            .layoutPriority(1)

            Divider()

            HStack(spacing: 10) {
                if wizardPage == 0 {
                    if !hasFullDiskAccess {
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
                        .buttonStyle(.bordered)
                        .fixedSize()
                    }
                    Spacer()
                    Button("Next: AI Storage Advisor →") {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            wizardPage = 1
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .fixedSize()
                } else {
                    Button("← Back") {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            wizardPage = 0
                        }
                    }
                    .buttonStyle(.bordered)
                    .fixedSize()

                    Spacer()

                    Button("Finish Without Tour") {
                        model.completeOnboarding(startTour: false)
                    }
                    .buttonStyle(.bordered)
                    .fixedSize()

                    Button(startTourAfterClose ? "Start Guided Tour" : "Get Started") {
                        model.completeOnboarding(startTour: startTourAfterClose)
                    }
                    .buttonStyle(.borderedProminent)
                    .fixedSize()
                }
            }
        }
        .padding(24)
        .frame(width: 620, height: 610)
        .environment(\.appTypography, model.typography)
        .task {
            await model.refreshDoctor()
        }
    }

    private var permissionsPage: some View {
        VStack(alignment: .leading, spacing: 14) {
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
                    Text("Permissions are all set!")
                        .font(.headline)
                    Text("Full Disk Access is active (notice the green dot in the bottom-left corner). Click Next to preview macintize's built-in local AI Storage Advisor.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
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
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Toggle("Check for updates automatically (opt-in)", isOn: Binding(
                    get: { model.autoCheckUpdates },
                    set: { model.setAutoCheckUpdates($0) }
                ))
                .font(.callout)
                Text("Queries GitHub Releases at most once per day. Never auto-downloads or sends telemetry.")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if model.autoCheckUpdates || MacintizeConstants.isPrereleaseBuild {
                    Toggle("Include beta pre-releases", isOn: Binding(
                        get: { model.includeBetaUpdates },
                        set: { model.setIncludeBetaUpdates($0) }
                    ))
                    .font(.callout)
                    .padding(.top, 2)
                }
            }
        }
        .padding(.vertical, 4)
        .padding(.trailing, 6)
    }

    private var aiShowcasePage: some View {
        VStack(alignment: .leading, spacing: 14) {
            benefitCard(
                icon: "sparkles",
                tint: .purple,
                title: "Plain-English File, Cache & App Explanations",
                body: "Unsure if a Library folder, Developer Cache, LaunchAgent, or Homebrew package is safe to remove? Click Ask AI anywhere for a clear breakdown—plus automatic one-line descriptions right beneath your installed apps."
            )

            benefitCard(
                icon: "lock.shield.fill",
                tint: .green,
                title: "100% Local on Your Mac with Apple Intelligence",
                body: "macintize uses Apple's built-in on-device model by default: completely free, fast, zero accounts or API keys, and zero network requests. Your data never leaves this Mac. It is strictly read-only and never deletes files."
            )

            benefitCard(
                icon: "slider.horizontal.3",
                tint: .blue,
                title: "Switch Providers or Models Anytime",
                body: "Prefer Google Gemini, Anthropic Claude, OpenAI, DeepInfra, OpenRouter, or a local Ollama / LM Studio / MLX server? You can change your provider, pick any model (with $–$$$$$ cost badges), or adjust fallback behavior anytime in Settings → AI Advisor."
            )

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                if appleStatus.isAvailable {
                    Toggle(isOn: Binding(
                        get: { model.aiAdvisorEnabled },
                        set: { model.setAIAdvisorEnabled($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable AI Storage Advisor (On-Device Apple Intelligence)")
                                .font(.callout.weight(.semibold))
                            Text("Free · 100% local · No API key. Uncheck here anytime if you prefer to turn off all AI features.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(.switch)
                } else {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple Intelligence isn't ready on this Mac")
                                .font(.callout.weight(.semibold))
                            Text(appleStatus.unavailableReason ?? "Enable Apple Intelligence in System Settings, or configure your own API key later in Settings → AI Advisor.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 10).fill(Color.purple.opacity(0.08)))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.purple.opacity(0.24), lineWidth: 1)
            )

            Toggle("Start the interactive Guided Tour after setup", isOn: $startTourAfterClose)
                .font(.callout)
                .padding(.top, 2)
        }
        .padding(.vertical, 4)
        .padding(.trailing, 6)
    }

    private func benefitCard(icon: String, tint: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 9).fill(tint.opacity(0.14)))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(body)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.04)))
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

private extension AppleIntelligenceStatus {
    var unavailableReason: String? {
        if case let .unavailable(reason) = self { return reason }
        return nil
    }
}

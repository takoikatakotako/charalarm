import SwiftUI
import UserNotifications

struct TutorialFinallyView: View {
    let character: TutorialCharacter
    let appearance: CharaAppearanceKind?
    let weatherRegion: WeatherRegion?
    let mentionNews: Bool
    let onBack: () -> Void

    @State private var registration = TutorialRegistration()
    @State private var isFinishing = false
    @State private var showError = false

    var body: some View {
        TutorialPage(step: 7, onBack: {
            if !isFinishing { onBack() }
        }) {
            VStack(spacing: 16) {
                TutorialPortrait(character: character, useIllustration: true, appearance: appearance)
                    .frame(width: 164, height: 164)
                    .background(Color.brand.opacity(0.15), in: Circle())
                    .clipShape(Circle())
                    .accessibilityHidden(true)
                Text(String(localized: "tutorial-finish-title"))
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(String(localized: "tutorial-finish-message \(character.name)"))
                    .foregroundStyle(.secondary)
                Text(String(localized: "tutorial-finish-alarm-calls"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Label(String(localized: "tutorial-finish-first-alarm"), systemImage: "alarm")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.brand)
                    .padding(12)
                    .background(Color.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            }
            .multilineTextAlignment(.center)
            .padding(24)
        } footer: {
            VStack(spacing: 8) {
                if isFinishing {
                    ProgressView(String(localized: "tutorial-finishing"))
                        .padding(.bottom, 4)
                }
                Button(String(localized: "tutorial-allow-notifications-and-start")) {
                    finish(allowNotifications: true)
                }
                .buttonStyle(.primary)
                .accessibilityIdentifier("tutorial-allow-notifications")
                Button(String(localized: "tutorial-notifications-later")) {
                    finish(allowNotifications: false)
                }
                .font(.body.weight(.semibold))
                .frame(minHeight: 44)
                .accessibilityIdentifier("tutorial-skip-notifications")
            }
            .disabled(isFinishing)
        }
        .alert(String(localized: "tutorial-setup-failed"), isPresented: $showError) {
            Button(String(localized: "common-close"), role: .cancel) {}
        } message: {
            Text(String(localized: "tutorial-setup-failed-message"))
        }
    }

    private func finish(allowNotifications: Bool) {
        guard !isFinishing else { return }
        isFinishing = true
        Task {
            defer { isFinishing = false }
            do {
                try await registration.finish(character: character, appearance: appearance, weatherRegion: weatherRegion, mentionNews: mentionNews)
                if allowNotifications {
                    let granted = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                    if granted == true {
                        UIApplication.shared.registerForRemoteNotifications()
                    }
                }
                NotificationCenter.default.post(name: NSNotification.doneTutorial, object: nil)
            } catch {
                CharalarmLogger.error("チュートリアルを完了できませんでした", error: error)
                showError = true
            }
        }
    }
}

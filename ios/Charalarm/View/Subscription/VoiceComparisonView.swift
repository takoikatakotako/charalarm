import SwiftUI

/// 無料の声と、プレミアムのキャラの声の聞きくらべ（プレミアムの特典の1つ目）
struct VoiceComparisonView: View {
    @State private var player = VoiceComparisonPlayer()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "voice-comparison-title"))
                    .font(.headline)
                Text(String(localized: "voice-comparison-description"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let language = player.substituteLanguage {
                Text(language == .japanese
                     ? String(localized: "voice-comparison-japanese-sample") : String(localized: "voice-comparison-english-sample"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("voice-comparison-sample-language")
            }
            row(.everyday, title: String(localized: "voice-comparison-everyday"), note: String(localized: "voice-comparison-everyday-note"))
            row(.character, title: String(localized: "voice-comparison-character"), note: String(localized: "subscription-title"))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .task {
            await player.loadLanguage()
        }
        .onDisappear {
            player.close()
        }
    }

    private func row(_ voice: VoiceComparisonPlayer.Voice, title: String, note: String) -> some View {
        let isActive = player.active == voice
        let status = player.isPreparing ? String(localized: "voice-comparison-preparing") : String(localized: "voice-comparison-playing")
        return Button {
            player.toggle(voice)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(voice == .character ? Color.brand : Color(.systemGray))
                    if isActive, player.isPreparing {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: isActive ? "stop.fill" : "play.fill")
                            .foregroundStyle(.white)
                    }
                }
                .frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.primary)
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(title)
        .accessibilityValue(isActive ? status : "")
        .accessibilityIdentifier("voice-comparison-\(voice.rawValue)")
    }
}

#Preview {
    VoiceComparisonView()
        .padding()
        .background(Color(.systemGroupedBackground))
}

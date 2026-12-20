import AVFoundation
import SwiftUI

/// 設定の「電話と会話」。言語・電話の長さ・電話の最初に話すこと
struct ConversationConfigView: View {
    /// WeatherKit のデータ提供元のページ（Apple Weather の表記と一緒に出す）
    private static let weatherLegalAttributionURL = URL(string: "https://weatherkit.apple.com/legal-attribution.html")!

    @Bindable var viewState: ConfigViewState

    var body: some View {
        Form {
            Section {
                Picker(String(localized: "config-conversation-language"), selection: $viewState.conversationLanguage) {
                    ForEach(ConversationLanguage.allCases) { language in
                        Text(language.displayName).tag(language)
                    }
                }
            } footer: {
                Text(String(localized: "config-conversation-language-footer"))
            }

            Section {
                Picker(String(localized: "config-call-time-limit"), selection: $viewState.callTimeLimit) {
                    ForEach(CallTimeLimit.allCases) { limit in
                        Text(limit.displayName).tag(limit)
                    }
                }
            } footer: {
                Text(String(localized: "config-call-time-limit-footer"))
            }

            Section {
                Picker(String(localized: "config-weather-region"), selection: $viewState.weatherRegion) {
                    Text(String(localized: "config-weather-region-none")).tag(WeatherRegion?.none)
                    ForEach(WeatherRegion.all) { region in
                        Text(region.displayName).tag(WeatherRegion?.some(region))
                    }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(String(localized: "config-weather-region-footer"))
                    // WeatherKit の利用条件: Apple Weather の表記と、データ提供元のページへのリンクを出す
                    HStack(spacing: 8) {
                        Text(verbatim: "\u{F8FF} Weather")
                        Link(String(localized: "config-weather-data-sources"), destination: Self.weatherLegalAttributionURL)
                    }
                }
            }

            Section {
                Toggle(String(localized: "config-mention-news-on-call"), isOn: $viewState.mentionNewsOnCall)
            } footer: {
                Text(String(localized: "config-mention-news-on-call-footer"))
            }

            if viewState.isShowingADs {
                freeVoiceSection
            }
        }
        .navigationTitle(String(localized: "config-conversation"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private var freeVoiceSection: some View {
        let preferredLanguage = viewState.conversationLanguage
        return Section {
            LabeledContent(ConversationLanguage.japanese.displayName, value: ChibiTextToSpeechRepository.voiceName)
            if preferredLanguage != .japanese {
                let voice = SystemTextToSpeechRepository.voice(for: preferredLanguage)
                LabeledContent(preferredLanguage.displayName) {
                    Text(voice.map { "\($0.name)（\(Self.qualityName($0.quality))）" } ?? "-")
                }
            }
        } header: {
            Text(String(localized: "config-system-voice"))
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "config-chibi-voice-footer"))
                if preferredLanguage != .japanese {
                    Text(String(localized: "config-system-voice-footer"))
                }
            }
        }
    }

    private static func qualityName(_ quality: AVSpeechSynthesisVoiceQuality) -> String {
        switch quality {
        case .premium: return String(localized: "config-system-voice-quality-premium")
        case .enhanced: return String(localized: "config-system-voice-quality-enhanced")
        default: return String(localized: "config-system-voice-quality-default")
        }
    }
}

#Preview {
    NavigationStack {
        ConversationConfigView(viewState: ConfigViewState())
    }
}

import SwiftUI

struct TutorialHolderView: View {
    private enum Step {
        case introduction, characters, privacy, call, guide, tracking, finish
    }

    @State private var step: Step = .introduction
    @State private var selectedCharacter: TutorialCharacter?
    /// 選んだ見た目（キャラごと）
    @State private var appearances: [TutorialCharacter.ID: CharaAppearanceKind] = [:]
    @State private var characters: [TutorialCharacter]?
    @State private var isAgeConfirmed = false
    @State private var weatherRegion = UserDefaultsRepository().getWeatherRegion()
    @State private var mentionNews = UserDefaultsRepository().getMentionNewsOnCall()

    private var selectedAppearance: CharaAppearanceKind? {
        selectedCharacter.flatMap { appearances[$0.id] }
    }

    var body: some View {
        switch step {
        case .introduction:
            TutorialIntroductionView { step = .characters }
        case .characters:
            TutorialCharaListView(characters: $characters, selection: $selectedCharacter, appearances: $appearances) {
                step = .introduction
            } onContinue: {
                step = .privacy
            }
        case .privacy:
            if let selectedCharacter {
                TutorialAcceptPrivacyPolicyView(character: selectedCharacter, isAgeConfirmed: $isAgeConfirmed) {
                    step = .characters
                } onContinue: {
                    step = .call
                }
            }
        case .call:
            if let selectedCharacter {
                TutorialCallView(character: selectedCharacter, appearance: selectedAppearance) {
                    step = .privacy
                } onContinue: {
                    step = .guide
                }
            }
        case .guide:
            if let selectedCharacter {
                TutorialGuideView(character: selectedCharacter, weatherRegion: $weatherRegion, mentionNews: $mentionNews) {
                    step = .call
                } onContinue: {
                    step = .tracking
                }
            }
        case .tracking:
            if let selectedCharacter {
                TutorialRequireTrackingView(character: selectedCharacter) {
                    step = .finish
                }
            }
        case .finish:
            if let selectedCharacter {
                TutorialFinallyView(character: selectedCharacter, appearance: selectedAppearance, weatherRegion: weatherRegion, mentionNews: mentionNews) {
                    step = .guide
                }
            }
        }
    }
}

#Preview {
    TutorialHolderView()
}

import SwiftUI

struct TutorialCallView: View {
    @State private var viewState: TutorialCallViewState
    @AppStorage(TopBackground.defaultsKey) private var selectedBackground = TopBackground.washitsu.rawValue
    private let appearance: CharaAppearanceKind?
    private let onBack: () -> Void
    private let onContinue: () -> Void

    init(character: TutorialCharacter, appearance: CharaAppearanceKind? = nil, onBack: @escaping () -> Void, onContinue: @escaping () -> Void) {
        _viewState = State(initialValue: TutorialCallViewState(character: character))
        self.appearance = appearance
        self.onBack = onBack
        self.onContinue = onContinue
    }

    var body: some View {
        ZStack {
            video

            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.68), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 250)
                Spacer(minLength: 0)
                LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 335)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 0) {
                TutorialProgressHeader(step: 4, onBack: onBack)
                    .foregroundStyle(.white)
                callHeader
                Spacer(minLength: 0)
                if viewState.phase == .incoming {
                    incomingActions
                } else {
                    conversationActions
                }
            }
            .padding(.bottom, 12)
        }
        .onAppear { viewState.onAppear() }
        .onDisappear { viewState.onDisappear() }
    }

    private var video: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Image(TopBackground.from(selectedBackground).image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()

                switch viewState.character.model(appearance: appearance) {
                case .vrm(let modelFileURL):
                    CharaVRMView(
                        charaID: viewState.character.id,
                        modelFileURL: modelFileURL,
                        framing: .bust,
                        mouthTrack: viewState.mouthTrack,
                        fallbackImage: TutorialPortrait.bundledArt(charaID: viewState.character.id, appearance: appearance)
                    )
                    .frame(width: geometry.size.width, height: geometry.size.height * 0.8)
                case .live2D(let modelFileURL):
                    // お試しの電話のために大きいモデルをダウンロードさせないよう、プレビューの動画を出す（口は動かない）
                    CharaModelPreviewView(model: .live2D(modelFileURL)) { portrait } failure: { portrait }
                        .aspectRatio(1, contentMode: .fill)
                        .frame(width: geometry.size.width, height: geometry.size.height * 0.72, alignment: .bottom)
                case nil:
                    portrait
                        .frame(width: geometry.size.width, height: geometry.size.height * 0.72, alignment: .bottom)
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var portrait: some View {
        TutorialPortrait(character: viewState.character, useIllustration: true, appearance: appearance)
    }

    private var callHeader: some View {
        VStack(spacing: 8) {
            let isIncoming = viewState.phase == .incoming
            let callKey: String.LocalizationValue = viewState.character.supportsConversation ? "tutorial-practice-call" : "tutorial-voice-sample"
            Label(String(localized: isIncoming ? "tutorial-practice-incoming" : callKey), systemImage: isIncoming ? "phone.arrow.down.left" : "waveform")
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.black.opacity(0.4), in: Capsule())

            Text(viewState.character.name)
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
                .accessibilityValue(appearance?.displayName ?? "")
                .accessibilityIdentifier("tutorial-caller")
        }
        .foregroundStyle(.white)
        .padding(.top, 12)
    }

    private var incomingActions: some View {
        HStack(spacing: 64) {
            VStack(spacing: 6) {
                CallActionButton(kind: .decline, size: 60, action: onContinue)
                    .accessibilityLabel(String(localized: "tutorial-skip-call"))
                    .accessibilityIdentifier("tutorial-skip-call")
                Text(String(localized: "tutorial-skip-call"))
                    .accessibilityHidden(true)
            }
            VStack(spacing: 6) {
                CallActionButton(kind: .answer, size: 60) { viewState.answerButtonTapped() }
                    .accessibilityLabel(String(localized: "tutorial-answer-call"))
                    .accessibilityIdentifier("answer")
                Text(String(localized: "tutorial-answer-call"))
                    .accessibilityHidden(true)
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.vertical, 8)
    }

    private var conversationActions: some View {
        VStack(spacing: 9) {
            if viewState.phase == .listening {
                Text(String(localized: "tutorial-yui-say-something"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                CallMicIndicator(level: viewState.listener.level, isListening: true)
                if !viewState.listener.heardText.isEmpty {
                    caption(viewState.listener.heardText, speaker: String(localized: "tutorial-call-you"))
                }
            } else {
                switch viewState.subtitle {
                case .spoken(let text):
                    caption(text, speaker: viewState.character.name)
                case .guidance(let text):
                    caption(text)
                case nil:
                    EmptyView()
                }
            }

            if viewState.showsVoiceNote {
                caption(String(localized: "tutorial-call-voice-note"))
            }

            if viewState.phase == .askingPermission {
                permissionCard
            } else if viewState.phase == .finished {
                Button(String(localized: "common-next"), action: onContinue)
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("tutorial-call-next")
            } else {
                Button(String(localized: "tutorial-skip-call"), action: onContinue)
                    .foregroundStyle(.white)
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 24)
    }

    private func caption(_ text: String, speaker: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let speaker {
                Text(speaker)
                    .font(.caption.weight(.semibold))
            } else {
                Label(String(localized: "tutorial-call-guide"), systemImage: "info.circle")
                    .font(.caption.weight(.semibold))
            }
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .foregroundStyle(.white)
        .background(.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 16))
    }

    private var permissionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(String(localized: "tutorial-mic-permission-title"), systemImage: "mic.fill")
                .font(.headline)
            Text(String(localized: "tutorial-mic-permission-message"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button(String(localized: "tutorial-mic-permission-allow")) {
                viewState.permissionChoiceMade(allow: true)
            }
            .buttonStyle(.primary)
            .accessibilityIdentifier("tutorial-use-microphone")
            Button(String(localized: "tutorial-mic-permission-later")) {
                viewState.permissionChoiceMade(allow: false)
            }
            .font(.subheadline.weight(.semibold))
            .frame(maxWidth: .infinity, minHeight: 44)
            .accessibilityIdentifier("tutorial-skip-microphone")
        }
        .padding(12)
        .background(TutorialPalette.surface, in: RoundedRectangle(cornerRadius: 18))
    }
}

#Preview {
    TutorialCallView(character: .yui, onBack: {}, onContinue: {})
}

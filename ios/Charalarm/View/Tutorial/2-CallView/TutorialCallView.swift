import SwiftUI

struct TutorialCallView: View {
    @State var viewState = TutorialCallViewState()

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(.systemBackground)
                .ignoresSafeArea()

            if let modelFileURL = TutorialCallViewState.modelFileURL {
                CharaVRMView(
                    charaID: TutorialCallViewState.charaID,
                    modelFileURL: modelFileURL,
                    framing: .bust,
                    mouthTrack: viewState.mouthTrack
                )
                .ignoresSafeArea()
            }

            if viewState.phase != .incoming {
                talkingOverlay
            }

            if viewState.phase == .incoming {
                incomingOverlay
                    .transition(.opacity)
            }
        }
        .onAppear {
            viewState.onAppear()
        }
        .onDisappear {
            viewState.onDisappear()
        }
        .navigationTitle("")
        .toolbar(.hidden, for: .navigationBar)
    }

    /// 着信の画面
    private var incomingOverlay: some View {
        ZStack {
            CallBackground()
            VStack {
                CallerNameText(name: String(localized: "tutorial-yui-name"))
                    .padding(.top, 120)
                Spacer()
                HStack {
                    NavigationLink {
                        TutorialThirdView()
                    } label: {
                        Image(systemName: "phone.down.fill")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 76, height: 76)
                            .background(Color(.callRed), in: Circle())
                    }
                    Spacer()
                    CallActionButton(kind: .answer) {
                        viewState.answerButtonTapped()
                    }
                }
                .padding(.horizontal, 56)
                .padding(.bottom, 64)
            }
        }
        .ignoresSafeArea()
    }

    /// 話しているあいだの字幕・マイク・ボタン
    private var talkingOverlay: some View {
        VStack(spacing: 16) {
            Spacer()

            if !viewState.userText.isEmpty || viewState.phase == .listening {
                let text = viewState.phase == .listening ? viewState.listener.heardText : viewState.userText
                if !text.isEmpty {
                    Text(text)
                        .font(.body)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Color(.callGreen).opacity(0.9), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }

            if viewState.phase == .speaking || viewState.phase == .finished {
                Text(viewState.subtitle)
                    .font(.body)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }

            if viewState.phase == .listening {
                VStack(spacing: 8) {
                    Text(String(localized: "tutorial-yui-say-something"))
                        .font(.subheadline.weight(.semibold))
                    CallMicIndicator(level: viewState.listener.level, isListening: true)
                }
                .padding(.vertical, 8)
            }

            if viewState.phase == .askingPermission {
                permissionCard
            }

            if viewState.phase == .finished {
                NavigationLink {
                    TutorialThirdView()
                } label: {
                    TutorialButtonContent(text: String(localized: "common-next"))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }

    /// マイクと音声認識を使う理由を伝えてから、許可を求める
    private var permissionCard: some View {
        VStack(spacing: 12) {
            Image(systemName: "mic.fill")
                .font(.title2)
                .foregroundStyle(Color(.callGreen))
            Text(String(localized: "tutorial-mic-permission-title"))
                .font(.headline)
            Text(String(localized: "tutorial-mic-permission-message"))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                viewState.permissionChoiceMade(allow: true)
            } label: {
                TutorialButtonContent(text: String(localized: "tutorial-mic-permission-allow"))
            }
            Button(String(localized: "tutorial-mic-permission-later")) {
                viewState.permissionChoiceMade(allow: false)
            }
            .font(.body.weight(.semibold))
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

#Preview {
    NavigationStack {
        TutorialCallView()
    }
}

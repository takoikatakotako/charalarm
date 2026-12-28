import SwiftUI

/// ダウンロードの画面の形（キャラの絵・進み具合・下のボタン）。キャラ選び・起動時・チュートリアルの最後で使う。
struct CharaDownloadPage<Actions: View>: View {
    let character: TutorialCharacter
    /// 選んだ見た目。見た目が一つだけのキャラでは nil
    let appearance: CharaAppearanceKind?
    let phase: ResourceDownloadViewState.Phase
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            CharaDownloadStatus(
                character: character,
                kind: appearance ?? character.appearanceChoices.first ?? .illustration,
                phase: phase
            )
            Spacer(minLength: 24)
            Spacer(minLength: 0)
            actions
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 480)
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TutorialPalette.background.ignoresSafeArea())
    }
}

/// ホームの準備ができたら出す「次へ」。出たときに絵が動かないよう、場所は先に取っておく
struct DownloadNextButton: View {
    let isReady: Bool
    let action: () -> Void

    var body: some View {
        ZStack {
            Color.clear.frame(height: 52)
            if isReady {
                Button(String(localized: "common-next"), action: action)
                    .buttonStyle(.primary)
                    .accessibilityIdentifier("download-next")
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: isReady)
    }
}

/// ダウンロードするキャラの絵と、進み具合
private struct CharaDownloadStatus: View {
    let character: TutorialCharacter
    let kind: CharaAppearanceKind
    let phase: ResourceDownloadViewState.Phase

    var body: some View {
        VStack(spacing: 32) {
            picture
            status
        }
    }

    private var picture: some View {
        Color.brand.opacity(0.14)
            .overlay(alignment: .bottom) {
                CharaAppearancePicture(character: character, kind: kind, isPlaying: true)
                    .padding(.top, 22)
            }
            .clipShape(.circle)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 300, maxHeight: 300)
            .opacity(phase == .failed ? 0.45 : 1)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var status: some View {
        switch phase {
        case .downloading(let percent):
            progress(title: String(localized: "download-in-progress"), percent: percent)
        case .finished:
            progress(title: String(localized: "download-complete"), percent: 100)
        case .failed:
            Text(String(localized: "download-failed"))
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
        }
    }

    private func progress(title: String, percent: Int) -> some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Capsule()
                .fill(.primary.opacity(0.1))
                .overlay {
                    GeometryReader { geometry in
                        Capsule()
                            .fill(Color.brand)
                            .frame(width: geometry.size.width * CGFloat(percent) / 100)
                    }
                }
                .clipShape(.capsule)
                .frame(width: 260, height: 10)
                .padding(.top, 8)
                .animation(.linear(duration: 0.2), value: percent)
                .accessibilityHidden(true)
            Text("\(percent)%")
                .accessibilityIdentifier("download-status")
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(.brand)
        }
    }
}

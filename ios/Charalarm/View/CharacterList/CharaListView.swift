import SwiftUI

/// ホームに出すキャラを選ぶ画面。オンボーディングのキャラ選びと同じ見た目にする。
struct CharaListView: View {
    @State private var viewState = CharaListViewState()
    @State private var loadAttempt = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.isHomeModelFailed) private var isHomeModelFailed

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                CharaSelectCloseButton { dismiss() }
                    .padding(.leading, -4)

                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "chara-select-title"))
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(String(localized: "chara-select-message"))
                        .foregroundStyle(.secondary)
                }

                if let characters = viewState.characters {
                    CharaSelectGrid(
                        characters: characters,
                        selectedID: viewState.currentCharaID,
                        selectedNote: viewState.currentNote(isHomeModelFailed: isHomeModelFailed)
                    ) {
                        viewState.openedCharacter = $0
                    }
                } else if viewState.loadFailed {
                    Text(String(localized: "character-failed-to-get-the-character"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button(String(localized: "tutorial-retry")) { loadAttempt += 1 }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: 528)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                openURL(viewState.requestURL)
            } label: {
                HStack {
                    Text(String(localized: "chara-select-request"))
                    Spacer(minLength: 8)
                    Image(systemName: "arrow.up.right")
                        .foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .padding(.horizontal, 16)
                .frame(minHeight: 48)
                .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))
                .contentShape(.rect(cornerRadius: 16))
            }
            .buttonStyle(.plain)
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(TutorialPalette.background)
        }
        .background(TutorialPalette.background.ignoresSafeArea())
        .task(id: loadAttempt) {
            await viewState.load()
        }
        .sheet(item: $viewState.openedCharacter, onDismiss: viewState.sheetDismissed) { character in
            let isCurrent = character.id == viewState.currentCharaID
            // ホームがモデルを読み込めていなければ、同じ見た目でも選び直して取り直せるようにする
            let shownAppearance = isCurrent && !isHomeModelFailed ? viewState.currentAppearance : nil
            CharaSelectSheet(
                character: character,
                initialAppearance: viewState.initialAppearance(for: character),
                usage: .home(isCurrent: isCurrent, currentAppearance: shownAppearance)
            ) { appearance in
                viewState.choose(character, appearance: appearance)
            }
        }
        .fullScreenCover(item: $viewState.downloading, onDismiss: viewState.reloadCurrent) { choice in
            ResourceDownloadView(viewState: ResourceDownloadViewState(character: choice.character, appearance: choice.appearance)) {
                // 一覧ごと閉じて、変わったキャラを見せる
                dismiss()
            }
        }
    }
}

#Preview {
    CharaListView()
}

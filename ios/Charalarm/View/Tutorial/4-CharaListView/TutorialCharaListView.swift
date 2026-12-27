import SwiftUI

struct TutorialCharaListView: View {
    @Binding var characters: [TutorialCharacter]?
    @Binding var selection: TutorialCharacter?
    /// 選んだ見た目（キャラごと）
    @Binding var appearances: [TutorialCharacter.ID: CharaAppearanceKind]
    let onBack: () -> Void
    let onContinue: () -> Void

    @State private var loadFailed = false
    @State private var loadAttempt = 0

    /// シートで見ているキャラ。決めるまで、キャラは選んだことにしない
    @State private var choosingCharacter: TutorialCharacter?

    var body: some View {
        TutorialPage(step: 2, onBack: onBack, contentAlignment: .top) {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(localized: "tutorial-character-choice-title"))
                        .font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text(String(localized: "tutorial-character-choice-message"))
                        .foregroundStyle(.secondary)
                }

                if let characters {
                    CharaSelectGrid(characters: characters, selectedID: selection?.id, selectedNote: selectedNote) { character in
                        // 一覧を読めなかったときの結衣は、見せる紹介がないのでそのまま選ぶ
                        if character.chara == nil {
                            selection = character
                        } else {
                            choosingCharacter = character
                        }
                    }
                } else if !loadFailed {
                    ProgressView().frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                }

                if loadFailed {
                    Text(String(localized: "tutorial-character-choice-failed"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button(String(localized: "tutorial-retry")) { loadAttempt += 1 }
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
        } footer: {
            let actionTitle: String.LocalizationValue = selection?.supportsConversation == false
                ? "tutorial-listen-to-character" : "tutorial-use-character"
            Button(String(localized: actionTitle), action: onContinue)
                .buttonStyle(.primary)
                .disabled(selection == nil)
                .accessibilityIdentifier("tutorial-confirm-character")
        }
        .sheet(item: $choosingCharacter) { character in
            CharaSelectSheet(character: character, initialAppearance: appearances[character.id], usage: .tutorial) { appearance in
                appearances[character.id] = appearance
                selection = character
            }
        }
        .task(id: loadAttempt) {
            guard characters?.first?.chara == nil || loadFailed else { return }
            loadFailed = false
            do {
                let choices = try await TutorialCharacter.fetchChoices()
                try Task.checkCancellation()
                characters = choices.isEmpty ? [.yui] : choices
                if let selection {
                    self.selection = characters?.first { $0.id == selection.id }
                }
            } catch {
                guard !Task.isCancelled else { return }
                CharalarmLogger.error("チュートリアルでキャラクター一覧を取得できませんでした", error: error)
                characters = [.yui]
                loadFailed = true
            }
        }
    }

    /// 選んだ見た目。見た目が一つだけのキャラでは出さない
    private var selectedNote: String? {
        guard let selection, let appearance = appearances[selection.id] else { return nil }
        return String(localized: "tutorial-chosen-appearance \(appearance.displayName)")
    }
}

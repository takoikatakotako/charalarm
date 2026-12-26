import SwiftUI

struct TutorialCharaListView: View {
    @Binding var characters: [TutorialCharacter]?
    @Binding var selection: TutorialCharacter?
    /// 選んだ見た目（キャラごと）
    @Binding var appearances: [TutorialCharacter.ID: CharaAppearanceKind]
    let onBack: () -> Void
    let onContinue: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var loadFailed = false
    @State private var loadAttempt = 0

    /// 見た目を選んでもらっているキャラ。見た目を決めるまで、キャラは選んだことにしない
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
                    characterGrid(characters)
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
            TutorialAppearanceSheet(character: character, initialAppearance: appearances[character.id]) { appearance in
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

    private func characterGrid(_ characters: [TutorialCharacter]) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(characters) { character in
                Button {
                    if character.offersAppearanceChoice {
                        choosingCharacter = character
                    } else {
                        selection = character
                    }
                } label: {
                    card(for: character)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("tutorial-character-\(character.id)")
                .accessibilityAddTraits(selection?.id == character.id ? .isSelected : [])
            }
        }
    }

    private func card(for character: TutorialCharacter) -> some View {
        let isSelected = selection?.id == character.id
        return VStack(alignment: .leading, spacing: 0) {
            TutorialPortrait(character: character, useIllustration: true, usePortrait: true)
                .frame(maxWidth: .infinity)
                .frame(height: 132)
                .background(Color.brand.opacity(0.14))
                .overlay(alignment: .topTrailing) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(isSelected ? Color.brand : Color.secondary, Color(.systemBackground))
                        .font(.title3)
                        .padding(9)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(character.name)
                    .font(.headline)
                if isSelected, let appearance = appearances[character.id] {
                    Text(String(localized: "tutorial-chosen-appearance \(appearance.displayName)"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.brand)
                } else if character.supportsConversation {
                    Text(String(localized: "tutorial-character-can-converse"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                // アラーム専用なのは大事なことなので、見た目を選んだあとも出しておく
                if !character.supportsConversation {
                    AlarmOnlyBadge()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        }
        .background(TutorialPalette.surface, in: RoundedRectangle(cornerRadius: 16))
        .clipShape(.rect(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(isSelected ? Color.brand : Color.primary.opacity(0.1), lineWidth: isSelected ? 2 : 1)
        }
    }
}

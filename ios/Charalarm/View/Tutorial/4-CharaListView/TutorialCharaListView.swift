import SwiftUI

struct TutorialCharaListView: View {
    @Binding var characters: [TutorialCharacter]?
    @Binding var selection: TutorialCharacter?
    @Binding var yuiAppearance: CharaAppearanceKind
    let onBack: () -> Void
    let onContinue: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var loadFailed = false
    @State private var loadAttempt = 0
    @State private var isComparingAppearance = false

    private var comparisonCharacter: TutorialCharacter? {
        guard isComparingAppearance, selection?.offersAppearanceChoice == true else { return nil }
        return selection
    }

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
                    let columnCount = dynamicTypeSize.isAccessibilitySize ? 1 : 2
                    if selection?.offersAppearanceChoice == true {
                        characterGrid(characters.prefix(columnCount), columnCount: columnCount)
                        appearanceRow
                        characterGrid(characters.dropFirst(columnCount), columnCount: columnCount)
                    } else {
                        characterGrid(characters[...], columnCount: columnCount)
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
        .allowsHitTesting(comparisonCharacter == nil)
        .accessibilityHidden(comparisonCharacter != nil)
        .overlay {
            if let comparisonCharacter {
                TutorialAppearanceDialog(character: comparisonCharacter, selection: yuiAppearance) {
                    isComparingAppearance = false
                } onConfirm: { appearance in
                    yuiAppearance = appearance
                    isComparingAppearance = false
                }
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

    private var appearanceRow: some View {
        Button {
            isComparingAppearance = true
        } label: {
            HStack {
                Text(String(localized: "tutorial-appearance"))
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 12)
                Text(yuiAppearance.displayName)
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .background(TutorialPalette.surface, in: RoundedRectangle(cornerRadius: 13))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "tutorial-appearance"))
        .accessibilityValue(yuiAppearance.displayName)
        .accessibilityIdentifier("tutorial-appearance-picker")
    }

    private func characterGrid(_ characters: ArraySlice<TutorialCharacter>, columnCount: Int) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: columnCount)
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(characters) { character in
                Button {
                    selection = character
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
            TutorialPortrait(character: character, appearance: isSelected && character.offersAppearanceChoice ? yuiAppearance : nil)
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
                if character.supportsConversation {
                    Text(String(localized: "tutorial-character-can-converse"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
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

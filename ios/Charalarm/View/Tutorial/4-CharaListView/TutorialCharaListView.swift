import SwiftUI

struct TutorialCharaListView: View {
    @Binding var characters: [TutorialCharacter]?
    @Binding var selection: TutorialCharacter?
    @Binding var yuiAppearance: CharaAppearanceKind?
    let onBack: () -> Void
    let onContinue: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var loadFailed = false
    @State private var loadAttempt = 0

    /// 見た目を選べるキャラ（結衣）を選んだのに、見た目がまだ決まっていない。
    private var needsAppearanceChoice: Bool {
        selection?.offersAppearanceChoice == true && yuiAppearance == nil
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
                    if let selection, selection.offersAppearanceChoice {
                        characterGrid(characters.prefix(columnCount), columnCount: columnCount)
                        appearanceChoice(for: selection)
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
                .disabled(selection == nil || needsAppearanceChoice)
                .accessibilityIdentifier("tutorial-confirm-character")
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

    /// 結衣を選んだときだけ出す見た目の選択肢。最初はどちらも選ばれていない。
    private func appearanceChoice(for character: TutorialCharacter) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "tutorial-appearance-title \(character.name)"))
                .font(.subheadline.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            layout {
                ForEach(CharaAppearanceKind.displayOrder, id: \.self) { kind in
                    appearanceOption(kind, character: character)
                }
            }
        }
        .padding(12)
        .background(TutorialPalette.surface, in: RoundedRectangle(cornerRadius: 16))
    }

    private func appearanceOption(_ kind: CharaAppearanceKind, character: TutorialCharacter) -> some View {
        let isSelected = yuiAppearance == kind
        return Button {
            yuiAppearance = kind
        } label: {
            VStack(spacing: 0) {
                TutorialPortrait(character: character, appearance: kind)
                    .frame(maxWidth: .infinity)
                    .frame(height: 96)
                    .background((kind == .vrm ? Color.brand : Color.orange).opacity(0.13))
                    .accessibilityHidden(true)
                HStack(spacing: 6) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(isSelected ? Color.brand : Color.secondary, Color(.systemBackground))
                        .accessibilityHidden(true)
                    Text(kind.displayName)
                        .font(.subheadline.weight(.semibold))
                }
                .frame(maxWidth: .infinity, minHeight: 40)
            }
            .background(isSelected ? Color.brand.opacity(0.12) : Color.clear)
            .clipShape(.rect(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(isSelected ? Color.brand : .secondary.opacity(0.25), lineWidth: isSelected ? 2 : 1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tutorial-appearance-card-\(kind.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
            TutorialPortrait(character: character, useIllustration: true, appearance: isSelected && character.offersAppearanceChoice ? yuiAppearance : nil, usePortrait: true)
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

import SwiftUI

/// キャラを選ぶカードの一覧。オンボーディングとホームのキャラ選びで使う。
struct CharaSelectGrid: View {
    let characters: [TutorialCharacter]
    let selectedID: TutorialCharacter.ID?
    /// 選んだキャラのカードに出す一言。nil なら、ほかのキャラと同じ
    let selectedNote: String?
    let onTap: (TutorialCharacter) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: dynamicTypeSize.isAccessibilitySize ? 1 : 2)
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(characters) { character in
                Button {
                    onTap(character)
                } label: {
                    card(for: character)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("chara-card-\(character.id)")
                .accessibilityAddTraits(selectedID == character.id ? .isSelected : [])
            }
        }
    }

    private func card(for character: TutorialCharacter) -> some View {
        let isSelected = selectedID == character.id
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
                if isSelected, let selectedNote {
                    Text(selectedNote)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.brand)
                } else if character.supportsConversation {
                    Text(String(localized: "tutorial-character-can-converse"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                // アラーム専用なのは大事なことなので、選んだあとも出しておく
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

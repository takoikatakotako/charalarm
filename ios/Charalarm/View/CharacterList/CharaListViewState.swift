import SwiftUI

@MainActor @Observable final class CharaListViewState {
    /// ダウンロードしてホームに出すキャラと見た目
    struct Choice: Identifiable {
        let character: TutorialCharacter
        let appearance: CharaAppearanceKind?
        var id: String { character.id }
    }

    var characters: [TutorialCharacter]?
    var loadFailed = false
    /// シートで見ているキャラ
    var openedCharacter: TutorialCharacter?
    var downloading: Choice?
    private(set) var currentCharaID: String?
    /// ホームに出すことにしている見た目。端末のファイルから決めるので、サーバの一覧の既定とは違うことがある
    private(set) var currentAppearance: CharaAppearanceKind?
    let requestURL = OpenURLRepository().characterAdditionRequestURL

    /// シートが閉じきるまで、ダウンロードの画面を出すのを待つ
    private var pendingChoice: Choice?
    private let userDefaultsRepository = UserDefaultsRepository()

    /// ホームに出ているキャラのカードの一言。ホームがモデルを読み込めていないときは、見た目の名前を付けない
    func currentNote(isHomeModelFailed: Bool) -> String {
        let current = characters?.first { $0.id == currentCharaID }
        guard !isHomeModelFailed, let currentAppearance, current?.offersAppearanceChoice == true else { return String(localized: "chara-select-current") }
        return String(localized: "chara-select-current \(currentAppearance.displayName)")
    }

    func load() async {
        loadFailed = false
        do {
            characters = try await TutorialCharacter.fetchChoices()
            reloadCurrent()
        } catch {
            guard !Task.isCancelled else { return }
            CharalarmLogger.error("キャラの一覧の取得に失敗", error: error)
            loadFailed = true
        }
    }

    /// 選び直すときに最初に見せる見た目
    func initialAppearance(for character: TutorialCharacter) -> CharaAppearanceKind? {
        let preferred = character.id == currentCharaID ? currentAppearance : userDefaultsRepository.getPreferredAppearance(charaID: character.id)
        let kind = character.chara?.appearance(preferred: preferred).kind
        return kind.flatMap { character.appearanceChoices.contains($0) ? $0 : nil }
    }

    func choose(_ character: TutorialCharacter, appearance: CharaAppearanceKind?) {
        pendingChoice = Choice(character: character, appearance: appearance)
    }

    func sheetDismissed() {
        downloading = pendingChoice
        pendingChoice = nil
    }

    func reloadCurrent() {
        currentCharaID = userDefaultsRepository.getCharaID()
        currentAppearance = currentCharaID.flatMap { charaID in
            let resource = try? LocalCharaResourceUseCase().loadCharaResource(charaID: charaID)
            return resource?.shownAppearance(preferred: userDefaultsRepository.getPreferredAppearance(charaID: charaID))
        }
    }
}

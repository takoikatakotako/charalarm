import Foundation

@MainActor @Observable final class ResourceDownloadViewState {
    private let charaID: String
    /// 選んだ見た目。ダウンロードできたら保存する
    private let appearance: CharaAppearanceKind?
    private let apiRepository = APIRepository()
    private let userDefaultsRepository = UserDefaultsRepository()

    var mainMessage: String = "リソースをダウンロードしています"
    var progressMessage: String = ""
    var showDismissButton = false

    init(charaID: String, appearance: CharaAppearanceKind?) {
        self.charaID = charaID
        self.appearance = appearance
    }

    func onAppear() {
        Task { @MainActor in
            do {
                let chara = try await apiRepository.fetchCharacter(charaID: charaID)
                try await CharaUseCase().prepareResources(for: chara) { progress in
                    progressMessage = "\(progress)%"
                }

                mainMessage = "設定完了しました"
                progressMessage = "100%"
                showDismissButton = true

                // キャラを更新する
                if let appearance {
                    userDefaultsRepository.setPreferredAppearance(charaID: charaID, kind: appearance)
                }
                userDefaultsRepository.setCharaDomain(charaDomain: charaID)
                let userInfo: [String: Any] = [
                    NSNotification.setCharaUserInfoKeyCharaID: charaID
                ]
                NotificationCenter.default.post(name: NSNotification.setChara, object: self, userInfo: userInfo)
            } catch {
                mainMessage = "ダウンロードに失敗しました"
                showDismissButton = true

            }
        }
    }
}

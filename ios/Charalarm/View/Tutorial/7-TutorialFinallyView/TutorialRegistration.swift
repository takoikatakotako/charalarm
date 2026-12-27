import Foundation

/// お試し通話までは端末で体験できる。アカウントは、チュートリアルを終えるときに作る。
@MainActor
struct TutorialRegistration {
    private let userID = UUID()
    private let authToken = UUID()
    private let keychain = KeychainRepository()
    private let api = APIRepository()

    func finish(character: TutorialCharacter, appearance: CharaAppearanceKind?, weatherRegion: WeatherRegion?, mentionNews: Bool,
                onDownloadProgress: @MainActor (Int) -> Void) async throws {
        // 結衣の3Dは同梱しているので、ほかの見た目を選んだときだけ、ホームで使うファイルを先に用意する。
        if let chara = character.chara, chara.charaID != TutorialCharacter.yuiID || appearance == .illustration || appearance == .live2D || chara.modelFileURL == nil {
            onDownloadProgress(0)
            try await CharaUseCase().prepareResources(for: chara, appearance: appearance, onProgress: onDownloadProgress)
        }

        let request = UserSignUpRequest(userID: userID.uuidString, authToken: authToken.uuidString, platform: "iOS")
        try await api.postUserSignup(request: request)
        try keychain.setAuthToken(authToken: authToken)

        let defaults = UserDefaultsRepository()
        defaults.setCharaDomain(charaDomain: character.id)
        defaults.setCharaName(charaName: character.name)
        if let appearance {
            defaults.setPreferredAppearance(charaID: character.id, kind: appearance)
        }
        defaults.setWeatherRegion(weatherRegion)
        defaults.setMentionNewsOnCall(mentionNews)
        AgeConfirmation.confirm()
        // アプリはキーが両方そろうと完了として扱う。ホームで使う値を保存してからそろえる。
        try keychain.setUserID(userID: userID)

        await SubscriptionRepository().logIn(userID: userID.uuidString)
        await registerExistingTokens()
    }

    private func registerExistingTokens() async {
        let notificationToken = Variables.shared.pushToken
        let callToken = Variables.shared.voipPushToken
        if !notificationToken.isEmpty {
            do {
                try await api.postPushTokenAddPushToken(userID: userID.uuidString, authToken: authToken.uuidString, pushToken: PushTokenRequest(pushToken: notificationToken))
            } catch {
                CharalarmLogger.error("お知らせ用の Push トークンを登録できませんでした", error: error)
            }
        }
        if !callToken.isEmpty {
            do {
                try await api.postPushTokenAddVoIPPushToken(userID: userID.uuidString, authToken: authToken.uuidString, pushToken: PushTokenRequest(pushToken: callToken))
            } catch {
                CharalarmLogger.error("アラーム用の VoIP トークンを登録できませんでした", error: error)
            }
        }
    }
}

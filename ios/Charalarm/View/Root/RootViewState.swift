import SwiftUI

@MainActor @Observable final class RootViewState {
    var type: RootViewType = .loading

    var charaID: String?
    var charaName: String?
    var callUUID: UUID?
    /// 鳴ったアラームの電話の設定。nil ならアプリ共通の設定
    var callSettings: CallSettings?
    /// 会話がうまくいかなかったときに代わりに流す録音ボイス
    var fallbackVoiceFileURL: URL?

    private let apiRepository = APIRepository()
    private let appUseCase = AppUseCase()
    private let charaUseCase = CharaUseCase()
    private let userDefaultsRepository = UserDefaultsRepository()
    private let fileRepository: FileRepositoryProtocol = FileRepository()

    /// 起動時のダウンロード。電話で画面が切り替わっても続くよう、ここで持つ。
    /// 「完了」も、「次へ」を押すまでは残し、電話のあとにまた出す
    private(set) var launchDownload: ResourceDownloadViewState?

    /// ホームを見せてよいか（はじめてキャラを出せたか、待たずに進むことを選んだ）。
    /// 電話のあとはホームを作り直すが、もう待たせないようここで覚えておく
    private(set) var isHomeReady = false

    /// 起動の確認を始めたか (一度だけ行う)
    private var hasStartedLaunching = false
    /// 起動の確認の最中か (もう一度試すを続けて押しても、二重に走らせない。エラーの画面のボタンもこれで押せなくする)
    private(set) var isLaunching = false
    /// 電話以外で出す画面 (起動の確認の結果、チュートリアルの完了・リセットで変わる)。電話が終わったらここに戻る
    private var launchDestination: RootViewType?

    func onAppear() {
        do {
            try MyCharaRemovalMigration().removeSavedData()
        } catch {
            CharalarmLogger.error("廃止した自分のキャラのファイルを削除できませんでした", error: error)
        }
        // 電話に出てアプリが起動したときは、起動の確認より先に電話の画面を出す
        syncWithAnsweredCall()
        guard !hasStartedLaunching else { return }
        hasStartedLaunching = true
        startLaunching()
    }

    /// 起動の確認に失敗した画面から、もう一度確かめる
    func retryLaunching() {
        startLaunching()
    }

    private func startLaunching() {
        guard !isLaunching else { return }
        isLaunching = true
        Task { @MainActor in
            defer { isLaunching = false }
            do {
                // 通信できないときは、この確認で失敗してエラーの画面（もう一度試せる）を出す
                // メンテナンス中か確認
                let isMaintenance = try await apiRepository.fetchMaintenance()
                if isMaintenance {
                    finishLaunching(.maintenance)
                    return
                }

                // アップデートが必要か確認
                let requireVersion = try await apiRepository.fetchRequireVersion()
                if requireVersion > appUseCase.appVersion {
                    finishLaunching(.updateRequire)
                    return
                }

                // UserDefaults に初期値を入れる
                charaUseCase.keepLegacyDefaultCharaForExistingUser()
                userDefaultsRepository.registerDefaults()

                // 初期ファイルが配置済みか確認する
                let exists: Bool = charaUseCase.isExistDefaultCharaResources()
                if exists == false {
                    try charaUseCase.copyToDefaultCharaDirectory()
                }

                // 失敗しても通常の起動は続け、次回起動で再試行する。
                await migrateRetiredCharaAlarms()

                // ホームに出すキャラがそろっていなければ、ダウンロードの画面を出し、終わってからホームに移る
                if appUseCase.isDoneTutorial {
                    if let (chara, appearance) = await charaUseCase.homeCharaToDownload() {
                        launchDownload = ResourceDownloadViewState(character: TutorialCharacter(chara: chara), appearance: appearance, purpose: .launch)
                        finishLaunching(.download)
                    } else {
                        finishLaunching(.top)
                    }
                    return
                }

                // デコードできるかチェックする
                if let localCharaResource = try? charaUseCase.loadLocalCharaResource() {
                    // 最新更新できるかチェックする
                    try? await charaUseCase.checkUpdateCharaResource(charaID: localCharaResource.charaID, updatedAt: localCharaResource.updatedAt)
                } else {
                    // 最新版を落とす
                    try? await charaUseCase.fetchAndDownloadCharaResource()
                }

                finishLaunching(.tutorial)
            } catch {
                CharalarmLogger.error("起動時の確認に失敗", error: error)
                finishLaunching(.error)
            }
        }
    }

    /// 起動時のダウンロードが終わった。「次へ」を押すまで「完了」を出しておき、後ろでホームを用意する
    func launchDownloadDone() {
        guard type == .download else { return }
        showDestination(.top)
    }

    /// ダウンロードをあとにした。モデルを待たずにホームを出す
    func skipLaunchDownload() {
        launchDownload = nil
        isHomeReady = true
        showDestination(.top)
    }

    /// ホームにキャラが出た。手前の「完了」に「次へ」を出す
    func homeCharaShown() {
        isHomeReady = true
    }

    /// 「次へ」を押した。手前の「完了」を片付けて、ホームを見せる
    func closeLaunchDownload() {
        withAnimation(.easeOut(duration: 0.35)) {
            launchDownload = nil
        }
    }

    /// チュートリアルが終わった。最後にダウンロードしていたら、起動時と同じく「完了」の後ろでホームを用意する
    func doneTutorial(download: ResourceDownloadViewState?) {
        guard let download else {
            showDestination(.top)
            return
        }
        launchDestination = .top
        // チュートリアルにも同じ「完了」が出ている。重ねきってから、後ろをホームに替える
        withAnimation(.easeOut(duration: 0.3)) {
            launchDownload = download
        } completion: {
            self.showDestination(.top)
        }
    }

    func didReset() {
        isHomeReady = false
        showDestination(.tutorial)
    }

    private func migrateRetiredCharaAlarms() async {
        let migration = MyCharaRemovalMigration()
        let keychain = KeychainRepository()
        guard migration.hasPendingAlarms,
              let userID = keychain.getUserID(), let userUUID = UUID(uuidString: userID),
              let authToken = keychain.getAuthToken() else { return }
        do {
            let alarms = try await apiRepository.fetchAlarms(userID: userID, authToken: authToken)
            for response in alarms where migration.isRetiredCharaID(response.charaID) {
                var alarm = response.toAlarm()
                // toAlarm は通常の一覧で VoIP に統一するが、移行では元の通知方法も維持する。
                guard let type = AlarmType(rawValue: response.type) else { continue }
                alarm.type = type
                alarm.charaID = MyCharaRemovalMigration.fallbackCharaID
                alarm.charaName = MyCharaRemovalMigration.fallbackCharaName
                alarm.voiceFileName = ""
                let request = AlarmEditRequest(alarm: alarm.toAlarmRequest(userID: userUUID))
                try await apiRepository.editAlarm(userID: userID, authToken: authToken, requestBody: request)
            }
            migration.finishAlarmMigration()
        } catch {
            CharalarmLogger.error("廃止した自分のキャラのアラームを移行できませんでした", error: error)
        }
    }

    /// 起動の確認が終わった
    private func finishLaunching(_ destination: RootViewType) {
        showDestination(destination)
    }

    /// 電話以外の画面に移る。電話中なら電話の画面のままにし、行き先を覚えて電話が終わってから出す
    private func showDestination(_ destination: RootViewType) {
        launchDestination = destination
        guard AnsweredCallStore.shared.call == nil else { return }
        // ホームはキャラが出るまでロゴで隠れている。フェードで重ねると、キャラのいないホームが透けて見える
        // ダウンロードの画面も、ロゴとキャラの絵が重なって見えないように、フェードしない
        guard destination != .top, destination != .download else {
            type = destination
            return
        }
        withAnimation(.linear(duration: 1)) {
            type = destination
        }
    }

    /// 画面を通話の状態に合わせる。電話に出ていれば電話の画面に、電話が終わっていれば元の画面に戻す。
    /// 知らせ (応答・終話) を受け取る準備をする前に状態が変わっていても、これで合わせられる
    func syncWithAnsweredCall() {
        if let call = AnsweredCallStore.shared.call {
            // 「完了」を出したまま電話に出たら、ホームは電話のあとに作り直す。「次へ」は、そのホームにキャラが出てから出す
            if launchDownload != nil {
                isHomeReady = false
            }
            // 移行前に届いた着信でも、削除済みのキャラを開かない。
            let isRetired = MyCharaRemovalMigration().isRetiredCharaID(call.charaID)
            charaID = isRetired ? MyCharaRemovalMigration.fallbackCharaID : call.charaID
            charaName = isRetired ? MyCharaRemovalMigration.fallbackCharaName : call.charaName
            callUUID = call.callUUID
            callSettings = call.callSettings
            fallbackVoiceFileURL = call.fallbackVoiceFileURL
            // 会話対応キャラは音声会話画面へ、それ以外は従来の録音再生へ
            type = call.conversation ? .conversation : .calling
        } else if type == .conversation || type == .calling {
            // 起動の確認がまだ終わっていなければ、終わるまでロゴを出す
            showDestination(launchDestination ?? .loading)
        }
    }
}

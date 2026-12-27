import UIKit
import AVFoundation
import Firebase
import UserNotifications
import PushKit
import CallKit
import AVKit
import GoogleMobileAds

class AppDelegate: UIResponder, UIApplicationDelegate {
    let model = AppDelegateModel(apiRepository: APIRepository(), keychainRepository: KeychainRepository())
    /// VoIP Push の受け口。受け取り続けるため、アプリが動いているあいだ持っておく
    private var voipRegistry: PKPushRegistry?
    /// 着信を出す CallKit の窓口。応答・終話の知らせを受け続けるため、同じものを持っておく。
    /// CallKit がリセットされると使えなくなるので、そのときは捨てて次の着信で作り直す
    private var callProvider: CXProvider?

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        // App Check（App Attest）。FirebaseApp.configure() より先に決める
        AppCheckRepository.configure()
        // Use Firebase library to configure APIs.
        FirebaseApp.configure()
        AppCheckRepository.prefetch()

        // Initialize the Google Mobile Ads SDK.
        MobileAds.shared.start()

        // 課金（RevenueCat）。購入状態の変化を見張る
        SubscriptionRepository().configure()

        //
        model.registerDefaults()

        // CallKit がもう知らない電話を「通話を終了」で閉じるときも、着信の音を止めてから終わらせる (#133)
        AnsweredCallStore.shared.endLocally = { [model] callUUID in
            // CXEndCallAction を通らないので、着信の計測もここで閉じる
            CallTimeline.end(callUUID: callUUID, reason: "CallKit が知らない電話をアプリで終えた")
            model.endCall(callUUID: callUUID)
        }

        // プッシュ通知を要求
        UIApplication.shared.registerForRemoteNotifications()

        // VoIP Pushを要求
        let voipRegistry = PKPushRegistry(queue: DispatchQueue.main)
        voipRegistry.delegate = self
        voipRegistry.desiredPushTypes = [PKPushType.voIP]
        self.voipRegistry = voipRegistry

        // バックグラウンドでの音声再生を有効化する
        do {
            try AVAudioSession.sharedInstance().setCategory(AVAudioSession.Category.playback, options: AVAudioSession.CategoryOptions.mixWithOthers)
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            assertionFailure("ERROR: CANNOT PLAY MUSIC IN BACKGROUND. Message from code: \"\(error)\"")
        }

        #if DEBUG
        // 端末内 VOICEVOX 合成の疎通確認 (VOICEVOX_POC=1 起動時のみ)
        VoicevoxPoC.runIfEnabled()
        #endif

        return true
    }

    // MARK: UISceneSession Lifecycle
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        // Called when a new scene session is being created.
        // Use this method to select a configuration to create the new scene with.
        return UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
    }

    func application(_ application: UIApplication, didDiscardSceneSessions sceneSessions: Set<UISceneSession>) {
        // Called when the user discards a scene session.
        // If any sessions were discarded while the application was not running, this will be called shortly after application:didFinishLaunchingWithOptions.
        // Use this method to release any resources that were specific to the discarded scenes, as they will not return.
    }

    func applicationWillEnterForeground(_ application: UIApplication) {
        // Called as part of the transition from the background to the active state; here you can undo many of the changes made on entering the background.
        // 課金の状態は RevenueCat が前に戻ったときに取り直し、SubscriptionRepository が受け取る
    }
}

// MARK: - Push Notification
extension AppDelegate {
    // プッシュ通知の利用登録が成功した場合
    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let token = deviceToken.map { String(format: "%.2hhx", $0) }.joined()
        model.registerPushToken(token: token)
    }

    // プッシュ通知の利用登録が失敗した場合
    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        model.failToRregisterPushToken(error: error)
    }
}

// MARK: - VoIP Push Notification
extension AppDelegate: PKPushRegistryDelegate {
    // VoIP Push トークンを取得
    func pushRegistry(_ registry: PKPushRegistry, didUpdate pushCredentials: PKPushCredentials, for type: PKPushType) {
        let token = pushCredentials.token.map { String(format: "%02.2hhx", $0) }.joined()
        model.registerVoipPushToken(token: token)
    }

    // VoIP Pushを受信
    func pushRegistry(_ registry: PKPushRegistry, didReceiveIncomingPushWith payload: PKPushPayload, for type: PKPushType, completion: @escaping () -> Void) {
        // 着信の計測は、CallKit に渡す通話の UUID ごとに分ける。
        // PKPushRegistry はメインキューで作っているので、知らせはメインスレッドで届く
        let callUUID = UUID()
        MainActor.assumeIsolated { CallTimeline.start(callUUID: callUUID) }
        // ペイロードのパース。中身は通話の UUID ごとに覚える
        var call = IncomingCall()
        if let aps = payload.dictionaryPayload["aps"] as? NSDictionary,
           let alert = aps["alert"] as? String,
           let data = alert.data(using: .utf8),
           let dataDictionary = try? JSONSerialization.jsonObject(with: data, options: []) as? [String: String],
           let charaName = dataDictionary["charaName"],
           let voiceFileURL = dataDictionary["voiceFileURL"] {
            call.charaID = dataDictionary["charaID"] ?? ""
            call.charaName = charaName
            call.voiceFileURL = voiceFileURL
            // 会話できるキャラか（サーバがキャラ情報を見て "true" / "false" を入れる）。
            // 入っていない（古いサーバ・キャラ情報を読めなかった）ときは nil
            call.conversation = dataDictionary["conversation"].flatMap(Bool.init)
            // アラームの電話の設定（長さ・話す内容）。設定の無い古いアラームは nil（アプリ共通の設定を使う）
            call.callSettings = CallSettings(payload: dataDictionary)
        }
        model.receiveIncomingCall(call, callUUID: callUUID)

        // 通話画面を表示。着信を出し終えたら PushKit に知らせる
        let update = CXCallUpdate()
        update.remoteHandle = CXHandle(type: .generic, value: call.charaName)
        makeCallProviderIfNeeded().reportNewIncomingCall(with: callUUID, update: update) { [model] error in
            // 着信を出し終えた時刻は、メインスレッドに移る前にここで取る（移るまでの待ちや、応答との前後を入れないため）
            let reportedAt = ContinuousClock.now
            if let error {
                CharalarmLogger.error("着信を出せませんでした", error: error)
            }
            Task { @MainActor in
                // 集中モードなどで CallKit が着信を断ったときは、電話にならないので中身を捨て、測るのをやめる
                if let error {
                    model.discardIncomingCall(callUUID: callUUID)
                    CallTimeline.end(callUUID: callUUID, reason: "着信を出せなかった \((error as NSError).code)")
                } else {
                    CallTimeline.record(.callReported, callUUID: callUUID, at: reportedAt)
                }
            }
            completion()
        }
    }
}

extension AppDelegate: CXProviderDelegate {
    private func makeCallProviderIfNeeded() -> CXProvider {
        if let callProvider {
            return callProvider
        }
        let config = CXProviderConfiguration()
        config.iconTemplateImageData = UIImage(resource: .callAlarm).pngData()
        config.includesCallsInRecents = true
        config.ringtoneSound = Ringtone.fileName
        let provider = CXProvider(configuration: config)
        provider.setDelegate(self, queue: nil)
        callProvider = provider
        return provider
    }

    /// CallKit がリセットされた。通話はすべて終わったものとして、画面と音声を片付ける。
    /// リセット後の provider は使えなくなるので捨て、次の着信で作り直す
    func providerDidReset(_ provider: CXProvider) {
        MainActor.assumeIsolated { CallTimeline.endAll(reason: "CallKit のリセット") }
        model.endAllCalls()
        provider.invalidate()
        if provider === callProvider {
            callProvider = nil
        }
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        MainActor.assumeIsolated { CallTimeline.record(.answered, callUUID: action.callUUID) }
        model.configureAudioSessionForAnsweredCall(callUUID: action.callUUID)
        action.fulfill()
        model.answerCall(callUUID: action.callUUID)
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        // CallKit の知らせはメインスレッドで届く (CXProvider の delegate の queue が nil)
        MainActor.assumeIsolated {
            CallTimeline.record(.audioActivated, callUUID: AnsweredCallStore.shared.call?.callUUID)
            AnsweredCallStore.shared.activateAudio()
        }
        model.receiveVoipPush()
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        MainActor.assumeIsolated { CallTimeline.end(callUUID: action.callUUID, reason: "電話が終わった") }
        action.fulfill()
        model.endCall(callUUID: action.callUUID)
    }
}

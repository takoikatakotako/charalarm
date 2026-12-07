import SwiftUI
import Speech
import AVFoundation
import CallKit

/// キャラとのリアルタイム音声会話（ターン制）。
/// 声（端末内の VOICEVOX か /tts の Gemini TTS）と通話の場面の指示は、キャラ情報（サーバ）から決める。
@MainActor @Observable
final class ConversationViewState: NSObject {

    // MARK: - Observed Properties

    var text = ""
    var charaName = ""
    var status: ConversationStatus = .idle
    var conversationDuration: TimeInterval = 0
    var shouldDismiss = false
    /// 「今日の予定」で、停止ボタンを押して黙っている（画面は閉じない）
    var isStopped = false
    /// 3D で出すキャラのモデル（見た目が 3D のとき）
    var vrmModelFileURL: URL?
    /// 3D のキャラの表情。キャラの返事に付いた印で変える
    var expression: VRMExpression = .neutral
    /// 立ち絵のキャラの絵（見た目が 3D でないとき。「今日の予定」の右下に出す）
    var charaImage: UIImage?
    /// 「今日の予定」のとき、画面に出す今日の予定（それ以外は nil）
    var todayEvents: [TodayEvent]?
    /// 聞いているあいだのマイクの音の大きさ (0〜1)。通話画面で、声が届いていることを見せる
    var micLevel: Float = 0
    /// キャラの声に合わせた口の動き。流しているあいだだけ入れる (3D のキャラの口パク)
    var mouthTrack: VRMMouthTrack?

    /// 今日の会話・読み上げの上限を超えたとき、サーバが返す
    private static let usageLimitStatusCode = 429
    private static let usageLimitMessage = "今日はたくさんお話ししたので、続きはまた明日お話ししましょう。"

    // MARK: - Mode

    /// 起動モード（アプリ内単体 or CallKit 着信フロー）。
    let mode: ConversationMode
    let topic: ConversationTopic

    private let callController = CXCallController()

    // MARK: - Repositories

    /// 会話するキャラ。人格プロンプトはサーバ側（chara-table）が持つ。
    let charaID: String
    /// キャラの会話の設定。会話を始めるときにサーバから取得する。
    private var conversation: CharaConversation?
    /// 会話の言語。設定で選んだ言語をキャラが話せればその言語、話せなければキャラの言語
    private(set) var language: ConversationLanguage = .japanese
    /// 声はキャラごとに決まるので、会話の設定を取得してから作る。テストでは外から渡せる。
    private(set) var textToSpeechRepository: TextToSpeechRepository?
    private let textGenerationRepository: TextGenerationRepository
    private let apiRepository = APIRepository()

    // MARK: - Speech Recognition

    /// 音声認識。会話の言語が決まってから作る
    var recognizer: SFSpeechRecognizer?
    let engine = AVAudioEngine()
    var request: SFSpeechAudioBufferRecognitionRequest?
    var task: SFSpeechRecognitionTask?
    var recognitionContinuation: CheckedContinuation<String, Error>?
    var silenceTimer: Timer?
    /// 今の聞き取りで聞こえた言葉（字幕の text は、キャラが話しているあいだキャラの言葉のままにするので分ける）
    var heardText = ""

    // MARK: - Audio Playback

    var audioPlayer: AVAudioPlayer?
    /// 電話の音声が使えるようになるのを待って着信音を流す
    var ringtoneTask: Task<Void, Never>?
    /// キャラの声を流すプレーヤー (音声認識と同じエンジンにつなぐ)
    let voicePlayerNode = AVAudioPlayerNode()
    var playbackContinuation: CheckedContinuation<Void, Never>?
    var isAudioEngineReady = false
    /// エンジンの設定が変わった (止まった) ことの通知
    var engineConfigurationObserver: NSObjectProtocol?
    /// キャラが話している最中も聞いていて、話しかけられたら止める
    var isListeningForBargeIn = false
    /// 話しかけられて、キャラの声を途中で止めた
    var isBargedIn = false
    /// 受け取る準備ができる前に話し終わった発話
    var pendingRecognizedText: String?

    // MARK: - Timers / State

    var conversationTimer: Timer?
    var conversationStartTime: Date?
    /// 電話の設定（長さ・話す内容）。アラームの電話はアラームごと、それ以外はアプリ共通の設定
    let callSettings: CallSettings
    /// 会話がうまくいかなかったときに代わりに流す録音ボイス（アラームの電話のとき）
    let fallbackVoiceFileURL: URL?
    /// キャラが一度でも話し出したか。話し出せないまま時間がたったら録音ボイスを流す
    var hasStartedSpeaking = false
    /// 録音ボイスを流したか（二度流さない）
    var didPlayFallbackVoice = false
    var fallbackTimeoutTask: Task<Void, Never>?
    /// 上限の時間になった。次の区切りでお別れに進む
    var isTimeUp = false
    /// 電話を切る・画面を閉じるのを頼んだ（手動の終了と時間切れが重なっても二度頼まない）
    var isEndRequested = false
    private(set) var chatMessages: [ChatMessage] = []
    var mainTask: Task<Void, Never>?
    /// 相づちの声と、流している相づち (#324)
    var backchannelVoices: BackchannelVoices?
    var backchannelTask: Task<Void, Never>?
    var backchannelPrepareTask: Task<Void, Never>?
    /// サーバが返事と一緒に作った最初の文の声。その返事を流すときに使う (#324)
    var prefetchedVoice: ChatFirstVoice?

    // MARK: - Initialization

    init(
        charaID: String,
        mode: ConversationMode = .standalone,
        topic: ConversationTopic = .call,
        textToSpeechRepository: TextToSpeechRepository? = nil,
        textGenerationRepository: TextGenerationRepository = BackendTextGenerationRepository(),
        callSettings: CallSettings = .appDefault,
        fallbackVoiceFileURL: URL? = nil
    ) {
        self.charaID = charaID
        self.mode = mode
        self.topic = topic
        self.callSettings = callSettings
        self.fallbackVoiceFileURL = fallbackVoiceFileURL
        self.textToSpeechRepository = textToSpeechRepository
        self.textGenerationRepository = textGenerationRepository
    }

    // MARK: - Public Methods

    /// 「今日の予定」の停止ボタン。読み上げも聞き取りもやめて黙る（画面は閉じない）
    func stopSpeaking() {
        guard !isStopped else { return }
        isStopped = true
        mainTask?.cancel()
        mainTask = nil
        voicePlayerNode.stop()
        finishPlayback()
        stopListening()
        conversationTimer?.invalidate()
        conversationTimer = nil
        status = .ended
        CharalarmLogger.breadcrumb("会話: 停止ボタンで止めた")
    }

    /// 「今日の予定」の再生ボタン。予定を読み直して、もう一度読み上げてもらう
    func replayTodaySchedule() {
        guard isStopped, !shouldDismiss else { return }
        isStopped = false
        reloadTodayEvents()
        CharalarmLogger.breadcrumb("会話: 再生ボタンで読み直す")
        startMessages(with: ConversationTopic.todaySchedulePrompt)
        startConversationTracking()
        mainTask = Task {
            do {
                try await speakFirstAndTalk(todayEvents: .always)
            } catch where Task.isCancelled {
                // 停止ボタンで止めた
            } catch CharalarmError.httpStatus(_, statusCode: Self.usageLimitStatusCode) {
                text = Self.usageLimitMessage
            } catch {
                CharalarmLogger.error("会話エラー", error: error, attributes: [
                    "conversation_status": "\(status)",
                    "conversation_mode": mode.logName,
                    "conversation_topic": topic.logName,
                    "conversation_language": language.rawValue
                ])
                text = "ごめんなさい、うまくつながりませんでした。少し時間をあけて、またかけてみてください。"
            }
        }
    }

    /// 画面に出す今日の予定を読み直す（使うカレンダーを選び直したとき）
    func reloadTodayEvents() {
        todayEvents = CalendarRepository().todayEvents()
    }

    func onAppear() {
        guard status == .idle else { return }
        startFallbackTimeout()
        mainTask = Task {
            do {
                try await startConversation()
            } catch where Task.isCancelled {
                // 停止ボタンで止めた
            } catch let error as ConversationError where error.isPermissionDenied {
                // ユーザーが自分で直せるので、何をすればよいかを出す
                text = error.localizedDescription
            } catch CharalarmError.httpStatus(_, statusCode: Self.usageLimitStatusCode) {
                text = Self.usageLimitMessage
            } catch {
                CharalarmLogger.error("会話エラー", error: error, attributes: [
                    "conversation_status": "\(status)",
                    "conversation_mode": mode.logName,
                    "conversation_topic": topic.logName,
                    "conversation_language": language.rawValue
                ])
                text = "ごめんなさい、うまくつながりませんでした。少し時間をあけて、またかけてみてください。"
                #if DEBUG
                text += "\n\n[DEBUG] \(error)"
                #endif
            }
            // 着信音を鳴らしっぱなしにしない（録音ボイスに切り替えたあとは、同じプレーヤーなので止めない）
            if !didPlayFallbackVoice { stopRingtone() }
            // アラームの電話で一言も話せなかったら、代わりに録音ボイスを流す（起こすのが先）
            if !Task.isCancelled, !hasStartedSpeaking {
                await playFallbackVoiceIfNeeded(reason: "error")
            }
        }
    }

    /// 「通話を終了」ボタン。モードにより挙動を分ける。
    func endButtonTapped() {
        switch mode {
        case .standalone:
            requestDismiss()
        case .callKit(let callUUID):
            requestCallKitEnd(callUUID: callUUID)
        }
    }

    /// 画面が閉じられる際のクリーンアップ（CallKit 終話で RootView が .top に戻ったとき等）。
    func teardown() {
        fallbackTimeoutTask?.cancel()
        fallbackTimeoutTask = nil
        cleanupResources()
    }

    private func requestDismiss() {
        guard !shouldDismiss else { return }
        isEndRequested = true
        cleanupResources()
        shouldDismiss = true
    }

    /// CallKit の通話を終了する。終話は endCall 通知経由で RootView が畳む。
    private func requestCallKitEnd(callUUID: UUID?) {
        guard let callUUID = callUUID else {
            // callUUID 不明時はフォールバックで画面だけ閉じる
            requestDismiss()
            return
        }
        guard !isEndRequested else { return }
        isEndRequested = true
        let endCallAction = CXEndCallAction(call: callUUID)
        let transaction = CXTransaction(action: endCallAction)
        callController.request(transaction) { [weak self] error in
            if let error = error {
                CharalarmLogger.error("CallKit 終話に失敗", error: error)
                // 切れていないので、もう一度「通話を終了」を押せるようにする
                Task { @MainActor in
                    self?.isEndRequested = false
                }
            }
        }
    }

    /// 会話が自然終了したとき、モードに応じて画面/通話を閉じる。
    /// 「今日の予定」は予定を見られるよう画面を閉じず、黙って再生ボタンを出す。
    func finishConversation() {
        if case .todaySchedule = topic {
            stopSpeaking()
            return
        }
        switch mode {
        case .standalone:
            requestDismiss()
        case .callKit(let callUUID):
            requestCallKitEnd(callUUID: callUUID)
        }
    }

    // MARK: - Conversation Flow

    private func startConversation() async throws {
        // キャラの会話の設定を取得し、声を準備する
        status = .preparing
        CharalarmLogger.breadcrumb("会話: 開始 chara=\(charaID) mode=\(mode.logName) topic=\(topic.logName)")
        // 着信で出たときは、キャラの設定を取りにいく前から着信音を流して、最初のひとことまでの待ちを埋める
        if case .callKit = mode, topic.isCall {
            CallTimeline.record(.conversationStarted, callUUID: mode.callUUID)
            playRingtoneWhenCallAudioIsActive()
        }
        let chara = try await apiRepository.fetchCharacter(charaID: charaID)
        CallTimeline.record(.charaFetched, callUUID: mode.callUUID)
        guard let conversation = chara.conversation else {
            throw ConversationError.notConversationChara
        }
        self.conversation = conversation
        language = conversation.language(preferred: UserDefaultsRepository().getConversationLanguage())
        recognizer = SFSpeechRecognizer(locale: language.locale)
        CharalarmLogger.breadcrumb("会話: 設定を取得 language=\(language.rawValue) voice=\(conversation.voiceProvider.rawValue)")
        charaName = chara.name
        // ユーザーが選んだ見た目（なければ既定）が 3D なら、会話の画面にも出す
        if case .vrm(let modelFileURL) = chara.appearance(preferred: UserDefaultsRepository().getPreferredAppearance(charaID: charaID)) {
            vrmModelFileURL = modelFileURL
        } else {
            charaImage = Self.loadCharaImage(charaID: charaID)
        }
        let textToSpeechRepository = self.textToSpeechRepository
            ?? Self.makeTextToSpeechRepository(charaID: charaID, conversation: conversation)
        self.textToSpeechRepository = textToSpeechRepository
        CallTimeline.record(.synthesizerSetupStarted, callUUID: mode.callUUID)
        try textToSpeechRepository.setupSynthesizer()
        CallTimeline.record(.synthesizerReady, callUUID: mode.callUUID)
        guard !isFinished else { return }

        // 音声認識とマイクの許可。会話の最初からマイクを開くので、録音を始める前に確かめる
        if listensToUser {
            guard await requestSpeechRecognitionPermission() else {
                throw ConversationError.speechRecognitionPermissionDenied
            }
            guard await AVAudioApplication.requestRecordPermission() else {
                throw ConversationError.microphonePermissionDenied
            }
        }
        guard !isFinished else { return }

        // 電話の時間はここから数える（許可を求めるダイアログを出しているあいだは数えない）
        startConversationTracking()

        // 着信音を再生（CallKit モードでは最初に鳴らしている。「今日の予定」は電話ではないので鳴らさない）
        // 着信音は、最初の声を合成し終えたところで止める。返事の生成と最初の声の合成のあいだも鳴らしておく
        if case .standalone = mode, topic.isCall {
            playRingtone()
        }

        // 初回の応答を生成
        switch topic {
        case .call:
            // 最初のひとことは、設定でオンにしていれば話題のニュースと今日の予定に触れる
            startMessages(with: conversation.openingPrompt, context: await callNewsPrompt())
            try await speakFirstAndTalk(todayEvents: .opening(callSettings))
        case .todaySchedule:
            // キャラが読み上げる予定を、画面にも出す
            reloadTodayEvents()
            startMessages(with: ConversationTopic.todaySchedulePrompt)
            try await speakFirstAndTalk(todayEvents: .always)
        case .trendNews(let news):
            startMessages(with: ConversationTopic.trendNewsPrompt(news))
            try await speakFirstAndTalk()
        }
    }

    /// 会話の履歴を、場面の指示から始める。3D のキャラなら、表情の印の指示を先に置く
    /// （最初のひとことでは最後の system がユーザーの発言として渡るので、場面の指示を最後にする）
    private func startMessages(with prompt: String, context: String? = nil) {
        chatMessages = vrmModelFileURL == nil ? [] : [ChatMessage(role: .system, content: VRMExpression.prompt)]
        chatMessages += [context, prompt].compactMap { $0 }.map { ChatMessage(role: .system, content: $0) }
    }

    /// キャラの最初のひとことを話して、そのまま会話を続ける
    private func speakFirstAndTalk(todayEvents: TodayEventsPolicy = .none) async throws {
        status = .generatingScript
        let initialScript = try await generateResponse(todayEvents: todayEvents)
        guard !isFinished else { return }

        chatMessages.append(ChatMessage(role: .assistant, content: initialScript))
        text = initialScript

        try await synthesizeAndPlayVoiceInChunks(from: initialScript, interruptible: listensToUser)
        guard !isFinished else { return }

        guard listensToUser else {
            // 一方的に話すだけ（「今日の予定」）。話し終えたら止まる
            finishConversation()
            return
        }
        prepareBackchannel()
        try await conversationLoop()
    }

    private func conversationLoop() async throws {
        guard !isFinished else { return }

        // キャラが話しているあいだに上限の時間になったら、聞かずにお別れする
        if isTimeUp {
            try await endConversation()
            return
        }

        // ユーザーの発話を認識（無音や一時失敗は聞き直す。上限の時間になったら聞くのをやめる）
        guard let userInput = await recognizeUserSpeechWithRetry() else {
            if !isFinished {
                try await endConversation(prompt: isTimeUp ? nil : conversation?.noInputEndingPrompt)
            }
            return
        }
        guard !isFinished else { return }

        chatMessages.append(ChatMessage(role: .user, content: userInput))

        // 話した回数か時間が上限に届いたら、今の話に答えつつ締めくくる
        if isTimeUp || userTurnCount >= Constants.maxUserTurns {
            try await endConversation()
            return
        }

        // 返事を待つあいだ、相づちを流す
        playBackchannel()
        status = .generatingScript
        let response = try await generateResponse()
        guard !isFinished else { return }

        chatMessages.append(ChatMessage(role: .assistant, content: response))
        text = response

        try await synthesizeAndPlayVoiceInChunks(from: response)
        guard !isFinished else { return }

        try await conversationLoop()
    }

    /// キャラの返事を作る。キャラがカレンダーを見るあいだは、そのひとこと（「ちょっと見てみますね」）を先に話す
    private func generateResponse(todayEvents: TodayEventsPolicy = .none) async throws -> String {
        CharalarmLogger.breadcrumb("返事: 作る messages=\(chatMessages.count)")
        var fillerTask: Task<Void, Never>?
        let response = try await textGenerationRepository.generateResponseWithVoice(
            charaID: charaID,
            language: language,
            inputs: chatMessages,
            todayEvents: todayEvents,
            // サーバで声を作るキャラなら、最初の文の声も一緒にもらう
            wantsVoice: textToSpeechRepository is BackendTextToSpeechRepository
        ) { [weak self] filler in
            guard let self else { return }
            let filler = self.applyExpression(filler)
            self.text = filler
            CharalarmLogger.breadcrumb("返事: カレンダーを見るひとこと chars=\(filler.count)")
            fillerTask = Task {
                await self.waitForBackchannel()
                do {
                    try await self.synthesizeAndPlayVoiceInChunks(from: filler, interruptible: false)
                } catch {
                    // ひとことが流せなくても返事は続ける。ただ無音になった理由は残す
                    CharalarmLogger.error("カレンダーを見るひとことを流せませんでした", error: error)
                }
            }
        }
        // ひとことを話し終えてから返事を話す。相づちを流していたら、それも終わってから
        await fillerTask?.value
        await waitForBackchannel()
        let text = applyExpression(response.text)
        prefetchedVoice = response.firstVoice
        CharalarmLogger.breadcrumb("返事: できた chars=\(text.count) expression=\(expression.rawValue)")
        return text
    }

    private func endConversation(prompt: String? = nil) async throws {
        if let prompt = prompt ?? conversation?.endingPrompt {
            chatMessages.append(ChatMessage(role: .system, content: prompt))
        }

        status = .generatingScript
        CharalarmLogger.breadcrumb("会話: 終える")
        let farewellScript = try await generateResponse()
        chatMessages.append(ChatMessage(role: .assistant, content: farewellScript))
        text = farewellScript

        try await synthesizeAndPlayVoiceInChunks(from: farewellScript, interruptible: false)

        status = .ended
        conversationTimer?.invalidate()
        CharalarmLogger.breadcrumb("会話: 終了")

        finishConversation()
    }

    /// 端末に保存してあるキャラの立ち絵（ふつうの表情があればそれ）
    private static func loadCharaImage(charaID: String) -> UIImage? {
        guard let resource = try? LocalCharaResourceUseCase().loadCharaResource(charaID: charaID) else {
            return nil
        }
        let expression = resource.expressions["normal"] ?? resource.expressions.values.first
        guard let imageName = expression?.imageFileNames.first,
              let data = try? FileRepository().loadData(directoryName: charaID, fileName: imageName) else {
            return nil
        }
        return UIImage(data: data)
    }

    // MARK: - Text to Speech

    /// キャラの声の出し方に合わせて音声合成を選ぶ。
    private static func makeTextToSpeechRepository(charaID: String, conversation: CharaConversation) -> TextToSpeechRepository {
        switch conversation.voiceProvider {
        case .voicevox:
            return VoicevoxRepository(styleId: conversation.voicevoxStyleID)
        case .gemini:
            return BackendTextToSpeechRepository(charaID: charaID)
        }
    }

    /// キャラの返事をチャンクに分けて、合成しながら流す。
    /// interruptible なら、流している最中に話しかけられたら止め、会話の履歴をそこまでに縮める。
    private func synthesizeAndPlayVoiceInChunks(from text: String, interruptible: Bool = true) async throws {
        let prefetched = takePrefetchedVoice(for: text)
        let chunks = Self.voiceChunks(for: text, prefetched: prefetched)
        guard !chunks.isEmpty else { return }
        CharalarmLogger.breadcrumb("声: 流す chunks=\(chunks.map(\.count))")

        isBargedIn = false
        // 合成は 2 つ先まで先に始めておく（最初の短い声のあと、続きを待つ間が空かないように）
        let queue = VoiceSynthesisQueue(chunks: chunks, firstAudio: prefetched?.audio) { [weak self] chunk in
            guard let self else { throw CancellationError() }
            return try await self.synthesizeVoice(from: chunk)
        }
        defer { queue.cancelAll() }
        queue.start(through: 1)
        let firstAudioData = try await queue.audio(at: 0)
        guard !isFinished, !isStopped, !didPlayFallbackVoice else { return }
        // 着信音を流したまま聞くと、着信音を話しかけと取り違えるので、止めてから聞く
        stopRingtone()
        if interruptible {
            // 話しかけて止められるよう、流している最中も聞く。マイクの準備ができていなければ、止められないまま流す
            do {
                try startListening()
                isListeningForBargeIn = true
            } catch {
                CharalarmLogger.error("流している最中の聞き取りを始められませんでした", error: error)
            }
        }
        defer { isListeningForBargeIn = false }

        var playedCount = 0
        for i in 0..<chunks.count {
            guard !isFinished, !isStopped, !isBargedIn, !didPlayFallbackVoice else { break }
            // 流しているあいだに、2 つ先までの合成を進める
            queue.start(through: i + 2)
            let audioData = i == 0 ? firstAudioData : try await queue.audio(at: i)
            guard !isFinished, !isStopped, !isBargedIn, !didPlayFallbackVoice else { break }
            try await playVoice(audioData)
            if !isBargedIn {
                playedCount += 1
            }
        }

        if isBargedIn {
            CharalarmLogger.breadcrumb("声: 話しかけられて止めた played=\(playedCount)/\(chunks.count)")
            markInterrupted(playedText: chunks.prefix(playedCount).joined())
        } else {
            CharalarmLogger.breadcrumb("声: 流し終えた played=\(playedCount)/\(chunks.count)")
        }
    }

    /// 話しかけられて止めたので、キャラの発言を聞こえたところまでにする (相手に届いていない部分を覚えさせない)
    private func markInterrupted(playedText: String) {
        guard let index = chatMessages.lastIndex(where: { $0.role == ChatMessage.Role.assistant.rawValue }) else { return }
        let note = language == .english
            ? "(The user started talking here, so I stopped.)"
            : "（ここでユーザーが話し始めたので、途中で止めました）"
        chatMessages[index] = ChatMessage(role: .assistant, content: (playedText.isEmpty ? "" : playedText + "…") + note)
    }

    // MARK: - Cleanup

    private func cleanupResources() {
        mainTask?.cancel()
        mainTask = nil
        // 相づちの用意を止める。合成の最中なら、合成器の解放はその合成が終わるまで待つ (VoicevoxRepository のロック)
        backchannelPrepareTask?.cancel()
        backchannelPrepareTask = nil
        backchannelTask?.cancel()

        if let engineConfigurationObserver {
            NotificationCenter.default.removeObserver(engineConfigurationObserver)
            self.engineConfigurationObserver = nil
        }

        silenceTimer?.invalidate()
        silenceTimer = nil
        conversationTimer?.invalidate()
        conversationTimer = nil

        task?.cancel()
        task?.finish()
        task = nil
        request?.endAudio()
        request = nil

        if engine.isRunning {
            engine.stop()
            if listensToUser {
                engine.inputNode.removeTap(onBus: 0)
            }
        }

        stopRingtone()
        audioPlayer = nil

        chatMessages.removeAll()
        textToSpeechRepository?.cleanupSynthesizer()
    }
}

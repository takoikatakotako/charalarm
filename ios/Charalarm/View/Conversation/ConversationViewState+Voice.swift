import Foundation

extension ConversationViewState {
    /// キャラの返事を作る。キャラがカレンダーを見るあいだは、そのひとこと（「ちょっと見てみますね」）を先に話す
    func generateResponse(todayEvents: TodayEventsPolicy = .none) async throws -> String {
        CharalarmLogger.breadcrumb("返事: 作る messages=\(chatMessages.count)")
        var fillerTask: Task<Void, Never>?
        defer { fillerTask?.cancel() }
        let response = try await textGenerationRepository.generateResponseWithVoice(
            charaID: charaID,
            language: language,
            inputs: chatMessages,
            todayEvents: todayEvents,
            // サーバで声を作るキャラなら、最初の文の声も一緒にもらう
            wantsVoice: textToSpeechRepository is BackendTextToSpeechRepository
        ) { [weak self] filler in
            guard let self, !Task.isCancelled else { return }
            let filler = self.applyExpression(filler)
            CharalarmLogger.breadcrumb("返事: カレンダーを見るひとこと chars=\(filler.count)")
            fillerTask = Task {
                await self.waitForBackchannel()
                do {
                    try await self.synthesizeAndPlayVoiceInChunks(from: filler, interruptible: false, subtitle: filler)
                } catch is CancellationError {
                    return
                } catch {
                    // ひとことが流せなくても返事は続ける。ただ無音になった理由は残す
                    CharalarmLogger.error("カレンダーを見るひとことを流せませんでした", error: error)
                }
            }
        }
        // ひとことを話し終えてから返事を話す。相づちを流していたら、それも終わってから
        if let fillerTask {
            await withTaskCancellationHandler {
                await fillerTask.value
            } onCancel: {
                fillerTask.cancel()
            }
        }
        await waitForBackchannel()
        try Task.checkCancellation()
        let text = applyExpression(response.text)
        prefetchedVoice = response.firstVoice
        CharalarmLogger.breadcrumb("返事: できた chars=\(text.count) expression=\(expression.rawValue)")
        return text
    }

    func synthesizeVoice(from script: String) async throws -> Data {
        guard let textToSpeechRepository = textToSpeechRepository else {
            throw ConversationError.notConversationChara
        }
        status = .synthesizingVoice
        do {
            return try await textToSpeechRepository.synthesize(text: script)
        } catch {
            CharalarmLogger.breadcrumb("声: 合成に失敗 chars=\(script.count)")
            throw error
        }
    }

    /// サーバが返事と一緒に作った最初の文の声を、その返事を流すときに一度だけ使う。
    /// 返事の頭と合わなければ使わない（表情の印を外したあとの文で比べる）
    func takePrefetchedVoice(for text: String) -> ChatFirstVoice? {
        defer { prefetchedVoice = nil }
        guard let voice = prefetchedVoice, !voice.text.isEmpty, text.hasPrefix(voice.text) else { return nil }
        return voice
    }

    /// 返事の声を、サーバが作った最初の文と、残りのチャンクに分ける
    static func voiceChunks(for text: String, prefetched: ChatFirstVoice?) -> [String] {
        guard let prefetched else { return TextChunker.split(text) }
        let rest = String(text.dropFirst(prefetched.text.count))
        return [prefetched.text] + TextChunker.split(rest)
    }

    /// 「いまは別の声で話しています」を出すか。無料プランで、キャラの声の代わりに端末で作った声で話しているとき。
    /// ホームからの電話だけに出し、アラームの電話や、ニュースの読み上げ・今日の予定では出さない
    var showsOtherVoiceNote: Bool {
        guard case .standalone = mode, topic.isCall else { return false }
        return textToSpeechRepository is ChibiTextToSpeechRepository || textToSpeechRepository is SystemTextToSpeechRepository
    }

    /// キャラの声の出し方に合わせて音声合成を選ぶ。
    /// サーバで作るキャラの声はプレミアムの人だけ。無料プランでは端末で合成する
    static func makeTextToSpeechRepository(
        charaID: String, conversation: CharaConversation, language: ConversationLanguage, isPremium: Bool
    ) -> TextToSpeechRepository {
        switch conversation.voiceProvider {
        case .voicevox:
            return VoicevoxRepository(styleId: conversation.voicevoxStyleID)
        case .gemini:
            guard isPremium else {
                if language == .japanese { return ChibiTextToSpeechRepository() }
                return SystemTextToSpeechRepository(language: language)
            }
            return BackendTextToSpeechRepository(charaID: charaID, language: language)
        }
    }
}

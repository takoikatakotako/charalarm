import UIKit

// MARK: - Premium Invitation

/// 無料プランで結衣と電話したとき、最初に結衣の本当の声（録音）で、
/// ここから声が変わることと、プレミアムプランにするとずっとこの声で話せることを伝える。
/// 無料プランの声は端末で作るので、チュートリアルで聞いた声と違うことに驚かないように。
extension ConversationViewState {
    private static let premiumInvitationCharaID = "com.charalarm.yui"

    /// 録音の名前と、流すあいだに出す字幕。録音と同じ文にする
    private static let premiumInvitations: [ConversationLanguage: (asset: String, subtitle: String)] = [
        .japanese: (
            "call-yui-premium-ja",
            "もしもし、結衣だよ！いまのがわたしの本当の声。ここからは、いつもの声でお話しするね。プレミアムプランにすると、ずっとこの声でお話しできるから、よかったらね。"
        ),
        .english: (
            "call-yui-premium-en",
            "Hi, it's Yui! This is my real voice. From here on, I'll talk in my everyday voice. With Premium, you can hear this voice on every call, so check it out if you like!"
        )
    ]

    /// 端末で作った声で話す（無料プラン）ときだけ流す
    private var usesOnDeviceVoice: Bool {
        textToSpeechRepository is ChibiTextToSpeechRepository || textToSpeechRepository is SystemTextToSpeechRepository
    }

    /// 最初のひとことを作り始めるところで呼ぶ。案内は返事を作るあいだに流し、最初のひとことはそのあとに話す
    func startPremiumInvitationIfNeeded() {
        guard case .call = topic, charaID == Self.premiumInvitationCharaID, usesOnDeviceVoice, !isFinished,
              let invitation = Self.premiumInvitations[language],
              let data = NSDataAsset(name: invitation.asset)?.data else { return }
        CharalarmLogger.breadcrumb("会話: プレミアムの声の案内を流す language=\(language.rawValue)")
        premiumInvitationTask = Task { [weak self] in
            guard let self else { return }
            self.stopRingtone()
            self.text = invitation.subtitle
            do {
                try await self.playVoice(data, countsAsSpeech: false)
            } catch is CancellationError {
                return
            } catch {
                CharalarmLogger.error("プレミアムの声の案内を流せませんでした", error: error)
            }
        }
    }

    /// 録音ボイスに切り替えるときに、案内を止める
    func stopPremiumInvitation() {
        guard let task = premiumInvitationTask else { return }
        task.cancel()
        premiumInvitationTask = nil
        voicePlayerNode.stop()
        finishPlayback()
    }

    /// 案内を流しているなら、終わるまで待つ（キャラの声が重ならないように）
    func waitForPremiumInvitation() async {
        guard let task = premiumInvitationTask else { return }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        premiumInvitationTask = nil
    }
}

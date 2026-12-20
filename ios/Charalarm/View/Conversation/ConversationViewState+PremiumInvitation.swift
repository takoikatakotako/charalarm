import UIKit

// MARK: - Premium Invitation

/// 無料プランで結衣と電話したとき、お別れのあとに結衣の本当の声（録音）で、
/// プレミアムプランにすると、いつもの電話もこの声になることを伝える。
/// 無料プランの声は端末で作るので、チュートリアルで聞いた声と違うことに驚かないように。
extension ConversationViewState {
    private static let premiumInvitationCharaID = "com.charalarm.yui"

    /// 録音の名前と、流すあいだに出す字幕。録音と同じ文にする
    private static let premiumInvitations: [ConversationLanguage: (asset: String, subtitle: String)] = [
        .japanese: ("call-yui-premium-ja", "あ、そうだ。プレミアムプランにすると、いつもの電話も、わたしのこの声でお話しできるよ。よかったらね！"),
        .english: ("call-yui-premium-en", "Oh, and one more thing. With Premium, you can hear this voice of mine on every call. Check it out if you like!")
    ]

    /// 端末で作った声で話していた（無料プラン）ときだけ流す
    private var usesOnDeviceVoice: Bool {
        textToSpeechRepository is ChibiTextToSpeechRepository || textToSpeechRepository is SystemTextToSpeechRepository
    }

    func playPremiumInvitationIfNeeded() async {
        guard topic.isCall, charaID == Self.premiumInvitationCharaID, usesOnDeviceVoice, !isFinished,
              let invitation = Self.premiumInvitations[language],
              let data = NSDataAsset(name: invitation.asset)?.data else { return }
        CharalarmLogger.breadcrumb("会話: プレミアムの声の案内を流す language=\(language.rawValue)")
        text = invitation.subtitle
        do {
            try await playVoice(data)
        } catch {
            CharalarmLogger.error("プレミアムの声の案内を流せませんでした", error: error)
        }
    }
}

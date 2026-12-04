import Foundation

/// 毎日のおしゃべりの残りと、尽きたときの広告・プレミアムの案内 (#376)
extension TopViewState {
    /// 今日のおしゃべりの残りを読み直す。取れなくても会話は止めない（サーバが上限で断る）
    func refreshUsage() async {
        guard let userID = KeychainRepository().getUserID(), let authToken = KeychainRepository().getAuthToken() else { return }
        do {
            usage = try await APIRepository().getUsage(userID: userID, authToken: authToken)
        } catch {
            CharalarmLogger.breadcrumb("おしゃべりの残りを取れませんでした")
        }
    }

    /// 電話を始めてよいか。残りがなければ、広告とプレミアムの案内を出す
    func hasCallsLeft() async -> Bool {
        await refreshUsage()
        guard let usage, usage.isEmpty else { return true }
        showingUsageLimitPrompt = true
        return false
    }

    /// 会話から戻った。会話のあいだに使い切ったなら、広告とプレミアムの案内を出す（ほかの案内が出ていなければ）
    func refreshUsageAfterConversation() async {
        let before = remainingCallsBeforeConversation
        remainingCallsBeforeConversation = nil
        await refreshUsage()
        guard let usage, usage.isEmpty, let before, before > 0, rewardedPrompt == nil else { return }
        showingUsageLimitPrompt = true
    }

    /// 広告を見て、おしゃべりを増やせるか
    var canWatchAdForCalls: Bool {
        guard let usage else { return false }
        return usage.adRewardsRemaining > 0 && rewardedAd.isAvailable
    }

    /// 案内の文
    var usageLimitMessage: String {
        guard let usage else { return "" }
        let premium = String(localized: "usage-limit-premium-message")
        guard canWatchAdForCalls else { return premium }
        return String(format: String(localized: "usage-limit-ad-message"), usage.adRewardCalls) + "\n" + premium
    }

    /// 「広告を見る」を押した。最後まで見たら、サーバでおしゃべりを増やしてもらう。
    /// AdMob がサーバに知らせる（SSV）のは少し遅れるので、増えるまで何度か読み直す
    func watchAdForCalls() {
        guard let userID = KeychainRepository().getUserID(), let authToken = KeychainRepository().getAuthToken() else { return }
        let before = usage?.dailyCalls ?? 0
        Task {
            guard await rewardedAd.present(verification: (userID: userID, customRewardText: "conversation")) else { return }
            // development は AdMob の知らせが届かないので、アプリから伝える（ほかの環境は断られる）
            if let rewarded = try? await APIRepository().postUsageAdReward(userID: userID, authToken: authToken) {
                usage = rewarded
                return
            }
            for _ in 0..<6 {
                try? await Task.sleep(for: .seconds(1.5))
                await refreshUsage()
                if let usage, usage.dailyCalls > before { return }
            }
            CharalarmLogger.breadcrumb("広告を見たが、おしゃべりが増えたことをまだ確かめられない")
        }
    }

    /// プレミアムプランの画面を出す
    func showSubscription() {
        sheet = .subscription
    }
}

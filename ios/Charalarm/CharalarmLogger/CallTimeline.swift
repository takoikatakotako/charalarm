import Darwin
import Foundation
import os

/// アラームの着信から最初に話すまでの時間を測る（#262）。
///
/// 区切りごとに、VoIP Push を受けてからの経過時間を端末のログ（Console.app）と Crashlytics の breadcrumb に残す。
/// 最初の声（または録音ボイス）を流したところで、区間ごとの時間を 1 行にまとめて出す。
/// Instruments の「Points of Interest」でも見られるように signpost も打つ。
/// 時間と段階の名前だけを残し、会話の中身などの個人情報は入れない。
@MainActor
enum CallTimeline {
    enum Mark: String {
        /// VoIP Push を受けた
        case pushReceived = "push"
        /// CallKit に着信を出し終えた
        case callReported = "reported"
        /// 電話に出た
        case answered
        /// CallKit が通話の音声を有効にした
        case audioActivated = "audio"
        /// 会話を始めた（会話の画面の処理の始まり）
        case conversationStarted = "conversation"
        /// キャラの情報を取った
        case charaFetched = "chara"
        /// 声の合成の準備を始めた・終えた（VOICEVOX は辞書と vvm の読み込み）
        case synthesizerSetupStarted = "synthStart"
        case synthesizerReady = "synthReady"
        /// 最初の声を流し始めた
        case firstVoice
        /// 会話の代わりに録音ボイスを流し始めた
        case fallbackVoice = "fallback"
    }

    private static let signposter = OSSignposter(
        subsystem: Bundle.main.bundleIdentifier ?? "Charalarm",
        category: .pointsOfInterest
    )

    private static var startedAt: ContinuousClock.Instant?
    private static var marks: [(mark: Mark, elapsed: Duration)] = []
    private static var isColdStart = false
    private static var launchToPush: Duration?

    /// VoIP Push を受けたところから測り始める。前の着信の記録は捨てる
    static func start() {
        let now = ContinuousClock.now
        startedAt = now
        marks = []
        // プロセスが立ち上がってから Push を受けるまで。アプリが落ちていたときは起動の時間がここに入る
        if let launch = processUptime() {
            launchToPush = launch
            isColdStart = launch < .seconds(10)
        } else {
            launchToPush = nil
            isColdStart = false
        }
        record(.pushReceived)
    }

    /// 区切りを記録する。Push を受けていない（ホームからかけた電話など）ときは何もしない。
    /// 同じ区切りは最初の 1 回だけ記録する
    static func record(_ mark: Mark) {
        guard let startedAt, !marks.contains(where: { $0.mark == mark }) else { return }
        let elapsed = ContinuousClock.now - startedAt
        marks.append((mark, elapsed))
        signposter.emitEvent("CallTimeline", "\(mark.rawValue, privacy: .public)")
        CharalarmLogger.breadcrumb("着信の計測: \(mark.rawValue) +\(milliseconds(elapsed))ms")

        if mark == .firstVoice || mark == .fallbackVoice {
            CharalarmLogger.breadcrumb(summary())
            self.startedAt = nil
        }
    }

    /// 話し出す前に電話が終わった（出なかった・切った・CallKit のリセット）。そこまでの記録をまとめて出し、測るのをやめる
    static func end() {
        guard startedAt != nil else { return }
        CharalarmLogger.breadcrumb(summary() + " | 話す前に終了")
        startedAt = nil
    }

    /// 例: 着信の計測まとめ cold=yes launch→push=1830ms push→reported=120ms reported→answered=4210ms answered→firstVoice=3900ms synth=1650ms | push=0 reported=120 ...
    private static func summary() -> String {
        func elapsed(_ mark: Mark) -> Duration? {
            marks.first { $0.mark == mark }?.elapsed
        }
        func span(_ from: Mark, _ to: Mark) -> String {
            guard let start = elapsed(from), let end = elapsed(to) else { return "-" }
            return "\(milliseconds(end - start))ms"
        }
        let spoken: Mark = elapsed(.fallbackVoice) != nil ? .fallbackVoice : .firstVoice
        let parts = [
            "cold=\(isColdStart ? "yes" : "no")",
            "launch→push=\(launchToPush.map { "\(milliseconds($0))ms" } ?? "-")",
            "push→reported=\(span(.pushReceived, .callReported))",
            "reported→answered=\(span(.callReported, .answered))",
            "answered→\(spoken.rawValue)=\(span(.answered, spoken))",
            "synth=\(span(.synthesizerSetupStarted, .synthesizerReady))"
        ]
        let all = marks.map { "\($0.mark.rawValue)=\(milliseconds($0.elapsed))" }.joined(separator: " ")
        return "着信の計測まとめ \(parts.joined(separator: " ")) | \(all)"
    }

    private static func milliseconds(_ duration: Duration) -> Int64 {
        let (seconds, attoseconds) = duration.components
        return seconds * 1000 + attoseconds / 1_000_000_000_000_000
    }

    /// プロセスが立ち上がってからの時間（sysctl の p_starttime）
    private static func processUptime() -> Duration? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return nil }
        let start = info.kp_proc.p_starttime
        let started = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        let uptime = Date().timeIntervalSince1970 - started
        guard uptime >= 0 else { return nil }
        return .milliseconds(Int64(uptime * 1000))
    }
}

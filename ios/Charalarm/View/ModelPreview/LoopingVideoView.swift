import AVFoundation
import SwiftUI

/// 端末内の短い動画を、音なしでくり返し流す。透過の動画は後ろが透ける。
struct LoopingVideoView: UIViewRepresentable {
    let fileURL: URL
    /// false なら最初のコマで止めておく
    var isPlaying = true
    /// 最初のコマを出せるようになったとき
    var onReady: () -> Void = {}
    var onFailed: () -> Void = {}

    func makeUIView(context: Context) -> PlayerView {
        PlayerView(fileURL: fileURL, isPlaying: isPlaying, onReady: onReady, onFailed: onFailed)
    }

    func updateUIView(_ uiView: PlayerView, context: Context) {}

    static func dismantleUIView(_ uiView: PlayerView, coordinator: ()) {
        uiView.stop()
    }

    final class PlayerView: UIView {
        override static var layerClass: AnyClass { AVPlayerLayer.self }

        private let player = AVQueuePlayer()
        private let looper: AVPlayerLooper
        private let isPlaying: Bool
        private var observations: [NSKeyValueObservation] = []

        init(fileURL: URL, isPlaying: Bool, onReady: @escaping () -> Void, onFailed: @escaping () -> Void) {
            looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: fileURL))
            self.isPlaying = isPlaying
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false

            guard let playerLayer = layer as? AVPlayerLayer else { return }
            playerLayer.videoGravity = .resizeAspectFill
            // 透過を残すには、透明度のある形式で受け取る
            playerLayer.pixelBufferAttributes = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            playerLayer.player = player
            observations = [
                playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { layer, _ in
                    guard layer.isReadyForDisplay else { return }
                    DispatchQueue.main.async(execute: onReady)
                },
                looper.observe(\.status, options: [.initial, .new]) { looper, _ in
                    guard looper.status == .failed else { return }
                    DispatchQueue.main.async(execute: onFailed)
                }
            ]
            // アプリを裏に回すと止まるので、戻ったら続きを流す
            NotificationCenter.default.addObserver(self, selector: #selector(resume), name: UIApplication.didBecomeActiveNotification, object: nil)
            resume()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        func stop() {
            observations = []
            looper.disableLooping()
            player.pause()
        }

        @objc private func resume() {
            guard isPlaying else { return }
            player.play()
        }
    }
}

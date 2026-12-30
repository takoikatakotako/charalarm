import SwiftUI

/// キャラとのリアルタイム音声会話画面。
/// ホーム画面の電話ボタン（standalone）と CallKit 着信フローの両方から使う。
struct ConversationView: View {
    @State private var viewState: ConversationViewState
    @Environment(\.dismiss) private var dismiss
    @AppStorage(TopBackground.defaultsKey) private var selectedBackground = TopBackground.washitsu.rawValue
    /// 報告するキャラの返事（#378）。入れるとシートを出す
    @State private var reportTarget: ReplyReportTarget?
    /// 読み込めなかった 3D・Live2D。そのあいだは立ち絵を出す
    @State private var failedModel: CharaModel?
    /// 字幕がスクロールになったときの位置。聞き取り中は、下を見ているあいだだけ新しい文字に合わせて送る
    @State private var captionPosition = ScrollPosition(edge: .top)
    private let topic: ConversationTopic

    init(
        charaID: String,
        mode: ConversationMode = .standalone,
        topic: ConversationTopic = .call,
        callSettings: CallSettings = .appDefault,
        fallbackVoiceFileURL: URL? = nil,
        textGenerationRepository: TextGenerationRepository = BackendTextGenerationRepository()
    ) {
        self.topic = topic
        _viewState = State(initialValue: ConversationViewState(
            charaID: charaID,
            mode: mode,
            topic: topic,
            textGenerationRepository: textGenerationRepository,
            callSettings: callSettings,
            fallbackVoiceFileURL: fallbackVoiceFileURL
        ))
    }

    var body: some View {
        Group {
            if isTodaySchedule {
                TodayScheduleView(viewState: viewState)
            } else {
                callBody
            }
        }
        .onAppear {
            viewState.onAppear()
        }
        .onDisappear {
            viewState.teardown()
        }
        .sheet(item: $reportTarget) { target in
            ReplyReportView(target: target)
        }
        .onChange(of: viewState.shouldDismiss) { _, shouldDismiss in
            if shouldDismiss {
                dismiss()
            }
        }
    }

    private var isTodaySchedule: Bool {
        if case .todaySchedule = topic { return true }
        return false
    }

    /// 電話・話題のときの画面。ビデオ通話のように、相手 (キャラ) の映像を画面いっぱいに出す
    private var callBody: some View {
        ZStack {
            callVideo

            // 上下を暗くして、名前と字幕を読みやすくする
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 220)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 320)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)

            VStack(spacing: 16) {
                callHeader
                Spacer()
                callCaption
                CallMicIndicator(level: viewState.micLevel, isListening: viewState.status == .recognizingSpeech)
                CallActionButton(kind: .decline, size: 68) {
                    viewState.endButtonTapped()
                }
                .accessibilityLabel(String(localized: "conversation-end"))
                .padding(.bottom, 16)
            }
            .padding(.horizontal, 16)
        }
    }

    /// 無料の声で話していることと、プレミアムで変わることを知らせる。
    /// 通話中ずっと出すので、顔にかからないよう右上に四角く出す
    private var otherVoiceNote: some View {
        VStack(spacing: 4) {
            Image(systemName: "waveform")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Color.brand, in: Circle())
            Text(String(localized: "conversation-other-voice"))
                .font(.caption.weight(.bold))
                .foregroundStyle(.black.opacity(0.88))
                .lineLimit(1)
            Text(String(localized: "conversation-other-voice-premium"))
                .font(.caption2)
                .foregroundStyle(.black.opacity(0.68))
                .lineLimit(2)
        }
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.7)
        .padding(8)
        .frame(width: 104, height: 100)
        .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("conversation-other-voice")
    }

    /// 相手のカメラの映像: ホームと同じ背景の前にキャラ
    private var callVideo: some View {
        GeometryReader { proxy in
            ZStack(alignment: .bottom) {
                Image(TopBackground.from(selectedBackground).image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()

                if let charaModel = viewState.charaModel, charaModel != failedModel {
                    CharaModelView(charaID: viewState.charaID, model: charaModel, framing: .bust, expression: viewState.expression, mouthTrack: viewState.mouthTrack,
                                   onFailed: { failedModel = charaModel })
                        .frame(width: proxy.size.width, height: proxy.size.height)
                } else if let charaImage = viewState.charaImage {
                    Image(uiImage: charaImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: proxy.size.width, height: proxy.size.height * 0.85, alignment: .bottom)
                }
            }
        }
        .ignoresSafeArea()
    }

    /// 左上に相手の名前・状態・通話時間
    private var callHeader: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(viewState.charaName)
                    .font(.title2.weight(.semibold))
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(.callGreen))
                        .frame(width: 8, height: 8)
                    Text(statusLabel)
                    Text(String(format: "%02d:%02d",
                                Int(viewState.conversationDuration) / 60,
                                Int(viewState.conversationDuration) % 60))
                        .monospacedDigit()
                }
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.85))
                // AI が作った返事と声であることを出す (#378)
                AIGeneratedLabel()
                    .foregroundStyle(.white.opacity(0.75))
            }
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.4), radius: 4)

            Spacer()

            VStack(alignment: .trailing, spacing: 10) {
                if viewState.showsOtherVoiceNote {
                    otherVoiceNote
                }
                // キャラの返事を報告する (#378)。話し始めてから出す
                if let target = viewState.reportTarget {
                    Button {
                        reportTarget = target
                    } label: {
                        Image(systemName: "flag")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(.black.opacity(0.35), in: Circle())
                    }
                    .accessibilityLabel(String(localized: "conversation-report"))
                    .accessibilityIdentifier("conversation-report")
                }
            }
        }
        .padding(.top, 8)
    }

    /// 字幕。長い返事も省かずに全部出し、枠は文の長さに合わせて空いている所まで上に広がる。
    /// それでも収まらないときは、終話ボタンを押せるよう枠の高さはそのままにして、枠の中でスクロールする。
    /// 何行にもなるので左寄せにし、文の長さで枠が伸び縮みしないよう横幅いっぱいにする
    @ViewBuilder
    private var callCaption: some View {
        if !viewState.text.isEmpty {
            ViewThatFits(in: .vertical) {
                captionText
                ScrollView {
                    captionText
                }
                .scrollIndicators(.visible)
                .scrollPosition($captionPosition)
                .onScrollGeometryChange(for: CaptionScrollMetrics.self) { geometry in
                    CaptionScrollMetrics(
                        contentHeight: geometry.contentSize.height,
                        visibleBottom: geometry.contentOffset.y + geometry.containerSize.height
                    )
                } action: { old, new in
                    // 聞き取りの途中で字幕が伸びたとき、下のほうを見ていたら新しい文字まで送る（読み返している途中なら動かさない）
                    guard isListening, new.contentHeight > old.contentHeight, old.isNearBottom else { return }
                    captionPosition.scrollTo(edge: .bottom)
                }
                .onAppear {
                    captionPosition.scrollTo(edge: isListening ? .bottom : .top)
                }
            }
            .onChange(of: isListening) { _, listening in
                // キャラの返事に替わったら先頭から読めるようにする
                if !listening { captionPosition.scrollTo(edge: .top) }
            }
            .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var isListening: Bool {
        viewState.status == .recognizingSpeech
    }

    private var captionText: some View {
        Text(viewState.text)
            .font(.callout)
            .foregroundStyle(.white)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
    }

    private var statusLabel: String {
        Self.statusLabel(viewState.status)
    }

    static func statusLabel(_ status: ConversationStatus) -> String {
        switch status {
        case .idle, .preparing: return String(localized: "conversation-status-preparing")
        case .requestingPermission: return String(localized: "conversation-status-permission")
        case .generatingScript: return String(localized: "conversation-status-thinking")
        case .synthesizingVoice: return String(localized: "conversation-status-voice")
        case .playingVoice: return String(localized: "conversation-status-speaking")
        case .recognizingSpeech: return String(localized: "conversation-status-listening")
        case .ended: return String(localized: "conversation-status-ended")
        }
    }
}

/// 字幕のスクロールの様子。下の端の近くを見ているかを決める
private struct CaptionScrollMetrics: Equatable {
    /// 下の端からこれだけ離れていても、下を見ているとみなす
    private static let nearBottomTolerance: CGFloat = 24

    let contentHeight: CGFloat
    let visibleBottom: CGFloat

    var isNearBottom: Bool {
        visibleBottom >= contentHeight - Self.nearBottomTolerance
    }
}

import SwiftUI

/// キャラのファイルをダウンロードする画面。
/// キャラ選びから開いたときは、終わるとホームのキャラが変わる。起動時は、終わると後ろでホームを用意し、「次へ」でホームに移る。
struct ResourceDownloadView: View {
    @State var viewState: ResourceDownloadViewState
    /// 起動時だけ: ホームの準備ができて「次へ」を押せるか
    var isNextReady = false
    /// 起動時だけ: 「次へ」を押したとき
    var onNext: () -> Void = {}
    /// 起動時だけ: 「あとにする」を押したとき
    var onLater: () -> Void = {}
    /// 終わって「閉じる」を押したとき。起動時は、終わったとき
    let onFinish: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        CharaDownloadPage(character: viewState.character, appearance: viewState.appearance, phase: viewState.phase) {
            actions
        }
        .onAppear {
            viewState.startIfNeeded()
        }
        .onChange(of: viewState.phase, initial: true) { _, phase in
            if phase == .finished, viewState.purpose == .launch {
                onFinish()
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch viewState.phase {
        case .downloading, .finished:
            if viewState.purpose == .launch {
                if viewState.phase == .finished {
                    DownloadNextButton(isReady: isNextReady, action: onNext)
                } else {
                    laterButton
                }
            } else if viewState.phase == .finished {
                Button(String(localized: "common-close"), action: onFinish)
                    .buttonStyle(.primary)
            } else {
                secondaryButton(String(localized: "download-cancel")) {
                    viewState.cancel()
                    dismiss()
                }
            }
        case .failed:
            VStack(spacing: 6) {
                Button(String(localized: "download-retry")) {
                    viewState.start()
                }
                .buttonStyle(.primary)
                switch viewState.purpose {
                case .switchCharacter:
                    secondaryButton(String(localized: "download-back")) {
                        dismiss()
                    }
                case .launch:
                    laterButton
                }
            }
        }
    }

    /// ダウンロードを待たずにホームへ進む。モデルはホームで取り直す
    private var laterButton: some View {
        secondaryButton(String(localized: "download-later")) {
            viewState.cancel()
            onLater()
        }
    }

    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)
                .frame(minHeight: 52)
                .padding(.horizontal, 24)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

import SwiftUI

/// 選んだキャラのファイルをダウンロードする画面。終わるとホームのキャラが変わる。
struct ResourceDownloadView: View {
    @State var viewState: ResourceDownloadViewState
    /// 終わって「閉じる」を押したとき
    let onFinish: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            picture
            status
                .padding(.top, 32)
            Spacer(minLength: 24)
            Spacer(minLength: 0)
            actions
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 480)
        .padding(.horizontal, 28)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TutorialPalette.background.ignoresSafeArea())
        .onAppear {
            viewState.start()
        }
    }

    private var picture: some View {
        let kind = viewState.appearance ?? viewState.character.appearanceChoices.first ?? .illustration
        return Color.brand.opacity(0.14)
            .overlay(alignment: .bottom) {
                CharaAppearancePicture(character: viewState.character, kind: kind, isPlaying: true)
                    .padding(.top, 22)
            }
            .clipShape(.circle)
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: 300, maxHeight: 300)
            .opacity(viewState.phase == .failed ? 0.45 : 1)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var status: some View {
        switch viewState.phase {
        case .downloading(let percent):
            progress(title: String(localized: "download-in-progress"), percent: percent)
        case .finished:
            progress(title: String(localized: "download-complete"), percent: 100)
        case .failed:
            VStack(spacing: 12) {
                Text(String(localized: "download-failed"))
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                Text(String(localized: "download-failed-message"))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func progress(title: String, percent: Int) -> some View {
        VStack(spacing: 12) {
            Text(title)
                .font(.title2.bold())
                .accessibilityAddTraits(.isHeader)
            Capsule()
                .fill(.primary.opacity(0.1))
                .overlay {
                    GeometryReader { geometry in
                        Capsule()
                            .fill(Color.brand)
                            .frame(width: geometry.size.width * CGFloat(percent) / 100)
                    }
                }
                .clipShape(.capsule)
                .frame(width: 260, height: 10)
                .padding(.top, 8)
                .animation(.linear(duration: 0.2), value: percent)
                .accessibilityHidden(true)
            Text("\(percent)%")
                .font(.headline)
                .monospacedDigit()
                .foregroundStyle(.brand)
        }
    }

    @ViewBuilder
    private var actions: some View {
        switch viewState.phase {
        case .downloading:
            secondaryButton(String(localized: "download-cancel")) {
                viewState.cancel()
                dismiss()
            }
        case .finished:
            Button(String(localized: "common-close"), action: onFinish)
                .buttonStyle(.primary)
        case .failed:
            VStack(spacing: 6) {
                Button(String(localized: "download-retry")) {
                    viewState.start()
                }
                .buttonStyle(.primary)
                secondaryButton(String(localized: "download-back")) {
                    dismiss()
                }
            }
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

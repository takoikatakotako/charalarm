import SwiftUI
import StoreKit
import SDWebImageSwiftUI

struct CharaProfileView: View {
    @Environment(\.requestReview) private var requestReview
    @State var viewState: CharaProfileViewState
    /// 読み込めなかった 3D・Live2D。そのあいだはサムネイルを出す
    @State private var failedModel: CharaModel?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Group {
                    if let chara = viewState.chara, let model = viewState.selectedAppearance?.model, model != failedModel {
                        CharaModelPreviewView(charaID: chara.charaID, model: model, onFailed: { failedModel = model }, placeholder: { thumbnail })
                            .id(model)
                    } else {
                        thumbnail
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                // 見た目を選び直したら、読めなかったモデルももう一度試す
                .onChange(of: viewState.selectedAppearance?.model) { failedModel = nil }
                .frame(maxWidth: .infinity)
                .clipped()

                // 3D とイラストの両方があるキャラは、見た目を選べる
                if let chara = viewState.chara, chara.appearances.count > 1 {
                    Picker("", selection: Binding(
                        get: { viewState.selectedAppearance?.kind ?? .illustration },
                        set: { viewState.selectAppearance(kind: $0) }
                    )) {
                        ForEach(CharaAppearanceKind.displayOrder.filter { kind in chara.appearances.contains { $0.kind == kind } }, id: \.self) { kind in
                            Text(kind.displayName)
                                .tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(16)
                }

                // アラーム専用のキャラは、電話でお話しできないことを先に伝える (#252)
                if let chara = viewState.chara, !chara.supportsConversation {
                    HStack(alignment: .top, spacing: 8) {
                        AlarmOnlyBadge()
                        Text(String(localized: "chara-alarm-only-description"))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                }

                VStack(spacing: 0) {
                    CharaProfileRow(title: String(localized: "profile-name"), text: viewState.chara?.name ?? "", url: nil)
                    CharaProfileRow(title: String(localized: "profile-profile"), text: viewState.chara?.description ?? "", url: nil)
                    if let profiles = viewState.chara?.profiles {
                        ForEach(profiles, id: \.hashValue) { profile in
                            CharaProfileRow(title: profile.title, text: profile.name, url: profile.url)
                        }
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 12) {
                Button {
                    guard viewState.chara != nil else { return }
                    viewState.showCallView = true
                } label: {
                    Label(String(localized: "profile-listen-call"), systemImage: "phone.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)

                Button {
                    viewState.showSelectAlert = true
                } label: {
                    Label(String(localized: "profile-select"), systemImage: "checkmark")
                }
                .buttonStyle(.primary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .navigationTitle(viewState.chara?.name ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            viewState.fetchCharacter()
        }
        // 見た目を切り替えたときにすぐ出せるよう、選んでいない見た目のプレビューも取っておく
        .task(id: viewState.chara) {
            await viewState.prefetchPreviews()
        }
        .alert(String(localized: "profile-character-selection"), isPresented: $viewState.showSelectAlert) {
            Button(String(localized: "common-close"), role: .cancel) {}
            Button(String(localized: "profile-yes")) {
                viewState.selectCharacter()
            }
        } message: {
            Text(String(localized: "profile-want-to-call-this-character"))
        }
        .sheet(isPresented: $viewState.showCallView, onDismiss: {
            requestReview()
        }) {
            CallView(viewState: CallViewState(charaDomain: viewState.chara?.charaID ?? "", charaName: viewState.chara?.name ?? ""))
        }
        .fullScreenCover(isPresented: $viewState.showingResourceDownloadView) {
            ResourceDownloadView(viewState: ResourceDownloadViewState(charaID: viewState.charaID))
        }
    }

    private var thumbnail: some View {
        WebImage(url: URL(string: viewState.charaThumbnailUrlString)) { image in
            image.resizable()
        } placeholder: {
            Image(.characterPlaceholder)
                .resizable()
        }
        .scaledToFill()
    }
}

#Preview {
    NavigationStack {
        CharaProfileView(viewState: CharaProfileViewState(charaID: "com.example.xxx"))
    }
}

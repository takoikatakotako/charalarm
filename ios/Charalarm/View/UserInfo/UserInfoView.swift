import SwiftUI

struct UserInfoView: View {
    @State var viewState: UserInfoViewState

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(String(localized: "contact-user-id"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(viewState.userID)
                        .font(.footnote.monospaced())
                        .textSelection(.enabled)
                }
                // 5 回押すと、調べるときに使う詳しい情報が出る
                .contentShape(Rectangle())
                .onTapGesture {
                    viewState.tapHidenButton()
                }
                Button {
                    viewState.copyUserID()
                } label: {
                    Label(
                        String(localized: viewState.didCopyUserID ? "user-info-copied" : "user-info-copy"),
                        systemImage: viewState.didCopyUserID ? "checkmark" : "doc.on.doc"
                    )
                }
            } footer: {
                Text(String(localized: "user-info-user-id-footer"))
            }

            Section {
                LabeledContent(String(localized: "config-premium-plan"), value: viewState.premiumPlan)
            }

            if viewState.showHidenInfos {
                Section("Debug") {
                    ForEach(viewState.hiddenInfos, id: \.title) { info in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(info.title)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(info.value)
                                .font(.caption.monospaced())
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
        .onAppear {
            viewState.fetchUserInfo()
        }
        .alert("", isPresented: $viewState.showingAlert) {
            Button(String(localized: "common-close")) {}
        } message: {
            Text(viewState.alertMessage ?? "")
        }
        .navigationTitle(String(localized: "config-user-info"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    NavigationStack {
        UserInfoView(viewState: UserInfoViewState())
    }
}

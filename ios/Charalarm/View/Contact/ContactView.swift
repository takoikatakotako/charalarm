import SwiftUI

struct ContactView: View {
    @State var viewState: ContactViewState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section {
                TextField(String(localized: "contact-message-placeholder"), text: $viewState.message, axis: .vertical)
                    .lineLimit(8...)
                    .accessibilityIdentifier("contact-message")
            } header: {
                Text(String(localized: "contact-message"))
            } footer: {
                if viewState.isMessageTooLong {
                    Text(String(localized: "contact-message-too-long"))
                        .foregroundStyle(.red)
                }
            }

            Section {
                TextField("name@example.com", text: $viewState.email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel(String(localized: "contact-email"))
                    .accessibilityIdentifier("contact-email")
            } header: {
                Text(String(localized: "contact-email"))
            } footer: {
                Text(String(localized: "contact-email-footer"))
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .overlay {
            if viewState.showingIndicator {
                CharalarmActivityIndicator()
            }
        }
        .navigationTitle(String(localized: "config-contact"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(String(localized: "contact-send")) {
                    viewState.sendMessage()
                }
                .fontWeight(.semibold)
                .disabled(!viewState.canSend)
            }
        }
        .alert("", isPresented: $viewState.showingAlert) {
            Button(String(localized: "common-close")) {
                // 送れたら設定に戻る。失敗したときは、書いた文を残す
                if viewState.didSend {
                    dismiss()
                }
            }
        } message: {
            Text(String(localized: viewState.didSend ? "contact-sent" : "contact-failed"))
        }
    }
}

#Preview {
    NavigationStack {
        ContactView(viewState: ContactViewState())
    }
}

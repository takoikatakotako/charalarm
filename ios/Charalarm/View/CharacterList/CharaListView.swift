import SwiftUI

struct CharaListView: View {
    @State var viewState: CharacterListViewState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(viewState.charaList) { chara in
                        NavigationLink {
                            CharaProfileView(viewState: CharaProfileViewState(chara: chara))
                        } label: {
                            CharacterListRow(chara: chara)
                        }
                    }
                }
            }
            .onAppear {
                viewState.fetchCharacters()
            }
            .alert("", isPresented: $viewState.showingAlert) {
                Button(String(localized: "common-close")) {}
            } message: {
                Text(viewState.alertMessage)
            }
            .navigationTitle(String(localized: "character-character-list"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    CloseBarButton {
                        dismiss()
                    }
                }
            }
        }
    }
}

#Preview {
    CharaListView(viewState: CharacterListViewState())
}

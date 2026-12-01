import SwiftUI

struct TutorialHolderView: View {
    // 画面の順番（フォルダの番号は昔の順番のまま）
    // 1. TutorialIntroductionView
    // 2. TutorialAcceptPrivacyPolicyView（ここでユーザー登録）
    // 3. TutorialCallView（結衣さんと短く話す。マイク・音声認識の許可もここで取る）
    // 4. TutorialThirdView
    // 5. TutorialCharaListView
    // 6. TutorialRequireTrackingView
    // 7. TutorialFinallyView
    var body: some View {
        NavigationStack {
            TutorialIntroductionView()
        }
    }
}

#Preview {
    TutorialHolderView()
}

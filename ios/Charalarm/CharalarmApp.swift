import SwiftUI
import FirebaseCore

@main
struct CharalarmApp: App {
    // register app delegate for Firebase setup
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate

    init() {
        #if DEBUG
        // 年齢の確認の UI テスト: 答えていない今のユーザーとして始める
        if ProcessInfo.processInfo.arguments.contains("--ui-test-reset-age-confirmation") {
            UserDefaultsRepository().setAgeConfirmationVersion(0)
        }
        // 起動時のダウンロードの UI テスト: iOS が Caches を消したあとと同じにする
        if ProcessInfo.processInfo.arguments.contains("--ui-test-clear-models"),
           let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            for name in ["vrm", "live2d"] {
                try? FileManager.default.removeItem(at: caches.appendingPathComponent(name, isDirectory: true))
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            // アイコンの UI テストは、起動時のサーバ確認・ログインに依存させない。
            if ProcessInfo.processInfo.arguments.contains("--ui-test-settings") {
                ConfigView(viewState: ConfigViewState())
            } else if ProcessInfo.processInfo.arguments.contains("--ui-test-tutorial") {
                TutorialHolderView()
            } else if ProcessInfo.processInfo.arguments.contains("--ui-test-tutorial-call") {
                // チュートリアルの電話だけを開く（ユーザー登録に依存させない）
                TutorialCallView(character: .yui, onBack: {}, onContinue: {})
            } else {
                RootView(viewState: RootViewState())
            }
            #else
            RootView(viewState: RootViewState())
            #endif
        }
    }
}

import Foundation

/// 3D モデルの口パク・表情の動き方 (#366)。モデルごとに違うので、サーバのキャラ情報で見た目ごとに持つ。
/// 省略した項目はビューア（viewer.js）がモデルを見て決めるか既定値を使う。名前は viewer.js の設定と同じ
struct VRMSettings: Codable, Equatable {
    var mouthExpression: String?
    var mouthMaxOpen: Double?
    var mouthOpenSpeed: Double?
    var mouthCloseSpeed: Double?
    var smileExpressions: [String]?
    var smileWeight: Double?
    var speakingEmotionDamping: Double?
}

/// サーバから受け取った 3D モデルの設定を、モデルの URL ごとに端末に置く。
/// トップはサーバに聞かずに端末のキャラ情報で 3D を出すので、受け取ったときに置いておき、どの画面でも同じ設定で動かす
enum VRMSettingsStore {
    private static let key = "VRM_SETTINGS_BY_MODEL_URL"

    static func save(_ settings: VRMSettings?, for modelFileURL: URL) {
        var all = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        if let settings, let data = try? JSONEncoder().encode(settings), let json = String(data: data, encoding: .utf8) {
            all[modelFileURL.absoluteString] = json
        } else {
            all.removeValue(forKey: modelFileURL.absoluteString)
        }
        UserDefaults.standard.set(all, forKey: key)
    }

    /// ビューアに渡す JSON。設定がなければ nil
    static func json(for modelFileURL: URL) -> String? {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String])?[modelFileURL.absoluteString]
    }
}

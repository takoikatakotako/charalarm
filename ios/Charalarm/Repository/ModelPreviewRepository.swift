import Foundation

/// 動くモデルのプレビュー（音のない透過の短い動画）を用意する。モデル本体よりずっと軽いので、キャラを選ぶ前の画面で使う。
/// 作り方は ios/scripts/make-model-preview.mjs。モデルと同じくキャッシュするので、作り直したらモデルと一緒に名前を変える。
struct ModelPreviewRepository {
    private let fileManager = FileManager.default

    /// 端末内のプレビューの場所。なければダウンロードする
    func previewFileURL(for model: CharaModel) async throws -> URL {
        guard let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            throw FileHandlerError.directoryNotFound
        }
        // サーバのパス（{キャラID}/...）のまま置く
        let cached = caches
            .appendingPathComponent("model-preview", isDirectory: true)
            .appendingPathComponent(model.previewURL.path)
        if fileManager.fileExists(atPath: cached.path) {
            return cached
        }
        let data = try await APIClient().downloadFile(url: model.previewURL)
        try fileManager.createDirectory(at: cached.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: cached, options: .atomic)
        return cached
    }
}

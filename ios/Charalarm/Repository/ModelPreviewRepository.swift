import AVFoundation

/// 動くモデルのプレビュー（音のない透過の短い動画）を用意する。モデル本体よりずっと軽いので、キャラを選ぶ前の画面で使う。
/// 作り方は ios/scripts/make-model-preview.mjs。モデルと同じくキャッシュするので、作り直したらモデルと一緒に名前を変える。
/// 流せない動画を AVPlayerLooper に渡すとアプリが落ちるので、流せると確かめたものだけを返す。
struct ModelPreviewRepository {
    private let fileManager = FileManager.default

    /// 端末内のプレビューの場所。なければダウンロードする。
    /// 先取りと表示が同時に同じプレビューを求めても、確かめて取り直す処理は 1 回だけ走らせて結果を分け合う
    func previewFileURL(for model: CharaModel) async throws -> URL {
        try await ModelPreviewTasks.shared.value(for: model.previewURL) {
            try await preparePreviewFile(for: model)
        }
    }

    private func preparePreviewFile(for model: CharaModel) async throws -> URL {
        guard let caches = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            throw FileHandlerError.directoryNotFound
        }
        // サーバのパス（{キャラID}/...）のまま置く
        let cached = caches
            .appendingPathComponent("model-preview", isDirectory: true)
            .appendingPathComponent(model.previewURL.path)
        if fileManager.fileExists(atPath: cached.path) {
            if await isPlayable(cached) {
                return cached
            }
            try fileManager.removeItem(at: cached)
        }

        let data = try await APIClient().downloadFile(url: model.previewURL)
        // 流せると確かめてからキャッシュに置く
        let downloaded = fileManager.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).mov")
        defer { try? fileManager.removeItem(at: downloaded) }
        try data.write(to: downloaded)
        guard await isPlayable(downloaded) else {
            throw ModelPreviewError.notPlayable
        }
        try fileManager.createDirectory(at: cached.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: cached, options: .atomic)
        return cached
    }

    /// 映像があって、長さが 0 でない動画か
    private func isPlayable(_ fileURL: URL) async -> Bool {
        let asset = AVURLAsset(url: fileURL)
        guard let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty,
              let duration = try? await asset.load(.duration) else {
            return false
        }
        return duration.isNumeric && duration > .zero
    }
}

/// いま用意しているプレビュー。同じ URL は 1 つの処理を分け合う。
/// 処理は呼び出し元から切り離して走らせるので、片方の画面が取りやめても、もう片方は結果を受け取れる
private actor ModelPreviewTasks {
    static let shared = ModelPreviewTasks()

    private var tasks: [URL: Task<URL, Error>] = [:]

    func value(for url: URL, prepare: @escaping @Sendable () async throws -> URL) async throws -> URL {
        if let task = tasks[url] {
            return try await task.value
        }
        let task = Task { try await prepare() }
        tasks[url] = task
        defer { tasks[url] = nil }
        return try await task.value
    }
}

enum ModelPreviewError: Error {
    /// 届いたファイルが動画として流せない
    case notPlayable
}

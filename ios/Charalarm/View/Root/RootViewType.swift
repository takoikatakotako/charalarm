import Foundation

enum RootViewType: Equatable {
    case loading
    case maintenance
    case updateRequire
    /// ホームに出すキャラのダウンロード（端末にそろっていないときだけ）
    case download
    case top
    case tutorial
    case calling
    case conversation
    case error
}

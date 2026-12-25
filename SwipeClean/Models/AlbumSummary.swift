import Foundation

struct AlbumSummary: Identifiable, Hashable {
    let id: String
    let title: String
    let assetCount: Int
    let estimatedBytes: Int64?
    let isDeletable: Bool
    let source: CleanSource

    var isSmartAlbum: Bool {
        source == .screenshots || source == .videos
    }
}


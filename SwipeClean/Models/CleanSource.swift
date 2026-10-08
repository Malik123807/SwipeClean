import Foundation

enum CleanSource: Hashable, Identifiable {
    case screenshots
    case album(id: String)
    case videos

    var id: String {
        switch self {
        case .screenshots: "smart:screenshots"
        case .album(let id): "album:\(id)"
        case .videos: "smart:videos"
        }
    }

    var titleKey: String {
        switch self {
        case .screenshots: "source_screenshots"
        case .album: "source_album"
        case .videos: "source_videos"
        }
    }

    var requiresPremium: Bool {
        switch self {
        case .screenshots: false
        case .album, .videos: true
        }
    }
}

enum SortOrder: String, CaseIterable, Identifiable {
    case newest
    case oldest
    case largest

    var id: Self { self }
    var titleKey: String {
        switch self {
        case .newest: "sort_newest"
        case .oldest: "sort_oldest"
        case .largest: "sort_largest"
        }
    }
    var requiresPremium: Bool { self == .largest }
}

enum DeleteMode: String, CaseIterable, Identifiable {
    case deleteFromLibrary
    case removeFromAlbumOnly

    var id: Self { self }
    var titleKey: String {
        switch self {
        case .deleteFromLibrary: "delete_from_library"
        case .removeFromAlbumOnly: "remove_from_album"
        }
    }
}


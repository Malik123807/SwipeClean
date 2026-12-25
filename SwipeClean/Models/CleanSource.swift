import Foundation

enum CleanSource: Hashable, Identifiable {
    case screenshots
    case album(id: String)
    case videos

    var id: String {
        switch self {
        case .screenshots: return "smart:screenshots"
        case .album(let id): return "album:\(id)"
        case .videos: return "smart:videos"
        }
    }

    var titleKey: String {
        switch self {
        case .screenshots: return "source_screenshots"
        case .album: return "source_album"
        case .videos: return "source_videos"
        }
    }

    var requiresPremium: Bool {
        switch self {
        case .screenshots: return false
        case .album, .videos: return true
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
        case .newest: return "sort_newest"
        case .oldest: return "sort_oldest"
        case .largest: return "sort_largest"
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
        case .deleteFromLibrary: return "delete_from_library"
        case .removeFromAlbumOnly: return "remove_from_album"
        }
    }
}


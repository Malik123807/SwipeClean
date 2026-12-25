import Foundation
import Observation

@MainActor
@Observable
final class AlbumPickerViewModel {
    private let photoService: AlbumListingServicing
    private let premiumCheck: () -> Bool
    private(set) var albums: [AlbumSummary] = []
    private(set) var isLoading = false
    private(set) var isLimitedAccess = false
    private(set) var errorMessage: String?
    private(set) var loadingSizeIDs: Set<String> = []
    private(set) var failedSizeIDs: Set<String> = []

    init(photoService: AlbumListingServicing, isPremium: @escaping () -> Bool) {
        self.photoService = photoService
        self.premiumCheck = isPremium
        photoService.observeLibraryChanges { [weak self] in
            Task { @MainActor [weak self] in await self?.load() }
        }
    }

    var isPremium: Bool { premiumCheck() }

    func isLocked(_ source: CleanSource) -> Bool {
        source.requiresPremium && !isPremium
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        isLimitedAccess = photoService.authorizationStatus() == .limited
        failedSizeIDs.removeAll()
        albums = await photoService.fetchAlbumSummaries()
    }

    func loadSize(for album: AlbumSummary) async {
        guard album.estimatedBytes == nil, !loadingSizeIDs.contains(album.id), !failedSizeIDs.contains(album.id) else { return }
        loadingSizeIDs.insert(album.id)
        defer { loadingSizeIDs.remove(album.id) }
        guard let bytes = await photoService.estimateBytes(for: album.source) else {
            failedSizeIDs.insert(album.id)
            return
        }
        guard let index = albums.firstIndex(where: { $0.id == album.id }) else { return }
        let current = albums[index]
        albums[index] = AlbumSummary(id: current.id, title: current.title, assetCount: current.assetCount, estimatedBytes: bytes, isDeletable: current.isDeletable, source: current.source)
    }
}


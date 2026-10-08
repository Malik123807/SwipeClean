import XCTest
import Photos
@testable import SwipeClean

@MainActor
final class AlbumPickerViewModelTests: XCTestCase {
    func testFreeAccountCanOpenScreenshotsButPremiumSourcesAreLocked() {
        let service = AlbumListingServiceStub()
        let model = AlbumPickerViewModel(photoService: service, isPremium: { false })

        XCTAssertFalse(model.isLocked(.screenshots))
        XCTAssertTrue(model.isLocked(.videos))
        XCTAssertTrue(model.isLocked(.album(id: "user-album")))
    }

    func testPremiumAccountCanOpenEverySource() {
        let service = AlbumListingServiceStub()
        let model = AlbumPickerViewModel(photoService: service, isPremium: { true })

        XCTAssertFalse(model.isLocked(.screenshots))
        XCTAssertFalse(model.isLocked(.videos))
        XCTAssertFalse(model.isLocked(.album(id: "user-album")))
    }

    func testLoadKeepsOnlyServiceProvidedAlbumsAndLimitedAccessState() async {
        let service = AlbumListingServiceStub()
        service.status = .limited
        service.albums = [AlbumSummary(id: "smart:screenshots", title: "Screenshots", assetCount: 4, estimatedBytes: nil, isDeletable: true, source: .screenshots)]
        let model = AlbumPickerViewModel(photoService: service, isPremium: { false })

        await model.load()

        XCTAssertTrue(model.isLimitedAccess)
        XCTAssertEqual(model.albums.map(\.id), ["smart:screenshots"])
    }
}

private final class AlbumListingServiceStub: AlbumListingServicing {
    var status: PHAuthorizationStatus = .authorized
    var albums: [AlbumSummary] = []
    func authorizationStatus() -> PHAuthorizationStatus { status }
    func fetchAlbumSummaries() async -> [AlbumSummary] { albums }
    func estimateBytes(for source: CleanSource) async -> Int64? { 1234 }
    func observeLibraryChanges(_ handler: @escaping () -> Void) { }
}


import XCTest
@testable import SwipeClean

final class CleanSourceTests: XCTestCase {
    func testAlbumSourceIdentityAndPremiumRequirement() {
        let source = CleanSource.album(id: "collection-id")
        XCTAssertEqual(source.id, "album:collection-id")
        XCTAssertTrue(source.requiresPremium)
        XCTAssertFalse(CleanSource.screenshots.requiresPremium)
    }

    func testLargestSortRequiresPremium() {
        XCTAssertTrue(SortOrder.largest.requiresPremium)
        XCTAssertFalse(SortOrder.newest.requiresPremium)
        XCTAssertFalse(SortOrder.oldest.requiresPremium)
    }
}


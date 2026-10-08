import XCTest
@testable import SwipeClean

final class UsageLimiterTests: XCTestCase {
    func testFreeUsageStopsAtConfiguredLimit() async {
        let result = await MainActor.run { () -> (Int, Bool, Int, Bool, Bool) in
            let defaults = UserDefaults(suiteName: UUID().uuidString)!
            let limiter = UsageLimiter(defaults: defaults, limit: 2)
            let initial = limiter.remainingToday
            let canStart = limiter.canSwipe(isPremium: false)
            limiter.registerSwipe()
            limiter.registerSwipe()
            return (initial, canStart, limiter.remainingToday, limiter.canSwipe(isPremium: false), limiter.canSwipe(isPremium: true))
        }

        XCTAssertEqual(result.0, 2)
        XCTAssertTrue(result.1)
        XCTAssertEqual(result.2, 0)
        XCTAssertFalse(result.3)
        XCTAssertTrue(result.4)
    }

    func testUsagePersistsAcrossLimiterInstances() async {
        let remaining = await MainActor.run { () -> Int in
            let defaults = UserDefaults(suiteName: UUID().uuidString)!
            let first = UsageLimiter(defaults: defaults, limit: 3)
            first.registerSwipe()
            let second = UsageLimiter(defaults: defaults, limit: 3)
            return second.remainingToday
        }
        XCTAssertEqual(remaining, 2)
    }
}


import XCTest
import StoreKit
@testable import SwipeClean

final class EntitlementStoreTests: XCTestCase {
    func testRefreshCachesActiveEntitlement() async {
        let store = await MainActor.run { () -> EntitlementStore in
            let defaults = UserDefaults(suiteName: UUID().uuidString)!
            let snapshot = EntitlementSnapshot(productID: ProductID.yearly.rawValue, expirationDate: Date().addingTimeInterval(60_000))
            return EntitlementStore(service: PurchaseServiceStub(entitlement: snapshot), defaults: defaults)
        }
        await store.refreshEntitlement()
        let state = await MainActor.run { (store.isPremium, store.activeProductID, store.expirationDate != nil) }
        XCTAssertTrue(state.0)
        XCTAssertEqual(state.1, ProductID.yearly.rawValue)
        XCTAssertTrue(state.2)
    }

    func testRevokedOrMissingEntitlementClearsCache() async {
        let store = await MainActor.run { () -> EntitlementStore in
            let defaults = UserDefaults(suiteName: UUID().uuidString)!
            defaults.set(true, forKey: "premiumEntitlementCache.v1")
            return EntitlementStore(service: PurchaseServiceStub(entitlement: nil), defaults: defaults)
        }
        await store.refreshEntitlement()
        let isPremium = await MainActor.run { store.isPremium }
        XCTAssertFalse(isPremium)
    }
}

private final class PurchaseServiceStub: PurchaseServicing {
    let entitlement: EntitlementSnapshot?
    @MainActor init(entitlement: EntitlementSnapshot?) { self.entitlement = entitlement }
    @MainActor func loadProducts() async throws -> [Product] { [] }
    @MainActor func purchase(_ product: Product) async throws -> PurchaseOutcome { .cancelled }
    @MainActor func restore() async throws {}
    @MainActor func currentEntitlement() async -> EntitlementSnapshot? { entitlement }
    @MainActor func listenForTransactions(onUpdate: @escaping @MainActor @Sendable () async -> Void) -> Task<Void, Never> { Task {} }
}


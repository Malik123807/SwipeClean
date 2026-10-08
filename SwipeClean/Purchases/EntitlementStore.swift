import Foundation
import Observation
import StoreKit

@MainActor
@Observable
final class EntitlementStore {
    private(set) var isPremium: Bool
    private(set) var products: [Product] = []
    private(set) var activeProductID: String?
    private(set) var expirationDate: Date?
    private(set) var isLoadingProducts = false
    private(set) var productLoadError: String?
    private let service: PurchaseServicing
    private let defaults: UserDefaults
    private var transactionTask: Task<Void, Never>?

    private static let premiumCacheKey = "premiumEntitlementCache.v1"

    init(service: PurchaseServicing? = nil, defaults: UserDefaults = .standard) {
        self.service = service ?? PurchaseService()
        self.defaults = defaults
        self.isPremium = defaults.bool(forKey: Self.premiumCacheKey)
        self.activeProductID = defaults.string(forKey: "premiumProductIDCache.v1")
        self.expirationDate = defaults.object(forKey: "premiumExpirationCache.v1") as? Date
        transactionTask = self.service.listenForTransactions { [weak self] in
            await self?.refreshEntitlement()
        }
        Task { await refreshEntitlement() }
    }

    func loadProducts() async {
        isLoadingProducts = true
        productLoadError = nil
        defer { isLoadingProducts = false }
        do {
            products = try await service.loadProducts().sorted { lhs, rhs in
                lhs.id == ProductID.yearly.rawValue && rhs.id != ProductID.yearly.rawValue
            }
        } catch {
            productLoadError = error.localizedDescription
        }
    }

    func product(for id: ProductID) -> Product? { products.first { $0.id == id.rawValue } }

    func purchase(_ product: Product) async throws -> PurchaseOutcome {
        let outcome = try await service.purchase(product)
        if case .success = outcome { await refreshEntitlement() }
        return outcome
    }

    func restorePurchases() async throws {
        try await service.restore()
        await refreshEntitlement()
    }

    func refreshEntitlement() async {
        let entitlement = await service.currentEntitlement()
        isPremium = entitlement != nil
        activeProductID = entitlement?.productID
        expirationDate = entitlement?.expirationDate
        defaults.set(isPremium, forKey: Self.premiumCacheKey)
        defaults.set(activeProductID, forKey: "premiumProductIDCache.v1")
        defaults.set(expirationDate, forKey: "premiumExpirationCache.v1")
    }

    var activePlanName: String? {
        guard isPremium else { return nil }
        if activeProductID == ProductID.lifetime.rawValue { return String(localized: "premium_lifetime") }
        return String(localized: "premium_yearly")
    }
}


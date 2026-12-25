import Foundation
import StoreKit

enum PurchaseOutcome {
    case success
    case pending
    case cancelled
}

enum PurchaseServiceError: LocalizedError {
    case unverifiedTransaction

    var errorDescription: String? {
        switch self {
        case .unverifiedTransaction: return String(localized: "purchase_verification_error")
        }
    }
}

struct EntitlementSnapshot {
    let productID: String
    let expirationDate: Date?
}

@MainActor
protocol PurchaseServicing {
    func loadProducts() async throws -> [Product]
    func purchase(_ product: Product) async throws -> PurchaseOutcome
    func restore() async throws
    func currentEntitlement() async -> EntitlementSnapshot?
    func listenForTransactions(onUpdate: @escaping @MainActor @Sendable () async -> Void) -> Task<Void, Never>
}

@MainActor
final class PurchaseService: PurchaseServicing {
    func loadProducts() async throws -> [Product] {
        try await Product.products(for: ProductID.storefrontIDs)
    }

    func purchase(_ product: Product) async throws -> PurchaseOutcome {
        switch try await product.purchase() {
        case .success(let verification):
            guard case .verified(let transaction) = verification else {
                throw PurchaseServiceError.unverifiedTransaction
            }
            await transaction.finish()
            return .success
        case .pending:
            return .pending
        case .userCancelled:
            return .cancelled
        @unknown default:
            return .cancelled
        }
    }

    func restore() async throws {
        try await AppStore.sync()
    }

    func currentEntitlement() async -> EntitlementSnapshot? {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  ProductID.storefrontIDs.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            if let expirationDate = transaction.expirationDate, expirationDate <= Date() { continue }
            return EntitlementSnapshot(productID: transaction.productID, expirationDate: transaction.expirationDate)
        }
        return nil
    }

    func listenForTransactions(onUpdate: @escaping @MainActor @Sendable () async -> Void) -> Task<Void, Never> {
        Task {
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await transaction.finish()
                await onUpdate()
            }
        }
    }
}


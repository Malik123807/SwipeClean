import Foundation

enum ProductID: String, CaseIterable, Identifiable {
    case yearly = "com.malik.swipeclean.premium.yearly"
    case lifetime = "com.malik.swipeclean.premium.lifetime"
    case weekly = "com.malik.swipeclean.premium.weekly"

    static let freeDailySwipeLimit = 30
    static let weeklyPlanEnabled = false
    static var storefrontIDs: [String] {
        allCases.filter { $0 != .weekly || weeklyPlanEnabled }.map(\.rawValue)
    }
    var id: String { rawValue }
}


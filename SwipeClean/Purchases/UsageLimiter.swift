import Foundation
import Observation

@MainActor
@Observable
final class UsageLimiter {
    private(set) var usedToday: Int
    private let defaults: UserDefaults
    private let calendar: Calendar
    private let limit: Int
    private let countKey = "dailySwipeCount.v1"
    private let dateKey = "dailySwipeDate.v1"

    init(defaults: UserDefaults = .standard, calendar: Calendar = .autoupdatingCurrent, limit: Int = ProductID.freeDailySwipeLimit) {
        self.defaults = defaults
        self.calendar = calendar
        self.limit = limit
        self.usedToday = defaults.integer(forKey: countKey)
        resetIfNewDay()
    }

    var remainingToday: Int {
        resetIfNewDay()
        return max(0, limit - usedToday)
    }

    func canSwipe(isPremium: Bool) -> Bool { isPremium || remainingToday > 0 }

    func registerSwipe() {
        resetIfNewDay()
        usedToday += 1
        defaults.set(usedToday, forKey: countKey)
        defaults.set(calendar.startOfDay(for: Date()), forKey: dateKey)
    }

    func resetIfNewDay() {
        guard let savedDate = defaults.object(forKey: dateKey) as? Date,
              calendar.isDateInToday(savedDate) else {
            usedToday = 0
            defaults.set(0, forKey: countKey)
            defaults.set(calendar.startOfDay(for: Date()), forKey: dateKey)
            return
        }
        usedToday = defaults.integer(forKey: countKey)
    }
}


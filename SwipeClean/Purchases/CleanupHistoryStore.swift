import Foundation
import Observation

struct CleanupSession: Identifiable, Codable {
    let id: UUID
    let date: Date
    let deletedCount: Int
    let freedBytes: Int64

    init(date: Date = .now, deletedCount: Int, freedBytes: Int64) {
        self.id = UUID()
        self.date = date
        self.deletedCount = deletedCount
        self.freedBytes = freedBytes
    }
}

@MainActor
@Observable
final class CleanupHistoryStore {
    private(set) var sessions: [CleanupSession]
    private(set) var totalDeletedCount: Int
    private(set) var totalFreedBytes: Int64
    private let defaults: UserDefaults
    private let key = "cleanupHistory.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let loadedSessions: [CleanupSession]
        if let data = defaults.data(forKey: key), let saved = try? JSONDecoder().decode([CleanupSession].self, from: data) {
            loadedSessions = saved.sorted { $0.date > $1.date }
        } else { loadedSessions = [] }
        sessions = loadedSessions
        totalDeletedCount = defaults.object(forKey: "cleanupHistoryTotalCount.v1") as? Int ?? loadedSessions.reduce(0) { $0 + $1.deletedCount }
        totalFreedBytes = defaults.object(forKey: "cleanupHistoryTotalBytes.v1") as? Int64 ?? loadedSessions.reduce(0) { $0 + $1.freedBytes }
    }

    func record(deletedCount: Int, freedBytes: Int64, date: Date = .now) {
        guard deletedCount > 0 else { return }
        sessions.insert(CleanupSession(date: date, deletedCount: deletedCount, freedBytes: freedBytes), at: 0)
        totalDeletedCount += deletedCount
        totalFreedBytes += freedBytes
        defaults.set(totalDeletedCount, forKey: "cleanupHistoryTotalCount.v1")
        defaults.set(totalFreedBytes, forKey: "cleanupHistoryTotalBytes.v1")
        if let data = try? JSONEncoder().encode(sessions) { defaults.set(data, forKey: key) }
    }
}


import Photos
import Foundation

struct ScreenshotItem: Identifiable, Hashable {
    let id: String
    let asset: PHAsset
    let creationDate: Date?
    var sizeBytes: Int64

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum SwipeDecision: Equatable { case keep, delete }

struct DecisionRecord {
    let item: ScreenshotItem
    let decision: SwipeDecision
    let assetIndex: Int

    init(item: ScreenshotItem, decision: SwipeDecision, assetIndex: Int) {
        self.item = item
        self.decision = decision
        self.assetIndex = assetIndex
    }
}


import Photos
import SwiftUI
import Observation

@MainActor
@Observable
final class CleanerViewModel {
    enum Screen { case permission, loading, swiping, reviewing, summary, empty }

    private let photoService: PhotoServicing
    private let keptStore: KeptStoring
    private(set) var screen: Screen = .loading
    private(set) var queue: [ScreenshotItem] = []
    private(set) var currentIndex = 0
    private(set) var decisions: [DecisionRecord] = []
    private(set) var deletedCount = 0
    private(set) var freedBytes: Int64 = 0
    var errorMessage: String?
    var isDeleting = false

    init(photoService: PhotoServicing = PhotoService(), keptStore: KeptStoring = KeptStore()) {
        self.photoService = photoService; self.keptStore = keptStore
    }

    var currentItem: ScreenshotItem? { currentIndex < queue.count ? queue[currentIndex] : nil }
    var progressText: String { "\(min(currentIndex + 1, queue.count)) / \(queue.count)" }
    var deleteItems: [ScreenshotItem] { decisions.filter { $0.decision == .delete }.map(\.item) }
    var deleteBytes: Int64 { deleteItems.reduce(0) { $0 + $1.sizeBytes } }
    var canUndo: Bool { !decisions.isEmpty }

    func refresh() async {
        errorMessage = nil
        switch photoService.authorizationStatus() {
        case .authorized, .limited: loadQueue()
        case .notDetermined: screen = .permission
        default: screen = .permission
        }
    }
    func requestPermission() async {
        let status = await photoService.requestAuthorization()
        if status == .authorized || status == .limited { loadQueue() } else { screen = .permission }
    }
    private func loadQueue() {
        queue = photoService.fetchScreenshots().filter { !keptStore.isKept($0.id) }
        currentIndex = 0; decisions = []; screen = queue.isEmpty ? .empty : .swiping
    }
    func decide(_ decision: SwipeDecision) {
        guard let item = currentItem else { screen = .reviewing; return }
        decisions.append(DecisionRecord(item: item, decision: decision))
        if decisions.count > 20 { decisions.removeFirst() }
        if decision == .keep { keptStore.keep(item.id) }
        currentIndex += 1
        if currentIndex >= queue.count { screen = .reviewing }
    }
    func undo() {
        guard let record = decisions.popLast() else { return }
        if record.decision == .keep { keptStore.unkeep(record.item.id) }
        currentIndex = max(0, currentIndex - 1)
        screen = .swiping
    }
    func removeFromDelete(_ item: ScreenshotItem) { decisions.removeAll { $0.item.id == item.id && $0.decision == .delete } }
    func finishReview() { screen = .reviewing }
    func resumeSwiping() { screen = currentIndex >= queue.count ? .reviewing : .swiping }
    func confirmDelete() async {
        let items = deleteItems
        guard !items.isEmpty else { finishSummary(count: 0, bytes: 0); return }
        isDeleting = true; errorMessage = nil
        do {
            try await photoService.delete(items.map(\.asset))
            finishSummary(count: items.count, bytes: items.reduce(0) { $0 + $1.sizeBytes })
        } catch { errorMessage = NSLocalizedString("delete_error", comment: "Deletion failed"); screen = .reviewing }
        isDeleting = false
    }
    private func finishSummary(count: Int, bytes: Int64) { deletedCount = count; freedBytes = bytes; screen = .summary }
    func acknowledgeSummary() { loadQueue() }
    func refreshOnForeground() async {
        let status = photoService.authorizationStatus()
        if status != .authorized && status != .limited { screen = .permission }
    }
    func image(for item: ScreenshotItem, size: CGSize) async -> UIImage? { await photoService.loadImage(for: item.asset, targetSize: size) }
    func cacheUpcoming(size: CGSize) { photoService.startCaching(Array(queue.dropFirst(currentIndex).prefix(5)).map(\.asset), targetSize: size) }
    func stopCaching() { photoService.stopCaching() }
}

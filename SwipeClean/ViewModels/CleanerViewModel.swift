import Photos
import SwiftUI
import Observation

@MainActor
@Observable
final class CleanerViewModel {
    enum Screen: Equatable { case permission, loading, albumPicker, swiping, limitReached, reviewing, summary, empty, emptyFiltered }

    private let photoService: PhotoServicing
    private let keptStore: KeptStoring
    private let entitlementStore: EntitlementStore
    private let usageLimiter: UsageLimiter
    let historyStore: CleanupHistoryStore
    private(set) var screen: Screen = .loading
    private(set) var queue: [ScreenshotItem] = []
    private(set) var savedScreenshots: [ScreenshotItem] = []
    private(set) var selectedDateFilter: Date?
    private(set) var activeSource: CleanSource = .screenshots
    private(set) var sortOrder: SortOrder = .newest
    private(set) var sourceTitle: String = String(localized: "source_screenshots")
    private(set) var currentIndex = 0
    private(set) var decisions: [DecisionRecord] = []
    private(set) var deletedCount = 0
    private(set) var freedBytes: Int64 = 0
    var errorMessage: String?
    var isDeleting = false

    init(photoService: PhotoServicing = PhotoService(), keptStore: KeptStoring = KeptStore(), entitlementStore: EntitlementStore? = nil, usageLimiter: UsageLimiter? = nil, historyStore: CleanupHistoryStore? = nil) {
        self.photoService = photoService; self.keptStore = keptStore
        self.entitlementStore = entitlementStore ?? EntitlementStore()
        self.usageLimiter = usageLimiter ?? UsageLimiter()
        self.historyStore = historyStore ?? CleanupHistoryStore()
    }

    var currentItem: ScreenshotItem? { currentIndex < queue.count ? queue[currentIndex] : nil }
    var progressText: String { "\(min(currentIndex + 1, queue.count)) / \(queue.count)" }
    var deleteItems: [ScreenshotItem] { decisions.filter { $0.decision == .delete }.map(\.item) }
    var deleteBytes: Int64 { deleteItems.reduce(0) { $0 + $1.sizeBytes } }
    var canUndo: Bool { !decisions.isEmpty }
    var remainingFreeSwipes: Int { usageLimiter.remainingToday }

    func refresh() async {
        errorMessage = nil
        switch photoService.authorizationStatus() {
        case .authorized, .limited: screen = .albumPicker
        case .notDetermined: screen = .permission
        default: screen = .permission
        }
    }
    func requestPermission() async {
        let status = await photoService.requestAuthorization()
        if status == .authorized || status == .limited { screen = .albumPicker } else { screen = .permission }
    }
    func selectSource(_ source: CleanSource, title: String? = nil) {
        guard !source.requiresPremium || entitlementStore.isPremium else { return }
        activeSource = source
        sourceTitle = title ?? String(localized: String.LocalizationValue(source.titleKey))
        selectedDateFilter = nil
        sortOrder = .newest
        loadQueue()
    }
    func returnToAlbumPicker() { screen = .albumPicker }
    func changeSortOrder(_ order: SortOrder) {
        guard decisions.isEmpty, !order.requiresPremium || entitlementStore.isPremium else { return }
        sortOrder = order
        loadQueue()
    }
    private func loadQueue() {
        let screenshots = fetchItems(for: activeSource, sort: sortOrder)
        savedScreenshots = screenshots.filter { keptStore.isKept($0.id) }
        let available = screenshots.filter { !keptStore.isKept($0.id) }
        queue = available.filter { item in
            guard let selectedDateFilter, let date = item.creationDate else { return selectedDateFilter == nil }
            return Calendar.current.isDate(date, inSameDayAs: selectedDateFilter)
        }
        currentIndex = 0; decisions = []
        if queue.isEmpty { screen = selectedDateFilter == nil ? .empty : .emptyFiltered }
        else { screen = usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) ? .swiping : .limitReached }
    }
    func canChangeDateFilter() -> Bool { entitlementStore.isPremium && decisions.isEmpty }
    func applyDateFilter(_ date: Date?) {
        guard entitlementStore.isPremium, decisions.isEmpty else { return }
        selectedDateFilter = date.map { Calendar.current.startOfDay(for: $0) }
        let available = fetchItems(for: activeSource, sort: sortOrder).filter { !keptStore.isKept($0.id) }
        queue = available.filter { item in
            guard let selectedDateFilter, let creationDate = item.creationDate else { return selectedDateFilter == nil }
            return Calendar.current.isDate(creationDate, inSameDayAs: selectedDateFilter)
        }
        currentIndex = 0
        screen = queue.isEmpty ? (selectedDateFilter == nil ? .empty : .emptyFiltered) : (usageLimiter.canSwipe(isPremium: true) ? .swiping : .limitReached)
    }
    func refreshSavedScreenshots() {
        guard entitlementStore.isPremium else { return }
        savedScreenshots = photoService.fetchScreenshots().filter { keptStore.isKept($0.id) }
    }
    private func fetchItems(for source: CleanSource, sort: SortOrder) -> [ScreenshotItem] {
        let result = photoService.fetchAssets(for: source, sort: sort)
        var items: [ScreenshotItem] = []
        items.reserveCapacity(min(result.count, sort == .largest ? 500 : result.count))
        result.enumerateObjects { asset, _, stop in
            let size = (PHAssetResource.assetResources(for: asset).first?.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0
            items.append(ScreenshotItem(id: asset.localIdentifier, asset: asset, creationDate: asset.creationDate, sizeBytes: size))
            if sort == .largest && items.count == 500 { stop.pointee = true }
        }
        if sort == .largest { items.sort { $0.sizeBytes > $1.sizeBytes } }
        return items
    }
    func removeFromSaved(_ item: ScreenshotItem) {
        guard entitlementStore.isPremium else { return }
        keptStore.unkeep(item.id)
        savedScreenshots.removeAll { $0.id == item.id }
    }
    func decide(_ decision: SwipeDecision) {
        guard usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) else { screen = .limitReached; return }
        guard let item = currentItem else { screen = .reviewing; return }
        if !entitlementStore.isPremium { usageLimiter.registerSwipe() }
        decisions.append(DecisionRecord(item: item, decision: decision))
        if decisions.count > 20 { decisions.removeFirst() }
        if decision == .keep { keptStore.keep(item.id) }
        currentIndex += 1
        if currentIndex >= queue.count { screen = .reviewing }
        else if !usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) { screen = .limitReached }
    }
    func undo() {
        guard let record = decisions.popLast() else { return }
        if record.decision == .keep { keptStore.unkeep(record.item.id) }
        currentIndex = max(0, currentIndex - 1)
        screen = usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) ? .swiping : .limitReached
    }
    func removeFromDelete(_ item: ScreenshotItem) { decisions.removeAll { $0.item.id == item.id && $0.decision == .delete } }
    func finishReview() { screen = .reviewing }
    func resumeSwiping() {
        if currentIndex >= queue.count { screen = .reviewing }
        else { screen = usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) ? .swiping : .limitReached }
    }
    func continueToReview() { screen = .reviewing }
    func resumeAfterPremiumUnlock() {
        if entitlementStore.isPremium, screen == .limitReached { screen = currentIndex >= queue.count ? .reviewing : .swiping }
    }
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
    private func finishSummary(count: Int, bytes: Int64) {
        deletedCount = count; freedBytes = bytes
        historyStore.record(deletedCount: count, freedBytes: bytes)
        screen = .summary
    }
    func acknowledgeSummary() { loadQueue() }
    func refreshOnForeground() async {
        usageLimiter.resetIfNewDay()
        await entitlementStore.refreshEntitlement()
        let status = photoService.authorizationStatus()
        if status != .authorized && status != .limited { screen = .permission }
        else if screen == .limitReached && usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) {
            screen = currentIndex >= queue.count ? .reviewing : .swiping
        }
    }
    func image(for item: ScreenshotItem, size: CGSize) async -> UIImage? { await photoService.loadImage(for: item.asset, targetSize: size) }
    func cacheUpcoming(size: CGSize) { photoService.startCaching(Array(queue.dropFirst(currentIndex).prefix(5)).map(\.asset), targetSize: size) }
    func stopCaching() { photoService.stopCaching() }
}


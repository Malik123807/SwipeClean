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
    private(set) var queue: PHFetchResult<PHAsset>?
    private(set) var largestQueue: [ScreenshotItem]?
    private(set) var savedScreenshots: [ScreenshotItem] = []
    private(set) var selectedDateFilter: Date?
    private(set) var activeSource: CleanSource = .screenshots
    private(set) var sortOrder: SortOrder = .newest
    private(set) var sourceTitle: String = String(localized: "source_screenshots")
    var deleteMode: DeleteMode = .deleteFromLibrary
    private(set) var currentIndex = 0
    private(set) var reviewedCount = 0
    private(set) var eligibleAssetCount = 0
    private(set) var decisions: [DecisionRecord] = []
    private var undoHistory: [DecisionRecord] = []
    private(set) var deletedCount = 0
    private(set) var freedBytes: Int64 = 0
    private var queueLoadToken = UUID()
    private var sizeCache: [String: Int64] = [:]
    var errorMessage: String?
    var isDeleting = false

    init(photoService: PhotoServicing = PhotoService(), keptStore: KeptStoring = KeptStore(), entitlementStore: EntitlementStore? = nil, usageLimiter: UsageLimiter? = nil, historyStore: CleanupHistoryStore? = nil) {
        self.photoService = photoService; self.keptStore = keptStore
        self.entitlementStore = entitlementStore ?? EntitlementStore()
        self.usageLimiter = usageLimiter ?? UsageLimiter()
        self.historyStore = historyStore ?? CleanupHistoryStore()
        photoService.observeLibraryChanges { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, case .album = self.activeSource else { return }
                let albums = await self.photoService.fetchAlbumSummaries()
                let available = albums.contains { $0.source == self.activeSource }
                if !available { self.returnToAlbumPicker() }
                else if self.screen == .albumPicker { await self.albumListChanged() }
            }
        }
    }

    var currentItem: ScreenshotItem? {
        if let largestQueue { return currentIndex < largestQueue.count ? largestQueue[currentIndex] : nil }
        guard let queue, currentIndex < queue.count else { return nil }
        return makeItem(for: queue.object(at: currentIndex))
    }
    var queueCount: Int { eligibleAssetCount }
    var progressText: String { "\(min(reviewedCount + 1, eligibleAssetCount)) / \(eligibleAssetCount)" }
    var deleteItems: [ScreenshotItem] { decisions.filter { $0.decision == .delete }.map(\.item) }
    var deleteBytes: Int64 { deleteItems.reduce(0) { $0 + $1.sizeBytes } }
    var canUndo: Bool { !undoHistory.isEmpty }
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
        deleteMode = .deleteFromLibrary
        screen = .loading
        Task { await loadQueue() }
    }
    func returnToAlbumPicker() { queueLoadToken = UUID(); screen = .albumPicker }
    private func albumListChanged() async { await loadQueue() }
    func changeSortOrder(_ order: SortOrder) {
        guard decisions.isEmpty, !order.requiresPremium || entitlementStore.isPremium else { return }
        sortOrder = order
        screen = .loading
        Task { await loadQueue() }
    }
    private func loadQueue() async {
        let token = UUID()
        queueLoadToken = token
        queue = nil
        largestQueue = nil
        savedScreenshots = []
        currentIndex = 0
        reviewedCount = 0
        eligibleAssetCount = 0
        decisions = []
        undoHistory = []
        if sortOrder == .largest {
            largestQueue = await photoService.fetchLargestItems(for: activeSource, on: selectedDateFilter)
        } else {
            queue = photoService.fetchAssets(for: activeSource, sort: sortOrder, on: selectedDateFilter)
        }
        guard queueLoadToken == token else { return }
        if let largestQueue {
            self.largestQueue = largestQueue.filter { item in
                if keptStore.isKept(item.id) { savedScreenshots.append(item); return false }
                return true
            }
            eligibleAssetCount = self.largestQueue?.count ?? 0
        } else if let queue {
            queue.enumerateObjects { asset, _, _ in
                if self.keptStore.isKept(asset.localIdentifier) { self.savedScreenshots.append(self.makeItem(for: asset)) }
                else { self.eligibleAssetCount += 1 }
            }
        }
        advancePastKeptAssets()
        if eligibleAssetCount == 0 { screen = selectedDateFilter == nil ? .empty : .emptyFiltered }
        else { screen = usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) ? .swiping : .limitReached }
    }
    func canChangeDateFilter() -> Bool { entitlementStore.isPremium && decisions.isEmpty }
    func applyDateFilter(_ date: Date?) {
        guard entitlementStore.isPremium, decisions.isEmpty else { return }
        selectedDateFilter = date.map { Calendar.current.startOfDay(for: $0) }
        screen = .loading
        Task { await loadQueue() }
    }
    func refreshSavedScreenshots() {
        guard entitlementStore.isPremium else { return }
        let assets = photoService.fetchAssets(for: .screenshots, sort: .newest, on: nil)
        savedScreenshots = []
        assets.enumerateObjects { asset, _, _ in
            if self.keptStore.isKept(asset.localIdentifier) { self.savedScreenshots.append(self.makeItem(for: asset)) }
        }
    }
    private func makeItem(for asset: PHAsset) -> ScreenshotItem {
        let identifier = asset.localIdentifier
        let size = sizeCache[identifier] ?? (PHAssetResource.assetResources(for: asset).first?.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0
        sizeCache[identifier] = size
        if sizeCache.count > 520 { sizeCache.removeValue(forKey: sizeCache.keys.first!) }
        return ScreenshotItem(id: identifier, asset: asset, creationDate: asset.creationDate, sizeBytes: size)
    }
    private func advancePastKeptAssets() {
        guard largestQueue == nil, let queue else { return }
        while currentIndex < queue.count && keptStore.isKept(queue.object(at: currentIndex).localIdentifier) { currentIndex += 1 }
    }
    func removeFromSaved(_ item: ScreenshotItem) {
        guard entitlementStore.isPremium else { return }
        keptStore.unkeep(item.id)
        savedScreenshots.removeAll { $0.id == item.id }
    }
    func decide(_ decision: SwipeDecision) {
        guard !activeSource.requiresPremium || entitlementStore.isPremium else { returnToAlbumPicker(); return }
        guard usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) else { screen = .limitReached; return }
        guard let item = currentItem else { screen = .reviewing; return }
        if !entitlementStore.isPremium { usageLimiter.registerSwipe() }
        let record = DecisionRecord(item: item, decision: decision, assetIndex: currentIndex)
        decisions.append(record)
        undoHistory.append(record)
        if undoHistory.count > 20 { undoHistory.removeFirst() }
        if decision == .keep { keptStore.keep(item.id) }
        reviewedCount += 1
        currentIndex += 1
        advancePastKeptAssets()
        if currentItem == nil { screen = .reviewing }
        else if !usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) { screen = .limitReached }
    }
    func undo() {
        guard let record = undoHistory.popLast() else { return }
        if let index = decisions.lastIndex(where: { $0.item.id == record.item.id && $0.decision == record.decision }) { decisions.remove(at: index) }
        if record.decision == .keep { keptStore.unkeep(record.item.id) }
        currentIndex = record.assetIndex
        reviewedCount = max(0, reviewedCount - 1)
        advancePastKeptAssets()
        screen = usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) ? .swiping : .limitReached
    }
    func removeFromDelete(_ item: ScreenshotItem) {
        decisions.removeAll { $0.item.id == item.id && $0.decision == .delete }
        undoHistory.removeAll { $0.item.id == item.id && $0.decision == .delete }
    }
    func finishReview() { screen = .reviewing }
    func resumeSwiping() {
        if currentItem == nil { screen = .reviewing }
        else { screen = usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) ? .swiping : .limitReached }
    }
    func continueToReview() { screen = .reviewing }
    func resumeAfterPremiumUnlock() {
        if !entitlementStore.isPremium, activeSource.requiresPremium { returnToAlbumPicker() }
        else if entitlementStore.isPremium, screen == .limitReached { screen = currentItem == nil ? .reviewing : .swiping }
    }
    func confirmDelete() async {
        let items = deleteItems
        guard !items.isEmpty else { finishSummary(count: 0, bytes: 0); return }
        isDeleting = true; errorMessage = nil
        do {
            if deleteMode == .removeFromAlbumOnly, case .album(let albumID) = activeSource {
                try await photoService.removeFromAlbum(items.map(\.asset), albumID: albumID)
            } else {
                try await photoService.delete(items.map(\.asset))
            }
            finishSummary(count: items.count, bytes: items.reduce(0) { $0 + $1.sizeBytes })
        } catch { errorMessage = NSLocalizedString("delete_error", comment: "Deletion failed"); screen = .reviewing }
        isDeleting = false
    }
    private func finishSummary(count: Int, bytes: Int64) {
        deletedCount = count; freedBytes = bytes
        historyStore.record(deletedCount: count, freedBytes: bytes)
        screen = .summary
    }
    func acknowledgeSummary() { screen = .loading; Task { await loadQueue() } }
    func refreshOnForeground() async {
        usageLimiter.resetIfNewDay()
        await entitlementStore.refreshEntitlement()
        if activeSource.requiresPremium && !entitlementStore.isPremium { returnToAlbumPicker(); return }
        let status = photoService.authorizationStatus()
        if status != .authorized && status != .limited { screen = .permission }
        else if screen == .limitReached && usageLimiter.canSwipe(isPremium: entitlementStore.isPremium) {
            screen = currentItem == nil ? .reviewing : .swiping
        }
    }
    func image(for item: ScreenshotItem, size: CGSize) async -> UIImage? { await photoService.loadImage(for: item.asset, targetSize: size) }
    func cacheUpcoming(size: CGSize) {
        let assets: [PHAsset]
        if let largestQueue { assets = largestQueue.dropFirst(currentIndex).prefix(5).map(\.asset) }
        else if let queue, currentIndex < queue.count {
            assets = (currentIndex..<min(queue.count, currentIndex + 8)).compactMap { index in
                let asset = queue.object(at: index)
                return keptStore.isKept(asset.localIdentifier) ? nil : asset
            }.prefix(5).map { $0 }
        } else { assets = [] }
        photoService.startCaching(assets.filter { $0.mediaType == .image }, targetSize: size)
    }
    func stopCaching() { photoService.stopCaching() }
}


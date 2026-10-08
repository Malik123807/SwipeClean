import Photos
import UIKit
import AVFoundation

protocol AlbumListingServicing {
    func authorizationStatus() -> PHAuthorizationStatus
    func fetchAlbumSummaries() async -> [AlbumSummary]
    func estimateBytes(for source: CleanSource) async -> Int64?
    func observeLibraryChanges(_ handler: @escaping () -> Void)
}

protocol PhotoServicing: AlbumListingServicing {
    func requestAuthorization() async -> PHAuthorizationStatus
    func fetchScreenshots() -> [ScreenshotItem]
    func loadImage(for asset: PHAsset, targetSize: CGSize) async -> UIImage?
    func delete(_ assets: [PHAsset]) async throws
    func startCaching(_ assets: [PHAsset], targetSize: CGSize)
    func stopCaching()
    func fetchAssets(for source: CleanSource, sort: SortOrder, on date: Date?) -> PHFetchResult<PHAsset>
    func fetchLargestItems(for source: CleanSource, on date: Date?) async -> [ScreenshotItem]
    func loadVideoPlayerItem(for asset: PHAsset) async -> AVPlayerItem?
    func removeFromAlbum(_ assets: [PHAsset], albumID: String) async throws
}

enum PhotoServiceError: LocalizedError {
    case albumUnavailable
    case albumDoesNotAllowRemoval

    var errorDescription: String? {
        switch self {
        case .albumUnavailable: return String(localized: "album_unavailable")
        case .albumDoesNotAllowRemoval: return String(localized: "album_remove_unsupported")
        }
    }
}

final class PhotoService: PhotoServicing {
    private let manager = PHCachingImageManager()
    private let sizeCache = AlbumSizeCache()
    private var changeObservers: [PhotoLibraryChangeHandler] = []

    deinit { changeObservers.forEach { PHPhotoLibrary.shared().unregisterChangeObserver($0) } }

    func authorizationStatus() -> PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }
    func observeLibraryChanges(_ handler: @escaping () -> Void) {
        let observer = PhotoLibraryChangeHandler { [weak self] in
            self?.sizeCache.clear()
            handler()
        }
        changeObservers.append(observer)
        PHPhotoLibrary.shared().register(observer)
    }
    func requestAuthorization() async -> PHAuthorizationStatus {
        await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { continuation.resume(returning: $0) }
        }
    }
    func fetchScreenshots() -> [ScreenshotItem] {
        let result = fetchAssets(for: .screenshots, sort: .newest)
        var items: [ScreenshotItem] = []; items.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            let bytes = (PHAssetResource.assetResources(for: asset).first?.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0
            items.append(ScreenshotItem(id: asset.localIdentifier, asset: asset, creationDate: asset.creationDate, sizeBytes: bytes))
        }
        return items
    }

    func fetchAlbumSummaries() async -> [AlbumSummary] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var summaries: [AlbumSummary] = []

                let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .albumRegular, options: nil)
                userAlbums.enumerateObjects { collection, _, _ in
                    guard collection.assetCollectionSubtype != .albumCloudShared,
                          collection.canPerform(.removeContent) else { return }
                    let result = PHAsset.fetchAssets(in: collection, options: nil)
                    guard result.count > 0 else { return }
                    summaries.append(AlbumSummary(
                        id: collection.localIdentifier,
                        title: collection.localizedTitle ?? String(localized: "source_album"),
                        assetCount: result.count,
                        estimatedBytes: self.sizeCache.value(for: collection.localIdentifier),
                        isDeletable: true,
                        source: .album(id: collection.localIdentifier)
                    ))
                }

                for (subtype, source, titleKey) in [
                    (PHAssetCollectionSubtype.smartAlbumScreenshots, CleanSource.screenshots, "source_screenshots"),
                    (PHAssetCollectionSubtype.smartAlbumVideos, CleanSource.videos, "source_videos")
                ] {
                    let collections = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: subtype, options: nil)
                    guard let collection = collections.firstObject else { continue }
                    let result = PHAsset.fetchAssets(in: collection, options: nil)
                    guard result.count > 0 else { continue }
                    summaries.append(AlbumSummary(
                        id: source.id,
                        title: collection.localizedTitle ?? String(localized: String.LocalizationValue(titleKey)),
                        assetCount: result.count,
                        estimatedBytes: self.sizeCache.value(for: source.id),
                        isDeletable: true,
                        source: source
                    ))
                }

                summaries.sort { lhs, rhs in
                    if lhs.isSmartAlbum != rhs.isSmartAlbum { return lhs.isSmartAlbum }
                    return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
                }
                continuation.resume(returning: summaries)
            }
        }
    }

    func fetchAssets(for source: CleanSource, sort: SortOrder, on date: Date? = nil) -> PHFetchResult<PHAsset> {
        let collection: PHAssetCollection?
        switch source {
        case .screenshots:
            collection = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumScreenshots, options: nil).firstObject
        case .videos:
            collection = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumVideos, options: nil).firstObject
        case .album(let id):
            collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
        }
        guard let collection else { return PHAsset.fetchAssets(withLocalIdentifiers: [], options: nil) }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: sort == .oldest)]
        var predicates: [NSPredicate] = []
        if source == .videos { predicates.append(NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue)) }
        if let date {
            let start = Calendar.current.startOfDay(for: date)
            if let end = Calendar.current.date(byAdding: .day, value: 1, to: start) {
                predicates.append(NSPredicate(format: "creationDate >= %@ AND creationDate < %@", start as NSDate, end as NSDate))
            }
        }
        if !predicates.isEmpty { options.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates) }
        return PHAsset.fetchAssets(in: collection, options: options)
    }

    func fetchLargestItems(for source: CleanSource, on date: Date? = nil) async -> [ScreenshotItem] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let assets = self.fetchAssets(for: source, sort: .newest, on: date)
                var largest: [ScreenshotItem] = []
                largest.reserveCapacity(min(assets.count, 500))
                assets.enumerateObjects { asset, _, _ in
                    let item = ScreenshotItem(id: asset.localIdentifier, asset: asset, creationDate: asset.creationDate, sizeBytes: Self.estimatedSize(of: asset))
                    if largest.count < 500 {
                        largest.append(item)
                    } else if let smallest = largest.indices.min(by: { largest[$0].sizeBytes < largest[$1].sizeBytes }), item.sizeBytes > largest[smallest].sizeBytes {
                        largest[smallest] = item
                    }
                }
                continuation.resume(returning: largest.sorted { $0.sizeBytes > $1.sizeBytes })
            }
        }
    }

    func estimateBytes(for source: CleanSource) async -> Int64? {
        let cacheKey = source.id
        if let cached = sizeCache.value(for: cacheKey) { return cached }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let assets = self.fetchAssets(for: source, sort: .newest, on: nil)
                guard assets.count > 0 else {
                    self.sizeCache.store(0, for: cacheKey)
                    continuation.resume(returning: 0)
                    return
                }
                var total: Int64 = 0
                assets.enumerateObjects { asset, _, _ in
                    total += Self.estimatedSize(of: asset)
                }
                self.sizeCache.store(total, for: cacheKey)
                continuation.resume(returning: total)
            }
        }
    }

    func loadVideoPlayerItem(for asset: PHAsset) async -> AVPlayerItem? {
        await withCheckedContinuation { continuation in
            let options = PHVideoRequestOptions()
            options.deliveryMode = .automatic
            options.isNetworkAccessAllowed = true
            manager.requestPlayerItem(forVideo: asset, options: options) { item, _ in continuation.resume(returning: item) }
        }
    }

    func removeFromAlbum(_ assets: [PHAsset], albumID: String) async throws {
        guard !assets.isEmpty else { return }
        guard let collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumID], options: nil).firstObject else {
            throw PhotoServiceError.albumUnavailable
        }
        guard collection.canPerform(.removeContent) else { throw PhotoServiceError.albumDoesNotAllowRemoval }
        let snapshot = PHAsset.fetchAssets(in: collection, options: nil)
        try await PHPhotoLibrary.shared().performChanges {
            guard let request = PHAssetCollectionChangeRequest(for: collection, assets: snapshot) else { return }
            request.removeAssets(assets as NSArray)
        }
    }
    func loadImage(for asset: PHAsset, targetSize: CGSize) async -> UIImage? {
        await withCheckedContinuation { continuation in
            let options = PHImageRequestOptions(); options.deliveryMode = .opportunistic; options.resizeMode = .fast; options.isNetworkAccessAllowed = true
            var finished = false
            manager.requestImage(for: asset, targetSize: targetSize, contentMode: .aspectFit, options: options) { image, info in
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                guard !finished else { return }; finished = true; continuation.resume(returning: image)
            }
        }
    }
    func delete(_ assets: [PHAsset]) async throws {
        guard !assets.isEmpty else { return }
        try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(assets as NSArray) }
    }

    private static func estimatedSize(of asset: PHAsset) -> Int64 {
        (PHAssetResource.assetResources(for: asset).first?.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0
    }
    func startCaching(_ assets: [PHAsset], targetSize: CGSize) {
        manager.startCachingImages(for: assets, targetSize: targetSize, contentMode: .aspectFit, options: nil)
    }
    func stopCaching() { manager.stopCachingImagesForAllAssets() }
}

private final class AlbumSizeCache: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Int64] = [:]
    func value(for key: String) -> Int64? { lock.lock(); defer { lock.unlock() }; return values[key] }
    func store(_ value: Int64, for key: String) { lock.lock(); defer { lock.unlock() }; values[key] = value }
    func clear() { lock.lock(); defer { lock.unlock() }; values.removeAll() }
}

private final class PhotoLibraryChangeHandler: NSObject, PHPhotoLibraryChangeObserver {
    private let handler: () -> Void
    init(handler: @escaping () -> Void) { self.handler = handler }
    func photoLibraryDidChange(_ changeInstance: PHChange) {
        DispatchQueue.main.async(execute: handler)
    }
}


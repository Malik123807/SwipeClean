import Photos
import UIKit
import AVFoundation

protocol AlbumListingServicing {
    func authorizationStatus() -> PHAuthorizationStatus
    func fetchAlbumSummaries() async -> [AlbumSummary]
    func estimateBytes(for source: CleanSource) async -> Int64?
}

protocol PhotoServicing {
    func authorizationStatus() -> PHAuthorizationStatus
    func requestAuthorization() async -> PHAuthorizationStatus
    func fetchScreenshots() -> [ScreenshotItem]
    func loadImage(for asset: PHAsset, targetSize: CGSize) async -> UIImage?
    func delete(_ assets: [PHAsset]) async throws
    func startCaching(_ assets: [PHAsset], targetSize: CGSize)
    func stopCaching()
    func fetchAssets(for source: CleanSource, sort: SortOrder) -> PHFetchResult<PHAsset>
    func loadVideoPlayerItem(for asset: PHAsset) async -> AVPlayerItem?
    func removeFromAlbum(_ assets: [PHAsset], albumID: String) async throws
}

final class PhotoService: PhotoServicing, AlbumListingServicing {
    private let manager = PHCachingImageManager()
    private let sizeCache = AlbumSizeCache()

    func authorizationStatus() -> PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }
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

    func fetchAssets(for source: CleanSource, sort: SortOrder) -> PHFetchResult<PHAsset> {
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
        if source == .videos { options.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.video.rawValue) }
        return PHAsset.fetchAssets(in: collection, options: options)
    }

    func estimateBytes(for source: CleanSource) async -> Int64? {
        let cacheKey = source.id
        if let cached = sizeCache.value(for: cacheKey) { return cached }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let assets = self.fetchAssets(for: source, sort: .newest)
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
        guard !assets.isEmpty,
              let collection = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumID], options: nil).firstObject,
              collection.canPerform(.removeContent) else { return }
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
}


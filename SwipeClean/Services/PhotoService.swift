import Photos
import UIKit

protocol PhotoServicing {
    func authorizationStatus() -> PHAuthorizationStatus
    func requestAuthorization() async -> PHAuthorizationStatus
    func fetchScreenshots() -> [ScreenshotItem]
    func loadImage(for asset: PHAsset, targetSize: CGSize) async -> UIImage?
    func delete(_ assets: [PHAsset]) async throws
    func startCaching(_ assets: [PHAsset], targetSize: CGSize)
    func stopCaching()
}

final class PhotoService: PhotoServicing {
    private let manager = PHCachingImageManager()

    func authorizationStatus() -> PHAuthorizationStatus { PHPhotoLibrary.authorizationStatus(for: .readWrite) }
    func requestAuthorization() async -> PHAuthorizationStatus {
        await withCheckedContinuation { continuation in
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { continuation.resume(returning: $0) }
        }
    }
    func fetchScreenshots() -> [ScreenshotItem] {
        let collections = PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumScreenshots, options: nil)
        guard let collection = collections.firstObject else { return [] }
        let options = PHFetchOptions(); options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let result = PHAsset.fetchAssets(in: collection, options: options)
        var items: [ScreenshotItem] = []; items.reserveCapacity(result.count)
        result.enumerateObjects { asset, _, _ in
            let bytes = (PHAssetResource.assetResources(for: asset).first?.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0
            items.append(ScreenshotItem(id: asset.localIdentifier, asset: asset, creationDate: asset.creationDate, sizeBytes: bytes))
        }
        return items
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
    func startCaching(_ assets: [PHAsset], targetSize: CGSize) {
        manager.startCachingImages(for: assets, targetSize: targetSize, contentMode: .aspectFit, options: nil)
    }
    func stopCaching() { manager.stopCachingImagesForAllAssets() }
}

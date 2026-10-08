import Photos
import SwiftUI

struct ReviewPreviewView: View {
    let item: ScreenshotItem
    let removeFromSelection: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            Group {
                if item.asset.mediaType == .video {
                    VideoCardContent(item: item).padding(.vertical)
                } else if let image {
                    Image(uiImage: image).resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity).padding()
                } else {
                    ProgressView()
                }
            }
            .background(Color(uiColor: .systemBackground))
            .navigationTitle(item.creationDate?.formatted(date: .abbreviated, time: .shortened) ?? "review_preview_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("close") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button("remove_from_delete", role: .destructive) { removeFromSelection(); dismiss() } }
            }
        }
        .task {
            guard item.asset.mediaType != .video else { return }
            image = await PhotoService().loadImage(for: item.asset, targetSize: CGSize(width: 1400, height: 1400))
        }
    }
}


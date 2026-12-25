import AVKit
import Photos
import SwiftUI

struct VideoCardContent: View {
    let item: ScreenshotItem
    @State private var player: AVPlayer?
    @State private var isPlaying = true
    @State private var loadFailed = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24).fill(Color(uiColor: .secondarySystemBackground))
            if let player {
                VideoPlayer(player: player).allowsHitTesting(false).clipShape(RoundedRectangle(cornerRadius: 24))
                Button {
                    if isPlaying { player.pause() } else { player.play() }
                    isPlaying.toggle()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.title2.weight(.bold)).foregroundStyle(.white)
                        .padding(18).background(.black.opacity(0.55), in: Circle())
                }
                .buttonStyle(.plain).accessibilityLabel(isPlaying ? "video_pause" : "video_play")
            } else if loadFailed {
                ContentUnavailableView("video_unavailable", systemImage: "video.slash", description: Text("video_unavailable_detail"))
            } else {
                ProgressView("video_loading")
            }

            VStack {
                HStack {
                    Label(item.asset.duration.formattedDuration, systemImage: "video")
                    Spacer()
                    Label("video_muted", systemImage: "speaker.slash.fill")
                }
                .font(.caption.weight(.semibold)).padding(10)
                .background(.ultraThinMaterial, in: Capsule())
                Spacer()
                HStack {
                    Text(item.creationDate?.formatted(date: .abbreviated, time: .omitted) ?? "")
                    Spacer()
                    Text(formatBytes(item.sizeBytes))
                }
                .font(.caption).padding(12).background(.ultraThinMaterial)
            }
            .padding(12)
            .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: 24)).padding(.horizontal, 18)
        .task(id: item.id) {
            let fetched = await PhotoService().loadVideoPlayerItem(for: item.asset)
            guard !Task.isCancelled else { return }
            guard let fetched else { loadFailed = true; return }
            let next = AVPlayer(playerItem: fetched)
            next.isMuted = true
            next.actionAtItemEnd = .pause
            player?.pause()
            player = next
            isPlaying = true
            next.play()
        }
        .onDisappear { player?.pause(); player = nil; isPlaying = false }
    }
}

private extension TimeInterval {
    var formattedDuration: String {
        guard isFinite, self >= 0 else { return "--:--" }
        let seconds = Int(self.rounded(.down))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}


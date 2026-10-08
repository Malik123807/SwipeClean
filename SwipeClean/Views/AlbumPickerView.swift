import Photos
import SwiftUI
import UIKit

struct AlbumPickerView: View {
    @Bindable var model: AlbumPickerViewModel
    let select: (CleanSource, String?) -> Void
    let openPaywall: () -> Void
    @State private var albumAwaitingConfirmation: AlbumSummary?
    @State private var showAlbumSafetyWarning = false

    private var smartSources: [AlbumSummary] { model.albums.filter(\.isSmartAlbum) }
    private var userAlbums: [AlbumSummary] { model.albums.filter { !$0.isSmartAlbum } }

    var body: some View {
        List {
            if model.isLimitedAccess {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("limited_album_banner", systemImage: "exclamationmark.circle")
                            .font(.subheadline.weight(.semibold))
                        Text("limited_album_banner_detail").font(.caption).foregroundStyle(.secondary)
                        PhotosSettingsButton()
                    }
                    .padding(.vertical, 4)
                }
            }

            Section("source_quick_access") {
                sourceTile(.screenshots, summary: smartSources.first { $0.source == .screenshots })
                sourceTile(.videos, summary: smartSources.first { $0.source == .videos })
            }

            Section("album_list_title") {
                if model.isLoading {
                    HStack { Spacer(); ProgressView("loading_albums"); Spacer() }
                } else if userAlbums.isEmpty {
                    ContentUnavailableView("albums_empty_title", systemImage: "rectangle.stack", description: Text("albums_empty_body"))
                } else {
                    ForEach(userAlbums) { album in
                        Button {
                            open(album)
                        } label: {
                            AlbumRow(album: album, isLocked: model.isLocked(album.source), isLoadingSize: model.loadingSizeIDs.contains(album.id), sizeUnavailable: model.failedSizeIDs.contains(album.id))
                        }
                        .buttonStyle(.plain)
                        .task { await model.loadSize(for: album) }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("album_picker_title")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { if model.isLoading { ProgressView() } } }
        .alert("album_safety_title", isPresented: $showAlbumSafetyWarning) {
            Button("cancel", role: .cancel) { albumAwaitingConfirmation = nil }
            Button("album_safety_continue") {
                guard let album = albumAwaitingConfirmation else { return }
                UserDefaults.standard.set(true, forKey: "albumSafetyAcknowledged.\(album.id)")
                select(album.source, album.title)
                albumAwaitingConfirmation = nil
            }
        } message: { Text("album_safety_message") }
        .task { if model.albums.isEmpty { await model.load() } }
    }

    private func open(_ album: AlbumSummary) {
        if model.isLocked(album.source) { openPaywall(); return }
        let key = "albumSafetyAcknowledged.\(album.id)"
        if UserDefaults.standard.bool(forKey: key) { select(album.source, album.title) }
        else { albumAwaitingConfirmation = album; showAlbumSafetyWarning = true }
    }

    @ViewBuilder
    private func sourceTile(_ source: CleanSource, summary: AlbumSummary?) -> some View {
        Button {
            if model.isLocked(source) { openPaywall() }
            else { select(source, summary?.title) }
        } label: {
            HStack(spacing: 14) {
                AlbumCover(source: source)
                VStack(alignment: .leading, spacing: 4) {
                    Text(summary?.title ?? String(localized: String.LocalizationValue(source.titleKey))).font(.headline)
                    Text("album_asset_count \(summary?.assetCount ?? 0)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.isLocked(source) { Image(systemName: "lock.fill").foregroundStyle(.secondary) }
                else { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct AlbumRow: View {
    let album: AlbumSummary
    let isLocked: Bool
    let isLoadingSize: Bool
    let sizeUnavailable: Bool

    var body: some View {
        HStack(spacing: 14) {
            AlbumCover(source: album.source)
            VStack(alignment: .leading, spacing: 4) {
                Text(album.title).font(.headline).lineLimit(1)
                HStack(spacing: 8) {
                    Text("album_asset_count \(album.assetCount)")
                    Text("·")
                    if let size = album.estimatedBytes { Text(formatBytes(size)) }
                    else if isLoadingSize { Text("calculating_size") }
                    else if sizeUnavailable { Text("size_unavailable") }
                    else { Text("calculating_size") }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if isLocked { Image(systemName: "lock.fill").foregroundStyle(.secondary) }
            else { Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary) }
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }
}

private struct AlbumCover: View {
    let source: CleanSource
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { RoundedRectangle(cornerRadius: 10).fill(.quaternary).overlay(Image(systemName: source == .videos ? "video" : "photo").foregroundStyle(.secondary)) }
        }
        .frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 10))
        .task {
            let service = PhotoService()
            let asset = service.fetchAssets(for: source, sort: .newest).firstObject
            if let asset { image = await service.loadImage(for: asset, targetSize: CGSize(width: 120, height: 120)) }
        }
    }
}


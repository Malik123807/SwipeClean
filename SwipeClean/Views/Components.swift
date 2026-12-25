import Photos
import SwiftUI
import UIKit

struct PermissionView: View {
    let status: PHAuthorizationStatus
    let request: () -> Void
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "photo.stack").font(.system(size: 56)).foregroundStyle(.tint)
            Text("permission_title").font(.title.bold())
            Text(LocalizedStringKey(status == .limited ? "limited_message" : "permission_message")).multilineTextAlignment(.center).foregroundStyle(.secondary)
            if status == .notDetermined { Button("allow_photos", action: request).buttonStyle(.borderedProminent) }
            else {
                Button("open_settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }.buttonStyle(.borderedProminent)
                if status == .limited { PhotosSettingsButton() }
            }
        }.padding(32)
    }
}

struct PhotosSettingsButton: View {
    var body: some View {
        Button("edit_selection") {
            guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
            UIApplication.shared.open(url)
        }
    }
}

struct CardStackView: View {
    @Bindable var model: CleanerViewModel
    @Environment(EntitlementStore.self) private var entitlements
    @State private var drag: CGSize = .zero
    @State private var image: UIImage?
    @State private var showUndo = false
    @State private var showDateFilter = false
    @State private var showPaywall = false

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.sourceTitle).font(.headline).lineLimit(1)
                        Text("source_item_count \(model.queueCount)").font(.caption2).foregroundStyle(.secondary)
                    }
                    ProgressView(value: Double(model.reviewedCount), total: Double(max(model.queueCount, 1))).tint(.green)
                    Text(model.progressText).font(.caption.monospacedDigit())
                    Menu {
                        ForEach(SortOrder.allCases) { order in
                            Button {
                                if order.requiresPremium && !entitlements.isPremium { showPaywall = true }
                                else { model.changeSortOrder(order); image = nil }
                            } label: {
                                if order == model.sortOrder { Label(LocalizedStringKey(order.titleKey), systemImage: "checkmark") }
                                else { Text(LocalizedStringKey(order.titleKey)) }
                            }
                        }
                    } label: { Image(systemName: "arrow.up.arrow.down").padding(6) }
                    .accessibilityLabel("sort_order")
                    if entitlements.isPremium {
                        Button { showDateFilter = true } label: {
                            Label(model.selectedDateFilter == nil ? "date_filter" : "date_filter_active", systemImage: "calendar")
                                .labelStyle(.iconOnly)
                        }
                        .accessibilityLabel(model.selectedDateFilter == nil ? Text("date_filter") : Text("date_filter_active"))
                        .disabled(!model.canChangeDateFilter())
                    } else {
                        Button { showPaywall = true } label: { PremiumBadge() }
                    }
                }.padding(.horizontal)
                HStack { Text("\(String(localized: "to_delete")): \(model.deleteItems.count) · \(formatBytes(model.deleteBytes))").font(.caption); Spacer() }
                    .padding(.horizontal)
                Spacer(minLength: 0)
                if let item = model.currentItem {
                    Group {
                        if item.asset.mediaType == .video { VideoCardContent(item: item) }
                        else { ScreenshotCardView(item: item, image: image, drag: drag, size: geometry.size) }
                    }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(x: drag.width, y: drag.height * 0.15)
                        .rotationEffect(.degrees(Double(drag.width / 22)))
                        .simultaneousGesture(DragGesture().onChanged { drag = $0.translation }
                            .onEnded { value in
                                let threshold = geometry.size.width * 0.3
                                if value.translation.width > threshold { decide(.keep) }
                                else if value.translation.width < -threshold { decide(.delete) }
                                else { withAnimation(.spring()) { drag = .zero } }
                            })
                        .task(id: item.id) {
                            image = item.asset.mediaType == .video ? nil : await model.image(for: item, size: CGSize(width: geometry.size.width * UIScreen.main.scale, height: geometry.size.height * UIScreen.main.scale))
                            model.cacheUpcoming(size: CGSize(width: geometry.size.width * UIScreen.main.scale, height: geometry.size.height * UIScreen.main.scale))
                        }
                } else { ProgressView() }
                Spacer(minLength: 0)
                HStack(spacing: 24) {
                    Button { model.undo(); image = nil } label: { Label("undo", systemImage: "arrow.uturn.backward") }.disabled(!model.canUndo)
                    Button(role: .destructive) { decide(.delete) } label: { Label("delete", systemImage: "xmark.circle.fill") }
                    Button { decide(.keep) } label: { Label("keep", systemImage: "checkmark.circle.fill") }.tint(.green)
                    Button { model.finishReview() } label: { Text("finish") }
                }.buttonStyle(.bordered).padding(.bottom, 8)
                if PHPhotoLibrary.authorizationStatus(for: .readWrite) == .limited {
                    PhotosSettingsButton().font(.caption)
                }
            }
            .padding(.top, 12)
        }
        .sheet(isPresented: $showDateFilter) {
            DateFilterSheet(initialDate: model.selectedDateFilter) { model.applyDateFilter($0) }
        }
        .sheet(isPresented: $showPaywall) { PaywallView(freedBytes: model.historyStore.totalFreedBytes) }
    }
    private func decide(_ decision: SwipeDecision) {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        withAnimation(.spring()) { model.decide(decision); drag = .zero; image = nil }
    }
}

struct ScreenshotCardView: View {
    let item: ScreenshotItem
    let image: UIImage?
    let drag: CGSize
    let size: CGSize
    var body: some View {
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 24).fill(Color(uiColor: .secondarySystemBackground)).shadow(radius: 8)
            if let image { Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 24)).padding(8) }
            else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            HStack {
                if drag.width > 20 { stamp("keep", color: .green, angle: -12); Spacer() }
                if drag.width < -20 { Spacer(); stamp("delete", color: .red, angle: 12) }
            }.padding(24).opacity(min(abs(drag.width) / (size.width * 0.3), 1))
            VStack { Spacer(); HStack { Text(item.creationDate?.formatted(date: .abbreviated, time: .omitted) ?? ""); Spacer(); Text(formatBytes(item.sizeBytes)) }.font(.caption).padding(14).background(.ultraThinMaterial) }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24)).padding(.horizontal, 18)
    }
    private func stamp(_ key: LocalizedStringKey, color: Color, angle: Double) -> some View { Text(key).font(.title.bold()).padding(8).overlay(RoundedRectangle(cornerRadius: 8).stroke(color, lineWidth: 4)).foregroundStyle(color).rotationEffect(.degrees(angle)) }
}

struct ReviewDeleteView: View {
    @Bindable var model: CleanerViewModel
    @State private var previewItem: ScreenshotItem?
    @State private var showLargeDeleteConfirmation = false
    private let columns = [GridItem(.adaptive(minimum: 90), spacing: 8)]
    var body: some View {
        VStack {
                if model.deleteItems.isEmpty { ContentUnavailableView("nothing_to_delete", systemImage: "checkmark.circle") }
                else {
                    Text("review_source_warning").font(.subheadline).foregroundStyle(.secondary).padding()
                    if case .album = model.activeSource {
                        Picker("delete_mode", selection: $model.deleteMode) {
                            ForEach(DeleteMode.allCases) { mode in Text(LocalizedStringKey(mode.titleKey)).tag(mode) }
                        }
                        .pickerStyle(.menu).padding(.horizontal)
                    }
                    Text(model.deleteMode == .removeFromAlbumOnly ? "review_album_warning \(model.deleteItems.count)" : "review_library_warning \(model.deleteItems.count)")
                        .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal)
                    ScrollView { LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(model.deleteItems) { item in
                            ReviewThumbnail(item: item) { previewItem = item }.overlay(alignment: .topTrailing) {
                                Button { model.removeFromDelete(item) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.red, .white).font(.title2) }.padding(4).accessibilityLabel("remove_from_delete")
                            }
                        }
                    }.padding(.horizontal) }
                }
                HStack {
                    Button("back_to_cards") { model.resumeSwiping() }.buttonStyle(.bordered)
                    Button(action: requestDelete) {
                        if model.isDeleting { ProgressView() }
                        else { Text("\(String(localized: String.LocalizationValue(model.deleteMode.titleKey))) (\(model.deleteItems.count))") }
                    }
                    .buttonStyle(.borderedProminent).tint(.red).disabled(model.deleteItems.isEmpty || model.isDeleting)
                }.padding()
                Text(model.deleteMode == .removeFromAlbumOnly ? "remove_album_note" : "recently_deleted_note")
                    .font(.caption).foregroundStyle(.secondary).padding(.bottom, 8)
        }.navigationTitle("review_title")
            .fullScreenCover(item: $previewItem) { item in
                ReviewPreviewView(item: item) { model.removeFromDelete(item); previewItem = nil }
            }
            .alert("delete_large_title", isPresented: $showLargeDeleteConfirmation) {
                Button("cancel", role: .cancel) { }
                Button("delete_large_confirm", role: .destructive) { Task { await model.confirmDelete() } }
            } message: { Text("delete_large_message \(model.deleteItems.count)") }
    }

    private func requestDelete() {
        if model.deleteItems.count >= 200 { showLargeDeleteConfirmation = true }
        else { Task { await model.confirmDelete() } }
    }
}

struct ReviewThumbnail: View {
    let item: ScreenshotItem
    let openPreview: () -> Void
    @State private var image: UIImage?
    var body: some View {
        Button(action: openPreview) {
            Group { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Color.gray.opacity(0.15).overlay(ProgressView()) } }
                .frame(height: 110).clipped().clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
            .task { image = await PhotoService().loadImage(for: item.asset, targetSize: CGSize(width: 220, height: 220)) }
    }
}

struct SummaryView: View {
    @Bindable var model: CleanerViewModel
    let openPremium: () -> Void
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundStyle(.green)
            Text("summary_title").font(.largeTitle.bold())
            Text(model.deleteMode == .removeFromAlbumOnly ? "summary_removed_count \(model.deletedCount)" : "summary_count \(model.deletedCount)").font(.title2)
            Text(model.deleteMode == .removeFromAlbumOnly ? "summary_removed_from_album \(model.sourceTitle)" : "summary_removed_from_library \(model.sourceTitle)")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text("summary_size \(formatBytes(model.freedBytes))").font(.title3).foregroundStyle(.secondary)
            if model.deletedCount > 0 { Button("premium_open") { openPremium() }.buttonStyle(.bordered) }
            Button("done") { model.acknowledgeSummary() }.buttonStyle(.borderedProminent)
        }.padding()
    }
}

struct DailyLimitView: View {
    let remaining: Int
    let openPremium: () -> Void
    let reviewSelection: () -> Void
    let undo: () -> Void
    let canUndo: Bool
    @State private var showTomorrowMessage = false
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "hourglass").font(.system(size: 54)).foregroundStyle(.orange)
            Text("daily_limit_title").font(.largeTitle.bold()).multilineTextAlignment(.center)
            Text("daily_limit_message").font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Text("daily_limit_count \(remaining)").font(.caption).foregroundStyle(.tertiary)
            Button("premium_open") { openPremium() }.buttonStyle(.borderedProminent)
            Button("review_my_selection") { reviewSelection() }.buttonStyle(.bordered)
            Button("undo") { undo() }.buttonStyle(.plain).disabled(!canUndo)
        }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity)
            .toolbar { Button("continue_tomorrow") { showTomorrowMessage = true } }
            .alert("daily_limit_title", isPresented: $showTomorrowMessage) {
                Button("ok", role: .cancel) { showTomorrowMessage = false }
            } message: { Text("daily_limit_tomorrow_message") }
    }
}

struct EmptyStateView: View {
    let refresh: () -> Void
    var body: some View {
        ContentUnavailableView("empty_title", systemImage: "sparkles", description: Text("empty_message"))
            .toolbar { Button("refresh", action: refresh) }
    }
}

func formatBytes(_ bytes: Int64) -> String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }


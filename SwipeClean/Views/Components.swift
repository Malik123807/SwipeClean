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
                if status == .limited { PhotosPickerLimitedAccessButton() }
            }
        }.padding(32)
    }
}

struct PhotosPickerLimitedAccessButton: View {
    var body: some View {
        Button("edit_selection") {
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  let controller = scene.windows.first?.rootViewController else { return }
            PHPhotoLibrary.shared().presentLimitedLibraryPicker(from: controller)
        }
    }
}

struct CardStackView: View {
    @Bindable var model: CleanerViewModel
    @State private var drag: CGSize = .zero
    @State private var image: UIImage?
    @State private var showUndo = false

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 14) {
                HStack {
                    ProgressView(value: Double(model.currentIndex), total: Double(max(model.queue.count, 1))).tint(.green)
                    Text(model.progressText).font(.caption.monospacedDigit())
                }.padding(.horizontal)
                HStack { Text("\(String(localized: "to_delete")): \(model.deleteItems.count) · \(formatBytes(model.deleteBytes))").font(.caption); Spacer() }
                    .padding(.horizontal)
                Spacer(minLength: 0)
                if let item = model.currentItem {
                    ScreenshotCardView(item: item, image: image, drag: drag, size: geometry.size)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(x: drag.width, y: drag.height * 0.15)
                        .rotationEffect(.degrees(Double(drag.width / 22)))
                        .gesture(DragGesture().onChanged { drag = $0.translation }
                            .onEnded { value in
                                let threshold = geometry.size.width * 0.3
                                if value.translation.width > threshold { decide(.keep) }
                                else if value.translation.width < -threshold { decide(.delete) }
                                else { withAnimation(.spring()) { drag = .zero } }
                            })
                        .task(id: item.id) {
                            image = await model.image(for: item, size: CGSize(width: geometry.size.width * UIScreen.main.scale, height: geometry.size.height * UIScreen.main.scale))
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
                    PhotosPickerLimitedAccessButton().font(.caption)
                }
            }
            .padding(.top, 12)
        }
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
    private let columns = [GridItem(.adaptive(minimum: 90), spacing: 8)]
    var body: some View {
        NavigationStack {
            VStack {
                if model.deleteItems.isEmpty { ContentUnavailableView("nothing_to_delete", systemImage: "checkmark.circle") }
                else {
                    Text("review_warning").font(.subheadline).foregroundStyle(.secondary).padding()
                    ScrollView { LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(model.deleteItems) { item in
                            ReviewThumbnail(item: item).overlay(alignment: .topTrailing) {
                                Button { model.removeFromDelete(item) } label: { Image(systemName: "minus.circle.fill").foregroundStyle(.red, .white).font(.title2) }.padding(4).accessibilityLabel("remove_from_delete")
                            }
                        }
                    }.padding(.horizontal) }
                }
                HStack {
                    Button("back_to_cards") { model.resumeSwiping() }.buttonStyle(.bordered)
                    Button { Task { await model.confirmDelete() } } label: { if model.isDeleting { ProgressView() } else { Text("delete_count \(model.deleteItems.count)") } }
                        .buttonStyle(.borderedProminent).tint(.red).disabled(model.deleteItems.isEmpty || model.isDeleting)
                }.padding()
                Text("recently_deleted_note").font(.caption).foregroundStyle(.secondary).padding(.bottom, 8)
            }.navigationTitle("review_title")
        }
    }
}

struct ReviewThumbnail: View {
    let item: ScreenshotItem
    @State private var image: UIImage?
    var body: some View {
        Group { if let image { Image(uiImage: image).resizable().scaledToFill() } else { Color.gray.opacity(0.15).overlay(ProgressView()) } }
            .frame(height: 110).clipped().clipShape(RoundedRectangle(cornerRadius: 10))
            .task { image = await PhotoService().loadImage(for: item.asset, targetSize: CGSize(width: 220, height: 220)) }
    }
}

struct SummaryView: View {
    @Bindable var model: CleanerViewModel
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 64)).foregroundStyle(.green)
            Text("summary_title").font(.largeTitle.bold())
            Text("summary_count \(model.deletedCount)").font(.title2)
            Text("summary_size \(formatBytes(model.freedBytes))").font(.title3).foregroundStyle(.secondary)
            Button("done") { model.acknowledgeSummary() }.buttonStyle(.borderedProminent)
        }.padding()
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

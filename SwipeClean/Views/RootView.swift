import Photos
import SwiftUI

struct RootView: View {
    @State private var model = CleanerViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch model.screen {
            case .permission: PermissionView(status: PHPhotoLibrary.authorizationStatus(for: .readWrite)) { Task { await model.requestPermission() } }
            case .loading: ProgressView().task { await model.refresh() }
            case .swiping: CardStackView(model: model)
            case .reviewing: ReviewDeleteView(model: model)
            case .summary: SummaryView(model: model)
            case .empty: EmptyStateView { Task { await model.refresh() } }
            }
        }
        .alert("Error", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
        .task { await model.refresh() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await model.refreshOnForeground() } } }
    }
}

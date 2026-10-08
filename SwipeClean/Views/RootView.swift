import Photos
import SwiftUI

struct RootView: View {
    @State private var entitlements: EntitlementStore
    @State private var usageLimiter: UsageLimiter
    @State private var model: CleanerViewModel
    @State private var albumPicker: AlbumPickerViewModel
    @State private var activeSheet: RootSheet?
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let entitlements = EntitlementStore()
        let usageLimiter = UsageLimiter()
        let photoService = PhotoService()
        _entitlements = State(initialValue: entitlements)
        _usageLimiter = State(initialValue: usageLimiter)
        _model = State(initialValue: CleanerViewModel(photoService: photoService, entitlementStore: entitlements, usageLimiter: usageLimiter))
        _albumPicker = State(initialValue: AlbumPickerViewModel(photoService: photoService, isPremium: { entitlements.isPremium }))
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.screen {
                case .permission: PermissionView(status: PHPhotoLibrary.authorizationStatus(for: .readWrite)) { Task { await model.requestPermission() } }
                case .loading: ProgressView()
                case .albumPicker: AlbumPickerView(model: albumPicker, select: { source, title in model.selectSource(source, title: title) }, openPaywall: { activeSheet = .paywall })
                case .swiping: CardStackView(model: model)
                case .limitReached: DailyLimitView(remaining: usageLimiter.remainingToday, openPremium: { activeSheet = .paywall }, reviewSelection: { model.continueToReview() }, undo: { model.undo() }, canUndo: model.canUndo)
                case .reviewing: ReviewDeleteView(model: model)
                case .summary: SummaryView(model: model, openPremium: { activeSheet = .paywall })
                case .empty: EmptyStateView { Task { await model.refresh() } }
                case .emptyFiltered: FilteredEmptyView { model.applyDateFilter(nil) }
                }
            }
            .toolbar {
                if model.screen != .permission && model.screen != .loading && model.screen != .albumPicker {
                    ToolbarItem(placement: .topBarLeading) {
                        Button { model.returnToAlbumPicker() } label: { Label("album_picker_title", systemImage: "chevron.left") }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { activeSheet = .settings } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("settings_title")
                }
            }
        }
        .environment(entitlements)
        .preferredColorScheme(.dark)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .paywall: PaywallView(freedBytes: model.historyStore.totalFreedBytes)
            case .settings: SettingsView(openPaywall: { activeSheet = .paywall }, openSaved: { activeSheet = .saved }, openHistory: { activeSheet = .history })
            case .saved: SavedScreenshotsView(model: model)
            case .history: CleanupHistoryView(store: model.historyStore)
            }
        }
        .onChange(of: entitlements.isPremium) { _, _ in model.resumeAfterPremiumUnlock() }
        .alert("error_title", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("ok", role: .cancel) { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
        .task { await model.refresh(); if model.screen == .albumPicker { await albumPicker.load() } }
        .onChange(of: model.screen) { _, screen in if screen == .albumPicker { Task { await albumPicker.load() } } }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await model.refreshOnForeground(); if model.screen == .albumPicker { await albumPicker.load() } } } }
    }
}

private enum RootSheet: String, Identifiable {
    case paywall
    case settings
    case saved
    case history
    var id: String { rawValue }
}


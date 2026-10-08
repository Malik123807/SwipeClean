import Photos
import SwiftUI

struct RootView: View {
    @State private var entitlements: EntitlementStore
    @State private var usageLimiter: UsageLimiter
    @State private var model: CleanerViewModel
    @State private var activeSheet: RootSheet?
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let entitlements = EntitlementStore()
        let usageLimiter = UsageLimiter()
        _entitlements = State(initialValue: entitlements)
        _usageLimiter = State(initialValue: usageLimiter)
        _model = State(initialValue: CleanerViewModel(entitlementStore: entitlements, usageLimiter: usageLimiter))
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.screen {
                case .permission: PermissionView(status: PHPhotoLibrary.authorizationStatus(for: .readWrite)) { Task { await model.requestPermission() } }
                case .loading: ProgressView()
                case .swiping: CardStackView(model: model)
                case .limitReached: DailyLimitView(remaining: usageLimiter.remainingToday, openPremium: { activeSheet = .paywall }, reviewSelection: { model.continueToReview() }, undo: { model.undo() }, canUndo: model.canUndo)
                case .reviewing: ReviewDeleteView(model: model)
                case .summary: SummaryView(model: model, openPremium: { activeSheet = .paywall })
                case .empty: EmptyStateView { Task { await model.refresh() } }
                case .emptyFiltered: FilteredEmptyView { model.applyDateFilter(nil) }
                }
            }
            .toolbar {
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
        .task { await model.refresh() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await model.refreshOnForeground() } } }
    }
}

private enum RootSheet: String, Identifiable {
    case paywall
    case settings
    case saved
    case history
    var id: String { rawValue }
}


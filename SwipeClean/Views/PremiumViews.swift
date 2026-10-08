import SwiftUI

struct SavedScreenshotsView: View {
    @Bindable var model: CleanerViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                if model.savedScreenshots.isEmpty {
                    ContentUnavailableView("saved_empty_title", systemImage: "bookmark", description: Text("saved_empty_message"))
                } else {
                    List(model.savedScreenshots) { item in
                        HStack(spacing: 12) {
                            ReviewThumbnail(item: item) { }.frame(width: 54, height: 68)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.creationDate?.formatted(date: .abbreviated, time: .omitted) ?? String(localized: "date_unknown"))
                                    .font(.subheadline)
                                Text(formatBytes(item.sizeBytes)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button { model.removeFromSaved(item) } label: { Image(systemName: "bookmark.slash") }
                                .accessibilityLabel("remove_saved")
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            .navigationTitle("saved_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("done") { dismiss() } } }
            .task { model.refreshSavedScreenshots() }
        }
    }
}

struct CleanupHistoryView: View {
    @Bindable var store: CleanupHistoryStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("stats_total_section") {
                    LabeledContent("stats_total_deleted", value: "\(store.totalDeletedCount)")
                    LabeledContent("stats_total_freed", value: formatBytes(store.totalFreedBytes))
                }
                Section("history_section") {
                    if store.sessions.isEmpty {
                        Text("history_empty").foregroundStyle(.secondary)
                    } else {
                        ForEach(store.sessions) { session in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(session.date.formatted(date: .long, time: .shortened)).font(.subheadline)
                                    Text("summary_count \(session.deletedCount)").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(formatBytes(session.freedBytes)).font(.subheadline.monospacedDigit())
                            }.padding(.vertical, 3)
                        }
                    }
                }
            }
            .navigationTitle("stats_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("done") { dismiss() } } }
        }
    }
}

struct DateFilterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var isEnabled: Bool
    let apply: (Date?) -> Void

    init(initialDate: Date?, apply: @escaping (Date?) -> Void) {
        _date = State(initialValue: initialDate ?? .now)
        _isEnabled = State(initialValue: initialDate != nil)
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            Form {
                Toggle("filter_enabled", isOn: $isEnabled)
                if isEnabled { DatePicker("filter_date", selection: $date, in: ...Date.now, displayedComponents: .date) }
                Section { Text("filter_note").font(.caption).foregroundStyle(.secondary) }
            }
            .navigationTitle("filter_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("apply") { apply(isEnabled ? date : nil); dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

struct FilteredEmptyView: View {
    let clearFilter: () -> Void
    var body: some View {
        ContentUnavailableView("filter_empty_title", systemImage: "calendar", description: Text("filter_empty_message"))
            .toolbar { Button("clear_filter", action: clearFilter) }
    }
}


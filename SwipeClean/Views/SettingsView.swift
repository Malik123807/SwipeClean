import StoreKit
import SwiftUI

struct SettingsView: View {
    @Environment(EntitlementStore.self) private var entitlements
    @Environment(\.dismiss) private var dismiss
    @State private var statusMessage: String?
    @State private var isRestoring = false
    @State private var showPrivacy = false
    let openPaywall: () -> Void
    let openSaved: () -> Void
    let openHistory: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section("premium_section") {
                    HStack {
                        Label("premium_status", systemImage: entitlements.isPremium ? "crown.fill" : "crown")
                        Spacer()
                        Text(entitlements.isPremium ? (entitlements.activePlanName ?? String(localized: "premium_active")) : String(localized: "premium_inactive"))
                            .foregroundStyle(.secondary)
                    }
                    if let expirationDate = entitlements.expirationDate {
                        LabeledContent("premium_renewal_date", value: expirationDate.formatted(date: .abbreviated, time: .omitted))
                    }
                    if !entitlements.isPremium {
                        Button("premium_open") { openPaywall() }.tint(.accentColor)
                    }
                    Button {
                        isRestoring = true
                        Task {
                            defer { isRestoring = false }
                            do {
                                try await entitlements.restorePurchases()
                                statusMessage = entitlements.isPremium ? String(localized: "restore_success") : String(localized: "restore_empty")
                            } catch { statusMessage = String(localized: "purchase_error") }
                        }
                    } label: {
                        HStack { Text("restore_purchases"); Spacer(); if isRestoring { ProgressView() } }
                    }.disabled(isRestoring)
                    if entitlements.isPremium, entitlements.activeProductID == ProductID.yearly.rawValue {
                        Link("manage_subscription", destination: URL(string: "https://apps.apple.com/account/subscriptions")!)
                    }
                }
                Section("premium_features_section") {
                    Button { entitlements.isPremium ? openSaved() : openPaywall() } label: {
                        HStack { Label("saved_title", systemImage: "bookmark"); Spacer(); if !entitlements.isPremium { PremiumBadge() } }
                    }.foregroundStyle(.primary)
                    Button { entitlements.isPremium ? openHistory() : openPaywall() } label: {
                        HStack { Label("stats_title", systemImage: "chart.bar"); Spacer(); if !entitlements.isPremium { PremiumBadge() } }
                    }.foregroundStyle(.primary)
                }
                Section("legal_section") {
                    Link("terms_of_use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                    Button("privacy_policy") { showPrivacy = true }
                }
                Section {
                    LabeledContent("app_version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                }
            }
            .navigationTitle("settings_title")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("done") { dismiss() } } }
            .alert("premium_notice_title", isPresented: Binding(get: { statusMessage != nil }, set: { if !$0 { statusMessage = nil } })) {
                Button("ok", role: .cancel) { statusMessage = nil }
            } message: { Text(statusMessage ?? "") }
            .sheet(isPresented: $showPrivacy) { PrivacyPolicyView() }
        }
    }
}

struct PremiumBadge: View {
    var body: some View {
        Label("premium_badge", systemImage: "crown.fill")
            .font(.caption2.bold())
            .foregroundStyle(.orange)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.orange.opacity(0.12), in: Capsule())
    }
}


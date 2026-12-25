import StoreKit
import SwiftUI
import UIKit

struct PaywallView: View {
    @Environment(EntitlementStore.self) private var entitlements
    @Environment(\.dismiss) private var dismiss
    @State private var selectedID: ProductID = .yearly
    @State private var isPurchasing = false
    @State private var message: String?
    @State private var showPrivacy = false
    let freedBytes: Int64

    private var selectedProduct: Product? { entitlements.product(for: selectedID) }
    private var subtitle: String {
        guard freedBytes > 0 else { return String(localized: "premium_subtitle") }
        return String.localizedStringWithFormat(String(localized: "premium_subtitle_with_space"), formatBytes(freedBytes))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("premium_title").font(.largeTitle.bold())
                        Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    }.padding(.top, 8)

                    VStack(alignment: .leading, spacing: 14) {
                        PremiumFeatureRow(title: "premium_feature_unlimited", symbol: "infinity")
                        PremiumFeatureRow(title: "premium_feature_albums", symbol: "rectangle.stack")
                        PremiumFeatureRow(title: "premium_feature_videos", symbol: "video")
                        PremiumFeatureRow(title: "premium_feature_largest", symbol: "arrow.down.to.line")
                        PremiumFeatureRow(title: "premium_feature_filters", symbol: "calendar")
                        PremiumFeatureRow(title: "premium_feature_saved", symbol: "bookmark")
                        PremiumFeatureRow(title: "premium_feature_stats", symbol: "chart.bar")
                    }.padding(.vertical, 4)

                    if entitlements.isLoadingProducts {
                        ProgressView("premium_loading").frame(maxWidth: .infinity).padding()
                    } else if entitlements.productLoadError != nil {
                        VStack(spacing: 10) {
                            Text("premium_load_error").foregroundStyle(.secondary)
                            Button("retry") { Task { await entitlements.loadProducts() } }
                        }.frame(maxWidth: .infinity).padding()
                    } else if entitlements.products.isEmpty {
                        VStack(spacing: 10) {
                            Text("premium_products_unavailable").foregroundStyle(.secondary)
                            Button("retry") { Task { await entitlements.loadProducts() } }
                        }.frame(maxWidth: .infinity).padding()
                    } else {
                        VStack(spacing: 10) {
                            ForEach([ProductID.yearly, .lifetime].compactMap { id in entitlements.product(for: id) }) { product in
                                PlanCard(product: product, selected: selectedID.rawValue == product.id) {
                                    selectedID = ProductID(rawValue: product.id) ?? .yearly
                                }
                            }
                        }

                        Button {
                            guard let selectedProduct else { return }
                            Task { await buy(selectedProduct) }
                        } label: {
                            HStack {
                                if isPurchasing { ProgressView().tint(.white) }
                                Text("premium_continue").fontWeight(.bold)
                            }.frame(maxWidth: .infinity).padding(.vertical, 15)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isPurchasing || selectedProduct == nil)
                    }

                    Text("premium_renewal_terms").font(.caption2).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 16) {
                        Button("restore_purchases") { Task { await restore() } }
                        Link("terms_of_use", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
                        Button("privacy_policy") { showPrivacy = true }
                    }
                    .font(.caption)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 14)
                }
                .padding(.horizontal, 22)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { dismiss() } label: { Image(systemName: "xmark.circle.fill").font(.title3).foregroundStyle(.secondary) }
                        .accessibilityLabel(Text("close"))
                }
            }
            .task { await entitlements.loadProducts() }
            .onChange(of: entitlements.products.map(\.id)) { _, ids in
                if !ids.contains(selectedID.rawValue), let first = ids.first, let productID = ProductID(rawValue: first) { selectedID = productID }
            }
            .alert("premium_notice_title", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("ok", role: .cancel) { message = nil }
            } message: { Text(message ?? "") }
            .sheet(isPresented: $showPrivacy) { PrivacyPolicyView() }
        }
    }

    private func buy(_ product: Product) async {
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            switch try await entitlements.purchase(product) {
            case .success: dismiss()
            case .pending: message = String(localized: "purchase_pending")
            case .cancelled: dismiss()
            }
        } catch { message = String(localized: "purchase_error") }
    }

    private func restore() async {
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            try await entitlements.restorePurchases()
            message = entitlements.isPremium ? String(localized: "restore_success") : String(localized: "restore_empty")
        } catch { message = String(localized: "purchase_error") }
    }
}

private struct PremiumFeatureRow: View {
    let title: LocalizedStringKey
    let symbol: String
    var body: some View {
        Label(title, systemImage: symbol).font(.subheadline).foregroundStyle(.primary)
    }
}

private struct PlanCard: View {
    let product: Product
    let selected: Bool
    let action: () -> Void
    private var id: ProductID? { ProductID(rawValue: product.id) }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .font(.title3).foregroundStyle(selected ? Color.accentColor : Color.secondary)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(id == .lifetime ? "premium_lifetime" : "premium_yearly").fontWeight(.semibold)
                        if id == .yearly { Text("premium_popular").font(.caption2.bold()).padding(.horizontal, 7).padding(.vertical, 3).background(Color.accentColor.opacity(0.15), in: Capsule()) }
                    }
                    if id == .yearly {
                        Text("\((product.price / Decimal(12)).formatted(product.priceFormatStyle)) / \(String(localized: "month_short"))")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(product.displayPrice).fontWeight(.semibold).monospacedDigit()
                    Text(id == .lifetime ? "premium_one_time" : "premium_per_year")
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            .padding(15)
            .contentShape(RoundedRectangle(cornerRadius: 16))
            .background(selected ? Color.accentColor.opacity(0.08) : Color(uiColor: .secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? Color.accentColor : Color.secondary.opacity(0.2), lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
    }
}

struct PrivacyPolicyView: View {
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("privacy_policy_heading").font(.title2.bold())
                    Text("privacy_policy_body").foregroundStyle(.secondary)
                }.padding(22)
            }
            .navigationTitle("privacy_policy")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { DismissButton() } }
        }
    }
}

private struct DismissButton: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View { Button("done") { dismiss() } }
}


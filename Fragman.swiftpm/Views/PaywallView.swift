import StoreKit
import SwiftUI

struct PaywallView: View {
    @Environment(StoreManager.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @State private var purchasing = false

    private let features: [(String, String)] = [
        ("flame", "Epik ve Kara Film dahil tüm şablonlar"),
        ("4k.tv", "1080p ve 4K dışa aktarma"),
        ("drop.halffull", "Filigransız fragmanlar"),
        ("infinity", "Sınırsız fragman"),
    ]

    var body: some View {
        @Bindable var shop = shop
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 54))
                        .foregroundStyle(Theme.gold)
                        .padding(.top, 20)
                    Text("Fragman Premium")
                        .font(Theme.serif(32))
                    Text("Hikâyeni en sinematik haliyle anlat.")
                        .foregroundStyle(.secondary)

                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(features, id: \.1) { feature in
                            Label(feature.1, systemImage: feature.0)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(18)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 16))

                    if shop.isPremium {
                        Label("Premium aktif. Teşekkürler!", systemImage: "checkmark.seal.fill")
                            .font(.headline)
                            .foregroundStyle(Theme.gold)
                    } else {
                        purchaseButtons
                    }

                    if shop.trailerCredits > 0 {
                        Text("Kullanılmamış fragman hakkı: \(shop.trailerCredits)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    if let error = shop.purchaseError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }

                    Button("Satın alımları geri yükle") {
                        Task { await shop.restore() }
                    }
                    .font(.footnote)

                    #if DEBUG
                    Toggle("Geliştirici: Premium'u aç", isOn: $shop.debugUnlock)
                        .font(.footnote)
                        .padding(.top, 12)
                    #endif
                }
                .padding(20)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Kapat") { dismiss() }
                }
            }
        }
    }

    @ViewBuilder
    private var purchaseButtons: some View {
        if shop.products.isEmpty {
            VStack(spacing: 8) {
                ProgressView()
                Text("Ürünler yükleniyor… (App Store Connect'te ürünlerin tanımlı olması gerekir)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        if let premium = shop.premiumProduct {
            PrimaryButton(title: "Premium — \(premium.displayPrice)", systemImage: "crown") {
                buy(premium)
            }
        }
        if let single = shop.singleTrailerProduct {
            Button {
                buy(single)
            } label: {
                VStack(spacing: 2) {
                    Text("Sadece bu fragman — \(single.displayPrice)")
                        .font(.headline)
                    Text("Bir fragman: filigransız, 1080p, tüm şablonlar")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 16))
            }
            .buttonStyle(.plain)
        }
    }

    private func buy(_ product: Product) {
        guard !purchasing else { return }
        purchasing = true
        Task {
            await shop.purchase(product)
            purchasing = false
            if shop.canUsePremiumFeatures { dismiss() }
        }
    }
}

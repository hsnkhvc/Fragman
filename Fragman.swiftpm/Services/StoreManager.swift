import Foundation
import Observation
import StoreKit

/// Gelir modeli: Premium (tek seferlik) + fragman başına ödeme.
///
/// App Store Connect'te bu ürün kimliklerini oluşturmanız gerekir:
/// - `com.fragman.premium`       Kalıcı (non-consumable): tüm şablonlar, 1080p/4K, filigransız
/// - `com.fragman.trailer.hd`    Tüketilebilir (consumable): tek fragmanı filigransız 1080p dışa aktarma
@Observable
final class StoreManager {
    static let premiumID = "com.fragman.premium"
    static let singleTrailerID = "com.fragman.trailer.hd"

    private(set) var products: [Product] = []
    private(set) var hasPremiumEntitlement = false
    /// Satın alınmış ama henüz kullanılmamış tekil fragman hakları.
    private(set) var trailerCredits: Int = UserDefaults.standard.integer(forKey: "trailerCredits")
    var purchaseError: String?

    /// Geliştirme sırasında StoreKit olmadan premium'u denemek için (yalnızca DEBUG arayüzünde gösterilir).
    var debugUnlock = false

    var isPremium: Bool { hasPremiumEntitlement || debugUnlock }

    /// Premium özellikler kullanılabilir mi (premium ya da kullanılmamış tekil hak).
    var canUsePremiumFeatures: Bool { isPremium || trailerCredits > 0 }

    var premiumProduct: Product? { products.first { $0.id == Self.premiumID } }
    var singleTrailerProduct: Product? { products.first { $0.id == Self.singleTrailerID } }

    @ObservationIgnored private var updates: Task<Void, Never>?

    init() {
        updates = Task.detached { [weak self] in
            for await result in Transaction.updates {
                await self?.handle(result)
            }
        }
        Task { @MainActor [weak self] in
            await self?.loadProducts()
            await self?.refreshEntitlements()
        }
    }

    deinit {
        updates?.cancel()
    }

    @MainActor
    func loadProducts() async {
        do {
            products = try await Product.products(for: [Self.premiumID, Self.singleTrailerID])
                .sorted { $0.price > $1.price }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    @MainActor
    func refreshEntitlements() async {
        var premium = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == Self.premiumID,
               transaction.revocationDate == nil {
                premium = true
            }
        }
        hasPremiumEntitlement = premium
    }

    @MainActor
    func purchase(_ product: Product) async {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                await handle(verification)
            case .pending, .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            purchaseError = error.localizedDescription
        }
    }

    @MainActor
    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            purchaseError = error.localizedDescription
        }
        await refreshEntitlements()
    }

    /// Tek fragman hakkını kullanır. Başarılıysa true döner.
    @MainActor
    func consumeTrailerCredit() -> Bool {
        guard trailerCredits > 0 else { return false }
        trailerCredits -= 1
        UserDefaults.standard.set(trailerCredits, forKey: "trailerCredits")
        return true
    }

    @MainActor
    private func handle(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        if transaction.productID == Self.singleTrailerID {
            trailerCredits += 1
            UserDefaults.standard.set(trailerCredits, forKey: "trailerCredits")
        }
        await transaction.finish()
        await refreshEntitlements()
    }
}

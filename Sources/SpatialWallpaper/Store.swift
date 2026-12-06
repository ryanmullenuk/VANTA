import Foundation
import StoreKit

/// Purchases: a free "7-Day Trial" and a one-time "Lifetime Access" unlock, both non-consumable
/// in-app purchases (Apple's approved way to offer a trial before a one-time purchase).
///
/// The trial's start date comes from its App Store transaction, so it survives reinstalls and
/// works across the user's Macs. Builds made with scripts/build-app.sh (DIRECT_BUILD) skip all of this.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()

    static let trialID = "com.vanta.spatial.trial"
    static let lifetimeID = "com.vanta.spatial.lifetime"
    static let trialLength: TimeInterval = 7 * 24 * 60 * 60

    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var ownsLifetime = false
    @Published private(set) var trialStart: Date?
    /// False until the first entitlement check finishes; access isn't taken away before then.
    @Published private(set) var checked = false
    @Published private(set) var busy = false
    @Published var message: String?
    /// Ticks every minute so trial countdowns and expiry update on screen.
    @Published private(set) var now = Date()

    /// Called whenever access may have changed (purchase, refund, trial running out).
    var onAccessChange: (() -> Void)?

    private var updatesTask: Task<Void, Never>?
    private var clock: Timer?

    private init() {
        #if DIRECT_BUILD
        checked = true
        #else
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task { await loadProducts(); await refresh() }
        clock = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let had = self.hasAccess
                self.now = Date()
                if had != self.hasAccess { self.onAccessChange?() }
            }
        }
        #endif
    }

    // MARK: - State

    var isDirectBuild: Bool {
        #if DIRECT_BUILD
        return true
        #else
        return false
        #endif
    }

    var trialEnds: Date? { trialStart.map { $0.addingTimeInterval(Self.trialLength) } }
    var trialActive: Bool { trialEnds.map { now < $0 } ?? false }
    var trialUsed: Bool { trialStart != nil }
    var hasAccess: Bool { isDirectBuild || ownsLifetime || trialActive }

    /// "6 days left", "1 day left", "Less than a day left".
    var trialRemainingText: String? {
        guard let end = trialEnds, trialActive else { return nil }
        let days = Int(ceil(end.timeIntervalSince(now) / 86_400))
        if end.timeIntervalSince(now) < 86_400 { return "Less than a day left" }
        return days == 1 ? "1 day left" : "\(days) days left"
    }

    /// The App Store price in the customer's currency, or nil until it has loaded.
    var lifetimePrice: String? { products[Self.lifetimeID]?.displayPrice }

    /// App Store page for redeeming an offer code (used where the in-app sheet isn't available).
    static let redeemURL = URL(string: "https://apps.apple.com/redeem?ctx=offercodes&id=6842972716")!

    // MARK: - Actions

    func loadProducts() async {
        do {
            let list = try await Product.products(for: [Self.trialID, Self.lifetimeID])
            products = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        } catch {
            message = "Couldn't reach the App Store. Check your connection and try again."
        }
    }

    func refresh() async {
        var lifetime = false
        var start: Date?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil else { continue }
            if t.productID == Self.lifetimeID { lifetime = true }
            if t.productID == Self.trialID { start = t.originalPurchaseDate }
        }
        ownsLifetime = lifetime
        trialStart = start
        now = Date()
        checked = true
        onAccessChange?()
    }

    func startTrial() async { await buy(Self.trialID) }
    func buyLifetime() async { await buy(Self.lifetimeID) }

    private func buy(_ id: String) async {
        if products[id] == nil { await loadProducts() }
        guard let product = products[id] else {
            message = message ?? "This purchase isn't available right now. Please try again later."
            return
        }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification { await transaction.finish() }
                await refresh()
            case .pending:
                message = "Your purchase is waiting for approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        busy = true
        defer { busy = false }
        do { try await AppStore.sync() } catch { message = error.localizedDescription }
        await refresh()
        if !hasAccess && !trialUsed { message = "No previous purchase was found for this Apple ID." }
    }
}

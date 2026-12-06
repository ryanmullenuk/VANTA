import StoreKit
import SwiftUI

/// Trial / unlock sheet, in the app's soft style.
struct PaywallView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var store = Store.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var showRedeem = false

    /// Offer codes: the in-app sheet on macOS 15+, the App Store's redeem page on macOS 14.
    private func redeem() {
        if #available(macOS 15.0, *) { showRedeem = true } else { openURL(Store.redeemURL) }
    }

    var body: some View {
        VStack(spacing: 0) {
            VantaLogo(height: 26)
                .padding(.top, 36)

            Text(headline)
                .font(Theme.titleFont)
                .foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
                .padding(.top, 22)
            Text(subheadline)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
                .padding(.horizontal, 30)

            VStack(alignment: .leading, spacing: 10) {
                feature("person.fill.viewfinder", "Head tracking: lean and look around your photo")
                feature("square.3.layers.3d", "Turn any photo into a live 3D wallpaper")
                feature("display.2", "A different photo on every display, with rotation")
                feature("lock.shield", "Photos are processed on your Mac and never uploaded")
            }
            .padding(.vertical, 22)

            if store.busy {
                ProgressView().controlSize(.regular).softControl().frame(height: 92)
            } else if !store.trialUsed {
                Button { Task { await store.startTrial() } } label: {
                    Text("Start\nFree Trial").multilineTextAlignment(.center).lineLimit(2)
                }
                .buttonStyle(GlowButtonStyle(diameter: 112))
                Button(store.lifetimePrice.map { "Or unlock now for \($0)" } ?? "Or unlock now") { Task { await store.buyLifetime() } }
                    .buttonStyle(.plain)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Theme.glow)
                    .padding(.top, 14)
            } else if !store.hasAccess {
                Button { Task { await store.buyLifetime() } } label: {
                    VStack(spacing: 2) {
                        Text("Unlock")
                        if let price = store.lifetimePrice {
                            Text(price).font(.system(size: 12, weight: .medium)).opacity(0.85)
                        }
                    }
                }
                .buttonStyle(GlowButtonStyle(diameter: 104))
            } else {
                Button("Continue") { dismiss() }.buttonStyle(GlowButtonStyle(diameter: 104))
            }

            Text(terms)
                .font(.system(size: 11))
                .foregroundStyle(Theme.tertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 40)
                .padding(.top, 16)

            if let message = store.message {
                Text(message)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.pink)
                    .multilineTextAlignment(.center)
                    .padding(.top, 8)
                    .padding(.horizontal, 30)
            }

            HStack(spacing: 18) {
                Button("Restore Purchases") { Task { await store.restore() } }
                Button("Redeem Code") { redeem() }
                Button("Not Now") { dismiss() }
            }
            .buttonStyle(.plain)
            .font(.system(size: 12))
            .foregroundStyle(Theme.secondary)
            .padding(.top, 18)
            .padding(.bottom, 26)
        }
        .frame(width: 460)
        .background(SoftBackground())
        .environment(\.colorScheme, .dark)
        .redeemSheet(isPresented: $showRedeem)
        .onAppear { store.message = nil }
        .onChange(of: store.hasAccess) { _, has in
            if has && !model.isActive && !model.library.readyItems.isEmpty { model.setActive(true) }
            if has { model.accessGranted(); dismiss() }
        }
    }

    private var headline: String {
        if store.hasAccess { return "You're all set" }
        return store.trialUsed ? "Your free trial has ended" : "Try VANTA Spatial free"
    }

    private var subheadline: String {
        if store.hasAccess { return "Enjoy your spatial desktop." }
        if store.trialUsed { return "Unlock VANTA Spatial for life with a single purchase to keep your desktop spatial." }
        return "Use every feature free for 7 days. Then keep it forever with a one-time purchase."
    }

    private var terms: String {
        let price = store.lifetimePrice.map { " for \($0)" } ?? ""
        if !store.trialUsed {
            return "The 7-day trial is free and doesn't renew or charge you. When it ends, the wallpaper stops until you unlock lifetime access\(price), a one-time purchase. No subscription."
        }
        let once = store.lifetimePrice.map { "One-time purchase of \($0)." } ?? "One-time purchase."
        return "\(once) No subscription. Works on all your Macs signed in with the same Apple ID."
    }

    private func feature(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 14))
                .foregroundStyle(Theme.glow)
                .frame(width: 22)
            Text(text).font(.system(size: 13)).foregroundStyle(Theme.text)
        }
    }
}

/// Small trial / purchase status line used in the sidebar.
struct TrialBadge: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var store = Store.shared

    var body: some View {
        if !store.isDirectBuild && store.checked && !store.ownsLifetime {
            Button { model.showPaywall = true } label: {
                HStack(spacing: 6) {
                    Image(systemName: store.trialActive ? "hourglass" : "lock.open")
                    Text(store.trialRemainingText.map { "Trial · \($0)" } ?? (store.trialUsed ? "Trial ended · Unlock" : "Start free trial"))
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(Theme.glow.opacity(0.18)))
                .overlay(Capsule().strokeBorder(Theme.glow.opacity(0.35)))
            }
            .buttonStyle(.plain)
            .padding(.leading, 6)
            .padding(.bottom, 10)
        }
    }
}

private extension View {
    /// Apple's offer-code redemption sheet (macOS 15+). Redeemed codes arrive through Transaction.updates.
    @ViewBuilder
    func redeemSheet(isPresented: Binding<Bool>) -> some View {
        if #available(macOS 15.0, *) {
            offerCodeRedemption(isPresented: isPresented) { _ in
                Task { await Store.shared.refresh() }
            }
        } else {
            self
        }
    }
}

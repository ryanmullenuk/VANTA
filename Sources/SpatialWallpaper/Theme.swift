import SwiftUI

/// Soft, glowing look built from the app icon's indigo → violet palette.
enum Theme {
    static let deep = Color(red: 0.07, green: 0.09, blue: 0.33)
    static let indigo = Color(red: 0.15, green: 0.17, blue: 0.55)
    static let violet = Color(red: 0.33, green: 0.20, blue: 0.62)
    static let plum = Color(red: 0.42, green: 0.22, blue: 0.58)
    static let glow = Color(red: 0.38, green: 0.84, blue: 1.0)
    static let pink = Color(red: 0.93, green: 0.52, blue: 0.95)
    static let text = Color.white
    static let secondary = Color.white.opacity(0.62)
    static let tertiary = Color.white.opacity(0.4)
    static let card = Color.white.opacity(0.07)
    static let cardStroke = Color.white.opacity(0.09)
    static let selection = Color.white.opacity(0.13)

    static let heroFont = Font.system(size: 34, weight: .bold, design: .rounded)
    static let titleFont = Font.system(size: 26, weight: .bold, design: .rounded)
}

/// Window background: diagonal gradient, a soft central glow and faint sparkles.
struct SoftBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.deep, Theme.indigo, Theme.violet, Theme.plum],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Theme.pink.opacity(0.28), .clear], center: UnitPoint(x: 0.62, y: 0.3),
                           startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Theme.glow.opacity(0.14), .clear], center: UnitPoint(x: 0.25, y: 0.95),
                           startRadius: 0, endRadius: 480)
            Sparkles()
        }
        .ignoresSafeArea()
    }
}

/// Slowly floating particles: tiny twinkling specks plus a few soft glowing orbs that drift upward.
/// Positions are worked out from the clock, so there is no per-frame state. Runs at 30 fps,
/// stops while the window is hidden or the app is saving power, and stays still with Reduce Motion.
struct Sparkles: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.controlActiveState) private var activeState
    @EnvironmentObject private var model: AppModel

    private struct Particle {
        var x, y, size, speed, sway, swayRate, phase, twinkle, alpha: CGFloat
        var orb: Bool
        var tint: Int
    }

    private static let particles: [Particle] = {
        var seed: UInt64 = 0x5EED
        func r() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
        }
        var list: [Particle] = []
        for i in 0..<150 {
            let orb = i < 14
            list.append(Particle(
                x: r(), y: r(),
                size: orb ? 18 + r() * 46 : 0.5 + r() * 1.4,
                speed: orb ? 0.004 + r() * 0.008 : 0.006 + r() * 0.02,
                sway: orb ? 0.01 + r() * 0.02 : 0.003 + r() * 0.012,
                swayRate: 0.05 + r() * 0.2,
                phase: r() * .pi * 2,
                twinkle: 0.4 + r() * 1.6,
                alpha: orb ? 0.12 + r() * 0.14 : 0.25 + r() * 0.55,
                orb: orb,
                tint: Int(r() * 3)))
        }
        return list
    }()

    private static let start = Date()

    var body: some View {
        let paused = reduceMotion || model.animationPaused
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused)) { context in
            let t = paused ? 0 : context.date.timeIntervalSince(Self.start)
            Canvas { ctx, size in draw(in: &ctx, size: size, time: CGFloat(t)) }
        }
        .allowsHitTesting(false)
    }

    private func draw(in ctx: inout GraphicsContext, size: CGSize, time t: CGFloat) {
        let tints = [Color.white, Theme.glow, Theme.pink]
        for p in Self.particles {
            // Drift upward and wrap; sway side to side.
            var y = (p.y - t * p.speed).truncatingRemainder(dividingBy: 1)
            if y < 0 { y += 1 }
            let x = p.x + sin(t * p.swayRate + p.phase) * p.sway
            // Fade in at the bottom and out at the top so wrapping never pops.
            let edge = min(1, min(y, 1 - y) / 0.08)
            let twinkle = p.orb ? 1 : 0.55 + 0.45 * sin(t * p.twinkle + p.phase)
            let a = p.alpha * edge * twinkle
            guard a > 0.01 else { continue }
            let c = CGPoint(x: x * size.width, y: y * size.height)
            let rect = CGRect(x: c.x - p.size, y: c.y - p.size, width: p.size * 2, height: p.size * 2)
            let color = tints[p.orb ? p.tint : (p.tint == 0 ? 0 : (p.tint == 1 ? 1 : 0))]
            if p.orb {
                ctx.fill(Path(ellipseIn: rect), with: .radialGradient(
                    Gradient(colors: [color.opacity(a), color.opacity(a * 0.4), .clear]),
                    center: c, startRadius: 0, endRadius: p.size))
            } else {
                ctx.fill(Path(ellipseIn: rect), with: .color(color.opacity(a)))
            }
        }
    }
}

/// Rounded translucent panel used for settings groups.
struct SoftCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.cardStroke))
    }
}

/// One line in a SoftCard: title, optional explanation, control on the right.
struct SoftRow<Control: View>: View {
    let title: String
    var detail: String? = nil
    var showDivider = true
    @ViewBuilder var control: Control

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Theme.text)
                    if let detail {
                        Text(detail).font(.system(size: 11.5)).foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 12)
                control
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            if showDivider { Rectangle().fill(Theme.cardStroke).frame(height: 1).padding(.leading, 18) }
        }
    }
}

/// The big round glowing call-to-action.
struct GlowButtonStyle: ButtonStyle {
    var diameter: CGFloat = 92
    var active = false
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(Color.black.opacity(0.22)))
            .background(Circle().fill(.ultraThinMaterial).opacity(0.5))
            .overlay(
                Circle().strokeBorder(
                    AngularGradient(colors: active ? [Theme.pink, Theme.glow, Theme.pink] : [Theme.glow, Theme.glow.opacity(0.7), Theme.glow],
                                    center: .center),
                    lineWidth: 3.5)
            )
            .shadow(color: (active ? Theme.pink : Theme.glow).opacity(hovering ? 0.9 : 0.6), radius: hovering ? 22 : 14)
            .scaleEffect(configuration.isPressed ? 0.95 : (hovering ? 1.04 : 1))
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: hovering)
            .animation(.spring(response: 0.2), value: configuration.isPressed)
            .onHover { hovering = $0 }
    }
}

/// Pill-shaped secondary button.
struct SoftButtonStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Capsule().fill(Color.white.opacity(configuration.isPressed ? 0.22 : (hovering ? 0.17 : 0.11))))
            .overlay(Capsule().strokeBorder(Theme.cardStroke))
            .onHover { hovering = $0 }
    }
}

/// Page title block used at the top of each section.
struct PageHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.titleFont).foregroundStyle(Theme.text)
            Text(subtitle).font(.system(size: 13)).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Standard look for controls placed on the soft background.
    func softControl() -> some View { tint(Theme.glow) }
}

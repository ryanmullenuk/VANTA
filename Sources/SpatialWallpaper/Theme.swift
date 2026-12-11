import SwiftUI

/// Dark, glassy look: a near-black violet base, hairline glass cards, and a
/// violet → magenta → rose gradient for headlines and the main buttons.
enum Theme {
    static let base = Color(red: 0.027, green: 0.024, blue: 0.043)        // #07060b
    static let raised = Color(red: 0.059, green: 0.051, blue: 0.094)      // #0f0d18
    static let violet = Color(red: 0.545, green: 0.361, blue: 0.965)      // #8b5cf6
    static let magenta = Color(red: 0.776, green: 0.184, blue: 0.867)     // #c62fdd
    static let rose = Color(red: 0.957, green: 0.247, blue: 0.463)        // #f43f76
    static let cyan = Color(red: 0.561, green: 0.847, blue: 1.0)          // #8fd8ff
    /// Accent for selection rings, icons and highlights.
    static let glow = Color(red: 0.70, green: 0.55, blue: 1.0)
    static let pink = rose
    static let text = Color(red: 0.965, green: 0.957, blue: 0.984)        // #f6f4fb
    static let secondary = Color(red: 0.667, green: 0.647, blue: 0.741)   // #aaa5bd
    static let tertiary = Color(red: 0.467, green: 0.447, blue: 0.545)    // #77728b
    static let card = Color.white.opacity(0.035)
    static let cardRaised = Color.white.opacity(0.06)
    static let cardStroke = Color.white.opacity(0.08)
    static let strongStroke = Color.white.opacity(0.14)
    static let selection = Color.white.opacity(0.07)

    static let brand = LinearGradient(stops: [.init(color: violet, location: 0), .init(color: magenta, location: 0.52),
                                              .init(color: rose, location: 1)],
                                      startPoint: UnitPoint(x: 0, y: 0.4), endPoint: UnitPoint(x: 1, y: 0.6))

    static let heroFont = Font.system(size: 40, weight: .bold)
    static let titleFont = Font.system(size: 28, weight: .bold)
}

extension View {
    /// Tight, display-style tracking for big headings.
    func displayTracking(_ size: CGFloat) -> some View { kerning(-size * 0.035) }
}

/// Small uppercase label in cyan, used above sections.
struct Eyebrow: View {
    let text: String
    var symbol: String? = nil
    var color: Color = Theme.cyan
    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol) }
            Text(text.uppercased()).kerning(1.4)
        }
        .font(.system(size: 10.5, weight: .semibold))
        .foregroundStyle(color)
    }
}

/// Window background: near-black, a soft violet haze up top, flowing silk lines and faint stars.
struct SoftBackground: View {
    var body: some View {
        ZStack {
            Theme.base
            RadialGradient(colors: [Theme.violet.opacity(0.16), .clear], center: UnitPoint(x: 0.5, y: -0.1),
                           startRadius: 0, endRadius: 620)
            RadialGradient(colors: [Theme.magenta.opacity(0.08), .clear], center: UnitPoint(x: 0.9, y: 0.75),
                           startRadius: 0, endRadius: 460)
            SilkLines()
            Sparkles()
        }
        .ignoresSafeArea()
    }
}

/// A ribbon of fine lines that slowly twists across the window, in the brand gradient.
struct SilkLines: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var model: AppModel
    private static let start = Date()

    var body: some View {
        let paused = reduceMotion || model.animationPaused
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: paused)) { context in
            let t = paused ? 0 : CGFloat(context.date.timeIntervalSince(Self.start))
            Canvas { ctx, size in
                let lines = 34
                let shading = GraphicsContext.Shading.linearGradient(
                    Gradient(stops: [.init(color: Theme.violet.opacity(0), location: 0),
                                     .init(color: Theme.violet, location: 0.2),
                                     .init(color: Theme.magenta, location: 0.6),
                                     .init(color: Theme.rose, location: 0.9),
                                     .init(color: Theme.rose.opacity(0), location: 1)]),
                    startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0))
                for i in 0..<lines {
                    let k = CGFloat(i) / CGFloat(lines - 1) - 0.5
                    var path = Path()
                    let steps = 90
                    for j in 0...steps {
                        let u = CGFloat(j) / CGFloat(steps)
                        let x = u * size.width
                        // A gentle wave, plus a twist that fans the lines out and back in.
                        let wave = sin(u * 4.2 + t * 0.12) * 0.07 + sin(u * 1.7 - t * 0.08 + 1) * 0.05
                        // Spread never drops to zero, so the ribbon twists without pinching to a point.
                        let twist = 0.05 + 0.13 * (0.5 + 0.5 * cos(u * 2.6 + t * 0.1))
                        let y = (0.6 + wave + k * twist * (0.6 + 0.4 * sin(u * 1.3 + 0.5)) - u * 0.1) * size.height
                        if j == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    ctx.opacity = 0.10 + 0.10 * (1 - abs(k) * 2)
                    ctx.stroke(path, with: shading, lineWidth: 0.7)
                }
            }
        }
        .allowsHitTesting(false)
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
        for i in 0..<110 {
            let orb = false
            list.append(Particle(
                x: r(), y: r(),
                size: orb ? 18 + r() * 46 : 0.5 + r() * 1.4,
                speed: orb ? 0.004 + r() * 0.008 : 0.006 + r() * 0.02,
                sway: orb ? 0.01 + r() * 0.02 : 0.003 + r() * 0.012,
                swayRate: 0.05 + r() * 0.2,
                phase: r() * .pi * 2,
                twinkle: 0.4 + r() * 1.6,
                alpha: orb ? 0.12 + r() * 0.14 : 0.15 + r() * 0.4,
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
        let tints = [Color.white, Theme.cyan, Theme.pink]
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

/// Hairline glass panel used for settings groups.
struct SoftCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        VStack(alignment: .leading, spacing: 0) { content }
            .background(Theme.card, in: shape)
            .overlay(shape.strokeBorder(Theme.cardStroke))
            // Light catching the top edge.
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.10), .clear],
                                                       startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.25))))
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
                    Text(title).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(Theme.text)
                    if let detail {
                        Text(detail).font(.system(size: 11.5)).foregroundStyle(Theme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 12)
                control
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            if showDivider { Rectangle().fill(Theme.cardStroke).frame(height: 1).padding(.horizontal, 18) }
        }
    }
}

/// The main call to action: a gradient pill that glows magenta.
/// When `active` (the wallpaper is running) it becomes a quiet glass pill.
struct GlowButtonStyle: ButtonStyle {
    var active = false
    var large = true
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: large ? 15 : 14, weight: .semibold))
            .kerning(-0.15)
            .foregroundStyle(.white)
            .padding(.horizontal, large ? 30 : 22)
            .frame(minWidth: large ? 150 : 0, minHeight: large ? 46 : 38)
            .background {
                if active {
                    Capsule().fill(Theme.cardRaised)
                } else {
                    Capsule().fill(Theme.brand)
                }
            }
            .overlay {
                if active {
                    Capsule().strokeBorder(Theme.brand, lineWidth: 1.2)
                } else {
                    Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.15)],
                                                          startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
            }
            .shadow(color: active ? .clear : Theme.magenta.opacity(hovering ? 0.75 : 0.55), radius: hovering ? 20 : 15, y: 10)
            .brightness(hovering && !active ? 0.05 : 0)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: hovering)
            .animation(.spring(response: 0.2), value: configuration.isPressed)
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}

/// Glass pill secondary button.
struct SoftButtonStyle: ButtonStyle {
    @State private var hovering = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Theme.text)
            .padding(.horizontal, 15)
            .padding(.vertical, 7)
            .background(Capsule().fill(Color.white.opacity(configuration.isPressed ? 0.14 : (hovering ? 0.1 : 0.06))))
            .overlay(Capsule().strokeBorder(Theme.strongStroke))
            .onHover { hovering = $0 }
            .contentShape(Capsule())
    }
}

/// Segmented control in the site's style: a dark capsule track with a white pill on the chosen option.
struct PillPicker<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(Value, String)]
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, option in
                let on = option.0 == selection
                Button { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) { selection = option.0 } } label: {
                    Text(option.1)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(on ? Color.black.opacity(0.88) : Theme.secondary)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 13)
                        .frame(minHeight: 26)
                        .background {
                            if on {
                                Capsule().fill(Color.white)
                                    .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                                    .matchedGeometryEffect(id: "pill", in: ns)
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Capsule().fill(Color.white.opacity(0.04)))
        .overlay(Capsule().strokeBorder(Theme.cardStroke))
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Page title block used at the top of each section.
struct PageHeader: View {
    let title: String
    let subtitle: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(Theme.titleFont).displayTracking(28).foregroundStyle(Theme.text)
            Text(subtitle).font(.system(size: 13.5)).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Standard look for controls placed on the background.
    func softControl() -> some View { tint(Theme.violet) }
}

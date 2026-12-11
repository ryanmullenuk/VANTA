import SwiftUI

// A short guided tour shown after the intro on first launch (and from General > Show Tour Again).
// Each step switches to its page and puts a spotlight on the part of the window it describes.

struct TourStep {
    let page: Page
    /// The tourAnchor id to spotlight, or nil for a centred card.
    let anchor: String?
    let symbol: String
    let title: String
    let text: String

    static let all: [TourStep] = [
        TourStep(page: .home, anchor: nil, symbol: "sparkles", title: "Welcome to VANTA Spatial",
                 text: "Your desktop becomes a window into a 3D scene that moves as you do. Here's a quick look at what everything does."),
        TourStep(page: .home, anchor: "start", symbol: "play.circle", title: "Start your spatial desktop",
                 text: "Press Start to put the scene on your desktop, behind your windows and icons. Press it again to stop."),
        TourStep(page: .home, anchor: "scene", symbol: "square.3.layers.3d", title: "Choose a scene",
                 text: "Open this to pick a spatial scene, its colours (or your own), and an effect like Flow or Breathe."),
        TourStep(page: .home, anchor: "headtracking", symbol: "person.fill.viewfinder", title: "Try head tracking",
                 text: "Uses your Mac's camera to follow your head, so the scene shifts as you lean and look around. Video stays on your Mac and is never saved."),
        TourStep(page: .library, anchor: "page.library", symbol: "photo.on.rectangle.angled", title: "Library",
                 text: "Add your own photos and VANTA Spatial works out their depth, so they come alive in 3D. Drop photos or folders anywhere in the window."),
        TourStep(page: .displays, anchor: "page.displays", symbol: "display.2", title: "Displays & Rotation",
                 text: "Show one photo on every screen or a different one on each, and change photos automatically."),
        TourStep(page: .motion, anchor: "page.motion", symbol: "move.3d", title: "Motion",
                 text: "Choose what moves the scene: your head, the pointer or a gentle drift. Head tracking's Recentre and Sensitivity are here too."),
        TourStep(page: .clock, anchor: "page.clock", symbol: "clock", title: "Clock",
                 text: "A Lock Screen-style clock that sits inside your photo, tucked behind the subject."),
        TourStep(page: .power, anchor: "page.power", symbol: "leaf", title: "Power",
                 text: "Pause the motion on battery or in Low Power Mode, and choose the frame rate."),
        TourStep(page: .general, anchor: "page.general", symbol: "gearshape", title: "General",
                 text: "Open at login, Dock and menu bar icons, and Reset. You can watch this tour again from here."),
        TourStep(page: .home, anchor: nil, symbol: "menubar.arrow.up.rectangle", title: "Quick controls in the menu bar",
                 text: "Use the VANTA Spatial icon in the menu bar to turn the wallpaper on or off and change scenes without opening this window."),
    ]
}

struct TourAnchorKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Marks a view the tour can spotlight.
    func tourAnchor(_ id: String) -> some View {
        anchorPreference(key: TourAnchorKey.self, value: .bounds) { [id: $0] }
    }
}

struct TourOverlay: View {
    @EnvironmentObject var model: AppModel
    let index: Int
    let target: CGRect?
    let size: CGSize

    private var step: TourStep { TourStep.all[index] }
    private var isLast: Bool { index == TourStep.all.count - 1 }
    private let cardWidth: CGFloat = 340
    private let cardHeight: CGFloat = 200

    var body: some View {
        ZStack(alignment: .topLeading) {
            spotlight
            card
                .frame(width: cardWidth)
                .position(cardPosition)
        }
        .frame(width: size.width, height: size.height)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: index)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: target)
    }

    private var hole: CGRect? { target?.insetBy(dx: -8, dy: -6) }

    private var spotlight: some View {
        ZStack {
            Path { p in
                p.addRect(CGRect(origin: .zero, size: size))
                if let hole { p.addRoundedRect(in: hole, cornerSize: CGSize(width: 14, height: 14)) }
            }
            .fill(Color.black.opacity(0.58), style: FillStyle(eoFill: true))
            .contentShape(Rectangle())
            .onTapGesture {}   // keep clicks off the window underneath
            if let hole {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.glow, lineWidth: 2)
                    .shadow(color: Theme.glow.opacity(0.8), radius: 12)
                    .frame(width: hole.width, height: hole.height)
                    .position(x: hole.midX, y: hole.midY)
                    .allowsHitTesting(false)
            }
        }
    }

    /// Beside sidebar items, above controls in the lower half, below anything else; centred with no target.
    private var cardPosition: CGPoint {
        func clampY(_ y: CGFloat) -> CGFloat { min(max(y, cardHeight / 2 + 16), size.height - cardHeight / 2 - 16) }
        func clampX(_ x: CGFloat) -> CGFloat { min(max(x, cardWidth / 2 + 16), size.width - cardWidth / 2 - 16) }
        guard let hole else { return CGPoint(x: size.width / 2, y: size.height / 2) }
        if hole.maxX < 300 {
            return CGPoint(x: hole.maxX + 24 + cardWidth / 2, y: clampY(hole.midY))
        }
        if hole.midY > size.height / 2 {
            return CGPoint(x: clampX(hole.midX), y: clampY(hole.minY - 20 - cardHeight / 2))
        }
        return CGPoint(x: clampX(hole.midX), y: clampY(hole.maxY + 20 + cardHeight / 2))
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: step.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Theme.brand))
                    .shadow(color: Theme.magenta.opacity(0.5), radius: 8, y: 3)
                Text(step.title).font(.system(size: 17, weight: .bold)).displayTracking(17).foregroundStyle(Theme.text)
                Spacer(minLength: 0)
            }
            Text(step.text)
                .font(.system(size: 13))
                .foregroundStyle(Theme.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if index > 0 {
                    Text("\(index) of \(TourStep.all.count - 1)")
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.tertiary)
                }
                Spacer()
                if !isLast {
                    Button(index == 0 ? "Not Now" : "Skip") { model.endTour() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.secondary)
                        .padding(.horizontal, 6)
                        .keyboardShortcut(.cancelAction)
                }
                if index > 1 {
                    Button("Back") { model.tourStep = index - 1 }.buttonStyle(SoftButtonStyle())
                }
                Button(index == 0 ? "Show Me" : (isLast ? "Done" : "Next")) {
                    if isLast { model.endTour() } else { model.tourStep = index + 1 }
                }
                .buttonStyle(GlowButtonStyle(large: false))
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 4)
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Theme.raised.opacity(0.96))
        )
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.strongStroke))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.14), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.3))))
        .shadow(color: Theme.violet.opacity(0.25), radius: 30, y: 10)
        .shadow(color: .black.opacity(0.6), radius: 24, y: 10)
    }
}

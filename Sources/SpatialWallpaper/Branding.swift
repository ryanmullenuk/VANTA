import AVFoundation
import AppKit
import SwiftUI

/// The VANTA Spatial wordmark, drawn from the outline in Resources/VantaLogo.svg.
struct VantaLogoShape: Shape {
    /// Parsed once: the outline only uses M (move), L (line) and Z (close).
    private static let outline: CGPath = {
        let path = CGMutablePath()
        let tokens = VantaLogoData.path.split(separator: " ")
        var i = 0
        var command: Character = "M"
        func number() -> CGFloat? {
            guard i < tokens.count else { return nil }
            var t = tokens[i]
            if let c = t.first, c.isLetter { command = c; t = t.dropFirst(); if t.isEmpty { return nil } }
            i += 1
            return Double(t).map { CGFloat($0) }
        }
        while i < tokens.count {
            if tokens[i] == "Z" { path.closeSubpath(); i += 1; continue }
            guard let x = number(), let y = number() else { i += 1; continue }
            if command == "M" { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        return path
    }()

    static var aspectRatio: CGFloat { CGFloat(VantaLogoData.viewBox.w / VantaLogoData.viewBox.h) }

    func path(in rect: CGRect) -> Path {
        let vb = VantaLogoData.viewBox
        let scale = min(rect.width / vb.w, rect.height / vb.h)
        let w = vb.w * scale, h = vb.h * scale
        var t = CGAffineTransform(translationX: rect.minX + (rect.width - w) / 2, y: rect.minY + (rect.height - h) / 2)
            .scaledBy(x: scale, y: scale)
            .translatedBy(x: -vb.x, y: -vb.y)
        return Path(Self.outline.copy(using: &t) ?? Self.outline)
    }
}

/// The wordmark as a view. `.solid` suits small sizes; `.hairline` is the outline style of the SVG.
struct VantaLogo: View {
    enum Style { case solid, hairline }
    var height: CGFloat
    var style: Style = .solid

    var body: some View {
        let shape = VantaLogoShape()
        Group {
            switch style {
            case .solid:
                shape.fill(LinearGradient(colors: [.white, Color(red: 0.85, green: 0.78, blue: 1.0)],
                                          startPoint: .top, endPoint: .bottom),
                           style: FillStyle(eoFill: true))
            case .hairline:
                ZStack {
                    shape.fill(Color.white.opacity(0.06), style: FillStyle(eoFill: true))
                    shape.stroke(Color.white, lineWidth: 1)
                }
            }
        }
        .frame(width: height * VantaLogoShape.aspectRatio, height: height)
        .accessibilityLabel("VANTA Spatial")
    }
}

// MARK: - Splash

/// Plays the intro animation (Resources/Splash.mp4) once, muted. Click or press Skip to end it early.
struct SplashView: View {
    let onFinish: () -> Void
    @State private var player: AVPlayer?
    @State private var showSkip = false

    static var videoURL: URL? { Bundle.main.url(forResource: "Splash", withExtension: "mp4") }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color(red: 0.043, green: 0.071, blue: 0.11)
            if let player {
                PlayerLayerView(player: player)
            }
            if showSkip {
                Button("Skip") { onFinish() }
                    .buttonStyle(SoftButtonStyle())
                    .padding(24)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { onFinish() }
        .onAppear(perform: start)
        .onDisappear { player?.pause() }
    }

    private func start() {
        guard let url = Self.videoURL else { onFinish(); return }
        let p = AVPlayer(url: url)
        p.isMuted = true
        p.actionAtItemEnd = .pause
        NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: p.currentItem, queue: .main) { _ in
            MainActor.assumeIsolated { onFinish() }
        }
        player = p
        p.play()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { withAnimation { showSkip = true } }
    }
}

/// AVPlayerLayer host that fills its bounds (cropping the 16:9 video as needed).
private struct PlayerLayerView: NSViewRepresentable {
    let player: AVPlayer

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        view.wantsLayer = true
        let layer = AVPlayerLayer(player: player)
        layer.videoGravity = .resizeAspectFill
        view.layer = layer
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        (view.layer as? AVPlayerLayer)?.player = player
    }
}

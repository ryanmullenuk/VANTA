import AppKit
import MetalKit
import SwiftUI
import simd

// MARK: - Scene options

/// What the wallpaper shows: a built-in head-tracked scene or a photo from the library.
enum WallpaperKind: String, Codable { case scene, photo }

/// Colour schemes for the built-in tunnel scene.
enum ScenePalette: String, Codable, CaseIterable, Identifiable {
    case porcelain, midnight, neon, sunset, mint, graphite
    var id: Self { self }

    var label: String {
        switch self {
        case .porcelain: return "Porcelain"
        case .midnight: return "Midnight"
        case .neon: return "Neon"
        case .sunset: return "Sunset"
        case .mint: return "Mint"
        case .graphite: return "Graphite"
        }
    }

    /// Wall colour, colour far down the tunnel, and edge glow (alpha = glow strength).
    var colors: (surface: SIMD3<Float>, deep: SIMD3<Float>, glow: SIMD4<Float>) {
        switch self {
        case .porcelain: return ([0.93, 0.95, 0.99], [0.20, 0.23, 0.29], [1, 1, 1, 0])
        case .midnight: return ([0.30, 0.38, 0.62], [0.02, 0.03, 0.08], [0.55, 0.75, 1.0, 0.35])
        case .neon: return ([0.17, 0.12, 0.30], [0.0, 0.0, 0.02], [1.0, 0.25, 0.85, 1.0])
        case .sunset: return ([1.0, 0.72, 0.58], [0.35, 0.08, 0.30], [1.0, 0.85, 0.6, 0.25])
        case .mint: return ([0.80, 0.97, 0.90], [0.05, 0.25, 0.27], [1, 1, 1, 0.1])
        case .graphite: return ([0.38, 0.40, 0.44], [0.02, 0.02, 0.03], [0.9, 0.95, 1.0, 0.15])
        }
    }

    var swatch: Color {
        let c = colors.surface
        return Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }
    var deepSwatch: Color {
        let c = colors.deep
        return Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
    }
    var glowSwatch: Color? {
        let g = colors.glow
        return g.w > 0.2 ? Color(red: Double(g.x), green: Double(g.y), blue: Double(g.z)) : nil
    }
}

/// How the tunnel moves on its own, on top of head or pointer motion.
enum SceneEffect: String, Codable, CaseIterable, Identifiable {
    case still, flow, breathe
    var id: Self { self }
    var label: String {
        switch self {
        case .still: return "Still"
        case .flow: return "Flow"
        case .breathe: return "Breathe"
        }
    }
}

/// The scene's stable identity, so the wallpaper window isn't rebuilt when only colours change.
let builtInSceneID = UUID(uuidString: "5CE0E000-0000-4000-8000-000000000001")!

// MARK: - Motion

/// Turns the pointer, head tracker or idle drift into a smoothed look direction in -1...1.
@MainActor
final class MotionSampler {
    private(set) var current = CGPoint.zero
    private var lastMouse = CGPoint(x: -1, y: -1)
    private var lastMouseMove = Date()
    private let start = Date()

    private func drift(_ t: Double) -> CGPoint {
        CGPoint(x: sin(t * 0.25) * 0.6, y: sin(t * 0.17 + 1.3) * 0.4)
    }

    /// Advances one frame. Returns true if the look direction moved enough to redraw.
    func step(_ s: WallpaperSettings, viewRect: CGRect, now: Date = Date()) -> Bool {
        let t = now.timeIntervalSince(start)
        var target: CGPoint
        switch s.motionSource {
        case .drift:
            target = drift(t)
        case .head:
            target = HeadTracker.shared.latest(maxAge: 1.5) ?? CGPoint(x: drift(t).x * 0.4, y: drift(t).y * 0.4)
        case .pointer:
            let mouse = NSEvent.mouseLocation
            if mouse != lastMouse { lastMouse = mouse; lastMouseMove = now }
            func c(_ v: CGFloat) -> CGFloat { max(-1, min(1, v)) }
            target = CGPoint(x: c((mouse.x - viewRect.midX) / (viewRect.width / 2)),
                             y: c((mouse.y - viewRect.midY) / (viewRect.height / 2)))
            let idle = now.timeIntervalSince(lastMouseMove)
            if s.idleMotion && idle > 4 {
                let blend = CGFloat(min(1, (idle - 4) / 4))
                let d = drift(t)
                target = CGPoint(x: target.x * (1 - blend) + d.x * blend, y: target.y * (1 - blend) + d.y * blend)
            }
        }
        let ease: CGFloat = s.motionSource == .head ? 0.14 : 0.07
        let next = CGPoint(x: current.x + (target.x - current.x) * ease, y: current.y + (target.y - current.y) * ease)
        let moved = abs(next.x - current.x) > 0.0002 || abs(next.y - current.y) > 0.0002
        current = next
        return moved
    }
}

// MARK: - Renderer

private let tunnelShader = """
#include <metal_stdlib>
using namespace metal;

struct U {
    float3 eye; float aspect;
    float3 surface; float phase;
    float3 deep; float stepDepth;
    float4 glow;
    float ratio; int steps; float2 pad;
};

struct VOut { float4 pos [[position]]; float2 uv; };

vertex VOut vtunnel(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    VOut o; o.pos = float4(p * 2 - 1, 0, 1); o.uv = p * 2 - 1;
    return o;
}

// Ray-casts a stepped rectangular tunnel behind the screen. The screen is the plane z = 0
// (half-height 1, half-width = aspect); the viewer's eye sits in front of it at u.eye.
fragment float4 ftunnel(VOut in [[stage_in]], constant U &u [[buffer(0)]]) {
    float3 o = u.eye;
    float3 p = float3(in.uv.x * u.aspect, in.uv.y, 0);
    float3 d = p - o;

    float3 color = u.deep;
    float zHit = 1e3;
    float glowAmt = 0;

    float zPrev = 0;
    for (int j = 0; j < u.steps; j++) {
        float uj = float(j) - u.phase;
        float uk = uj + 1;
        float z0 = max(uj, 0.0) * u.stepDepth;
        float z1 = max(uk, 0.0) * u.stepDepth;
        float s0 = pow(u.ratio, uj), s1 = pow(u.ratio, uk);
        float W = u.aspect * s0, H = s0;
        float W2 = u.aspect * s1, H2 = s1;
        if (z1 <= zPrev + 1e-5) continue;

        // Where the ray reaches this segment's side walls.
        float zx = d.x != 0 ? o.z + (sign(d.x) * W - o.x) * d.z / d.x : 1e9;
        float zy = d.y != 0 ? o.z + (sign(d.y) * H - o.y) * d.z / d.y : 1e9;
        float zw = min(zx, zy);
        if (zw < z1 && zw >= zPrev - 1e-4) {
            // Side wall. Light comes from above and in front: floors bright, ceilings darker.
            float lit = zx < zy ? (d.x > 0 ? 0.84 : 0.88) : (d.y > 0 ? 0.72 : 0.97);
            float f = saturate((zw - z0) / max(z1 - z0, 1e-4));
            lit *= 1.0 - 0.32 * smoothstep(0.45, 1.0, f);      // shadow where the wall meets the next step
            lit += 0.05 * (1.0 - smoothstep(0.0, 0.12, f));    // highlight on the front edge
            color = u.surface * lit;
            glowAmt = 1.0 - smoothstep(0.0, 0.07, f);
            zHit = zw;
            break;
        }

        float t = (z1 - o.z) / d.z;
        float2 q = o.xy + d.xy * t;
        if (abs(q.x) < W2 && abs(q.y) < H2) { zPrev = z1; continue; }

        // The flat step facing the viewer.
        float across = min((W - abs(q.x)) / max(W - W2, 1e-4), (H - abs(q.y)) / max(H - H2, 1e-4));
        float lit = mix(0.78, 1.0, smoothstep(0.0, 0.55, across));
        lit += 0.06 * smoothstep(0.82, 1.0, across);
        color = u.surface * lit;
        glowAmt = smoothstep(0.9, 1.0, across);
        zHit = z1;
        break;
    }

    // Fade into the colour at the far end of the tunnel.
    float fog = 1.0 - exp(-zHit * 0.30);
    color = mix(color, u.deep, pow(saturate(fog), 1.15));
    color += u.glow.rgb * u.glow.a * glowAmt * (1.0 - fog * 0.6);
    float vig = 1.0 - 0.10 * dot(in.uv, in.uv) * 0.5;
    return float4(color * vig, 1);
}
"""

private struct TunnelUniforms {
    var eye: SIMD3<Float>
    var aspect: Float
    var surface: SIMD3<Float>
    var phase: Float
    var deep: SIMD3<Float>
    var stepDepth: Float
    var glow: SIMD4<Float>
    var ratio: Float
    var steps: Int32
    var pad: SIMD2<Float> = .zero
}

/// Draws the built-in tunnel scene, seen from wherever your head (or pointer) is.
final class TunnelView: MTKView {
    private static let sharedDevice = MTLCreateSystemDefaultDevice()!
    private static let pipeline: MTLRenderPipelineState = {
        let library = try! sharedDevice.makeLibrary(source: tunnelShader, options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "vtunnel")
        desc.fragmentFunction = library.makeFunction(name: "ftunnel")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        return try! sharedDevice.makeRenderPipelineState(descriptor: desc)
    }()

    private let queue: MTLCommandQueue
    private var link: CADisplayLink?
    private let start = Date()
    private var dirty = true
    private lazy var motion = MainActor.assumeIsolated { MotionSampler() }
    /// Fixed look direction for previews and screenshots; nil follows the live motion source.
    var fixedLook: CGPoint?

    override init(frame frameRect: CGRect, device: MTLDevice?) {
        queue = Self.sharedDevice.makeCommandQueue()!
        super.init(frame: frameRect, device: Self.sharedDevice)
        isPaused = true
        enableSetNeedsDisplay = false
        colorPixelFormat = .bgra8Unorm
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged),
                                               name: .spatialSettingsChanged, object: nil)
        #if DEBUG
        if let look = ProcessInfo.processInfo.environment["VANTA_LOOK"]?.split(separator: ",").compactMap({ Double($0) }),
           look.count == 2 { fixedLook = CGPoint(x: look[0], y: look[1]) }
        #endif
    }

    convenience init(frame: CGRect) { self.init(frame: frame, device: nil) }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    deinit { NotificationCenter.default.removeObserver(self) }

    private var settings: WallpaperSettings { MainActor.assumeIsolated { AppModel.shared.settings } }
    private var motionPaused: Bool { MainActor.assumeIsolated { AppModel.shared.animationPaused } }

    @objc private func settingsChanged() {
        dirty = true
        let fps = Float(settings.frameRate)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: min(fps, 15), maximum: fps, preferred: fps)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let l = displayLink(target: self, selector: #selector(tick))
        l.add(to: .main, forMode: .common)
        link = l
        settingsChanged()
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        dirty = true
    }

    @objc private func tick() {
        guard let window, bounds.width > 0, window.occlusionState.contains(.visible) else { return }
        let s = settings
        var needsDraw = dirty
        if !motionPaused {
            if fixedLook == nil {
                let rect = window.convertToScreen(convert(bounds, to: nil))
                if MainActor.assumeIsolated({ motion.step(s, viewRect: rect) }) { needsDraw = true }
            }
            if s.sceneEffect != .still { needsDraw = true }
        }
        if needsDraw {
            dirty = false
            draw()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var u = uniforms()
        encoder.setRenderPipelineState(Self.pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<TunnelUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    private func uniforms() -> TunnelUniforms {
        let s = settings
        let look = fixedLook ?? MainActor.assumeIsolated { motion.current }
        let aspect = Float(bounds.width / max(bounds.height, 1))
        // How far the viewpoint can travel: head tracking gets the biggest range for the full illusion.
        let reach = Float(0.5 + s.intensity * 1.3) * (s.motionSource == .head ? 1.35 : 1.0)
        let eye = SIMD3<Float>(Float(look.x) * reach * aspect * 0.55, Float(look.y) * reach * 0.55, -2.6)
        let t = motionPaused ? 0 : Float(Date().timeIntervalSince(start))
        var phase: Float = 0
        var stepDepth: Float = 0.62
        switch s.sceneEffect {
        case .still: break
        case .flow: phase = (t * 0.22).truncatingRemainder(dividingBy: 1)
        case .breathe: stepDepth *= 1 + 0.28 * sin(t * 0.55)
        }
        let c = s.scenePalette.colors
        return TunnelUniforms(eye: eye, aspect: aspect, surface: c.surface, phase: phase, deep: c.deep,
                              stepDepth: stepDepth, glow: c.glow, ratio: 0.86, steps: 20)
    }
}

/// The tunnel scene inside SwiftUI (the live preview on the Wallpaper page).
struct TunnelPreview: NSViewRepresentable {
    func makeNSView(context: Context) -> TunnelView { TunnelView(frame: .zero) }
    func updateNSView(_ view: TunnelView, context: Context) {}
}

/// A small drawn picture of the tunnel in a palette, for the scene picker.
struct SceneThumbnail: View {
    let palette: ScenePalette
    var selected = false

    var body: some View {
        Canvas { ctx, size in
            let steps = 11
            for i in 0..<steps {
                let f = CGFloat(i) / CGFloat(steps)
                let s = pow(0.86, CGFloat(i))
                let rect = CGRect(x: size.width * (1 - s) / 2, y: size.height * (1 - s) / 2,
                                  width: size.width * s, height: size.height * s)
                let shade = 1 - f * 0.85
                let c = palette.colors
                let mix = { (a: Float, b: Float) in Double(a) * shade + Double(b) * (1 - shade) }
                let color = Color(red: mix(c.surface.x, c.deep.x), green: mix(c.surface.y, c.deep.y), blue: mix(c.surface.z, c.deep.z))
                ctx.fill(Path(rect), with: .color(color))
                if let glow = palette.glowSwatch {
                    ctx.stroke(Path(rect), with: .color(glow.opacity(0.9 - f * 0.6)), lineWidth: 1)
                } else {
                    ctx.stroke(Path(rect), with: .color(.black.opacity(0.10)), lineWidth: 1)
                }
            }
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(selected ? Theme.glow : Color.white.opacity(0.12), lineWidth: selected ? 2.5 : 1))
        .shadow(color: selected ? Theme.glow.opacity(0.5) : .clear, radius: 10)
    }
}

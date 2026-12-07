import AppKit
import MetalKit
import SwiftUI
import simd

// MARK: - Scene options

/// What the wallpaper shows: a built-in head-tracked scene or a photo from the library.
enum WallpaperKind: String, Codable { case scene, photo }

/// The built-in scenes. Each is a 3D space behind the screen that you look into.
enum SceneShape: String, Codable, CaseIterable, Identifiable, Sendable {
    case space, orbs, tunnel, rings, grid, pins
    var id: Self { self }

    var label: String {
        switch self {
        case .orbs: return "Orbs"
        case .tunnel: return "Tunnel"
        case .rings: return "Rings"
        case .grid: return "Grid Room"
        case .pins: return "Pins"
        case .space: return "Galaxy"
        }
    }

    var index: Int32 {
        switch self {
        case .tunnel: return 0
        case .rings: return 1
        case .grid: return 2
        case .pins: return 3
        case .space: return 4
        case .orbs: return 5
        }
    }
}

/// An RGB colour that can be saved in settings.
struct SceneRGB: Codable, Equatable {
    var r: Double, g: Double, b: Double
    var simd: SIMD3<Float> { [Float(r), Float(g), Float(b)] }
    var color: Color { Color(red: r, green: g, blue: b) }

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    init(_ color: Color) {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .white
        r = Double(c.redComponent); g = Double(c.greenComponent); b = Double(c.blueComponent)
    }
}

/// The user's own colours for the scenes.
struct CustomSceneColors: Codable, Equatable {
    var walls = SceneRGB(r: 0.55, g: 0.75, b: 0.95)
    var depth = SceneRGB(r: 0.03, g: 0.05, b: 0.12)
    var glow = SceneRGB(r: 0.40, g: 0.90, b: 1.0)
    var glowStrength = 0.6
}

/// The colours a scene is drawn with.
struct SceneColors: Equatable {
    var surface: SIMD3<Float>
    var deep: SIMD3<Float>
    var glow: SIMD4<Float>

    func mixed(with o: SceneColors, _ t: Float) -> SceneColors {
        SceneColors(surface: simd_mix(surface, o.surface, SIMD3(repeating: t)),
                    deep: simd_mix(deep, o.deep, SIMD3(repeating: t)),
                    glow: simd_mix(glow, o.glow, SIMD4(repeating: t)))
    }

    private func color(_ v: SIMD3<Float>) -> Color { Color(red: Double(v.x), green: Double(v.y), blue: Double(v.z)) }
    var surfaceColor: Color { color(surface) }
    var deepColor: Color { color(deep) }
    var glowColor: Color? { glow.w > 0.2 ? color(SIMD3(glow.x, glow.y, glow.z)) : nil }

    /// Rounded values, for caching thumbnails.
    var key: String {
        [surface.x, surface.y, surface.z, deep.x, deep.y, deep.z, glow.x, glow.y, glow.z, glow.w]
            .map { String(Int(($0 * 100).rounded())) }.joined(separator: ",")
    }
}

/// Colour schemes for the scenes, including your own colours and colours that follow the time of day.
enum ScenePalette: String, Codable, CaseIterable, Identifiable, Sendable {
    case porcelain, midnight, neon, sunset, mint, graphite, timeOfDay, custom
    var id: Self { self }

    static let presets: [ScenePalette] = [.porcelain, .midnight, .neon, .sunset, .mint, .graphite]

    var label: String {
        switch self {
        case .porcelain: return "Porcelain"
        case .midnight: return "Midnight"
        case .neon: return "Neon"
        case .sunset: return "Sunset"
        case .mint: return "Mint"
        case .graphite: return "Graphite"
        case .timeOfDay: return "Time of Day"
        case .custom: return "Custom"
        }
    }

    /// Wall colour, colour far into the scene, and edge glow (alpha = glow strength).
    private var preset: SceneColors {
        switch self {
        case .porcelain: return SceneColors(surface: [0.93, 0.95, 0.99], deep: [0.20, 0.23, 0.29], glow: [1, 1, 1, 0])
        case .midnight: return SceneColors(surface: [0.30, 0.38, 0.62], deep: [0.02, 0.03, 0.08], glow: [0.55, 0.75, 1.0, 0.35])
        case .neon: return SceneColors(surface: [0.17, 0.12, 0.30], deep: [0.0, 0.0, 0.02], glow: [1.0, 0.25, 0.85, 1.0])
        case .sunset: return SceneColors(surface: [1.0, 0.72, 0.58], deep: [0.35, 0.08, 0.30], glow: [1.0, 0.85, 0.6, 0.25])
        case .mint: return SceneColors(surface: [0.80, 0.97, 0.90], deep: [0.05, 0.25, 0.27], glow: [1, 1, 1, 0.1])
        case .graphite: return SceneColors(surface: [0.38, 0.40, 0.44], deep: [0.02, 0.02, 0.03], glow: [0.9, 0.95, 1.0, 0.15])
        case .timeOfDay, .custom: return ScenePalette.porcelain.preset
        }
    }

    func colors(custom: CustomSceneColors, at date: Date = Date()) -> SceneColors {
        switch self {
        case .custom:
            return SceneColors(surface: custom.walls.simd, deep: custom.depth.simd,
                               glow: SIMD4(custom.glow.simd, Float(custom.glowStrength)))
        case .timeOfDay:
            return Self.daylight(at: date)
        default:
            return preset
        }
    }

    /// Night blues, a warm sunrise, bright white days and a sunset glow, blended through the day.
    static func daylight(at date: Date) -> SceneColors {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = Double(parts.hour ?? 12) + Double(parts.minute ?? 0) / 60
        let keys: [(Double, ScenePalette)] = [(0, .midnight), (5, .midnight), (6.5, .sunset), (8.5, .porcelain),
                                              (17, .porcelain), (19, .sunset), (21, .midnight), (24, .midnight)]
        for i in 0..<(keys.count - 1) where hour >= keys[i].0 && hour <= keys[i + 1].0 {
            let span = keys[i + 1].0 - keys[i].0
            let t = span > 0 ? (hour - keys[i].0) / span : 0
            let s = Float(t * t * (3 - 2 * t))
            return keys[i].1.preset.mixed(with: keys[i + 1].1.preset, s)
        }
        return ScenePalette.midnight.preset
    }
}

extension WallpaperSettings {
    func sceneColors(_ palette: ScenePalette? = nil, at date: Date = Date()) -> SceneColors {
        (palette ?? scenePalette).colors(custom: customColors, at: date)
    }
}

/// How the scene moves on its own, on top of head or pointer motion.
enum SceneEffect: String, Codable, CaseIterable, Identifiable, Sendable {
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

private let sceneShader = """
#include <metal_stdlib>
using namespace metal;

struct U {
    float3 eye; float aspect;
    float3 surface; float phase;
    float3 deep; float stepDepth;
    float4 glow;
    float ratio; int steps; int shape; float time;
};

struct VOut { float4 pos [[position]]; float2 uv; };
struct Hit { float3 color; float z; float glow; };

vertex VOut vscene(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);
    VOut o; o.pos = float4(p * 2 - 1, 0, 1); o.uv = p * 2 - 1;
    return o;
}

static float hash21(float2 p) {
    p = fract(p * float2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// Shading shared by the tunnels: light comes from above and in front, so floors are bright and ceilings darker.
static float wallLight(float base, float f) {
    float lit = base * (1.0 - 0.32 * smoothstep(0.45, 1.0, f));   // shadow where the wall meets the next step
    return lit + 0.05 * (1.0 - smoothstep(0.0, 0.12, f));         // highlight on the front edge
}
static float stepLight(float across) {
    return mix(0.78, 1.0, smoothstep(0.0, 0.55, across)) + 0.06 * smoothstep(0.82, 1.0, across);
}

// A stepped rectangular tunnel. The screen is the plane z = 0 (half-height 1, half-width = aspect).
static Hit tunnel(float3 o, float3 d, constant U &u) {
    Hit h = { u.deep, 1e3, 0 };
    float zPrev = 0;
    for (int j = 0; j < u.steps; j++) {
        float uj = float(j) - u.phase, uk = uj + 1;
        float z0 = max(uj, 0.0) * u.stepDepth, z1 = max(uk, 0.0) * u.stepDepth;
        float s0 = pow(u.ratio, uj), s1 = pow(u.ratio, uk);
        float W = u.aspect * s0, H = s0, W2 = u.aspect * s1, H2 = s1;
        if (z1 <= zPrev + 1e-5) continue;
        float zx = d.x != 0 ? o.z + (sign(d.x) * W - o.x) * d.z / d.x : 1e9;
        float zy = d.y != 0 ? o.z + (sign(d.y) * H - o.y) * d.z / d.y : 1e9;
        float zw = min(zx, zy);
        if (zw < z1 && zw >= zPrev - 1e-4) {
            float base = zx < zy ? (d.x > 0 ? 0.84 : 0.88) : (d.y > 0 ? 0.72 : 0.97);
            float f = saturate((zw - z0) / max(z1 - z0, 1e-4));
            h.color = u.surface * wallLight(base, f);
            h.glow = 1.0 - smoothstep(0.0, 0.07, f);
            h.z = zw;
            return h;
        }
        float t = (z1 - o.z) / d.z;
        float2 q = o.xy + d.xy * t;
        if (abs(q.x) < W2 && abs(q.y) < H2) { zPrev = z1; continue; }
        float across = min((W - abs(q.x)) / max(W - W2, 1e-4), (H - abs(q.y)) / max(H - H2, 1e-4));
        h.color = u.surface * stepLight(across);
        h.glow = smoothstep(0.9, 1.0, across);
        h.z = z1;
        return h;
    }
    return h;
}

// A stepped round tunnel, seen through a porthole in the screen.
static Hit rings(float3 o, float3 d, constant U &u) {
    Hit h = { u.deep, 1e3, 0 };
    float2 os = o.xy;
    float2 ds = d.xy;
    float scale = min(u.aspect, 1.0) * 0.98;   // the porthole fits the screen height
    float r0 = pow(u.ratio, -u.phase) * scale;
    float2 screen = o.xy + d.xy;
    if (length(screen) > r0) {
        float e = length(screen) - r0;
        h.color = u.surface * (0.93 + 0.05 * smoothstep(0.0, 0.05, e));
        h.glow = 1.0 - smoothstep(0.0, 0.03, e);
        h.z = 0;
        return h;
    }
    float zPrev = 0;
    float a = dot(ds, ds), b = 2 * dot(os, ds);
    for (int j = 0; j < u.steps; j++) {
        float uj = float(j) - u.phase, uk = uj + 1;
        float z0 = max(uj, 0.0) * u.stepDepth, z1 = max(uk, 0.0) * u.stepDepth;
        float R = pow(u.ratio, uj) * scale, R2 = pow(u.ratio, uk) * scale;
        if (z1 <= zPrev + 1e-5) continue;
        float c = dot(os, os) - R * R;
        float disc = b * b - 4 * a * c;
        if (a > 1e-8 && disc > 0) {
            float t = (-b + sqrt(disc)) / (2 * a);
            float zw = o.z + d.z * t;
            if (zw < z1 && zw >= zPrev - 1e-4) {
                float2 n = normalize(os + ds * t);
                float f = saturate((zw - z0) / max(z1 - z0, 1e-4));
                h.color = u.surface * wallLight(mix(0.97, 0.74, 0.5 + 0.5 * n.y) - 0.04 * abs(n.x), f);
                h.glow = 1.0 - smoothstep(0.0, 0.07, f);
                h.z = zw;
                return h;
            }
        }
        float t = (z1 - o.z) / d.z;
        float r = length(os + ds * t);
        if (r < R2) { zPrev = z1; continue; }
        float across = (R - r) / max(R - R2, 1e-4);
        h.color = u.surface * stepLight(across);
        h.glow = smoothstep(0.9, 1.0, across);
        h.z = z1;
        return h;
    }
    return h;
}

// A deep box room lined with a grid.
static Hit grid(float3 o, float3 d, constant U &u) {
    float D = 7.5 * u.stepDepth;
    float tx = d.x != 0 ? (sign(d.x) * u.aspect - o.x) / d.x : 1e9;
    float ty = d.y != 0 ? (sign(d.y) - o.y) / d.y : 1e9;
    float tz = (D - o.z) / d.z;
    float t = min(min(tx, ty), tz);
    float3 p = o + d * t;
    float z = p.z + u.phase;               // Flow slides the lines towards you
    float2 g; float lit;
    if (t == tz) { g = p.xy; lit = 0.66; }
    else if (t == tx) { g = float2(z, p.y); lit = d.x > 0 ? 0.84 : 0.88; }
    else { g = float2(p.x, z); lit = d.y > 0 ? 0.72 : 0.97; }
    float2 cell = g / 0.25;
    float2 dist = abs(fract(cell - 0.5) - 0.5) / max(fwidth(cell), 1e-4);
    float line = 1.0 - min(min(dist.x, dist.y) / 1.3, 1.0);
    Hit h;
    h.color = u.surface * lit;
    if (u.glow.a > 0.05) h.color += u.glow.rgb * u.glow.a * line * 0.9;
    else h.color = mix(h.color, u.surface * lit * 0.62, line * 0.85);
    // Soft shadow where walls meet.
    float2 edge = float2(u.aspect - abs(p.x), 1 - abs(p.y));
    float corner = t == tz ? min(edge.x, edge.y) : (t == tx ? edge.y : edge.x);
    h.color *= mix(0.82, 1.0, smoothstep(0.0, 0.35, corner));
    h.z = p.z;
    h.glow = 0;
    return h;
}

// A board of square pins pushed back to different depths, like pin art.
static float pinDepth(float2 cell, constant U &u) {
    float r = hash21(cell);
    float wave = 0.5 + 0.5 * sin(cell.x * 0.55 + cell.y * 0.35 - u.time * 1.3);
    float calm = 0.5 + 0.5 * sin(cell.x * 0.31 + 1.3) * cos(cell.y * 0.27 - 0.6);
    float h = u.phase >= 0 ? mix(r, wave, 0.85) : mix(r, calm, 0.6);   // Flow ripples the pins
    return (0.08 + 0.85 * h) * u.stepDepth / 0.62;
}

static Hit pins(float3 o, float3 d, constant U &u) {
    Hit h = { u.deep, 1e3, 0 };
    float c = 0.16;
    float2 pos = o.xy + d.xy;               // where the ray crosses the screen (t = 1)
    float2 cell = floor(pos / c);
    float2 stepv = float2(d.x >= 0 ? 1 : -1, d.y >= 0 ? 1 : -1);
    float2 tDelta = float2(d.x != 0 ? abs(c / d.x) : 1e9, d.y != 0 ? abs(c / d.y) : 1e9);
    float2 bound = (cell + max(stepv, 0.0)) * c;
    float2 tMax = float2(d.x != 0 ? (bound.x - o.x) / d.x : 1e9, d.y != 0 ? (bound.y - o.y) / d.y : 1e9);
    float tEnter = 1;
    int side = -1;
    for (int i = 0; i < 80; i++) {
        float pd = pinDepth(cell, u);
        float tExit = min(tMax.x, tMax.y);
        float zEnter = o.z + d.z * tEnter, zExit = o.z + d.z * tExit;
        if (side >= 0 && zEnter >= pd) {
            float base = side == 0 ? (stepv.x > 0 ? 0.80 : 0.86) : (stepv.y > 0 ? 0.66 : 0.95);
            float down = saturate((zEnter - pd) / 0.5);
            h.color = u.surface * base * (1.0 - 0.35 * down);
            h.glow = 1.0 - smoothstep(0.0, 0.04, zEnter - pd);
            h.z = zEnter;
            return h;
        }
        if (zExit >= pd) {
            float t = (pd - o.z) / d.z;
            float2 local = fract((o.xy + d.xy * t) / c);
            float edge = min(min(local.x, 1 - local.x), min(local.y, 1 - local.y));
            h.color = u.surface * (0.97 + 0.05 * smoothstep(0.02, 0.0, edge));
            h.glow = smoothstep(0.06, 0.0, edge);
            h.z = pd;
            return h;
        }
        if (tMax.x < tMax.y) { tEnter = tMax.x; tMax.x += tDelta.x; cell.x += stepv.x; side = 0; }
        else { tEnter = tMax.y; tMax.y += tDelta.y; cell.y += stepv.y; side = 1; }
    }
    return h;
}

static float vnoise(float2 p) {
    float2 i = floor(p), f = fract(p);
    f = f * f * (3 - 2 * f);
    return mix(mix(hash21(i), hash21(i + float2(1, 0)), f.x), mix(hash21(i + float2(0, 1)), hash21(i + 1), f.x), f.y);
}
static float fbm(float2 p) {
    float v = 0, a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * vnoise(p); p = p * 2.03 + 11.7; a *= 0.5; }
    return v;
}

// A spiral galaxy far away: bright core, two dusty arms, tilted away from you.
static float3 spiralGalaxy(float2 g, float3 armTint, float time) {
    float c = 0.82, sn = 0.57;                         // tilt the disc
    float2 p = float2(c * g.x - sn * g.y, sn * g.x + c * g.y);
    p.y /= 0.42;                                        // seen at an angle
    float r = length(p);
    float a = atan2(p.y, p.x);
    float arms = pow(0.5 + 0.5 * cos(2.0 * a - 5.2 * log(r + 0.05) + time * 0.015), 1.7);
    float disc = exp(-r / 0.62);
    float dust = fbm(p * 5.0 + 4.0);
    float speckle = smoothstep(0.62, 0.9, vnoise(p * 38.0)) * disc * arms;
    float core = exp(-r * r / 0.012) + 0.5 * exp(-r * r / 0.06);
    float3 col = float3(1.0, 0.88, 0.72) * core * 1.1;
    col += mix(armTint, float3(1.0, 0.85, 0.75), 0.25) * disc * arms * (0.35 + 0.65 * dust) * 0.9;
    col += armTint * disc * 0.12;
    col += float3(0.9, 0.95, 1.0) * speckle * 0.8;
    col *= 1.0 - 0.45 * smoothstep(0.55, 0.8, dust) * disc;  // dark dust lanes
    return col;
}

// Layers of stars at different depths in front of a distant galaxy and the haze of the Milky Way.
static float3 space(float3 o, float3 d, float2 uv, constant U &u) {
    float spacing = 0.7 * u.stepDepth / 0.62;
    int layers = 16;
    float far = float(layers) * spacing;
    // The far backdrop barely moves while the stars sweep past.
    float2 fp = o.xy + d.xy * ((far + 2 - o.z) / d.z);
    float2 nq = fp * 0.08;
    float3 tint = mix(u.surface, u.glow.rgb, saturate(u.glow.a * 1.5));
    float3 col = u.deep * (1.0 + 0.35 * (1.0 - saturate(length(uv) * 0.7)));
    // Milky Way: a soft diagonal band of haze, broken up by dust.
    float band = exp(-pow(dot(fp, float2(0.42, 0.91)) + 0.8, 2.0) / 9.0);
    float haze = fbm(nq * 3.0 + 1.7);
    col += tint * band * (0.14 + 0.30 * smoothstep(0.35, 0.85, haze));
    col += tint * (smoothstep(0.35, 0.85, fbm(nq + 3.0)) * 0.08);
    // The galaxy, off to one side so windows don't cover it.
    float2 centre = float2(2.6 * u.aspect / 1.6, 1.3);
    col += spiralGalaxy((fp - centre) / 2.7, tint, u.time);
    for (int k = 0; k < layers; k++) {
        float z = (float(k) + 1 - u.phase) * spacing;
        float t = (z - o.z) / d.z;
        float2 q = o.xy + d.xy * t;
        float cs = 0.42;
        float2 cell = floor(q / cs);
        float2 id = cell + float(k) * 17.31;
        float r = hash21(id);
        if (r < 0.58) continue;
        float2 at = (float2(hash21(id + 3.1), hash21(id + 7.7)) - 0.5) * 0.7;
        float dist = length(fract(q / cs) - 0.5 - at) * cs;
        float size = 0.007 + 0.016 * pow(hash21(id + 1.9), 3.0);
        float b = smoothstep(size, size * 0.2, dist) + 0.5 * exp(-dist / (size * 1.2));
        float fade = smoothstep(0.0, 0.6, z) * smoothstep(far, far - 2.0, z) * exp(-z * 0.10);
        float warm = hash21(id + 5.3);
        float3 starColor = warm < 0.25 ? float3(1.0, 0.85, 0.7) : (warm > 0.8 ? float3(0.75, 0.85, 1.0) : float3(1.0));
        starColor = mix(starColor, mix(u.surface, u.glow.rgb, u.glow.a), 0.25);
        col += starColor * b * fade * mix(0.7, 1.4, r);
    }
    return col;
}

// Glossy spheres floating at different depths in a softly lit room. A couple sit just in front of the glass.
constant float4 orbList[7] = {
    float4(-0.95, -0.42, 1.70, 0.42), float4(0.95, -0.10, 2.40, 0.34), float4(0.05, 0.55, 3.10, 0.22),
    float4(0.15, -0.72, 1.05, 0.20), float4(1.15, 0.58, 1.30, 0.17), float4(0.55, -0.58, -0.06, 0.13),
    float4(-1.15, 0.55, 2.60, 0.26)
};
constant float3 orbTint[5] = {
    float3(1.0, 0.70, 0.78), float3(0.76, 0.72, 1.0), float3(0.64, 0.84, 1.0), float3(1.0, 0.82, 0.62), float3(0.70, 0.95, 0.84)
};
constant float3 orbLight = float3(0.2236, 0.8944, -0.3873);   // normalize(0.25, 1, -0.45): above, right, in front

static float4 orbAt(int i, constant U &u) {
    float4 s = orbList[i];
    s.x *= u.aspect / 1.6;
    float k = float(i);
    if (u.phase >= 0) {                     // Flow: a slow float
        s.y += 0.07 * sin(u.time * 0.55 + k * 1.7);
        s.x += 0.05 * sin(u.time * 0.37 + k * 2.3);
    }
    s.z += (u.stepDepth / 0.62 - 1) * 1.6;  // Breathe: drift towards and away from the glass
    return s;
}

// Soft shadows and contact darkening from the spheres.
static float orbShade(float3 p, float3 n, int skip, constant U &u) {
    float vis = 1;
    for (int i = 0; i < 7; i++) {
        if (i == skip) continue;
        float4 s = orbAt(i, u);
        float3 c = s.xyz - p;
        float dd = dot(c, c);
        vis *= 1.0 - 0.8 * saturate(s.w * s.w / dd * saturate(dot(n, c * rsqrt(dd))));
        float t = dot(c, orbLight);
        if (t > 0) vis *= mix(0.6, 1.0, smoothstep(s.w * 0.4, s.w + t * 0.5, length(c - orbLight * t)));
    }
    return vis;
}

static Hit orbs(float3 o, float3 d, constant U &u) {
    float D = 3.8;
    float3 dn = normalize(d);
    float tx = d.x != 0 ? (sign(d.x) * u.aspect - o.x) / d.x : 1e9;
    float ty = d.y != 0 ? (sign(d.y) - o.y) / d.y : 1e9;
    float tz = (D - o.z) / d.z;
    float t = min(min(tx, ty), tz);
    float3 p = o + d * t;
    float3 n; float lit;
    if (t == tz) { n = float3(0, 0, -1); lit = 0.86; }
    else if (t == tx) { n = float3(-sign(d.x), 0, 0); lit = d.x > 0 ? 0.86 : 0.90; }
    else { n = float3(0, -sign(d.y), 0); lit = d.y > 0 ? 0.80 : 0.98; }
    float2 edge = float2(u.aspect - abs(p.x), 1 - abs(p.y));
    float corner = t == tz ? min(edge.x, edge.y) : (t == tx ? min(edge.y, D - p.z) : min(edge.x, D - p.z));
    Hit h;
    h.color = u.surface * lit * mix(0.80, 1.0, smoothstep(0.0, 0.5, corner)) * orbShade(p, n, -1, u);
    h.z = p.z;
    h.glow = 0;

    int hit = -1;
    float best = t;
    float a = dot(d, d);
    for (int i = 0; i < 7; i++) {
        float4 s = orbAt(i, u);
        float3 oc = o - s.xyz;
        float b = dot(oc, d), c = dot(oc, oc) - s.w * s.w;
        float disc = b * b - a * c;
        if (disc > 0) {
            float ts = (-b - sqrt(disc)) / a;
            if (ts > 0 && ts < best) { best = ts; hit = i; }
        }
    }
    if (hit < 0) return h;

    float4 s = orbAt(hit, u);
    p = o + d * best;
    n = normalize(p - s.xyz);
    float lum = dot(u.surface, float3(0.3, 0.59, 0.11));
    float3 tint = mix(u.surface, orbTint[hit % 5] * clamp(lum * 1.1, 0.42, 1.0), 0.78);
    if (u.glow.a > 0.3 && hit % 2 == 0) tint = mix(tint, u.glow.rgb * 0.7, u.glow.a * 0.45);
    float diff = saturate(dot(n, orbLight));
    float amb = 0.50 + 0.14 * n.y + 0.10 * saturate(-n.y);   // sky above, light bounced off the floor below
    float3 col = tint * (amb + 0.62 * diff) * orbShade(p, n, hit, u);
    col += pow(saturate(dot(reflect(dn, n), orbLight)), 70.0) * 0.75;
    float rim = pow(1.0 - saturate(dot(n, -dn)), 3.0);
    col += rim * (u.glow.a > 0.05 ? u.glow.rgb * u.glow.a * 0.9 : u.surface * 0.2);
    h.color = col;
    h.z = max(p.z, 0.0);
    return h;
}

fragment float4 fscene(VOut in [[stage_in]], constant U &u [[buffer(0)]]) {
    float3 o = u.eye;
    float3 d = float3(in.uv.x * u.aspect, in.uv.y, 0) - o;
    float3 color;
    float vig = 1.0 - 0.05 * dot(in.uv, in.uv);
    if (u.shape == 4) return float4(space(o, d, in.uv, u) * vig, 1);
    Hit h;
    float fogK = 0.30;
    if (u.shape == 1) h = rings(o, d, u);
    else if (u.shape == 2) { h = grid(o, d, u); fogK = 0.24; }
    else if (u.shape == 3) { h = pins(o, d, u); fogK = 0.9; }
    else if (u.shape == 5) { h = orbs(o, d, u); fogK = 0.14; }
    else h = tunnel(o, d, u);
    float fog = 1.0 - exp(-h.z * fogK);
    color = mix(h.color, u.deep, pow(saturate(fog), 1.15));
    color += u.glow.rgb * u.glow.a * h.glow * (1.0 - fog * 0.6);
    return float4(color * vig, 1);
}
"""

private struct SceneUniforms {
    var eye: SIMD3<Float>
    var aspect: Float
    var surface: SIMD3<Float>
    var phase: Float
    var deep: SIMD3<Float>
    var stepDepth: Float
    var glow: SIMD4<Float>
    var ratio: Float
    var steps: Int32
    var shape: Int32
    var time: Float
}

/// Builds the shader once and draws any scene into a render pass.
enum SceneRenderer {
    static let device = MTLCreateSystemDefaultDevice()!
    static let pipeline: MTLRenderPipelineState = {
        let library = try! device.makeLibrary(source: sceneShader, options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "vscene")
        desc.fragmentFunction = library.makeFunction(name: "fscene")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        return try! device.makeRenderPipelineState(descriptor: desc)
    }()
    static let queue = device.makeCommandQueue()!

    struct Params {
        var shape: SceneShape
        var colors: SceneColors
        var effect: SceneEffect = .still
        var look: CGPoint = .zero
        var reach: Float = 1.3
        var aspect: Float
        var time: Float = 0
    }

    fileprivate static func uniforms(_ p: Params) -> SceneUniforms {
        let eye = SIMD3<Float>(Float(p.look.x) * p.reach * p.aspect * 0.55, Float(p.look.y) * p.reach * 0.55, -2.6)
        var phase: Float = 0
        var stepDepth: Float = 0.62
        switch p.effect {
        case .still: if p.shape == .pins || p.shape == .orbs { phase = -1 }   // no ripple or float
        case .flow: phase = (p.time * (p.shape == .space ? 0.35 : 0.22)).truncatingRemainder(dividingBy: 1)
        case .breathe:
            stepDepth *= 1 + 0.28 * sin(p.time * 0.55)
            if p.shape == .pins || p.shape == .orbs { phase = -1 }
        }
        return SceneUniforms(eye: eye, aspect: p.aspect, surface: p.colors.surface, phase: phase, deep: p.colors.deep,
                             stepDepth: stepDepth, glow: p.colors.glow, ratio: p.shape == .rings ? 0.84 : 0.86,
                             steps: 22, shape: p.shape.index, time: p.time)
    }

    static func encode(_ p: Params, into encoder: MTLRenderCommandEncoder) {
        var u = uniforms(p)
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&u, length: MemoryLayout<SceneUniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }

    /// Renders a still picture of a scene, for thumbnails.
    static func image(_ p: Params, width: Int, height: Int) -> CGImage? {
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        desc.usage = [.renderTarget]
        desc.storageMode = .managed
        guard let texture = device.makeTexture(descriptor: desc), let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return nil }
        encode(p, into: encoder)
        encoder.endEncoding()
        if let blit = buffer.makeBlitCommandEncoder() { blit.synchronize(resource: texture); blit.endEncoding() }
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Draws the built-in scene on the desktop or in the preview, seen from wherever your head (or pointer) is.
final class TunnelView: MTKView {
    private var link: CADisplayLink?
    private let start = Date()
    private var dirty = true
    private var colorMinute = -1
    private lazy var motion = MainActor.assumeIsolated { MotionSampler() }
    /// Fixed look direction for previews and screenshots; nil follows the live motion source.
    var fixedLook: CGPoint?

    override init(frame frameRect: CGRect, device: MTLDevice?) {
        super.init(frame: frameRect, device: SceneRenderer.device)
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
        // Time of Day colours change slowly: redraw once a minute.
        if s.scenePalette == .timeOfDay {
            let minute = Calendar.current.component(.minute, from: Date())
            if minute != colorMinute { colorMinute = minute; needsDraw = true }
        }
        if needsDraw {
            dirty = false
            draw()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = SceneRenderer.queue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        SceneRenderer.encode(params(), into: encoder)
        encoder.endEncoding()
        buffer.present(drawable)
        buffer.commit()
    }

    private func params() -> SceneRenderer.Params {
        let s = settings
        let look = fixedLook ?? MainActor.assumeIsolated { motion.current }
        // How far the viewpoint can travel: head tracking gets the biggest range for the full illusion.
        let reach = Float(0.5 + s.intensity * 1.3) * (s.motionSource == .head ? 1.35 : 1.0)
        return SceneRenderer.Params(shape: s.sceneShape, colors: s.sceneColors(), effect: s.sceneEffect,
                                    look: look, reach: reach, aspect: Float(bounds.width / max(bounds.height, 1)),
                                    time: motionPaused ? 0 : Float(Date().timeIntervalSince(start)))
    }
}

/// The scene inside SwiftUI (the live preview on the Wallpaper and Motion pages).
struct TunnelPreview: NSViewRepresentable {
    func makeNSView(context: Context) -> TunnelView { TunnelView(frame: .zero) }
    func updateNSView(_ view: TunnelView, context: Context) {}
}

/// Rendered thumbnails, cached by scene and colours.
@MainActor
enum SceneThumbnails {
    private static var cache: [String: NSImage] = [:]

    static func image(_ shape: SceneShape, _ colors: SceneColors) -> NSImage? {
        let key = "\(shape.rawValue)|\(colors.key)"
        if let hit = cache[key] { return hit }
        if cache.count > 150 { cache.removeAll() }   // colour pickers make many one-off colours
        let params = SceneRenderer.Params(shape: shape, colors: colors, look: CGPoint(x: 0.55, y: 0.35), aspect: 1.6)
        guard let cg = SceneRenderer.image(params, width: 320, height: 200) else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: 160, height: 100))
        cache[key] = image
        return image
    }
}

/// A small rendered picture of a scene, for the pickers.
struct SceneThumbnail: View {
    @EnvironmentObject var model: AppModel
    var shape: SceneShape? = nil
    var palette: ScenePalette? = nil
    var selected = false

    var body: some View {
        let s = model.settings
        Group {
            if let image = SceneThumbnails.image(shape ?? s.sceneShape, s.sceneColors(palette)) {
                Image(nsImage: image).resizable()
            } else {
                Rectangle().fill(s.sceneColors(palette).surfaceColor)
            }
        }
        .aspectRatio(16 / 10, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(selected ? Theme.glow : Color.white.opacity(0.12), lineWidth: selected ? 2.5 : 1))
        .overlay(alignment: .bottomTrailing) {
            if palette == .timeOfDay || palette == .custom {
                Image(systemName: palette == .timeOfDay ? "sun.horizon.fill" : "paintpalette.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(4)
                    .background(Circle().fill(.black.opacity(0.45)))
                    .padding(5)
            }
        }
        .shadow(color: selected ? Theme.glow.opacity(0.5) : .clear, radius: 10)
    }
}

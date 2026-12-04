import AppKit
import MetalKit

extension Notification.Name {
    static let spatialSettingsChanged = Notification.Name("SpatialSettingsChanged")
}

/// Matches `Uniforms` in the shader: six float2 then eight floats = 80 bytes.
private struct Uniforms {
    var offset: SIMD2<Float> = .zero      // parallax shift in image UV per unit of depth
    var uvScale: SIMD2<Float> = .one      // visible part of the image
    var uvOrigin: SIMD2<Float> = .zero
    var clockOffset: SIMD2<Float> = .zero // clock shift in view UV
    var tilt: SIMD2<Float> = .zero        // perspective tilt of the whole scene
    var texel: SIMD2<Float> = .zero       // image UV per screen pixel, for stretch detection
    var focus: Float = 0.5
    var clockDepth: Float = 0.55
    var clockOn: Float = 1
    var steps: Float = 32
    var dolly: Float = 0                  // depth-aware push-in: near grows faster than far
    var useBack: Float = 1
    var pad0: Float = 0
    var pad1: Float = 0
}

private let shaderSource = """
#include <metal_stdlib>
using namespace metal;

struct VOut { float4 pos [[position]]; float2 uv; };
struct Uniforms {
    float2 offset; float2 uvScale; float2 uvOrigin; float2 clockOffset; float2 tilt; float2 texel;
    float focus; float clockDepth; float clockOn; float steps; float dolly; float useBack; float pad0; float pad1;
};

vertex VOut vmain(uint vid [[vertex_id]]) {
    float2 p = float2((vid << 1) & 2, vid & 2);   // full-screen triangle
    VOut o;
    o.pos = float4(p * 2.0 - 1.0, 0.0, 1.0);
    o.uv = float2(p.x, 1.0 - p.y);
    return o;
}

// March from the nearest depth to the farthest; stop at the first surface the ray meets.
static float march(texture2d<float> depth, sampler s, float2 base, float2 D, float focus, int n, thread float2 &p) {
    float h = 1.0;
    p = base + D * (h - focus);
    float lastDiff = depth.sample(s, p, level(0)).r - h;
    if (lastDiff >= 0.0) return h;
    float lastH = h;
    for (int i = 1; i <= n; i++) {
        h = 1.0 - float(i) / float(n);
        p = base + D * (h - focus);
        float diff = depth.sample(s, p, level(0)).r - h;
        if (diff >= 0.0) {
            float t = lastDiff / (lastDiff - diff);
            h = mix(lastH, h, t);
            p = base + D * (h - focus);
            return h;
        }
        lastH = h; lastDiff = diff;
    }
    return h;
}

fragment float4 fmain(VOut in [[stage_in]],
                      texture2d<float> color [[texture(0)]],
                      texture2d<float> depth [[texture(1)]],
                      texture2d<float> clock [[texture(2)]],
                      texture2d<float> backColor [[texture(3)]],
                      texture2d<float> backDepth [[texture(4)]],
                      constant Uniforms& u [[buffer(0)]]) {
    constexpr sampler s(filter::linear, address::clamp_to_edge);

    // Slight perspective tilt of the whole scene.
    float2 c = in.uv - 0.5;
    float2 uv = c / (1.0 + dot(u.tilt, c)) + 0.5;

    float2 base = u.uvOrigin + uv * u.uvScale;
    float2 center = u.uvOrigin + 0.5 * u.uvScale;
    float2 D = u.offset - u.dolly * (base - center);
    int n = max(int(u.steps), 2);

    float2 p;
    float h = march(depth, s, base, D, u.focus, n, p);
    float3 col = color.sample(s, p, level(0)).rgb;

    // Where depth falls away steeply along the direction of motion, the front layer gets
    // stretched across a gap (J = how much photo each screen pixel covers: 1/(1 - grad.D)).
    // Show the background layer there instead. Computed per pixel so edges stay smooth.
    float frontW = 1.0;
    float dLen = length(D);
    if (u.useBack > 0.5 && dLen > 1e-5) {
        float2 dt = 1.0 / float2(depth.get_width(), depth.get_height());
        float2 e = (D / dLen) * 1.5 * dt;
        float slope = (depth.sample(s, p + e, level(0)).r - depth.sample(s, p - e, level(0)).r) / (2.0 * length(e));
        float gD = slope * dLen;
        float J = gD < 1.0 ? 1.0 / (1.0 - gD) : 1.0;
        frontW = smoothstep(0.1, 0.3, J);
    }
    if (frontW < 0.999) {
        float2 pb;
        float hb = march(backDepth, s, base, D, u.focus, n, pb);
        float3 bc = backColor.sample(s, pb, level(0)).rgb;
        col = mix(bc, col, frontW);
        h = mix(hb, h, frontW);
    }

    if (u.clockOn > 0.5) {
        float4 k = clock.sample(s, uv + u.clockOffset, level(0));            // premultiplied
        float behind = smoothstep(u.clockDepth + 0.03, u.clockDepth - 0.03, h); // 1 where the scene is behind the clock
        col = col * (1.0 - k.a * behind) + k.rgb * behind;
    }
    return float4(col, 1.0);
}
"""

/// Renders a photo + depth map as a live 3D scene that responds to the pointer, head or drift.
final class SpatialView: MTKView {
    var layers: SpatialLayers? {
        didSet {
            guard layers?.id != oldValue?.id else { return }
            loadTextures()
        }
    }

    private static let sharedDevice = MTLCreateSystemDefaultDevice()!
    private static let pipeline: MTLRenderPipelineState = {
        let device = sharedDevice
        let library = try! device.makeLibrary(source: shaderSource, options: nil)
        let desc = MTLRenderPipelineDescriptor()
        desc.vertexFunction = library.makeFunction(name: "vmain")
        desc.fragmentFunction = library.makeFunction(name: "fmain")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        return try! device.makeRenderPipelineState(descriptor: desc)
    }()

    private let queue: MTLCommandQueue
    private let loader: MTKTextureLoader
    private var colorTex: MTLTexture?
    private var depthTex: MTLTexture?
    private var backColorTex: MTLTexture?
    private var backDepthTex: MTLTexture?
    private var clockTex: MTLTexture?

    private var link: CADisplayLink?
    private var current = CGPoint.zero
    private var lastMouse = CGPoint(x: -1, y: -1)
    private var lastMouseMove = Date()
    private let start = Date()
    private var clockKey = ""
    private var dirty = true
    /// Set by snapshot() so test renders are deterministic.
    private var frozenTime: Double?

    private let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("jmm")
        f.amSymbol = ""
        f.pmSymbol = ""
        return f
    }()

    private let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return f
    }()

    override init(frame frameRect: CGRect, device: MTLDevice?) {
        let device = Self.sharedDevice
        queue = device.makeCommandQueue()!
        loader = MTKTextureLoader(device: device)
        super.init(frame: frameRect, device: device)
        isPaused = true
        enableSetNeedsDisplay = false
        colorPixelFormat = .bgra8Unorm
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        (layer as? CAMetalLayer)?.colorspace = CGColorSpace(name: CGColorSpace.sRGB)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged),
                                               name: .spatialSettingsChanged, object: nil)
    }

    convenience init(frame: CGRect) { self.init(frame: frame, device: nil) }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    deinit { NotificationCenter.default.removeObserver(self) }

    private struct Env { var settings: WallpaperSettings; var paused: Bool }
    private var env: Env {
        MainActor.assumeIsolated { Env(settings: AppModel.shared.settings, paused: AppModel.shared.animationPaused) }
    }

    @objc private func settingsChanged() {
        clockKey = ""
        dirty = true
        applyFrameRate()
    }

    private func applyFrameRate() {
        let fps = Float(env.settings.frameRate)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: min(fps, 15), maximum: fps, preferred: fps)
    }

    private func loadTextures() {
        guard let layers else {
            colorTex = nil; depthTex = nil; backColorTex = nil; backDepthTex = nil
            return
        }
        colorTex = Self.texture(from: layers.original, gray: false)
        depthTex = Self.texture(from: layers.depth, gray: true)
        backColorTex = Self.texture(from: layers.backColor, gray: false)
        backDepthTex = Self.texture(from: layers.backDepth, gray: true)
        if colorTex == nil || depthTex == nil {
            NSLog("VANTA Spatial: could not upload textures for %dx%d photo", layers.original.width, layers.original.height)
        }
        dirty = true
    }

    /// Uploads a CGImage by drawing it into 8-bit pixels and copying them straight into a texture.
    /// MTKTextureLoader fails on very large photos (about 6000 px and up), which left the wallpaper black.
    static func texture(from image: CGImage, gray: Bool) -> MTLTexture? {
        let w = image.width, h = image.height
        let maxSide = sharedDevice.supportsFamily(.apple3) ? 16384 : 8192
        guard w > 0, h > 0, w <= maxSide, h <= maxSide else { return nil }
        let bpp = gray ? 1 : 4
        let space = gray ? CGColorSpaceCreateDeviceGray() : (CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB())
        let info = gray ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * bpp,
                                  space: space, bitmapInfo: info), let data = ctx.data else { return nil }
        ctx.interpolationQuality = .none
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: gray ? .r8Unorm : .rgba8Unorm,
                                                            width: w, height: h, mipmapped: false)
        desc.usage = .shaderRead
        desc.storageMode = .shared
        guard let tex = sharedDevice.makeTexture(descriptor: desc) else { return nil }
        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: w * bpp)
        return tex
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        guard window != nil else { return }
        let l = displayLink(target: self, selector: #selector(tick))
        l.add(to: .main, forMode: .common)
        link = l
        applyFrameRate()
        dirty = true
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        clockKey = ""
        dirty = true
    }

    // MARK: - Motion

    private func driftPoint(_ t: Double) -> CGPoint {
        CGPoint(x: sin(t * 0.25) * 0.6, y: sin(t * 0.17 + 1.3) * 0.4)
    }

    private func motionTarget(_ s: WallpaperSettings, now: Date, viewRect: CGRect) -> CGPoint {
        let t = now.timeIntervalSince(start)
        switch s.motionSource {
        case .drift:
            return driftPoint(t)
        case .head:
            return HeadTracker.shared.latest(maxAge: 1.5) ?? CGPoint(x: driftPoint(t).x * 0.4, y: driftPoint(t).y * 0.4)
        case .pointer:
            let mouse = NSEvent.mouseLocation
            if mouse != lastMouse {
                lastMouse = mouse
                lastMouseMove = now
            }
            var target = CGPoint(x: clamp((mouse.x - viewRect.midX) / (viewRect.width / 2)),
                                 y: clamp((mouse.y - viewRect.midY) / (viewRect.height / 2)))
            let idle = now.timeIntervalSince(lastMouseMove)
            if s.idleMotion && idle > 4 {
                let blend = CGFloat(min(1, (idle - 4) / 4))
                let drift = driftPoint(t)
                target = CGPoint(x: target.x * (1 - blend) + drift.x * blend,
                                 y: target.y * (1 - blend) + drift.y * blend)
            }
            return target
        }
    }

    @objc private func tick() {
        guard let window, layers != nil, bounds.width > 0 else { return }
        if !window.occlusionState.contains(.visible) { return }

        let e = env
        var needsDraw = dirty
        if !e.paused {
            let rect = window.convertToScreen(convert(bounds, to: nil))
            let target = motionTarget(e.settings, now: Date(), viewRect: rect)
            let ease: CGFloat = e.settings.motionSource == .head ? 0.12 : 0.07
            let next = CGPoint(x: current.x + (target.x - current.x) * ease,
                               y: current.y + (target.y - current.y) * ease)
            if abs(next.x - current.x) > 0.0002 || abs(next.y - current.y) > 0.0002 { needsDraw = true }
            current = next
            if e.settings.breathing { needsDraw = true }
        }
        if e.settings.showClock && updateClockTextureIfNeeded() { needsDraw = true }
        if needsDraw {
            dirty = false
            draw()
        }
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable,
              let buffer = queue.makeCommandBuffer() else { return }
        guard encode(into: buffer, pass: pass, viewSize: bounds.size, pixelSize: drawableSize) else { return }
        buffer.present(drawable)
        buffer.commit()
    }

    private func encode(into buffer: MTLCommandBuffer, pass: MTLRenderPassDescriptor, viewSize: CGSize, pixelSize: CGSize) -> Bool {
        guard let layers, let colorTex, let depthTex, viewSize.width > 0, viewSize.height > 0,
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return false }

        let e = env
        let s = e.settings
        let I = Float(s.intensity)
        let viewAspect = Float(viewSize.width / viewSize.height)
        let imageAspect = Float(layers.size.width / layers.size.height)
        let t = frozenTime ?? Date().timeIntervalSince(start)

        // Parallax strength as a fraction of view width, for a full 0→1 depth difference.
        let a = 0.07 * I
        let px = Float(current.x), py = Float(current.y)
        let offsetView = SIMD2<Float>(px * a, -py * a * 0.6 * viewAspect)

        // Zoom & tilt: push in as the view moves off-centre, and turn the scene slightly toward it.
        let motion = min(1, (px * px + py * py).squareRoot())
        let dollyMove: Float = s.zoomTilt ? 0.025 * I : 0
        let dollyBreath: Float = s.breathing ? 0.012 * I : 0
        let breath = e.paused ? 0 : Float(0.5 - 0.5 * cos(t * 2 * .pi / 9))
        let dolly = dollyMove * motion + dollyBreath * breath
        let tiltMax: Float = s.zoomTilt ? 0.04 * I : 0
        let tilt = SIMD2<Float>(-px, py) * tiltMax

        // Aspect-fill, then zoom in just enough that nothing ever reveals the photo's edge.
        var scale = imageAspect > viewAspect ? SIMD2<Float>(viewAspect / imageAspect, 1) : SIMD2<Float>(1, imageAspect / viewAspect)
        let focus = Float(s.focus)
        let half = max(focus, 1 - focus)
        let dollyMax = dollyMove + dollyBreath
        let mx = half * a + half * dollyMax * 0.5 + 0.6 * tiltMax
        let my = half * a * 0.6 * viewAspect + half * dollyMax * 0.5 + 0.6 * tiltMax
        let m = min(1, (1 / (1 + 2 * mx * 1.05)) / scale.x, (1 / (1 + 2 * my * 1.05)) / scale.y)
        scale *= m

        var u = Uniforms()
        u.uvScale = scale
        u.uvOrigin = (SIMD2<Float>(1, 1) - scale) / 2
        u.offset = offsetView * scale
        u.tilt = tilt
        u.texel = SIMD2<Float>(scale.x / Float(pixelSize.width), scale.y / Float(pixelSize.height))
        u.focus = focus
        u.dolly = dolly
        u.useBack = backColorTex != nil && backDepthTex != nil ? 1 : 0
        u.clockDepth = max(0.05, min(0.95, layers.clockDepth + Float(s.clockDepthBias)))
        u.clockOn = (s.showClock && clockTex != nil) ? 1 : 0
        u.clockOffset = offsetView * (u.clockDepth - u.focus)
        let travelPx = (simd_length(offsetView) + dolly * 0.5) * Float(pixelSize.width)
        u.steps = min(96, max(12, travelPx / 1.5))

        encoder.setRenderPipelineState(Self.pipeline)
        encoder.setFragmentTexture(colorTex, index: 0)
        encoder.setFragmentTexture(depthTex, index: 1)
        encoder.setFragmentTexture(clockTex ?? colorTex, index: 2)
        encoder.setFragmentTexture(backColorTex ?? colorTex, index: 3)
        encoder.setFragmentTexture(backDepthTex ?? depthTex, index: 4)
        encoder.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return true
    }

    /// Renders one frame offscreen at a fixed pointer position (used by the --render debug flag).
    func snapshot(size: CGSize, pointer: CGPoint, time: Double = 0) -> CGImage? {
        current = pointer
        frozenTime = time
        defer { frozenTime = nil }
        let w = Int(size.width), h = Int(size.height)
        if env.settings.showClock { clockKey = ""; _ = updateClockTextureIfNeeded(pixelSize: size) }
        let desc = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        desc.usage = [.renderTarget, .shaderRead]
        desc.storageMode = .shared
        guard let target = Self.sharedDevice.makeTexture(descriptor: desc), let buffer = queue.makeCommandBuffer() else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        guard encode(into: buffer, pass: pass, viewSize: size, pixelSize: size) else { return nil }
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        target.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        return bytes.withUnsafeMutableBytes { ptr in
            CGContext(data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info)?.makeImage()
        }
    }

    // MARK: - Clock

    /// Redraws the clock texture when the minute, size or settings change.
    private func updateClockTextureIfNeeded(pixelSize: CGSize? = nil) -> Bool {
        let s = env.settings
        let now = Date()
        let time = timeFormatter.string(from: now).trimmingCharacters(in: .whitespaces)
        let date = dateFormatter.string(from: now)
        let size = pixelSize ?? drawableSize
        guard size.width > 0, size.height > 0 else { return false }
        let key = "\(time)|\(date)|\(size)|\(s.clockScale)|\(s.clockPosition)"
        guard key != clockKey else { return false }
        clockKey = key

        let w = Int(size.width), h = Int(size.height)
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)

        let H = CGFloat(h)
        let fontSize = H * 0.17 * CGFloat(s.clockScale)
        let dateSize = max(11, fontSize * 0.16)
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.25)
        shadow.shadowBlurRadius = fontSize * 0.08
        let color = NSColor.white.withAlphaComponent(0.94)
        let timeFont: NSFont = {
            let base = NSFont.systemFont(ofSize: fontSize, weight: .bold)
            guard let d = base.fontDescriptor.withDesign(.rounded) else { return base }
            return NSFont(descriptor: d, size: fontSize) ?? base
        }()

        let topInset = H * (0.08 + 0.5 * CGFloat(s.clockPosition))
        let dateHeight = dateSize * 1.4
        let timeHeight = fontSize * 1.15
        let dateRect = CGRect(x: 0, y: H - topInset - dateHeight, width: CGFloat(w), height: dateHeight)
        let timeRect = CGRect(x: 0, y: dateRect.minY - timeHeight, width: CGFloat(w), height: timeHeight)
        (date as NSString).draw(in: dateRect, withAttributes: [
            .font: NSFont.systemFont(ofSize: dateSize, weight: .semibold),
            .foregroundColor: color, .paragraphStyle: para, .shadow: shadow])
        (time as NSString).draw(in: timeRect, withAttributes: [
            .font: timeFont, .foregroundColor: color, .paragraphStyle: para, .shadow: shadow])

        NSGraphicsContext.restoreGraphicsState()
        guard let image = ctx.makeImage() else { return false }
        clockTex = try? loader.newTexture(cgImage: image, options: [.SRGB: false, .origin: MTKTextureLoader.Origin.topLeft])
        return true
    }

    private func clamp(_ v: CGFloat) -> CGFloat { max(-1, min(1, v)) }
}

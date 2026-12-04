import AVFoundation
import CoreImage
import CoreML
import Foundation
import ImageIO
import UniformTypeIdentifiers
import Vision

enum DepthSource: String, Codable {
    case model, camera
    var label: String { self == .camera ? "iPhone camera depth + AI" : "AI estimate" }
}

/// A photo, its per-pixel depth (1 = nearest, 0 = farthest), and a background-only
/// layer used to fill in what nearer things uncover when they move.
struct SpatialLayers: @unchecked Sendable {
    let id = UUID()
    /// The photo, upright and size-capped.
    let original: CGImage
    /// 8-bit greyscale depth map, edge-aligned to the photo.
    let depth: CGImage
    /// The scene with foreground objects removed and filled from their surroundings.
    let backColor: CGImage
    let backDepth: CGImage
    /// Depth of the plane the clock sits on: between the subject and the background.
    let clockDepth: Float
    let depthSource: DepthSource

    var size: CGSize { CGSize(width: original.width, height: original.height) }
}

enum LayerError: LocalizedError {
    case unreadable
    case modelMissing

    var errorDescription: String? {
        switch self {
        case .unreadable: return "That file couldn't be read as an image."
        case .modelMissing: return "The depth model is missing from the app bundle. Rebuild with scripts/build-app.sh."
        }
    }
}

enum LayerExtractor {
    private static let maxLongEdge: CGFloat = 6144
    /// Resolution of the refined depth map.
    private static let depthLongEdge: CGFloat = 1536
    private static let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!

    static func extract(from url: URL) throws -> SpatialLayers {
        guard var image = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
            throw LayerError.unreadable
        }
        image = image.transformed(by: .init(translationX: -image.extent.minX, y: -image.extent.minY))
        let longEdge = max(image.extent.width, image.extent.height)
        if longEdge > maxLongEdge {
            let s = maxLongEdge / longEdge
            image = image.transformed(by: .init(scaleX: s, y: s))
        }
        let extent = image.extent.integral
        image = image.cropped(to: extent)

        let context = CIContext(options: [.workingColorSpace: sRGB, .outputColorSpace: sRGB])
        let rawContext = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        guard let original = context.createCGImage(image, from: extent, format: .RGBA8, colorSpace: sRGB) else {
            throw LayerError.unreadable
        }

        // Working size for the depth map.
        let ds = min(1, depthLongEdge / max(extent.width, extent.height))
        let w = max(1, Int((extent.width * ds).rounded()))
        let h = max(1, Int((extent.height * ds).rounded()))

        // 1. Raw depth from the neural network (low resolution, soft edges),
        //    blended with real camera depth when the photo carries it (iPhone Portrait etc.).
        var raw = try estimateDepth(image: image, extent: extent, width: w, height: h, context: rawContext)
        var source = DepthSource.model
        if let camera = embeddedDepth(url: url, extent: extent, width: w, height: h, context: rawContext) {
            for i in raw.indices { raw[i] = 0.55 * raw[i] + 0.45 * camera[i] }
            normalize(&raw)
            source = .camera
        }

        // 2. Snap depth edges to the photo's edges with a guided filter.
        let rgba = render(image, width: w, height: h, extent: extent, context: context, format: .RGBAf, channels: 4)
        var guide = [Float](repeating: 0, count: w * h)
        for i in 0..<(w * h) {
            guide[i] = 0.299 * rgba[i * 4] + 0.587 * rgba[i * 4 + 1] + 0.114 * rgba[i * 4 + 2]
        }
        var depth = GuidedFilter.apply(guide: guide, input: raw, width: w, height: h,
                                       radius: max(2, w / 160), eps: 2e-4)
        depth = GuidedFilter.apply(guide: guide, input: depth, width: w, height: h,
                                   radius: max(1, w / 400), eps: 1e-4)
        normalize(&depth)

        // 3. Put the clock between the main subject and what's behind it.
        let clockDepth = clockPlane(image: image, original: original, depth: depth,
                                    width: w, height: h, extent: extent, context: rawContext)

        // 4. Background-only layer for filling in behind moving foreground.
        let back = BackLayer.build(rgba: rgba, depth: depth, width: w, height: h)

        return SpatialLayers(original: original,
                             depth: makeGrayImage(depth, width: w, height: h),
                             backColor: makeColorImage(back.color, width: w, height: h),
                             backDepth: makeGrayImage(back.depth, width: w, height: h),
                             clockDepth: clockDepth, depthSource: source)
    }

    // MARK: - Camera depth

    /// Disparity stored in the photo by the camera (dual/TrueDepth/LiDAR), upright and normalised.
    private static func embeddedDepth(url: URL, extent: CGRect, width: Int, height: Int, context: CIContext) -> [Float]? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        for type in [kCGImageAuxiliaryDataTypeDisparity, kCGImageAuxiliaryDataTypeDepth] {
            guard let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(src, 0, type) as? [AnyHashable: Any],
                  var data = try? AVDepthData(fromDictionaryRepresentation: info) else { continue }
            data = data.converting(toDepthDataType: kCVPixelFormatType_DisparityFloat32)
            let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any]
            if let raw = props?[kCGImagePropertyOrientation] as? UInt32,
               let orientation = CGImagePropertyOrientation(rawValue: raw) {
                data = data.applyingExifOrientation(orientation)
            }
            var ci = CIImage(cvPixelBuffer: data.depthDataMap, options: [.colorSpace: NSNull()])
            ci = ci.transformed(by: .init(translationX: -ci.extent.minX, y: -ci.extent.minY))
            var values = render(ci, width: width, height: height, extent: ci.extent, context: context, format: .Rf, channels: 1)
            for i in values.indices where !values[i].isFinite { values[i] = 0 }
            normalize(&values)
            return values
        }
        return nil
    }

    // MARK: - Depth network

    private static let model: MLModel? = {
        let name = "DepthAnythingV2SmallF16"
        var candidates = [Bundle.main.url(forResource: name, withExtension: "mlmodelc")]
        // Running unbundled (swift run): look in ./Models.
        candidates.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("Models/\(name).mlmodelc"))
        guard let url = candidates.compactMap({ $0 }).first(where: { FileManager.default.fileExists(atPath: $0.path) })
        else { return nil }
        let config = MLModelConfiguration()
        config.computeUnits = .all
        return try? MLModel(contentsOf: url, configuration: config)
    }()

    /// Runs Depth Anything V2. Returns inverse depth (bigger = closer) at width x height.
    private static func estimateDepth(image: CIImage, extent: CGRect, width: Int, height: Int, context: CIContext) throws -> [Float] {
        guard let model else { throw LayerError.modelMissing }
        // The model wants a landscape 4:3 input; turn portrait photos sideways and back.
        let portrait = extent.height > extent.width
        var input = portrait ? image.oriented(.right) : image
        input = input.transformed(by: .init(translationX: -input.extent.minX, y: -input.extent.minY))
        guard let cg = context.createCGImage(input, from: input.extent, format: .RGBA8, colorSpace: sRGB) else {
            throw LayerError.unreadable
        }

        let request = VNCoreMLRequest(model: try VNCoreMLModel(for: model))
        request.imageCropAndScaleOption = .scaleFill
        try VNImageRequestHandler(cgImage: cg, options: [:]).perform([request])
        guard let buffer = (request.results?.first as? VNPixelBufferObservation)?.pixelBuffer else {
            throw LayerError.unreadable
        }

        var depth = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: NSNull()])
        if portrait { depth = depth.oriented(.left) }
        depth = depth.transformed(by: .init(translationX: -depth.extent.minX, y: -depth.extent.minY))
        var out = render(depth, width: width, height: height, extent: depth.extent, context: context, format: .Rf, channels: 1)
        normalize(&out)
        return out
    }

    // MARK: - Clock plane

    private static func clockPlane(image: CIImage, original: CGImage, depth: [Float], width: Int, height: Int,
                                   extent: CGRect, context: CIContext) -> Float {
        let fallback: Float = 0.55
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: original, options: [:])
        guard (try? handler.perform([request])) != nil,
              let obs = request.results?.first, !obs.allInstances.isEmpty,
              let buffer = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler)
        else { return fallback }

        let maskCI = CIImage(cvPixelBuffer: buffer, options: [.colorSpace: NSNull()])
        let mask = render(maskCI, width: width, height: height, extent: maskCI.extent, context: context, format: .Rf, channels: 1)
        var fg: [Float] = [], bg: [Float] = []
        for i in stride(from: 0, to: width * height, by: 3) {
            if mask[i] > 0.6 { fg.append(depth[i]) } else if mask[i] < 0.05 { bg.append(depth[i]) }
        }
        guard fg.count > 50, bg.count > 50 else { return fallback }
        fg.sort(); bg.sort()
        // Far edge of the subject vs. the nearer part of the background.
        let subjectBack = fg[Int(Double(fg.count) * 0.2)]
        let backgroundFront = bg[Int(Double(bg.count) * 0.7)]
        return max(0.15, min(0.9, (subjectBack + backgroundFront) / 2))
    }

    // MARK: - Helpers

    private static func render(_ image: CIImage, width: Int, height: Int, extent: CGRect, context: CIContext,
                               format: CIFormat, channels: Int) -> [Float] {
        let scaled = image
            .transformed(by: .init(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: .init(scaleX: CGFloat(width) / extent.width, y: CGFloat(height) / extent.height))
        var buffer = [Float](repeating: 0, count: width * height * channels)
        buffer.withUnsafeMutableBytes { ptr in
            context.render(scaled, toBitmap: ptr.baseAddress!, rowBytes: width * 4 * channels,
                           bounds: CGRect(x: 0, y: 0, width: width, height: height),
                           format: format, colorSpace: format == .Rf ? nil : sRGB)
        }
        return buffer
    }

    /// Stretch to 0...1 using robust percentiles.
    private static func normalize(_ values: inout [Float]) {
        var sample = Swift.stride(from: 0, to: values.count, by: max(1, values.count / 20000)).map { values[$0] }
        sample.sort()
        guard let first = sample.first else { return }
        let lo = sample[Int(Double(sample.count - 1) * 0.01)]
        let hi = sample[Int(Double(sample.count - 1) * 0.995)]
        let range = max(hi - lo, 1e-6)
        _ = first
        for i in values.indices { values[i] = max(0, min(1, (values[i] - lo) / range)) }
    }

    private static func makeColorImage(_ rgba: [Float], width: Int, height: Int) -> CGImage {
        var bytes = rgba.map { UInt8(max(0, min(255, ($0 * 255).rounded()))) }
        for i in 0..<(width * height) { bytes[i * 4 + 3] = 255 }
        let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: sRGB, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        return ctx.makeImage()!
    }

    private static func makeGrayImage(_ values: [Float], width: Int, height: Int) -> CGImage {
        var bytes = values.map { UInt8(max(0, min(255, ($0 * 255).rounded()))) }
        let ctx = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        return ctx.makeImage()!
    }
}

/// He et al. guided filter with a greyscale guide: edge-aware smoothing that
/// pulls the blurry network depth onto the photo's real edges.
enum GuidedFilter {
    static func apply(guide I: [Float], input p: [Float], width w: Int, height h: Int, radius r: Int, eps: Float) -> [Float] {
        let n = w * h
        var Ip = [Float](repeating: 0, count: n), II = [Float](repeating: 0, count: n)
        for i in 0..<n { Ip[i] = I[i] * p[i]; II[i] = I[i] * I[i] }
        let mI = box(I, w, h, r), mp = box(p, w, h, r), mIp = box(Ip, w, h, r), mII = box(II, w, h, r)
        var a = [Float](repeating: 0, count: n), b = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let varI = mII[i] - mI[i] * mI[i]
            let cov = mIp[i] - mI[i] * mp[i]
            a[i] = cov / (varI + eps)
            b[i] = mp[i] - a[i] * mI[i]
        }
        let ma = box(a, w, h, r), mb = box(b, w, h, r)
        var q = [Float](repeating: 0, count: n)
        for i in 0..<n { q[i] = ma[i] * I[i] + mb[i] }
        return q
    }

    /// Mean over a (2r+1)^2 window using an integral image.
    static func box(_ src: [Float], _ w: Int, _ h: Int, _ r: Int) -> [Float] {
        let sw = w + 1
        var integral = [Double](repeating: 0, count: sw * (h + 1))
        for y in 0..<h {
            var row = 0.0
            for x in 0..<w {
                row += Double(src[y * w + x])
                integral[(y + 1) * sw + x + 1] = integral[y * sw + x + 1] + row
            }
        }
        var out = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            let y0 = max(0, y - r), y1 = min(h, y + r + 1)
            for x in 0..<w {
                let x0 = max(0, x - r), x1 = min(w, x + r + 1)
                let sum = integral[y1 * sw + x1] - integral[y0 * sw + x1] - integral[y1 * sw + x0] + integral[y0 * sw + x0]
                out[y * w + x] = Float(sum / Double((y1 - y0) * (x1 - x0)))
            }
        }
        return out
    }
}

/// Builds the "what's behind" layer: anything noticeably nearer than its surroundings is
/// removed and filled in from the background around it (colour and depth).
enum BackLayer {
    static func build(rgba: [Float], depth: [Float], width w: Int, height h: Int) -> (color: [Float], depth: [Float]) {
        let n = w * h
        // How far foreground can slide: anything this close to an edge may be uncovered.
        let r = max(4, Int(Float(max(w, h)) * 0.05))
        let localFar = GuidedFilter.box(ExtremeFilter.apply(depth, w, h, radius: r, max: false), w, h, max(1, r / 2))

        var hole = [Float](repeating: 0, count: n)
        for i in 0..<n where depth[i] > localFar[i] + 0.08 { hole[i] = 1 }
        // Grow the hole a little so foreground edge colours don't bleed into the fill.
        hole = ExtremeFilter.apply(hole, w, h, radius: max(2, w / 500), max: true)

        // 1. Work out how far away the hidden background is at each hole pixel by looking
        //    outward for the farthest visible surface (sky above, heath beside, etc.).
        var target = [Float](repeating: 0, count: n)
        var found = [Float](repeating: 0, count: n)
        directionalDepth(depth: depth, hole: hole, width: w, height: h, maxDistance: r * 3, target: &target, found: &found)
        let backDepthField = PushPull.fill(target, channels: 1, weight: found, width: w, height: h)

        // 2. Only visible pixels at (or beyond) that background depth may donate colour, so
        //    near objects never smear into the fill, but a receding ground plane still can.
        var weight = [Float](repeating: 0, count: n)
        for i in 0..<n where hole[i] < 0.5 && depth[i] <= backDepthField[i] + 0.12 { weight[i] = 1 }
        var color = PushPull.fill(rgba, channels: 4, weight: weight, width: w, height: h)
        var back = PushPull.fill(depth, channels: 1, weight: weight, width: w, height: h)

        // 3. Where there's background directly to the left/right, continue it sideways instead:
        //    horizons, ground and walls carry on level behind people.
        horizontalFill(rgba: rgba, depth: depth, hole: hole, width: w, height: h, maxDistance: r * 3,
                       field: backDepthField, color: &color)

        // Soften streaks inside the fill.
        let blurR = max(2, w / 300)
        var blurred = [[Float]]()
        for ch in 0..<4 {
            blurred.append(GuidedFilter.box((0..<n).map { color[$0 * 4 + ch] }, w, h, blurR))
        }
        // Outside the hole the back layer is just the photo.
        for i in 0..<n {
            if hole[i] < 0.5 {
                for ch in 0..<4 { color[i * 4 + ch] = rgba[i * 4 + ch] }
                back[i] = depth[i]
            } else {
                for ch in 0..<4 { color[i * 4 + ch] = blurred[ch][i] }
                back[i] = min(back[i], depth[i])
            }
        }
        return (color, back)
    }

    /// Copies the nearest background-depth pixel from the left and/or right into each hole pixel.
    private static func horizontalFill(rgba: [Float], depth: [Float], hole: [Float], width w: Int, height h: Int,
                                       maxDistance: Int, field: [Float], color: inout [Float]) {
        for y in 0..<h {
            let row = y * w
            for x in 0..<w where hole[row + x] > 0.5 {
                let limit = field[row + x] + 0.12
                var sum: (Float, Float, Float) = (0, 0, 0), wsum: Float = 0
                for dir in [-1, 1] {
                    var px = x
                    for k in 1...maxDistance {
                        px += dir
                        if px < 0 || px >= w { break }
                        let j = row + px
                        if hole[j] < 0.5 {
                            if depth[j] <= limit {
                                let wgt = 1 / Float(k)
                                sum.0 += rgba[j * 4] * wgt; sum.1 += rgba[j * 4 + 1] * wgt; sum.2 += rgba[j * 4 + 2] * wgt
                                wsum += wgt
                            }
                            break
                        }
                    }
                }
                if wsum > 0 {
                    let i = row + x
                    color[i * 4] = sum.0 / wsum; color[i * 4 + 1] = sum.1 / wsum; color[i * 4 + 2] = sum.2 / wsum
                }
            }
        }
    }

    /// For each hidden pixel, look outward in 8 directions for visible pixels and record the
    /// distance-weighted depth of the farthest ones (within a small tolerance).
    private static func directionalDepth(depth: [Float], hole: [Float], width w: Int, height h: Int,
                                         maxDistance: Int, target: inout [Float], found: inout [Float]) {
        // Third value is a distance penalty: side-by-side surfaces are usually the true
        // background at that height, so horizontal neighbours count more than vertical ones.
        let dirs: [(Int, Int, Float)] = [(1, 0, 0.7), (-1, 0, 0.7), (0, 1, 1.3), (0, -1, 1.3),
                                          (1, 1, 1.414), (1, -1, 1.414), (-1, 1, 1.414), (-1, -1, 1.414)]
        depth.withUnsafeBufferPointer { dep in
        hole.withUnsafeBufferPointer { hol in
            var candDepth = [Float](repeating: 0, count: 8)
            var candDist = [Float](repeating: 0, count: 8)
            for y in 0..<h {
                for x in 0..<w where hol[y * w + x] > 0.5 {
                    var count = 0
                    for (dx, dy, len) in dirs {
                        var px = x, py = y
                        for k in 1...maxDistance {
                            px += dx; py += dy
                            if px < 0 || py < 0 || px >= w || py >= h { break }
                            let j = py * w + px
                            if hol[j] < 0.5 {
                                candDepth[count] = dep[j]; candDist[count] = Float(k) * len
                                count += 1
                                break
                            }
                        }
                    }
                    guard count > 0 else { continue }
                    var minDepth: Float = 2
                    for c in 0..<count { minDepth = min(minDepth, candDepth[c]) }
                    var sum: Float = 0, wsum: Float = 0
                    for c in 0..<count where candDepth[c] <= minDepth + 0.15 {
                        let wgt = 1 / (candDist[c] * candDist[c])
                        sum += candDepth[c] * wgt
                        wsum += wgt
                    }
                    target[y * w + x] = sum / wsum
                    found[y * w + x] = 1
                }
            }
        }
        }
    }
}

/// Running min/max over a (2r+1)^2 square, O(n) per pass (van Herk / Gil-Werman).
enum ExtremeFilter {
    static func apply(_ src: [Float], _ w: Int, _ h: Int, radius r: Int, max isMax: Bool) -> [Float] {
        var tmp = [Float](repeating: 0, count: w * h)
        var line = [Float](repeating: 0, count: max(w, h))
        for y in 0..<h {
            for x in 0..<w { line[x] = src[y * w + x] }
            let out = run(Array(line[0..<w]), r, isMax)
            for x in 0..<w { tmp[y * w + x] = out[x] }
        }
        var result = tmp
        for x in 0..<w {
            for y in 0..<h { line[y] = tmp[y * w + x] }
            let out = run(Array(line[0..<h]), r, isMax)
            for y in 0..<h { result[y * w + x] = out[y] }
        }
        return result
    }

    private static func run(_ a: [Float], _ r: Int, _ isMax: Bool) -> [Float] {
        let n = a.count, k = 2 * r + 1
        let length = ((n + 2 * r + k - 1) / k) * k
        var p = [Float](repeating: isMax ? -.infinity : .infinity, count: length)
        for i in 0..<n { p[i + r] = a[i] }
        var g = p, hh = p
        if isMax {
            for i in 1..<length where i % k != 0 { g[i] = Swift.max(g[i - 1], p[i]) }
            for i in stride(from: length - 2, through: 0, by: -1) where (i + 1) % k != 0 { hh[i] = Swift.max(hh[i + 1], p[i]) }
        } else {
            for i in 1..<length where i % k != 0 { g[i] = Swift.min(g[i - 1], p[i]) }
            for i in stride(from: length - 2, through: 0, by: -1) where (i + 1) % k != 0 { hh[i] = Swift.min(hh[i + 1], p[i]) }
        }
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n { out[i] = isMax ? Swift.max(hh[i], g[i + 2 * r]) : Swift.min(hh[i], g[i + 2 * r]) }
        return out
    }
}

/// Push-pull hole filling: average known pixels down a pyramid, then blend back up.
enum PushPull {
    static func fill(_ values: [Float], channels c: Int, weight: [Float], width: Int, height: Int) -> [Float] {
        struct Level { var color: [Float]; var weight: [Float]; let w: Int; let h: Int }
        var premul = [Float](repeating: 0, count: width * height * c)
        for i in 0..<(width * height) { for ch in 0..<c { premul[i * c + ch] = values[i * c + ch] * weight[i] } }
        var levels = [Level(color: premul, weight: weight, w: width, h: height)]

        while let top = levels.last, top.w > 1 || top.h > 1 {
            let nw = max(1, (top.w + 1) / 2), nh = max(1, (top.h + 1) / 2)
            var col = [Float](repeating: 0, count: nw * nh * c)
            var wt = [Float](repeating: 0, count: nw * nh)
            for y in 0..<nh {
                for x in 0..<nw {
                    let o = y * nw + x
                    for dy in 0..<2 {
                        for dx in 0..<2 {
                            let j = min(top.h - 1, y * 2 + dy) * top.w + min(top.w - 1, x * 2 + dx)
                            for ch in 0..<c { col[o * c + ch] += top.color[j * c + ch] * 0.25 }
                            wt[o] += top.weight[j] * 0.25
                        }
                    }
                }
            }
            levels.append(Level(color: col, weight: wt, w: nw, h: nh))
        }

        let coarse = levels[levels.count - 1]
        var resolved = [Float](repeating: 0, count: coarse.w * coarse.h * c)
        for i in 0..<(coarse.w * coarse.h) {
            let a = max(coarse.weight[i], 1e-6)
            for ch in 0..<c { resolved[i * c + ch] = coarse.color[i * c + ch] / a }
        }
        var rw = coarse.w, rh = coarse.h
        for li in stride(from: levels.count - 2, through: 0, by: -1) {
            let level = levels[li]
            var next = [Float](repeating: 0, count: level.w * level.h * c)
            for y in 0..<level.h {
                let fy = max(0, min(Float(rh - 1), (Float(y) + 0.5) / 2 - 0.5))
                let y0 = Int(fy), y1 = min(rh - 1, y0 + 1), ty = fy - Float(y0)
                for x in 0..<level.w {
                    let fx = max(0, min(Float(rw - 1), (Float(x) + 0.5) / 2 - 0.5))
                    let x0 = Int(fx), x1 = min(rw - 1, x0 + 1), tx = fx - Float(x0)
                    let i = y * level.w + x
                    let a = level.weight[i]
                    let alpha = min(1, a * 4)
                    for ch in 0..<c {
                        let c00 = resolved[(y0 * rw + x0) * c + ch], c10 = resolved[(y0 * rw + x1) * c + ch]
                        let c01 = resolved[(y1 * rw + x0) * c + ch], c11 = resolved[(y1 * rw + x1) * c + ch]
                        let up = (c00 * (1 - tx) + c10 * tx) * (1 - ty) + (c01 * (1 - tx) + c11 * tx) * ty
                        let own = a > 1e-6 ? level.color[i * c + ch] / a : 0
                        next[i * c + ch] = own * alpha + up * (1 - alpha)
                    }
                }
            }
            resolved = next
            rw = level.w; rh = level.h
        }
        return resolved
    }
}

/// Saves and loads a processed photo.
enum LayerStore {
    private struct Meta: Codable { var clockDepth: Float; var depthSource: DepthSource }

    static func save(_ l: SpatialLayers, to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try ImageIOHelper.write(l.original, to: dir.appendingPathComponent("original.jpg"), type: .jpeg)
        try ImageIOHelper.write(l.depth, to: dir.appendingPathComponent("depth.png"), type: .png)
        try ImageIOHelper.write(l.backColor, to: dir.appendingPathComponent("back.jpg"), type: .jpeg)
        try ImageIOHelper.write(l.backDepth, to: dir.appendingPathComponent("backdepth.png"), type: .png)
        try JSONEncoder().encode(Meta(clockDepth: l.clockDepth, depthSource: l.depthSource))
            .write(to: dir.appendingPathComponent("meta.json"))
    }

    static func isComplete(_ dir: URL) -> Bool {
        FileManager.default.fileExists(atPath: dir.appendingPathComponent("meta.json").path)
    }

    static func load(from dir: URL) -> SpatialLayers? {
        guard let o = ImageIOHelper.read(dir.appendingPathComponent("original.jpg")),
              let d = ImageIOHelper.read(dir.appendingPathComponent("depth.png")),
              let bc = ImageIOHelper.read(dir.appendingPathComponent("back.jpg")),
              let bd = ImageIOHelper.read(dir.appendingPathComponent("backdepth.png")),
              let data = try? Data(contentsOf: dir.appendingPathComponent("meta.json")),
              let meta = try? JSONDecoder().decode(Meta.self, from: data) else { return nil }
        return SpatialLayers(original: o, depth: d, backColor: bc, backDepth: bd,
                             clockDepth: meta.clockDepth, depthSource: meta.depthSource)
    }
}

enum ImageIOHelper {
    static func write(_ image: CGImage, to url: URL, type: UTType, quality: Double = 0.92) throws {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }

    static func read(_ url: URL) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }
}

import AppKit
// Builds a 1024px macOS app icon from Resources/AppIcon-source.png: finds the coloured
// rounded square, trims the white margin and drop shadow, and re-masks it on Apple's icon grid.
let args = CommandLine.arguments
let out = URL(fileURLWithPath: args[1])
let src = NSImage(contentsOfFile: args[2])!
var rect = CGRect(origin: .zero, size: src.size)
let cg = src.cgImage(forProposedRect: &rect, context: nil, hints: nil)!
let w = cg.width, h = cg.height
var px = [UInt8](repeating: 0, count: w * h * 4)
let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
// Bounding box of saturated blue/purple pixels (the tile), ignoring white and grey shadow.
var minX = w, minY = h, maxX = 0, maxY = 0
for y in 0..<h { for x in 0..<w {
    let i = (y * w + x) * 4
    let r = Int(px[i]), b = Int(px[i + 2])
    if b - r > 40 { minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y) }
} }
let tile = CGRect(x: minX, y: h - maxY - 1, width: maxX - minX + 1, height: maxY - minY + 1)
let cropped = cg.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))!
_ = tile
let size = 1024, inner: CGFloat = 824, radius: CGFloat = 185
let o = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let r = CGRect(x: (CGFloat(size) - inner) / 2, y: (CGFloat(size) - inner) / 2 - 10, width: inner, height: inner)
// Soft drop shadow like system icons.
o.saveGState()
o.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: NSColor(white: 0, alpha: 0.35).cgColor)
o.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
o.setFillColor(NSColor(srgbRed: 0.1, green: 0.15, blue: 0.6, alpha: 1).cgColor)
o.fillPath()
o.restoreGState()
o.addPath(CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil))
o.clip()
// Slight overscale so the source's own rounded corners fall outside the mask.
o.draw(cropped, in: r.insetBy(dx: -inner * 0.012, dy: -inner * 0.012))
let rep = NSBitmapImageRep(cgImage: o.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: out)

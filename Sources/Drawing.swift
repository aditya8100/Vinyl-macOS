import AppKit
import CoreImage
import Foundation

// MARK: - Colour

/// `C(0xE8DCC8)` / `C(0xE8DCC8, 0.5)`. Scenes are painted almost entirely
/// from hex swatches, so this earns its brevity.
func C(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
func NS(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
func mix(_ a: CGColor, _ b: CGColor, _ t: CGFloat) -> CGColor {
    let x = a.components ?? [0, 0, 0, 1], y = b.components ?? [0, 0, 0, 1]
    func l(_ i: Int) -> CGFloat { x[i] + (y[i] - x[i]) * t }
    return CGColor(srgbRed: l(0), green: l(1), blue: l(2), alpha: l(3))
}
func withAlpha(_ c: CGColor, _ a: CGFloat) -> CGColor { c.copy(alpha: a) ?? c }

// MARK: - Deterministic randomness (textures must look the same every launch)

struct RNG {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 6364136223846793005 &+ 1442695040888963407 }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
    mutating func range(_ lo: Double, _ hi: Double) -> Double { lo + next() * (hi - lo) }
    mutating func pick<T>(_ xs: [T]) -> T { xs[min(xs.count - 1, Int(next() * Double(xs.count)))] }
}

// MARK: - Geometry

struct Quad {
    var tl, tr, br, bl: CGPoint
    var bounds: CGRect {
        let xs = [tl.x, tr.x, br.x, bl.x], ys = [tl.y, tr.y, br.y, bl.y]
        return CGRect(x: xs.min()!, y: ys.min()!,
                      width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!)
    }
    var path: CGPath {
        let p = CGMutablePath()
        p.move(to: tl); p.addLine(to: tr); p.addLine(to: br); p.addLine(to: bl); p.closeSubpath()
        return p
    }
    func moved(dx: CGFloat, dy: CGFloat) -> Quad {
        Quad(tl: CGPoint(x: tl.x + dx, y: tl.y + dy), tr: CGPoint(x: tr.x + dx, y: tr.y + dy),
             br: CGPoint(x: br.x + dx, y: br.y + dy), bl: CGPoint(x: bl.x + dx, y: bl.y + dy))
    }
    /// Bilinear interpolation: u goes left→right, v goes top→bottom.
    func point(_ u: CGFloat, _ v: CGFloat) -> CGPoint {
        let top = CGPoint(x: tl.x + (tr.x - tl.x) * u, y: tl.y + (tr.y - tl.y) * u)
        let bot = CGPoint(x: bl.x + (br.x - bl.x) * u, y: bl.y + (br.y - bl.y) * u)
        return CGPoint(x: top.x + (bot.x - top.x) * v, y: top.y + (bot.y - top.y) * v)
    }
}

func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
func clamp(_ v: CGFloat, _ lo: CGFloat = 0, _ hi: CGFloat = 1) -> CGFloat { min(max(v, lo), hi) }
func easeOut(_ t: CGFloat) -> CGFloat { 1 - pow(1 - clamp(t), 3) }
func ellipseRect(center: CGPoint, rx: CGFloat, ry: CGFloat) -> CGRect {
    CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2)
}

// MARK: - Contexts
//
// Every context in this app is flipped, so y grows downwards and scene code
// reads the way the picture looks. `drawImage` compensates for the flip,
// which plain `CGContext.draw` would otherwise apply to the image itself.

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func makeContext(pixelWidth: Int, pixelHeight: Int) -> CGContext? {
    guard pixelWidth > 0, pixelHeight > 0,
          let ctx = CGContext(data: nil, width: pixelWidth, height: pixelHeight,
                              bitsPerComponent: 8, bytesPerRow: 0, space: srgb,
                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    ctx.translateBy(x: 0, y: CGFloat(pixelHeight))
    ctx.scaleBy(x: 1, y: -1)
    ctx.interpolationQuality = .high
    ctx.setAllowsAntialiasing(true)
    return ctx
}

/// Renders `body` into an offscreen image. `size` is in points; the context
/// is pre-scaled so drawing code can stay in points.
func renderImage(size: CGSize, scale: CGFloat = 1, _ body: (CGContext) -> Void) -> CGImage? {
    let w = Int((size.width * scale).rounded()), h = Int((size.height * scale).rounded())
    guard let ctx = makeContext(pixelWidth: w, pixelHeight: h) else { return nil }
    ctx.scaleBy(x: scale, y: scale)
    body(ctx)
    return ctx.makeImage()
}

func drawImage(_ ctx: CGContext, _ image: CGImage, in rect: CGRect, alpha: CGFloat = 1) {
    ctx.saveGState()
    if alpha < 1 { ctx.setAlpha(alpha) }
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
    ctx.restoreGState()
}

// MARK: - Fills, gradients, strokes

func fill(_ ctx: CGContext, _ path: CGPath, _ color: CGColor) {
    ctx.saveGState(); ctx.addPath(path); ctx.setFillColor(color); ctx.fillPath(); ctx.restoreGState()
}
func fill(_ ctx: CGContext, _ rect: CGRect, _ color: CGColor) {
    ctx.saveGState(); ctx.setFillColor(color); ctx.fill(rect); ctx.restoreGState()
}
func fillEllipse(_ ctx: CGContext, _ rect: CGRect, _ color: CGColor) {
    fill(ctx, CGPath(ellipseIn: rect, transform: nil), color)
}
func stroke(_ ctx: CGContext, _ path: CGPath, _ color: CGColor, _ width: CGFloat,
            cap: CGLineCap = .round) {
    ctx.saveGState()
    ctx.addPath(path); ctx.setStrokeColor(color); ctx.setLineWidth(width)
    ctx.setLineCap(cap); ctx.setLineJoin(.round); ctx.strokePath()
    ctx.restoreGState()
}
func linePath(_ a: CGPoint, _ b: CGPoint) -> CGPath {
    let p = CGMutablePath(); p.move(to: a); p.addLine(to: b); return p
}
func polyPath(_ pts: [CGPoint]) -> CGPath {
    let p = CGMutablePath()
    guard let first = pts.first else { return p }
    p.move(to: first)
    for q in pts.dropFirst() { p.addLine(to: q) }
    p.closeSubpath()
    return p
}
func rounded(_ r: CGRect, _ radius: CGFloat) -> CGPath {
    CGPath(roundedRect: r, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: srgb, colors: stops.map(\.1) as CFArray,
               locations: stops.map(\.0))!
}
/// Linear gradient clipped to `path`, running from `a` to `b`.
func fillGradient(_ ctx: CGContext, _ path: CGPath, _ stops: [(CGFloat, CGColor)],
                  from a: CGPoint, to b: CGPoint) {
    ctx.saveGState()
    ctx.addPath(path); ctx.clip()
    ctx.drawLinearGradient(gradient(stops), start: a, end: b,
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}
func fillGradient(_ ctx: CGContext, _ rect: CGRect, _ stops: [(CGFloat, CGColor)],
                  vertical: Bool = true) {
    fillGradient(ctx, CGPath(rect: rect, transform: nil), stops,
                 from: CGPoint(x: rect.minX, y: rect.minY),
                 to: vertical ? CGPoint(x: rect.minX, y: rect.maxY)
                              : CGPoint(x: rect.maxX, y: rect.minY))
}
/// Soft radial glow. `squash` flattens it, which is how light pools on a desk.
func glow(_ ctx: CGContext, center: CGPoint, radius: CGFloat,
          _ stops: [(CGFloat, CGColor)], squash: CGFloat = 1,
          blend: CGBlendMode = .normal) {
    ctx.saveGState()
    ctx.setBlendMode(blend)
    ctx.translateBy(x: center.x, y: center.y)
    ctx.scaleBy(x: 1, y: squash)
    ctx.drawRadialGradient(gradient(stops), startCenter: .zero, startRadius: 0,
                           endCenter: .zero, endRadius: radius, options: [])
    ctx.restoreGState()
}
func withClip(_ ctx: CGContext, _ path: CGPath, _ body: () -> Void) {
    ctx.saveGState(); ctx.addPath(path); ctx.clip(); body(); ctx.restoreGState()
}
func withState(_ ctx: CGContext, _ body: () -> Void) {
    ctx.saveGState(); body(); ctx.restoreGState()
}
/// Runs `body` with a drop shadow set. Note the flipped context, so a
/// positive `dy` here means the shadow falls downwards, as you'd expect.
func withShadow(_ ctx: CGContext, dx: CGFloat = 0, dy: CGFloat, blur: CGFloat,
                _ color: CGColor, _ body: () -> Void) {
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: dx, height: -dy), blur: blur, color: color)
    body()
    ctx.restoreGState()
}

// MARK: - Core Image (perspective + blur)

let ciContext = CIContext(options: [.workingColorSpace: srgb, .outputColorSpace: srgb])

func blurred(_ image: CGImage, radius: CGFloat) -> CGImage? {
    guard radius > 0.2 else { return image }
    let ci = CIImage(cgImage: image).clampedToExtent()
    guard let f = CIFilter(name: "CIGaussianBlur", parameters: [
        kCIInputImageKey: ci, kCIInputRadiusKey: radius])?.outputImage else { return image }
    let r = CGRect(x: 0, y: 0, width: image.width, height: image.height)
    return ciContext.createCGImage(f, from: r) ?? image
}

/// Warps a flat image onto a quad — the desk top, a leaning sleeve, a lyric
/// sheet on the table. Quad points are in pixels, y downwards, relative to
/// whatever origin the caller wants back in `rect`.
func perspectiveWarp(_ image: CGImage, to quad: Quad) -> (image: CGImage, rect: CGRect)? {
    let box = quad.bounds.integral
    guard box.width >= 2, box.height >= 2 else { return nil }
    // Core Image works y-upwards from the bottom-left of the output extent.
    func v(_ p: CGPoint) -> CIVector {
        CIVector(x: p.x - box.minX, y: box.height - (p.y - box.minY))
    }
    guard let out = CIFilter(name: "CIPerspectiveTransform", parameters: [
        kCIInputImageKey: CIImage(cgImage: image),
        "inputTopLeft": v(quad.tl), "inputTopRight": v(quad.tr),
        "inputBottomRight": v(quad.br), "inputBottomLeft": v(quad.bl),
    ])?.outputImage,
        let cg = ciContext.createCGImage(out, from: CGRect(x: 0, y: 0, width: box.width, height: box.height))
    else { return nil }
    return (cg, box)
}

// MARK: - Type

func serifFont(_ size: CGFloat, weight: NSFont.Weight = .regular, italic: Bool = false) -> NSFont {
    var desc = NSFont.systemFont(ofSize: size, weight: weight).fontDescriptor
    if let d = desc.withDesign(.serif) { desc = d }
    if italic { desc = desc.withSymbolicTraits(desc.symbolicTraits.union(.italic)) }
    return NSFont(descriptor: desc, size: size) ?? NSFont.systemFont(ofSize: size, weight: weight)
}
func namedFont(_ names: [String], _ size: CGFloat, fallback: NSFont) -> NSFont {
    for n in names { if let f = NSFont(name: n, size: size) { return f } }
    return fallback
}
func displayFont(_ size: CGFloat) -> NSFont {          // track titles, wall lyrics
    serifFont(size, weight: .regular, italic: true)
}
func labelFont(_ size: CGFloat, weight: NSFont.Weight = .medium) -> NSFont {
    NSFont.systemFont(ofSize: size, weight: weight)
}

struct TextStyle {
    var font: NSFont
    var color: NSColor
    var tracking: CGFloat = 0
    var alignment: NSTextAlignment = .left
    var lineSpacing: CGFloat = 1.15
    var shadow: (color: NSColor, dx: CGFloat, dy: CGFloat, blur: CGFloat)? = nil

    var attributes: [NSAttributedString.Key: Any] {
        let p = NSMutableParagraphStyle()
        p.alignment = alignment
        p.lineHeightMultiple = lineSpacing
        p.lineBreakMode = .byWordWrapping
        var a: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color,
                                                .paragraphStyle: p]
        if tracking != 0 { a[.kern] = tracking }
        if let s = shadow {
            let sh = NSShadow()
            sh.shadowColor = s.color
            sh.shadowOffset = NSSize(width: s.dx, height: -s.dy)  // flipped space
            sh.shadowBlurRadius = s.blur
            a[.shadow] = sh
        }
        return a
    }
}

/// Draws text into a flipped CGContext. Returns the height it actually used,
/// which callers need when stacking lyric lines of unknown length.
@discardableResult
func drawText(_ ctx: CGContext, _ text: String, in rect: CGRect, _ style: TextStyle) -> CGFloat {
    guard !text.isEmpty else { return 0 }
    let s = NSAttributedString(string: text, attributes: style.attributes)
    let h = textHeight(s, width: rect.width)
    withState(ctx) {
        let g = NSGraphicsContext(cgContext: ctx, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = g
        s.draw(in: NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: max(h, rect.height)))
        NSGraphicsContext.restoreGraphicsState()
    }
    return h
}
func textHeight(_ s: NSAttributedString, width: CGFloat) -> CGFloat {
    ceil(s.boundingRect(with: NSSize(width: width, height: 10000),
                        options: [.usesLineFragmentOrigin, .usesFontLeading]).height)
}
func measureText(_ text: String, width: CGFloat, _ style: TextStyle) -> CGFloat {
    textHeight(NSAttributedString(string: text, attributes: style.attributes), width: width)
}
func singleLineWidth(_ text: String, _ style: TextStyle) -> CGFloat {
    NSAttributedString(string: text, attributes: style.attributes).size().width
}

/// Largest size at which `text` still fits `width`, so a long lyric line
/// shrinks a little instead of wrapping into a second ragged line.
func fittingSize(_ text: String, width: CGFloat, base: CGFloat, minSize: CGFloat,
                 font: (CGFloat) -> NSFont, tracking: CGFloat = 0) -> CGFloat {
    var size = base
    while size > minSize {
        let st = TextStyle(font: font(size), color: .black, tracking: tracking)
        if singleLineWidth(text, st) <= width { return size }
        size -= base * 0.04
    }
    return minSize
}

func writePNG(_ image: CGImage, to url: URL) -> Bool {
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)
    else { return false }
    CGImageDestinationAddImage(dest, image, nil)
    return CGImageDestinationFinalize(dest)
}

import AppKit
import Foundation

// Procedural materials. Everything here is deterministic and cached, because
// a desk whose grain moved between launches would give the game away, and a
// 5K texture is not something to repaint on a whim.

private var noiseTileCache: CGImage?
func noiseTile() -> CGImage? {
    if let n = noiseTileCache { return n }
    let s = 384
    var pixels = [UInt8](repeating: 0, count: s * s * 4)
    var rng = RNG(0x5EED)
    for i in 0..<(s * s) {
        let v = UInt8(rng.next() * 255)
        pixels[i * 4] = v; pixels[i * 4 + 1] = v; pixels[i * 4 + 2] = v; pixels[i * 4 + 3] = 255
    }
    let img = pixels.withUnsafeMutableBytes { buf -> CGImage? in
        CGContext(data: buf.baseAddress, width: s, height: s, bitsPerComponent: 8,
                  bytesPerRow: s * 4, space: srgb,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
    }
    noiseTileCache = img
    return img
}

private var filmTileCache: CGImage?
/// Black and white specks with their own alpha, so grain can sit over a
/// finished scene as an ordinary layer. This is the cheapest realism there
/// is: real cameras never give you a perfectly clean gradient.
func filmGrain(_ ctx: CGContext, in rect: CGRect, strength: CGFloat = 1) {
    if filmTileCache == nil {
        let s = 384
        var pixels = [UInt8](repeating: 0, count: s * s * 4)
        var rng = RNG(0x6A11)
        for i in 0..<(s * s) {
            let bright = rng.next() > 0.5
            let v: UInt8 = bright ? 255 : 8
            // Mostly almost nothing, occasionally a visible grain.
            let a = pow(rng.next(), 2.6) * 30
            pixels[i * 4] = UInt8(Double(v) * a / 255)
            pixels[i * 4 + 1] = UInt8(Double(v) * a / 255)
            pixels[i * 4 + 2] = UInt8(Double(v) * a / 255)
            pixels[i * 4 + 3] = UInt8(a)
        }
        filmTileCache = pixels.withUnsafeMutableBytes { buf in
            CGContext(data: buf.baseAddress, width: s, height: s, bitsPerComponent: 8,
                      bytesPerRow: s * 4, space: srgb,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.makeImage()
        }
    }
    guard let tile = filmTileCache else { return }
    let s: CGFloat = 384
    withState(ctx) {
        ctx.addPath(CGPath(rect: rect, transform: nil)); ctx.clip()
        var y = rect.minY - 97
        var row = 0
        while y < rect.maxY {
            var x = rect.minX - (row % 2 == 0 ? 41 : 233)
            while x < rect.maxX {
                drawImage(ctx, tile, in: CGRect(x: x, y: y, width: s, height: s), alpha: strength)
                x += s
            }
            y += s; row += 1
        }
    }
}

/// Film grain / plaster tooth. Drawn in overlay, so it sits on light and dark
/// surfaces alike without washing either one out.
func addGrain(_ ctx: CGContext, in rect: CGRect, alpha: CGFloat = 0.06, tile: CGFloat = 384) {
    guard let n = noiseTile() else { return }
    withState(ctx) {
        ctx.addPath(CGPath(rect: rect, transform: nil)); ctx.clip()
        ctx.setBlendMode(.overlay)
        var y = rect.minY - tile * 0.37
        var row = 0
        while y < rect.maxY {
            var x = rect.minX - tile * (row % 2 == 0 ? 0.13 : 0.61)
            while x < rect.maxX {
                drawImage(ctx, n, in: CGRect(x: x, y: y, width: tile, height: tile), alpha: alpha)
                x += tile
            }
            y += tile; row += 1
        }
    }
}

struct WoodPalette {
    var base: CGColor, light: CGColor, dark: CGColor, deep: CGColor
    static let mahogany = WoodPalette(base: C(0x7E451F), light: C(0xB07A3E),
                                      dark: C(0x5A2E13), deep: C(0x3D1D0A))
    static let walnut = WoodPalette(base: C(0x6B4A30), light: C(0x94704C),
                                    dark: C(0x4A2F1B), deep: C(0x31200F))
    static let oak = WoodPalette(base: C(0xA67C4E), light: C(0xC69E68),
                                 dark: C(0x7D5831), deep: C(0x5A3E20))
}

/// A flat plank top: long grain along x, growth rings, pores, the odd knot,
/// and seams between boards. Callers warp it onto whatever plane they need,
/// which is what makes the grain converge toward the horizon correctly.
func woodTexture(width: Int, height: Int, palette: WoodPalette = .mahogany,
                 planks: Int = 5, seed: UInt64 = 7, knots: Int = 3) -> CGImage? {
    let size = CGSize(width: width, height: height)
    guard let raw = renderImage(size: size, { ctx in
        var rng = RNG(seed)
        fill(ctx, CGRect(origin: .zero, size: size), palette.base)
        let plankH = size.height / CGFloat(max(planks, 1))

        // Each board gets its own tone before any grain goes on.
        for i in 0..<max(planks, 1) {
            let t = CGFloat(rng.range(-0.16, 0.20))
            let col = t > 0 ? mix(palette.base, palette.light, t * 1.6)
                            : mix(palette.base, palette.dark, -t * 1.8)
            fill(ctx, CGRect(x: 0, y: plankH * CGFloat(i), width: size.width, height: plankH + 1), col)
        }
        // Broad, soft tonal drift along the length of the boards.
        for _ in 0..<26 {
            let y = CGFloat(rng.range(0, size.height))
            let x = CGFloat(rng.range(-0.2, 1.2)) * size.width
            let r = CGFloat(rng.range(0.18, 0.55)) * size.width
            let col = rng.next() > 0.45 ? palette.light : palette.dark
            glow(ctx, center: CGPoint(x: x, y: y), radius: r,
                 [(0, withAlpha(col, 0.16)), (1, withAlpha(col, 0))], squash: 0.13)
        }
        // Growth rings: a wavering line per row, dark where the ring function
        // peaks. Straight scanlines read as corduroy, hence the wander.
        var y: CGFloat = 0
        while y < size.height {
            let plank = Int(y / plankH)
            let local = y - plankH * CGFloat(plank)
            let ring = 0.5 + 0.5 * sin(Double(local) * 0.42 + sin(Double(local) * 0.031 + Double(plank) * 7.3) * 5.0
                                       + Double(plank) * 13.7)
            let fine = 0.5 + 0.5 * sin(Double(local) * 1.9 + Double(plank) * 3.1)
            let dark = CGFloat(pow(ring, 2.6) * 0.52 + pow(fine, 3.0) * 0.16)
            let light = CGFloat(pow(1 - ring, 2.0) * 0.20)
            if dark > 0.02 { grainStroke(ctx, y: y, size: size, plank: plank,
                                         color: withAlpha(palette.dark, dark), width: 1.6, rng: &rng) }
            if light > 0.02 { grainStroke(ctx, y: y + 1.1, size: size, plank: plank,
                                          color: withAlpha(palette.light, light), width: 1.4, rng: &rng) }
            y += 2.0
        }
        // A few assertive grain lines and thousands of pores on top.
        for _ in 0..<210 {
            let gy = CGFloat(rng.range(0, size.height))
            grainStroke(ctx, y: gy, size: size, plank: Int(gy / plankH),
                        color: withAlpha(rng.next() > 0.3 ? palette.deep : palette.light,
                                         CGFloat(rng.range(0.14, 0.42))),
                        width: CGFloat(rng.range(0.6, 1.8)), rng: &rng,
                        span: (CGFloat(rng.range(-0.1, 0.7)), CGFloat(rng.range(0.3, 1.1))))
        }
        for _ in 0..<4200 {
            let x = CGFloat(rng.range(0, size.width)), py = CGFloat(rng.range(0, size.height))
            let len = CGFloat(rng.range(3, 18))
            stroke(ctx, linePath(CGPoint(x: x, y: py), CGPoint(x: x + len, y: py + CGFloat(rng.range(-0.6, 0.6)))),
                   withAlpha(palette.deep, CGFloat(rng.range(0.08, 0.24))), 0.9)
        }
        for _ in 0..<knots { drawKnot(ctx, size: size, palette: palette, rng: &rng) }
        // Board seams, with the lit arris just below each gap.
        for i in 1..<max(planks, 1) {
            let sy = plankH * CGFloat(i)
            stroke(ctx, linePath(CGPoint(x: 0, y: sy), CGPoint(x: size.width, y: sy)),
                   withAlpha(palette.deep, 0.55), 2.2)
            stroke(ctx, linePath(CGPoint(x: 0, y: sy + 2.2), CGPoint(x: size.width, y: sy + 2.2)),
                   withAlpha(palette.light, 0.30), 1.6)
        }
        addGrain(ctx, in: CGRect(origin: .zero, size: size), alpha: 0.10)
    }) else { return nil }
    return blurred(raw, radius: 0.7) ?? raw
}

func grainStroke(_ ctx: CGContext, y: CGFloat, size: CGSize, plank: Int,
                 color: CGColor, width: CGFloat, rng: inout RNG,
                 span: (CGFloat, CGFloat) = (0, 1)) {
    // Wander is a function of the board and the row, not of the RNG, so
    // neighbouring rows drift together the way real grain does.
    let p = CGMutablePath()
    let x0 = size.width * span.0, x1 = size.width * span.1
    let steps = 26
    for i in 0...steps {
        let x = x0 + (x1 - x0) * CGFloat(i) / CGFloat(steps)
        let d = sin(Double(x) * 0.0042 + Double(plank) * 5.1 + Double(y) * 0.011) * 5.5
              + sin(Double(x) * 0.017 + Double(y) * 0.05) * 1.6
              + sin(Double(x) * 0.0009 - Double(y) * 0.004) * 9.0
        let pt = CGPoint(x: x, y: y + CGFloat(d))
        if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
    }
    stroke(ctx, p, color, width)
}

func drawKnot(_ ctx: CGContext, size: CGSize, palette: WoodPalette, rng: inout RNG) {
    let c = CGPoint(x: CGFloat(rng.range(0.08, 0.92)) * size.width,
                    y: CGFloat(rng.range(0.1, 0.9)) * size.height)
    let r = CGFloat(rng.range(10, 26))
    for i in stride(from: 7, through: 1, by: -1) {
        let rx = r * CGFloat(i) * 0.85, ry = r * CGFloat(i) * 0.30
        stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: rx, ry: ry), transform: nil),
               withAlpha(palette.dark, 0.10 + CGFloat(7 - i) * 0.035), 2.4)
    }
    fillEllipse(ctx, ellipseRect(center: c, rx: r * 0.62, ry: r * 0.22),
                withAlpha(palette.deep, 0.72))
    fillEllipse(ctx, ellipseRect(center: CGPoint(x: c.x - r * 0.1, y: c.y - r * 0.05),
                                 rx: r * 0.30, ry: r * 0.10),
                withAlpha(palette.dark, 0.8))
}

/// Warm laid paper for the vellum lyric sheet and the now-playing card.
func paperTexture(width: Int, height: Int, base: CGColor = C(0xF1E7D3),
                  seed: UInt64 = 21) -> CGImage? {
    renderImage(size: CGSize(width: width, height: height)) { ctx in
        var rng = RNG(seed)
        let size = CGSize(width: width, height: height)
        fill(ctx, CGRect(origin: .zero, size: size), base)
        for _ in 0..<18 {   // uneven pulp
            let c = CGPoint(x: CGFloat(rng.range(0, size.width)), y: CGFloat(rng.range(0, size.height)))
            let col = rng.next() > 0.5 ? C(0xE2D2B4) : C(0xFBF5E7)
            glow(ctx, center: c, radius: CGFloat(rng.range(60, 240)),
                 [(0, withAlpha(col, 0.35)), (1, withAlpha(col, 0))], squash: 0.7)
        }
        for _ in 0..<1800 { // fibres
            let x = CGFloat(rng.range(0, size.width)), y = CGFloat(rng.range(0, size.height))
            let a = CGFloat(rng.range(0, Double.pi)), len = CGFloat(rng.range(3, 13))
            stroke(ctx, linePath(CGPoint(x: x, y: y),
                                 CGPoint(x: x + cos(a) * len, y: y + sin(a) * len)),
                   withAlpha(rng.next() > 0.5 ? C(0xCBB894) : C(0xFFF9EC),
                             CGFloat(rng.range(0.14, 0.42))), 0.7)
        }
        var y: CGFloat = 4  // chain lines from the mould
        while y < size.height {
            stroke(ctx, linePath(CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y)),
                   C(0xD8C6A4, 0.13), 1)
            y += 7
        }
        addGrain(ctx, in: CGRect(origin: .zero, size: size), alpha: 0.05)
    }
}

/// Matte lacquered plinth top, or brushed aluminium when `brushed` is set.
func plinthTexture(width: Int, height: Int, base: CGColor, brushed: Bool = false) -> CGImage? {
    renderImage(size: CGSize(width: width, height: height)) { ctx in
        var rng = RNG(99)
        let size = CGSize(width: width, height: height)
        fill(ctx, CGRect(origin: .zero, size: size), base)
        if brushed {
            for _ in 0..<5200 {
                let y = CGFloat(rng.range(0, size.height))
                let x = CGFloat(rng.range(-0.1, 1.0)) * size.width
                let len = CGFloat(rng.range(30, 320))
                stroke(ctx, linePath(CGPoint(x: x, y: y), CGPoint(x: x + len, y: y)),
                       withAlpha(rng.next() > 0.5 ? C(0xFFFFFF) : C(0x6E675C),
                                 CGFloat(rng.range(0.04, 0.13))), 0.7)
            }
        }
        for _ in 0..<10 {
            let c = CGPoint(x: CGFloat(rng.range(0, size.width)), y: CGFloat(rng.range(0, size.height)))
            glow(ctx, center: c, radius: CGFloat(rng.range(90, 320)),
                 [(0, C(0xFFFFFF, 0.07)), (1, C(0xFFFFFF, 0))], squash: 0.6)
        }
        if !brushed {
            // Orange-peel lacquer: thousands of tiny cells, each catching a
            // little light on one side. Flat cream is what reads as vector art.
            for _ in 0..<9000 {
                let x = CGFloat(rng.range(0, size.width)), y = CGFloat(rng.range(0, size.height))
                let r = CGFloat(rng.range(1.2, 3.4))
                fillEllipse(ctx, ellipseRect(center: CGPoint(x: x, y: y), rx: r, ry: r * 0.8),
                            withAlpha(rng.next() > 0.5 ? C(0xFFFFFF) : C(0x7A6A54),
                                      CGFloat(rng.range(0.05, 0.16))))
            }
        }
        for _ in 0..<26 {   // handling smudges and dust
            let c = CGPoint(x: CGFloat(rng.range(0, size.width)), y: CGFloat(rng.range(0, size.height)))
            glow(ctx, center: c, radius: CGFloat(rng.range(24, 130)),
                 [(0, withAlpha(rng.next() > 0.5 ? C(0x8A7458) : C(0xFFFFFF),
                                CGFloat(rng.range(0.05, 0.13)))), (1, C(0xFFFFFF, 0))],
                 squash: CGFloat(rng.range(0.25, 0.7)))
        }
        for _ in 0..<700 {
            let x = CGFloat(rng.range(0, size.width)), y = CGFloat(rng.range(0, size.height))
            fillEllipse(ctx, ellipseRect(center: CGPoint(x: x, y: y), rx: 1.1, ry: 1.1),
                        withAlpha(C(0x6E5C46), CGFloat(rng.range(0.10, 0.35))))
        }
        for _ in 0..<46 {   // hairline scratches
            let x = CGFloat(rng.range(0, size.width)), y = CGFloat(rng.range(0, size.height))
            let a = CGFloat(rng.range(0, Double.pi)), len = CGFloat(rng.range(14, 130))
            stroke(ctx, linePath(CGPoint(x: x, y: y),
                                 CGPoint(x: x + cos(a) * len, y: y + sin(a) * len)),
                   withAlpha(rng.next() > 0.5 ? C(0xFFFFFF) : C(0x7A6A54),
                             CGFloat(rng.range(0.08, 0.22))), 0.8)
        }
        addGrain(ctx, in: CGRect(origin: .zero, size: size), alpha: brushed ? 0.07 : 0.11)
    }
}

// MARK: - Pictures inside the pictures

/// Woodblock-style seascape for the Listening Room frame: flat colour, a
/// seigaiha wave field, one pine bough. Flat is correct here — it's a print.
func seascapePrint(width: Int, height: Int) -> CGImage? {
    let size = CGSize(width: width, height: height)
    let u = size.width / 800
    guard let raw = renderImage(size: size, { ctx in
        var rng = RNG(4242)
        fill(ctx, CGRect(origin: .zero, size: size), C(0xE9DFC9))
        // sky, banded the way a baren leaves it
        fillGradient(ctx, CGRect(x: 0, y: 0, width: size.width, height: size.height * 0.62),
                     [(0, C(0xC9C0A4)), (0.45, C(0xE3D8BE)), (1, C(0xEFE4CB))])
        for _ in 0..<90 {
            let y = CGFloat(rng.range(0, size.height * 0.6))
            stroke(ctx, linePath(CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y)),
                   C(0xB8AC8C, CGFloat(rng.range(0.04, 0.12))), CGFloat(rng.range(1, 5)) * u)
        }
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: size.width * 0.71, y: size.height * 0.26),
                                     rx: 62 * u, ry: 62 * u), C(0xB0523A, 0.92))
        // headlands
        func hill(_ pts: [(CGFloat, CGFloat)], _ col: CGColor) {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: pts[0].0 * size.width, y: pts[0].1 * size.height))
            for i in 1..<pts.count - 1 {
                let q = CGPoint(x: pts[i].0 * size.width, y: pts[i].1 * size.height)
                let n = CGPoint(x: pts[i + 1].0 * size.width, y: pts[i + 1].1 * size.height)
                p.addQuadCurve(to: CGPoint(x: (q.x + n.x) / 2, y: (q.y + n.y) / 2), control: q)
            }
            p.addLine(to: CGPoint(x: size.width, y: size.height * 0.66))
            p.addLine(to: CGPoint(x: 0, y: size.height * 0.66)); p.closeSubpath()
            fill(ctx, p, col)
        }
        hill([(-0.05, 0.60), (0.10, 0.46), (0.24, 0.50), (0.36, 0.40), (0.50, 0.52), (0.66, 0.60), (1.05, 0.64)],
             C(0x5E7268, 0.75))
        hill([(-0.05, 0.66), (0.08, 0.52), (0.20, 0.48), (0.30, 0.57), (0.44, 0.62), (1.05, 0.67)],
             C(0x33473F, 0.92))
        // sea
        let seaY = size.height * 0.65
        fillGradient(ctx, CGRect(x: 0, y: seaY, width: size.width, height: size.height - seaY),
                     [(0, C(0x3D6058)), (1, C(0x223C38))])
        withClip(ctx, CGPath(rect: CGRect(x: 0, y: seaY, width: size.width,
                                          height: size.height - seaY), transform: nil)) {
            let r = 46 * u
            var row = 0
            var y = seaY + r * 0.2
            while y < size.height + r {
                var x = (row % 2 == 0 ? 0 : -r)
                while x < size.width + r {
                    for k in stride(from: 4, through: 1, by: -1) {
                        let rr = r * CGFloat(k) / 4
                        let p = CGMutablePath()
                        p.addArc(center: CGPoint(x: x + r, y: y), radius: rr,
                                 startAngle: .pi, endAngle: 0, clockwise: false)
                        stroke(ctx, p, C(0xD9CBA6, 0.34 - CGFloat(k) * 0.045), 2.6 * u)
                    }
                    x += r * 2
                }
                y += r * 0.52; row += 1
            }
            for _ in 0..<60 {   // foam flecks
                let x = CGFloat(rng.range(0, size.width))
                let fy = seaY + CGFloat(rng.range(0, size.height - seaY))
                stroke(ctx, linePath(CGPoint(x: x, y: fy), CGPoint(x: x + CGFloat(rng.range(8, 44)) * u, y: fy)),
                       C(0xEDE2C6, CGFloat(rng.range(0.15, 0.5))), 2.2 * u)
            }
        }
        // pine bough reaching in from the top-left
        let branch = CGMutablePath()
        branch.move(to: CGPoint(x: -20 * u, y: size.height * 0.10))
        branch.addCurve(to: CGPoint(x: size.width * 0.44, y: size.height * 0.20),
                        control1: CGPoint(x: size.width * 0.14, y: size.height * 0.06),
                        control2: CGPoint(x: size.width * 0.28, y: size.height * 0.22))
        stroke(ctx, branch, C(0x3A2C1E), 13 * u)
        stroke(ctx, branch, C(0x57422B), 6 * u)
        for i in 0..<26 {
            let t = CGFloat(i) / 25
            let bx = lerp(-10 * u, size.width * 0.46, t)
            let by = size.height * (0.10 + sin(t * 2.4) * 0.045 + t * 0.07)
            let clusters = 1 + (i % 3)
            for _ in 0..<clusters {
                let c = CGPoint(x: bx + CGFloat(rng.range(-40, 40)) * u,
                                y: by + CGFloat(rng.range(-38, 30)) * u)
                for _ in 0..<34 {
                    let a = CGFloat(rng.range(-2.6, 0.6))
                    let len = CGFloat(rng.range(20, 52)) * u
                    stroke(ctx, linePath(c, CGPoint(x: c.x + cos(a) * len, y: c.y + sin(a) * len)),
                           withAlpha(rng.next() > 0.4 ? C(0x2E4A38) : C(0x47684B),
                                     CGFloat(rng.range(0.5, 0.95))), 2.4 * u)
                }
            }
        }
        // seal
        let seal = CGRect(x: size.width * 0.075, y: size.height * 0.80, width: 46 * u, height: 46 * u)
        fill(ctx, rounded(seal, 5 * u), C(0xA63D2A, 0.92))
        for _ in 0..<9 {
            let x = seal.minX + CGFloat(rng.range(6, 38)) * u
            let y = seal.minY + CGFloat(rng.range(6, 38)) * u
            let vert = rng.next() > 0.5
            let len = CGFloat(rng.range(6, 16)) * u
            stroke(ctx, linePath(CGPoint(x: x, y: y),
                                 CGPoint(x: vert ? x : x + len, y: vert ? y + len : y)),
                   C(0xE9DFC9, 0.9), 3 * u)
        }
        addGrain(ctx, in: CGRect(origin: .zero, size: size), alpha: 0.09)
    }) else { return nil }
    return blurred(raw, radius: 0.8) ?? raw
}

/// Dark floral still life for After Hours. Painted with soft dabs and blurred
/// overall, because at wallpaper distance the light matters more than the
/// botany, and hard edges would read as clip art.
func stillLifePainting(width: Int, height: Int) -> CGImage? {
    let size = CGSize(width: width, height: height)
    let u = size.width / 800
    guard let raw = renderImage(size: size, { ctx in
        var rng = RNG(777)
        fillGradient(ctx, CGRect(origin: .zero, size: size),
                     [(0, C(0x2A211A)), (0.55, C(0x1C1611)), (1, C(0x120E0A))])
        glow(ctx, center: CGPoint(x: size.width * 0.42, y: size.height * 0.42),
             radius: size.width * 0.62,
             [(0, C(0x6B5136, 0.55)), (1, C(0x6B5136, 0))], squash: 0.85)
        // table line and its shadow
        fill(ctx, CGRect(x: 0, y: size.height * 0.80, width: size.width, height: size.height * 0.20),
             C(0x2E2117))
        glow(ctx, center: CGPoint(x: size.width * 0.48, y: size.height * 0.86),
             radius: size.width * 0.4, [(0, C(0x000000, 0.6)), (1, C(0x000000, 0))], squash: 0.16)
        // leaves first, dark and broad
        func dab(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, _ col: CGColor, _ a: CGFloat) {
            withState(ctx) {
                ctx.translateBy(x: c.x, y: c.y)
                ctx.rotate(by: CGFloat(rng.range(-0.9, 0.9)))
                glow(ctx, center: .zero, radius: rx,
                     [(0, withAlpha(col, a)), (0.7, withAlpha(col, a * 0.75)), (1, withAlpha(col, 0))],
                     squash: max(ry / max(rx, 1), 0.08))
            }
        }
        for _ in 0..<90 {
            let t = CGFloat(rng.next())
            let c = CGPoint(x: size.width * (0.20 + t * 0.58) + CGFloat(rng.range(-40, 40)) * u,
                            y: size.height * CGFloat(rng.range(0.16, 0.66)))
            dab(c, CGFloat(rng.range(34, 96)) * u, CGFloat(rng.range(10, 26)) * u,
                rng.pick([C(0x24301F), C(0x2E3B26), C(0x1B2518), C(0x3A4730)]),
                CGFloat(rng.range(0.5, 0.95)))
        }
        // vase, mostly silhouette with one lit shoulder
        let vx = size.width * 0.47
        let vase = CGMutablePath()
        vase.move(to: CGPoint(x: vx - 34 * u, y: size.height * 0.58))
        vase.addCurve(to: CGPoint(x: vx - 78 * u, y: size.height * 0.82),
                      control1: CGPoint(x: vx - 40 * u, y: size.height * 0.68),
                      control2: CGPoint(x: vx - 92 * u, y: size.height * 0.70))
        vase.addLine(to: CGPoint(x: vx + 78 * u, y: size.height * 0.82))
        vase.addCurve(to: CGPoint(x: vx + 34 * u, y: size.height * 0.58),
                      control1: CGPoint(x: vx + 92 * u, y: size.height * 0.70),
                      control2: CGPoint(x: vx + 40 * u, y: size.height * 0.68))
        vase.closeSubpath()
        fillGradient(ctx, vase, [(0, C(0x17120E)), (0.38, C(0x4A3A2A)), (0.62, C(0x241B13)), (1, C(0x100C08))],
                     from: CGPoint(x: vx - 90 * u, y: 0), to: CGPoint(x: vx + 90 * u, y: 0))
        // blooms: layered petals around a dark heart, brightest toward the light
        let palettes: [[CGColor]] = [
            [C(0x8E5A4E), C(0xC08B74), C(0xE0B79E)],
            [C(0x6E3B34), C(0x9C5548), C(0xC4806A)],
            [C(0x7A6A4E), C(0xB09A70), C(0xD8C096)],
            [C(0x4E4048), C(0x77626E), C(0xA68C94)],
            [C(0x94502E), C(0xC47A42), C(0xE8AC6C)],
        ]
        var heads: [(CGPoint, CGFloat, [CGColor])] = []
        for i in 0..<15 {
            let a = CGFloat(rng.range(0, Double.pi * 2))
            let rr = CGFloat(pow(rng.next(), 0.6))
            let c = CGPoint(x: size.width * 0.47 + cos(a) * rr * size.width * 0.30,
                            y: size.height * 0.38 + sin(a) * rr * size.height * 0.26)
            heads.append((c, CGFloat(rng.range(30, 78)) * u * (i < 4 ? 1.25 : 1), palettes[i % palettes.count]))
        }
        for (c, r, pal) in heads.sorted(by: { $0.0.y < $1.0.y }) {
            dab(c, r * 1.15, r * 0.95, C(0x14100C), 0.55)          // cast shade
            for layer in 0..<3 {
                let n = 9 - layer * 2
                for i in 0..<n {
                    let a = CGFloat(i) / CGFloat(n) * .pi * 2 + CGFloat(rng.range(-0.3, 0.3))
                    let d = r * (0.62 - CGFloat(layer) * 0.20)
                    let p = CGPoint(x: c.x + cos(a) * d, y: c.y + sin(a) * d * 0.85)
                    // petals on the lamp side catch more light
                    let lit = clamp(0.55 + (p.x - c.x) / max(r, 1) * 0.5 - (p.y - c.y) / max(r, 1) * 0.2)
                    dab(p, r * CGFloat(rng.range(0.30, 0.48)), r * 0.24,
                        mix(pal[layer], pal[min(layer + 1, 2)], lit), 0.95)
                }
            }
            dab(c, r * 0.30, r * 0.26, pal[2], 0.95)
            dab(c, r * 0.16, r * 0.13, C(0x3A2A18), 0.9)
            for _ in 0..<7 {   // stamens
                dab(CGPoint(x: c.x + CGFloat(rng.range(-0.12, 0.12)) * r,
                            y: c.y + CGFloat(rng.range(-0.10, 0.10)) * r),
                    r * 0.05, r * 0.05, C(0xE8C87E), 0.9)
            }
        }
        // fallen fruit and petals on the table
        for (fx, col) in [(0.72, C(0xB06A2E)), (0.79, C(0x7E5A34)), (0.24, C(0x8C4A34))] as [(CGFloat, CGColor)] {
            let c = CGPoint(x: size.width * fx, y: size.height * 0.845)
            glow(ctx, center: CGPoint(x: c.x + 14 * u, y: c.y + 30 * u), radius: 52 * u,
                 [(0, C(0x000000, 0.55)), (1, C(0x000000, 0))], squash: 0.3)
            dab(c, 42 * u, 38 * u, col, 1)
            dab(CGPoint(x: c.x + 13 * u, y: c.y - 14 * u), 20 * u, 14 * u, C(0xE9C08A), 0.75)
        }
        for _ in 0..<16 {
            dab(CGPoint(x: size.width * CGFloat(rng.range(0.14, 0.88)),
                        y: size.height * CGFloat(rng.range(0.84, 0.96))),
                CGFloat(rng.range(9, 20)) * u, 5 * u,
                rng.pick([C(0xC08B74), C(0xD8C096), C(0x9C5548)]), 0.8)
        }
        addGrain(ctx, in: CGRect(origin: .zero, size: size), alpha: 0.12)
    }) else { return nil }
    return blurred(raw, radius: 2.2 * u) ?? raw
}

/// The sleeve that's on the stand before anything plays, and whenever a
/// track turns up without art. A quiet mid-century record jacket, so the
/// room never looks broken or empty.
func defaultAlbumArt(size: Int = 1000) -> CGImage? {
    let s = CGFloat(size), u = s / 1000
    return renderImage(size: CGSize(width: s, height: s)) { ctx in
        var rng = RNG(33)
        fill(ctx, CGRect(x: 0, y: 0, width: s, height: s), C(0xE7DAC0))
        fillGradient(ctx, CGRect(x: 0, y: 0, width: s, height: s),
                     [(0, C(0xEFE3CB)), (1, C(0xDCC9A6))])
        // concentric groove arcs rising from the bottom corner
        let c = CGPoint(x: s * 0.86, y: s * 1.02)
        for i in 0..<26 {
            let r = (90 + CGFloat(i) * 46) * u
            let p = CGMutablePath()
            p.addArc(center: c, radius: r, startAngle: .pi * 1.02, endAngle: .pi * 1.62, clockwise: false)
            stroke(ctx, p, withAlpha(i % 5 == 0 ? C(0x31473F) : C(0x8A7A5C),
                                     i % 5 == 0 ? 0.85 : 0.42), (i % 5 == 0 ? 5 : 2.4) * u)
        }
        // sun, slightly misregistered the way a second colour plate lands
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: s * 0.365, y: s * 0.415), rx: 212 * u, ry: 212 * u),
                    C(0xC8763C, 0.55))
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: s * 0.355, y: s * 0.400), rx: 212 * u, ry: 212 * u),
                    C(0xB0523A))
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: s * 0.355, y: s * 0.400), rx: 60 * u, ry: 60 * u),
                    C(0xE7DAC0))
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: s * 0.355, y: s * 0.400), rx: 9 * u, ry: 9 * u),
                    C(0x31473F))
        // tonearm slash
        let arm = CGMutablePath()
        arm.move(to: CGPoint(x: s * 0.92, y: s * 0.10))
        arm.addLine(to: CGPoint(x: s * 0.50, y: s * 0.62))
        stroke(ctx, arm, C(0x26362F), 13 * u)
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: s * 0.92, y: s * 0.10), rx: 46 * u, ry: 46 * u), C(0x26362F))
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: s * 0.92, y: s * 0.10), rx: 18 * u, ry: 18 * u), C(0xC8A96A))
        withState(ctx) {
            ctx.translateBy(x: s * 0.50, y: s * 0.62); ctx.rotate(by: 0.89)
            fill(ctx, rounded(CGRect(x: -22 * u, y: -14 * u, width: 72 * u, height: 28 * u), 6 * u), C(0x26362F))
        }
        drawText(ctx, "VINYL", in: CGRect(x: 72 * u, y: 66 * u, width: s * 0.7, height: 90 * u),
                 TextStyle(font: namedFont(["Futura-Medium", "Futura"], 74 * u,
                                           fallback: labelFont(74 * u, weight: .medium)),
                           color: NS(0x26362F), tracking: 26 * u))
        drawText(ctx, "LONG PLAYING  ·  33⅓  ·  STEREO",
                 in: CGRect(x: 76 * u, y: s * 0.885, width: s * 0.85, height: 40 * u),
                 TextStyle(font: labelFont(26 * u, weight: .semibold), color: NS(0x6B5B40), tracking: 6 * u))
        drawText(ctx, "Side A is quiet for now",
                 in: CGRect(x: 74 * u, y: s * 0.815, width: s * 0.8, height: 56 * u),
                 TextStyle(font: serifFont(44 * u, italic: true), color: NS(0x4A3C28)))
        for _ in 0..<40 {   // print wear
            let x = CGFloat(rng.range(0, s)), y = CGFloat(rng.range(0, s))
            glow(ctx, center: CGPoint(x: x, y: y), radius: CGFloat(rng.range(4, 26)) * u,
                 [(0, C(0xFFFFFF, CGFloat(rng.range(0.04, 0.13)))), (1, C(0xFFFFFF, 0))])
        }
        addGrain(ctx, in: CGRect(x: 0, y: 0, width: s, height: s), alpha: 0.10)
    }
}

private var textureCache: [String: CGImage] = [:]
/// Procedural textures are scaffolding: once a room is painted nobody needs
/// the desk-sized plank top again, and together they run past a hundred MB.
func releaseTextures() {
    textureCache.removeAll()
    ciContext.clearCaches()
}
func cachedTexture(_ key: String, _ make: () -> CGImage?) -> CGImage? {
    if let t = textureCache[key] { return t }
    let t = make()
    if let t { textureCache[key] = t }
    return t
}

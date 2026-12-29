import AppKit
import Foundation

/// The record itself, painted flat and square. Callers rotate it and then
/// squash it into the platter's ellipse, in that order, so the grooves
/// foreshorten the way they would in a photograph. The sheen is a separate
/// image precisely because reflections don't rotate with the vinyl.
/// The light of whichever room something is standing in. Sleeve and label
/// both go through here, or the same cover ends up two colours at once —
/// lamplight took the blue out of the jacket while the label kept it.
func applyRoomLight(_ ctx: CGContext, in rect: CGRect, warm: Bool, dim: CGFloat = 0) {
    if warm {
        withState(ctx) {
            ctx.setBlendMode(.multiply)
            fill(ctx, rect, C(0xF0D2AC))
        }
        withState(ctx) {
            ctx.setBlendMode(.softLight)
            fill(ctx, rect, C(0xC4884E, 0.55))
        }
    } else {
        withState(ctx) {
            ctx.setBlendMode(.multiply)
            fill(ctx, rect, C(0xF8EFDF))
        }
    }
    if dim > 0 { fill(ctx, rect, C(0x140B05, dim)) }
}

func discImage(diameter: Int, art: CGImage, seed: UInt64, warm: Bool = false) -> CGImage? {
    let d = CGFloat(diameter), c = CGPoint(x: d / 2, y: d / 2), R = d / 2 - 2
    return renderImage(size: CGSize(width: d, height: d)) { ctx in
        var rng = RNG(seed)
        fillEllipse(ctx, ellipseRect(center: c, rx: R, ry: R), C(0x141311))
        // Vinyl is never flat black: a warm falloff toward the rim.
        glow(ctx, center: c, radius: R,
             [(0, C(0x2A2724, 0.9)), (0.55, C(0x1B1917, 0.55)), (0.92, C(0x0E0D0C, 0.9)), (1, C(0x080707))])
        withClip(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: R, ry: R), transform: nil)) {
            // Recorded bands. Where the songs break depends on the album, so
            // the breaks come from a seed rather than sitting in one place.
            var breaks: [CGFloat] = []
            var t: CGFloat = 0.90
            while t > 0.46 {
                breaks.append(t)
                t -= CGFloat(rng.range(0.055, 0.115))
            }
            var r = R * 0.985
            while r > R * 0.375 {
                let frac = r / R
                let inBreak = breaks.contains { abs($0 - frac) < 0.006 }
                let wobble = 0.5 + 0.5 * sin(Double(r) * 0.55 + sin(Double(r) * 0.043) * 4)
                let a = inBreak ? 0.03 : CGFloat(0.05 + wobble * 0.16)
                stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: r, ry: r), transform: nil),
                       C(0x8E867C, a), max(d / 900, 0.7))
                r -= max(d / 620, 1.1)
            }
            for b in breaks {   // the polished blank between tracks
                stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: R * b, ry: R * b), transform: nil),
                       C(0x050505, 0.75), R * 0.011)
                stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: R * (b + 0.007), ry: R * (b + 0.007)), transform: nil),
                       C(0xB8AC9C, 0.20), max(d / 800, 0.8))
            }
            // Lead-in and run-out catch the light differently.
            stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: R * 0.975, ry: R * 0.975), transform: nil),
                   C(0xCFC4B2, 0.28), R * 0.014)
            stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: R * 0.40, ry: R * 0.40), transform: nil),
                   C(0xCFC4B2, 0.16), R * 0.02)
            // Dead-wax etching and a little dust, for whoever zooms in.
            for _ in 0..<260 {
                let a = CGFloat(rng.range(0, Double.pi * 2))
                let rr = R * CGFloat(rng.range(0.42, 0.97))
                let p = CGPoint(x: c.x + cos(a) * rr, y: c.y + sin(a) * rr)
                fillEllipse(ctx, ellipseRect(center: p, rx: d / 1100 + 0.5, ry: d / 1100 + 0.5),
                            C(0xD8CDBB, CGFloat(rng.range(0.05, 0.3))))
            }
            addGrain(ctx, in: CGRect(x: 0, y: 0, width: d, height: d), alpha: 0.07)
        }
        // Label: the cover again, centre-cropped into the circle.
        let lr = R * 0.365
        withShadow(ctx, dy: d * 0.004, blur: d * 0.010, C(0x000000, 0.65)) {
            fillEllipse(ctx, ellipseRect(center: c, rx: lr, ry: lr), C(0x201D1A))
        }
        withClip(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: lr, ry: lr), transform: nil)) {
            drawImage(ctx, art, in: squareCropRect(art: art, into: ellipseRect(center: c, rx: lr, ry: lr)))
            applyRoomLight(ctx, in: ellipseRect(center: c, rx: lr, ry: lr), warm: warm,
                           dim: warm ? 0.10 : 0)
            // Pressed paper: a shade at the rim and a moulding ring.
            glow(ctx, center: c, radius: lr,
                 [(0, C(0x000000, 0)), (0.78, C(0x000000, 0)), (0.97, C(0x1A120A, 0.42)), (1, C(0x100B06, 0.7))])
            stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: lr * 0.86, ry: lr * 0.86), transform: nil),
                   C(0xFFFFFF, 0.13), d * 0.004)
            stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: lr * 0.30, ry: lr * 0.30), transform: nil),
                   C(0x000000, 0.16), d * 0.003)
            addGrain(ctx, in: ellipseRect(center: c, rx: lr, ry: lr), alpha: 0.08)
        }
        fillEllipse(ctx, ellipseRect(center: c, rx: R * 0.032, ry: R * 0.032), C(0x0B0A09))
        stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: R * 0.991, ry: R * 0.991), transform: nil),
               C(0x6E6558, 0.55), max(d / 700, 1))
    }
}

/// Where to draw `art` so `box` is filled without distorting it.
func squareCropRect(art: CGImage, into box: CGRect) -> CGRect {
    let a = CGFloat(art.width) / max(CGFloat(art.height), 1)
    let b = box.width / box.height
    if a > b {
        let w = box.height * a
        return CGRect(x: box.midX - w / 2, y: box.minY, width: w, height: box.height)
    }
    let h = box.width / a
    return CGRect(x: box.minX, y: box.midY - h / 2, width: box.width, height: h)
}

/// The two opposed wedges of light that sit on a spinning record. Fixed in
/// space, so this is drawn unrotated over the turning disc.
func discSheen(diameter: Int, warm: Bool, strength: CGFloat = 1) -> CGImage? {
    let d = CGFloat(diameter), c = CGPoint(x: d / 2, y: d / 2), R = d / 2 - 2
    guard let raw = renderImage(size: CGSize(width: d, height: d), { ctx in
        let tint: CGColor = warm ? C(0xFFD9A8) : C(0xFFF4E2)
        withClip(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: R, ry: R), transform: nil)) {
            for (angle, a) in [(-0.92, 0.34), (2.22, 0.22), (0.55, 0.10)] as [(CGFloat, CGFloat)] {
                let p = CGMutablePath()
                p.move(to: c)
                p.addArc(center: c, radius: R * 1.02, startAngle: angle - 0.30,
                         endAngle: angle + 0.30, clockwise: false)
                p.closeSubpath()
                fill(ctx, p, withAlpha(tint, a * strength))
                let core = CGMutablePath()
                core.move(to: c)
                core.addArc(center: c, radius: R * 1.02, startAngle: angle - 0.09,
                            endAngle: angle + 0.09, clockwise: false)
                core.closeSubpath()
                fill(ctx, core, withAlpha(C(0xFFFFFF), a * 0.8 * strength))
            }
            // The wedges live in the grooves, not on the paper label.
            ctx.setBlendMode(.destinationOut)
            fillEllipse(ctx, ellipseRect(center: c, rx: R * 0.40, ry: R * 0.40), C(0x000000, 0.88))
            ctx.setBlendMode(.normal)
            glow(ctx, center: c, radius: R,
                 [(0, C(0x000000, 0)), (0.86, C(0x000000, 0)), (1, C(0x000000, 0.35))])
        }
    }) else { return nil }
    return blurred(raw, radius: d * 0.028) ?? raw
}

/// A cover as a physical object: board edge, spine, ring wear, and the light
/// of whichever room it's standing in. Painted flat, warped by the caller.
func sleeveImage(size: Int, art: CGImage, warm: Bool, dim: CGFloat = 0,
                 gloss: CGFloat = 1) -> CGImage? {
    let s = CGFloat(size), u = s / 1000
    return renderImage(size: CGSize(width: s, height: s)) { ctx in
        let box = CGRect(x: 0, y: 0, width: s, height: s)
        withClip(ctx, rounded(box, 7 * u)) {
            drawImage(ctx, art, in: squareCropRect(art: art, into: box))
            // Ring wear, the ghost of the disc inside.
            stroke(ctx, CGPath(ellipseIn: ellipseRect(center: CGPoint(x: s / 2, y: s / 2),
                                                      rx: s * 0.455, ry: s * 0.455), transform: nil),
                   C(0xFFFFFF, 0.10), 7 * u)
            stroke(ctx, CGPath(ellipseIn: ellipseRect(center: CGPoint(x: s / 2, y: s / 2),
                                                      rx: s * 0.448, ry: s * 0.448), transform: nil),
                   C(0x000000, 0.10), 4 * u)
            // Spine down the left, opening edge on the right.
            fillGradient(ctx, CGRect(x: 0, y: 0, width: 46 * u, height: s),
                         [(0, C(0x000000, 0.42)), (0.35, C(0x000000, 0.20)),
                          (0.62, C(0xFFFFFF, 0.10)), (1, C(0xFFFFFF, 0))], vertical: false)
            fillGradient(ctx, CGRect(x: s - 26 * u, y: 0, width: 26 * u, height: s),
                         [(0, C(0x000000, 0)), (1, C(0x000000, 0.30))], vertical: false)
            fillGradient(ctx, CGRect(x: 0, y: 0, width: s, height: 30 * u),
                         [(0, C(0xFFFFFF, 0.16)), (1, C(0xFFFFFF, 0))])
            fillGradient(ctx, CGRect(x: 0, y: s - 44 * u, width: s, height: 44 * u),
                         [(0, C(0x000000, 0)), (1, C(0x000000, 0.34))])
            // One slow gloss across the jacket. Matte sleeves still have it;
            // without it the cover reads as a screenshot pasted on.
            if gloss > 0 {
                withState(ctx) {
                    ctx.setBlendMode(.softLight)
                    fillGradient(ctx, CGPath(rect: box, transform: nil),
                                 [(0, C(0xFFFFFF, 0.85 * gloss)), (0.38, C(0xFFFFFF, 0.18 * gloss)),
                                  (0.62, C(0x000000, 0.10 * gloss)), (1, C(0x000000, 0.55 * gloss))],
                                 from: CGPoint(x: 0, y: 0), to: CGPoint(x: s * 0.85, y: s))
                }
                withState(ctx) {
                    ctx.translateBy(x: s * 0.16, y: 0); ctx.rotate(by: 0.42)
                    fillGradient(ctx, CGRect(x: -s * 0.14, y: -s * 0.3, width: s * 0.28, height: s * 1.7),
                                 [(0, C(0xFFFFFF, 0)), (0.5, C(0xFFFFFF, (warm ? 0.10 : 0.15) * gloss)),
                                  (1, C(0xFFFFFF, 0))], vertical: false)
                }
            }
            applyRoomLight(ctx, in: box, warm: warm, dim: dim)
            // Shelf wear: rubbed corners, a crease or two, scuffed edges.
            var wearRng = RNG(1977)
            for corner in [CGPoint(x: 0, y: 0), CGPoint(x: s, y: 0),
                           CGPoint(x: 0, y: s), CGPoint(x: s, y: s)] {
                glow(ctx, center: corner, radius: CGFloat(wearRng.range(46, 120)) * u,
                     [(0, C(0xEDE2CC, 0.5)), (1, C(0xEDE2CC, 0))])
            }
            for _ in 0..<7 {
                let x = CGFloat(wearRng.range(0, s))
                let path = CGMutablePath()
                path.move(to: CGPoint(x: x, y: CGFloat(wearRng.range(0, s * 0.4))))
                path.addLine(to: CGPoint(x: x + CGFloat(wearRng.range(-70, 70)) * u,
                                         y: s * CGFloat(wearRng.range(0.5, 1.0))))
                stroke(ctx, path, C(0xFFFFFF, 0.10), 2.2 * u)
                withState(ctx) { ctx.translateBy(x: 2.4 * u, y: 0)
                    stroke(ctx, path, C(0x000000, 0.10), 2.2 * u) }
            }
            for _ in 0..<240 {
                let edge = wearRng.next()
                let t = CGFloat(wearRng.range(0, s))
                let p = edge < 0.5 ? CGPoint(x: t, y: edge < 0.25 ? CGFloat(wearRng.range(0, 14)) * u
                                                                   : s - CGFloat(wearRng.range(0, 14)) * u)
                                   : CGPoint(x: edge < 0.75 ? CGFloat(wearRng.range(0, 14)) * u
                                                            : s - CGFloat(wearRng.range(0, 14)) * u, y: t)
                fillEllipse(ctx, ellipseRect(center: p, rx: CGFloat(wearRng.range(1, 5)) * u,
                                             ry: CGFloat(wearRng.range(1, 3)) * u),
                            C(0xEDE2CC, CGFloat(wearRng.range(0.15, 0.55))))
            }
            addGrain(ctx, in: box, alpha: 0.09)
        }
        stroke(ctx, rounded(box.insetBy(dx: 1.5 * u, dy: 1.5 * u), 7 * u),
               C(0x2A1D10, 0.36), 2.4 * u)
        stroke(ctx, rounded(box.insetBy(dx: 5 * u, dy: 5 * u), 6 * u),
               C(0xFFFFFF, 0.14), 2 * u)
    }
}

/// Warps a flat image onto a quad given in points, for a context that will be
/// scaled by `scale`. Returns the image and where to draw it, also in points.
func warpInPoints(_ image: CGImage, to quad: Quad, scale: CGFloat) -> (CGImage, CGRect)? {
    func p(_ q: CGPoint) -> CGPoint { CGPoint(x: q.x * scale, y: q.y * scale) }
    guard let w = perspectiveWarp(image, to: Quad(tl: p(quad.tl), tr: p(quad.tr),
                                                  br: p(quad.br), bl: p(quad.bl)))
    else { return nil }
    return (w.image, CGRect(x: w.rect.minX / scale, y: w.rect.minY / scale,
                            width: w.rect.width / scale, height: w.rect.height / scale))
}

extension SceneRenderer {
    /// Record, sheen, spindle, and tonearm — the parts that move, shared by
    /// every scene. `arm` is playback progress, or nil when it's parked.
    func drawRecord(_ ctx: CGContext, platter p: Platter, u: CGFloat, scale: CGFloat,
                    _ input: SceneInput, arm: Double?, warm: Bool) {
        let diameter = Int(min(p.radius * 2 * scale, 1200))
        let seed = UInt64(abs((input.track?.album ?? "vinyl").hashValue % 100000)) &+ 5
        func disc(_ art: CGImage, _ tag: String) -> CGImage? {
            cachedDisc("disc|\(tag)|\(diameter)|\(seed)|\(warm)") {
                discImage(diameter: diameter, art: art, seed: seed, warm: warm)
            }
        }
        func spin(_ image: CGImage?, alpha: CGFloat) {
            guard let image, alpha > 0.003 else { return }
            withState(ctx) {
                ctx.translateBy(x: p.center.x, y: p.center.y)
                ctx.scaleBy(x: 1, y: p.squash)
                ctx.rotate(by: input.angle)
                drawImage(ctx, image,
                          in: CGRect(x: -p.radius, y: -p.radius, width: p.radius * 2, height: p.radius * 2),
                          alpha: alpha)
            }
        }
        let t = CGFloat(easeOut(CGFloat(input.transition)))
        if t < 1, let old = input.previousArt { spin(disc(old, "prev\(input.artGeneration - 1)"), alpha: 1 - t) }
        spin(disc(input.art, "cur\(input.artGeneration)"), alpha: input.previousArt == nil ? 1 : max(t, 0.15))
        if let sheen = cachedDisc("sheen|\(diameter)|\(warm)", {
            discSheen(diameter: diameter, warm: warm, strength: p.squash > 0.7 ? 0.85 : 1.1)
        }) {
            withState(ctx) {
                ctx.translateBy(x: p.center.x, y: p.center.y)
                ctx.scaleBy(x: 1, y: p.squash)
                drawImage(ctx, sheen,
                          in: CGRect(x: -p.radius, y: -p.radius, width: p.radius * 2, height: p.radius * 2))
            }
        }
        drawTonearm(ctx, platter: p, u: u, arm: arm, warm: warm)
        drawSpindle(ctx, platter: p, u: u)
    }

    func drawSpindle(_ ctx: CGContext, platter p: Platter, u: CGFloat) {
        let sr = max(p.radius * 0.030, 2.2 * u)
        let lift = (1 - p.squash) * 13 * u
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: p.center.x, y: p.center.y + 1.5 * u),
                                     rx: sr * 1.25, ry: sr * p.squash * 1.25), C(0x000000, 0.45))
        if lift > 1 {
            fillGradient(ctx, CGPath(rect: CGRect(x: p.center.x - sr * 0.72, y: p.center.y - lift,
                                                  width: sr * 1.44, height: lift), transform: nil),
                         [(0, C(0x4E483F)), (0.38, C(0xD6CBB6)), (0.62, C(0x8A8073)), (1, C(0x37322B))],
                         from: CGPoint(x: p.center.x - sr, y: 0), to: CGPoint(x: p.center.x + sr, y: 0))
        }
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: CGPoint(x: p.center.x, y: p.center.y - lift),
                                                        rx: sr, ry: max(sr * p.squash, sr * 0.55)), transform: nil),
                     [(0, C(0xE9DFCC)), (0.55, C(0xA99C87)), (1, C(0x584F42))],
                     from: CGPoint(x: p.center.x - sr, y: p.center.y - lift - sr),
                     to: CGPoint(x: p.center.x + sr, y: p.center.y - lift + sr))
    }

    /// The turning parts as images, for Core Animation to own.
    func recordImages(platter p: Platter, scale: CGFloat, _ input: SceneInput, warm: Bool)
        -> (current: CGImage?, previous: CGImage?, sheen: CGImage?) {
        let diameter = Int(min(p.radius * 2 * scale, 1200))
        let seed = UInt64(abs((input.track?.album ?? "vinyl").hashValue % 100000)) &+ 5
        func disc(_ art: CGImage, _ tag: String) -> CGImage? {
            cachedDisc("disc|\(tag)|\(diameter)|\(seed)|\(warm)") {
                discImage(diameter: diameter, art: art, seed: seed, warm: warm)
            }
        }
        return (disc(input.art, "cur\(input.artGeneration)"),
                input.previousArt.flatMap { disc($0, "prev\(input.artGeneration - 1)") },
                cachedDisc("sheen|\(diameter)|\(warm)") {
                    discSheen(diameter: diameter, warm: warm, strength: p.squash > 0.7 ? 0.85 : 1.1)
                })
    }

    /// Tonearm, spindle, and power lamp in one small image. It only needs
    /// repainting when the arm has visibly moved, a few times a song.
    func armImage(rect: CGRect, platter p: Platter, u: CGFloat, scale: CGFloat,
                  arm: Double?, warm: Bool, led: CGPoint, playing: Bool,
                  topDown: Bool) -> CGImage? {
        renderImage(size: rect.size, scale: scale) { ctx in
            ctx.translateBy(x: -rect.minX, y: -rect.minY)
            drawTonearm(ctx, platter: p, u: u, arm: arm, warm: warm)
            drawSpindle(ctx, platter: p, u: u)
            drawLED(ctx, at: led, u: u, playing: playing, topDown: topDown)
        }
    }

    func drawTonearm(_ ctx: CGContext, platter p: Platter, u: CGFloat,
                     arm: Double?, warm: Bool) {
        // Work in the platter's own plan, where the record is a circle, then
        // foreshorten the answer. The stylus is where the arm's fixed length
        // meets the groove it's currently in, so it arcs properly.
        func toPlan(_ q: CGPoint) -> CGPoint {
            CGPoint(x: q.x, y: p.center.y + (q.y - p.center.y) / p.squash)
        }
        func toScreen(_ q: CGPoint) -> CGPoint {
            CGPoint(x: q.x, y: p.center.y + (q.y - p.center.y) * p.squash)
        }
        let pivot = toPlan(p.pivot)
        let stylus: CGPoint
        if let arm {
            let r = p.radius * lerp(0.925, 0.455, CGFloat(min(max(arm, 0), 1)))
            let d = hypot(pivot.x - p.center.x, pivot.y - p.center.y)
            let L = p.armLength
            let a = (r * r - L * L + d * d) / (2 * d)
            let h = sqrt(max(r * r - a * a, 0))
            let ux = (pivot.x - p.center.x) / d, uy = (pivot.y - p.center.y) / d
            let base = CGPoint(x: p.center.x + ux * a, y: p.center.y + uy * a)
            let one = CGPoint(x: base.x - uy * h, y: base.y + ux * h)
            let two = CGPoint(x: base.x + uy * h, y: base.y - ux * h)
            stylus = toScreen(one.y > two.y ? one : two)   // the near intersection
        } else {
            stylus = p.rest
        }
        let lift = (1 - p.squash) * 26 * u + (arm == nil ? 7 * u : 0)
        let head = CGPoint(x: stylus.x, y: stylus.y - lift * 0.32)
        let joint = CGPoint(x: p.pivot.x, y: p.pivot.y - lift)
        // Cast shadow on the vinyl, softened by hand since this runs per frame.
        let off = CGPoint(x: (warm ? -13 : 16) * u, y: 13 * u)
        for (w, a) in [(15 * u, 0.10), (9 * u, 0.16), (5 * u, 0.22)] as [(CGFloat, CGFloat)] {
            stroke(ctx, linePath(CGPoint(x: joint.x + off.x, y: joint.y + off.y + lift * 0.6),
                                 CGPoint(x: stylus.x + off.x * 0.7, y: stylus.y + off.y * 0.7)),
                   C(0x090604, a), w)
        }
        // Counterweight stub, behind the pivot.
        let dx = head.x - joint.x, dy = head.y - joint.y
        let len = max(hypot(dx, dy), 1)
        let ux = dx / len, uy = dy / len
        let tail = CGPoint(x: joint.x - ux * 62 * u, y: joint.y - uy * 62 * u)
        stroke(ctx, linePath(joint, tail), C(0x3B352D), 7 * u)
        withState(ctx) {
            ctx.translateBy(x: tail.x, y: tail.y)
            ctx.rotate(by: atan2(uy, ux))
            let w = 40 * u, h = 40 * u * max(p.squash, 0.62)
            withShadow(ctx, dx: 5 * u, dy: 8 * u, blur: 9 * u, C(0x000000, 0.45)) {
                fillGradient(ctx, rounded(CGRect(x: -w / 2, y: -h / 2, width: w, height: h), h * 0.34),
                             [(0, C(0x191613)), (0.30, C(0x5A5145)), (0.52, C(0x2B2620)), (1, C(0x100E0C))],
                             from: CGPoint(x: 0, y: -h / 2), to: CGPoint(x: 0, y: h / 2))
            }
            stroke(ctx, linePath(CGPoint(x: -w * 0.18, y: -h / 2 + 2 * u),
                                 CGPoint(x: -w * 0.18, y: h / 2 - 2 * u)), C(0xC9BBA2, 0.35), 2 * u)
            stroke(ctx, linePath(CGPoint(x: w * 0.14, y: -h / 2 + 2 * u),
                                 CGPoint(x: w * 0.14, y: h / 2 - 2 * u)), C(0x000000, 0.5), 2.4 * u)
        }
        // Arm tube: dark core, metal, then one bright edge. Three strokes are
        // cheaper than a gradient and read just as round.
        let tubeStop = CGPoint(x: head.x - ux * 30 * u, y: head.y - uy * 30 * u)
        stroke(ctx, linePath(joint, tubeStop), C(0x2E2924), 9.5 * u)
        stroke(ctx, linePath(joint, tubeStop), warm ? C(0xB08B62) : C(0x9B9284), 6.4 * u)
        let n = CGPoint(x: -uy * 1.8 * u, y: ux * 1.8 * u)
        stroke(ctx, linePath(CGPoint(x: joint.x + n.x, y: joint.y + n.y),
                             CGPoint(x: tubeStop.x + n.x, y: tubeStop.y + n.y)),
               warm ? C(0xFFE2B4, 0.95) : C(0xF2EADD, 0.95), 2.2 * u)
        // Headshell and cartridge, angled off the tube the way real ones are.
        withState(ctx) {
            ctx.translateBy(x: head.x, y: head.y)
            ctx.rotate(by: atan2(uy, ux) + 0.34)
            let w = 66 * u, h = 21 * u * max(p.squash + 0.35, 0.72)
            withShadow(ctx, dx: 4 * u, dy: 6 * u, blur: 7 * u, C(0x000000, 0.5)) {
                fillGradient(ctx, rounded(CGRect(x: -w * 0.72, y: -h / 2, width: w, height: h), 5 * u),
                             [(0, C(0x3A342D)), (0.35, C(0x171411)), (1, C(0x0C0A09))],
                             from: CGPoint(x: 0, y: -h / 2), to: CGPoint(x: 0, y: h / 2))
            }
            for i in 0..<4 {    // finger holes
                fillEllipse(ctx, ellipseRect(center: CGPoint(x: -w * 0.56 + CGFloat(i) * 11 * u, y: 0),
                                             rx: 3 * u, ry: 3 * u), C(0x000000, 0.7))
            }
            fillGradient(ctx, rounded(CGRect(x: w * 0.02, y: -h * 0.42, width: 24 * u, height: h * 0.96), 3 * u),
                         [(0, C(0xD98A4A)), (0.5, C(0xA85A28)), (1, C(0x6E3A18))],
                         from: CGPoint(x: 0, y: -h / 2), to: CGPoint(x: 0, y: h / 2))
            stroke(ctx, linePath(CGPoint(x: -w * 0.66, y: -h * 0.5),
                                 CGPoint(x: -w * 0.86, y: -h * 1.5)), C(0xCFC2AC), 2.6 * u)  // finger lift
        }
        // Bearing cap over the pivot.
        let cap = 17 * u
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: joint, rx: cap,
                                                        ry: cap * max(p.squash, 0.6)), transform: nil),
                     [(0, C(0xE6DAC4)), (0.45, C(0x8E8271)), (1, C(0x40392F))],
                     from: CGPoint(x: joint.x - cap, y: joint.y - cap),
                     to: CGPoint(x: joint.x + cap, y: joint.y + cap))
        fillEllipse(ctx, ellipseRect(center: joint, rx: cap * 0.34, ry: cap * 0.34 * max(p.squash, 0.6)),
                    C(0x241F19))
    }
}

/// A blurred silhouette: cast shadows that aren't attached to the object
/// throwing them, which `setShadow` can't express.
func drawSoftPath(_ ctx: CGContext, _ path: CGPath, _ color: CGColor,
                  blur: CGFloat, scale: CGFloat) {
    let box = path.boundingBox.insetBy(dx: -blur * 2.5, dy: -blur * 2.5)
    guard box.width > 1, box.height > 1 else { return }
    var shifted = CGAffineTransform(translationX: -box.minX, y: -box.minY)
    guard let local = path.copy(using: &shifted),
          let raw = renderImage(size: box.size, scale: scale, { fill($0, local, color) }),
          let soft = blurred(raw, radius: blur * scale) else { return }
    drawImage(ctx, soft, in: box)
}

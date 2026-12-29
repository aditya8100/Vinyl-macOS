import AppKit
import Foundation

// Furniture that doesn't depend on what's playing, so it gets baked into the
// cached background rather than repainted thirty times a second.

func drawFramedPicture(_ ctx: CGContext, rect: CGRect, art: CGImage?, u: CGFloat,
                       tint: CGColor?, scale: CGFloat, backlight: Bool = false) {
    if backlight {
        glow(ctx, center: CGPoint(x: rect.midX, y: rect.midY + rect.height * 0.1),
             radius: rect.width * 0.85,
             [(0, C(0xFFB36B, 0.45)), (0.55, C(0xE08040, 0.20)), (1, C(0xE08040, 0))],
             squash: 0.8)
    }
    drawSoftPath(ctx, rounded(rect.offsetBy(dx: 10 * u, dy: 18 * u), 4 * u),
                 C(0x1E1207, backlight ? 0.45 : 0.34), blur: 18 * u, scale: scale)
    // Oak frame with a mitred edge, then the mount, then the picture.
    let frame = 17 * u
    fillGradient(ctx, rounded(rect, 3 * u),
                 [(0, C(0x8A6540)), (0.35, C(0x6B4B2A)), (0.75, C(0x4E3519)), (1, C(0x644727))],
                 from: CGPoint(x: rect.minX, y: rect.minY),
                 to: CGPoint(x: rect.maxX, y: rect.maxY))
    if let wood = cachedTexture("frame-wood", {
        woodTexture(width: 900, height: 300, palette: .oak, planks: 3, seed: 4, knots: 0)
    }) {
        withState(ctx) {
            ctx.setBlendMode(.multiply); ctx.setAlpha(0.55)
            ctx.addPath(rounded(rect, 3 * u)); ctx.clip()
            for bar in [CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: frame),
                        CGRect(x: rect.minX, y: rect.maxY - frame, width: rect.width, height: frame)] {
                drawImage(ctx, wood, in: bar.insetBy(dx: -40 * u, dy: -frame))
            }
            for bar in [CGRect(x: rect.minX, y: rect.minY, width: frame, height: rect.height),
                        CGRect(x: rect.maxX - frame, y: rect.minY, width: frame, height: rect.height)] {
                withState(ctx) {
                    ctx.translateBy(x: bar.midX, y: bar.midY); ctx.rotate(by: .pi / 2)
                    drawImage(ctx, wood, in: CGRect(x: -bar.height / 2, y: -frame,
                                                    width: bar.height, height: frame * 3))
                }
            }
        }
    }
    let mount = rect.insetBy(dx: frame, dy: frame)
    fillGradient(ctx, mount, [(0, C(0xF0E7D4)), (1, C(0xD9CBB0))])
    // Inner lip shadow, so the mount sits inside the frame rather than on it.
    for (r, vertical, flip) in [(CGRect(x: mount.minX, y: mount.minY, width: mount.width, height: 16 * u), true, false),
                                (CGRect(x: mount.minX, y: mount.minY, width: 16 * u, height: mount.height), false, false),
                                (CGRect(x: mount.minX, y: mount.maxY - 12 * u, width: mount.width, height: 12 * u), true, true),
                                (CGRect(x: mount.maxX - 12 * u, y: mount.minY, width: 12 * u, height: mount.height), false, true)] {
        let a: (CGFloat, CGColor) = flip ? (0, C(0x3A2814, 0)) : (0, C(0x3A2814, 0.42))
        let b: (CGFloat, CGColor) = flip ? (1, C(0x3A2814, 0.30)) : (1, C(0x3A2814, 0))
        fillGradient(ctx, r, [a, b], vertical: vertical)
    }
    let picture = mount.insetBy(dx: rect.width * 0.105, dy: rect.height * 0.115)
    fill(ctx, picture.insetBy(dx: -3 * u, dy: -3 * u), C(0xB7A584))
    if let art { drawImage(ctx, art, in: squareCropRect(art: art, into: picture)) }
    withClip(ctx, CGPath(rect: picture, transform: nil)) {
        // Glass: one broad diagonal reflection, stronger where the light is.
        withState(ctx) {
            ctx.translateBy(x: picture.minX + picture.width * 0.1, y: picture.minY)
            ctx.rotate(by: 0.5)
            fillGradient(ctx, CGRect(x: -picture.width * 0.2, y: -picture.height * 0.4,
                                     width: picture.width * 0.42, height: picture.height * 2),
                         [(0, C(0xFFFFFF, 0)), (0.5, C(0xFFF2DC, backlight ? 0.16 : 0.20)),
                          (1, C(0xFFFFFF, 0))], vertical: false)
        }
    }
    if let tint { fill(ctx, rounded(rect, 3 * u), tint) }
    stroke(ctx, rounded(rect, 3 * u), C(0x2A1B0C, 0.42), 1.6 * u)
    stroke(ctx, rounded(rect.insetBy(dx: 2.5 * u, dy: 2.5 * u), 3 * u), C(0xD8B98A, 0.35), 1.6 * u)
}

/// Bookshelf speaker: walnut cheeks, cream baffle, and drivers with actual
/// surrounds. Geometric enough to paint convincingly, unlike a plant.
func drawSpeaker(_ ctx: CGContext, cx: CGFloat, baseY: CGFloat, u: CGFloat,
                 scale: CGFloat, warm: Bool) {
    let w = 186 * u, h = 292 * u, depth = 58 * u
    let x = cx - w / 2, y = baseY - h
    drawSoftPath(ctx, polyPath([CGPoint(x: x - 12 * u, y: baseY + 6 * u),
                                CGPoint(x: x + w + depth + (warm ? -70 : 120) * u, y: baseY + 34 * u),
                                CGPoint(x: x + w + depth + (warm ? -40 : 150) * u, y: baseY + 66 * u),
                                CGPoint(x: x + 30 * u, y: baseY + 44 * u)]),
                 C(0x160B04, 0.42), blur: 20 * u, scale: scale)
    drawSoftPath(ctx, polyPath([CGPoint(x: x + 10 * u, y: baseY + 6 * u),
                                CGPoint(x: x + w + depth, y: baseY + 2 * u),
                                CGPoint(x: x + w + depth + 60 * u, y: baseY + 92 * u),
                                CGPoint(x: x + 50 * u, y: baseY + 98 * u)]),
                 C(0xE8C8A0, 0.10), blur: 24 * u, scale: scale)
    drawSoftPath(ctx, CGPath(rect: CGRect(x: x - 5 * u, y: baseY - 7 * u,
                                          width: w + depth * 0.8, height: 15 * u), transform: nil),
                 C(0x080302, 0.86), blur: 5 * u, scale: scale)
    let top = Quad(tl: CGPoint(x: x + depth * 0.72, y: y - depth * 0.52),
                   tr: CGPoint(x: x + w + depth * 0.72, y: y - depth * 0.52),
                   br: CGPoint(x: x + w, y: y), bl: CGPoint(x: x, y: y))
    let side = Quad(tl: top.tr, tr: top.tr, br: CGPoint(x: x + w, y: baseY), bl: CGPoint(x: x + w, y: y))
    let sideQuad = Quad(tl: CGPoint(x: x + w, y: y), tr: top.tr,
                        br: CGPoint(x: x + w + depth * 0.72, y: baseY - depth * 0.52),
                        bl: CGPoint(x: x + w, y: baseY))
    _ = side
    if let walnut = cachedTexture("speaker-wood", {
        woodTexture(width: 700, height: 900, palette: .walnut, planks: 3, seed: 19, knots: 1)
    }) {
        if let t = warpInPoints(walnut, to: top, scale: scale) {
            drawImage(ctx, t.0, in: t.1)
            fill(ctx, top.path, C(0xFFF0D8, warm ? 0.05 : 0.16))
        }
        if let t = warpInPoints(walnut, to: sideQuad, scale: scale) {
            drawImage(ctx, t.0, in: t.1)
            fill(ctx, sideQuad.path, C(0x140B04, warm ? 0.55 : 0.36))
        }
        withClip(ctx, rounded(CGRect(x: x, y: y, width: w, height: h), 8 * u)) {
            drawImage(ctx, walnut, in: CGRect(x: x - w * 0.2, y: y, width: w * 1.6, height: h))
        }
    }
    // Baffle, inset from the cheeks.
    let baffle = CGRect(x: x + 13 * u, y: y + 13 * u, width: w - 26 * u, height: h - 26 * u)
    withShadow(ctx, dy: 3 * u, blur: 8 * u, C(0x000000, 0.4)) {
        fillGradient(ctx, rounded(baffle, 6 * u),
                     [(0, warm ? C(0x4E4034) : C(0x45403A)), (0.6, warm ? C(0x382C22) : C(0x322E2A)),
                      (1, warm ? C(0x241A12) : C(0x201D1A))],
                     from: CGPoint(x: baffle.minX, y: baffle.minY),
                     to: CGPoint(x: baffle.maxX, y: baffle.maxY))
    }
    withClip(ctx, rounded(baffle, 6 * u)) {
        var fy = baffle.minY
        while fy < baffle.maxY {   // woven grille cloth behind the drivers
            stroke(ctx, linePath(CGPoint(x: baffle.minX, y: fy), CGPoint(x: baffle.maxX, y: fy)),
                   C(0x5E4E3A, 0.13), 1.1 * u)
            fy += 3.4 * u
        }
        var fx = baffle.minX
        while fx < baffle.maxX {
            stroke(ctx, linePath(CGPoint(x: fx, y: baffle.minY), CGPoint(x: fx, y: baffle.maxY)),
                   C(0xFFF6E8, 0.08), 1.0 * u)
            fx += 3.4 * u
        }
        addGrain(ctx, in: baffle, alpha: 0.10)
    }
    func driver(_ cy: CGFloat, _ r: CGFloat, dome: Bool) {
        let c = CGPoint(x: cx, y: cy)
        fillEllipse(ctx, ellipseRect(center: c, rx: r * 1.10, ry: r * 1.10), C(0x241A10, 0.85))
        // Rubber surround, lit on the side the light comes from.
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: r, ry: r), transform: nil),
                     [(0, warm ? C(0x6E5138) : C(0x5C554B)), (0.45, C(0x211D19)), (1, C(0x0D0B0A))],
                     from: CGPoint(x: c.x + (warm ? r : -r), y: c.y - r),
                     to: CGPoint(x: c.x + (warm ? -r : r), y: c.y + r))
        let cr = r * 0.82
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: cr, ry: cr), transform: nil),
                     [(0, C(0x100E0C)), (0.55, warm ? C(0x3A2C1E) : C(0x332E27)), (1, C(0x161310))],
                     from: CGPoint(x: c.x + (warm ? -cr : cr), y: c.y + cr),
                     to: CGPoint(x: c.x + (warm ? cr : -cr), y: c.y - cr))
        withClip(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: cr, ry: cr), transform: nil)) {
            var rr = cr
            while rr > cr * 0.2 {   // paper cone ribs
                stroke(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: rr, ry: rr), transform: nil),
                       C(0x000000, 0.16), 1.6 * u)
                rr -= 7 * u
            }
            addGrain(ctx, in: ellipseRect(center: c, rx: cr, ry: cr), alpha: 0.14)
        }
        let dr = r * (dome ? 0.52 : 0.38)
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: c, rx: dr, ry: dr), transform: nil),
                     dome ? [(0, C(0xE8DCC6)), (0.4, C(0x8E8071)), (1, C(0x2A241D))]
                          : [(0, warm ? C(0x5C4630) : C(0x4C443A)), (0.6, C(0x241F1A)), (1, C(0x12100E))],
                     from: CGPoint(x: c.x + (warm ? dr * 0.7 : -dr * 0.7), y: c.y - dr),
                     to: CGPoint(x: c.x + (warm ? -dr : dr), y: c.y + dr))
        glow(ctx, center: CGPoint(x: c.x + (warm ? dr * 0.35 : -dr * 0.35), y: c.y - dr * 0.45),
             radius: dr * 0.55, [(0, C(0xFFFFFF, dome ? 0.75 : 0.28)), (1, C(0xFFFFFF, 0))])
        for i in 0..<6 {    // baffle screws
            let a = CGFloat(i) / 6 * .pi * 2 + 0.26
            let p = CGPoint(x: c.x + cos(a) * r * 1.10, y: c.y + sin(a) * r * 1.10)
            fillEllipse(ctx, ellipseRect(center: p, rx: 3.2 * u, ry: 3.2 * u), C(0x6E6252))
            stroke(ctx, linePath(CGPoint(x: p.x - 2 * u, y: p.y), CGPoint(x: p.x + 2 * u, y: p.y)),
                   C(0x1A140C), 1.2 * u)
        }
    }
    driver(y + h * 0.225, 33 * u, dome: true)
    driver(y + h * 0.635, 69 * u, dome: false)
    // Brass badge low on the baffle.
    fill(ctx, rounded(CGRect(x: cx - 26 * u, y: y + h * 0.915, width: 52 * u, height: 13 * u), 3 * u),
         C(0xB08D54))
    drawText(ctx, "VINYL", in: CGRect(x: cx - 26 * u, y: y + h * 0.915 + 1.5 * u, width: 52 * u, height: 12 * u),
             TextStyle(font: labelFont(8.5 * u, weight: .bold), color: NS(0x3A2A14),
                       tracking: 2.4 * u, alignment: .center))
    if warm { fill(ctx, rounded(CGRect(x: x, y: y, width: w, height: h), 8 * u), C(0x2A1406, 0.22)) }
}

/// Ribbed glass dome lamp, the only light source After Hours has. The glow is
/// painted in layers — halo on the wall, glass, filament, pool on the desk —
/// because one radial gradient always looks like a lens flare.
func drawLamp(_ ctx: CGContext, cx: CGFloat, baseY: CGFloat, u: CGFloat, scale: CGFloat) {
    let domeW = 216 * u, domeH = 268 * u
    let domeBase = baseY - 92 * u
    let bulb = CGPoint(x: cx, y: domeBase - domeH * 0.42)
    // Cord trailing off the desk.
    let cord = CGMutablePath()
    cord.move(to: CGPoint(x: cx + 40 * u, y: baseY - 10 * u))
    cord.addCurve(to: CGPoint(x: cx + 340 * u, y: baseY + 26 * u),
                  control1: CGPoint(x: cx + 150 * u, y: baseY + 4 * u),
                  control2: CGPoint(x: cx + 210 * u, y: baseY - 16 * u))
    stroke(ctx, cord, C(0x0E0703, 0.55), 9 * u)
    stroke(ctx, cord, C(0x241407), 5 * u)
    drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(center: CGPoint(x: cx - 16 * u, y: baseY + 12 * u),
                                                    rx: 108 * u, ry: 24 * u), transform: nil),
                 C(0x120702, 0.55), blur: 16 * u, scale: scale)
    drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(center: CGPoint(x: cx, y: baseY + 8 * u),
                                                    rx: 92 * u, ry: 13 * u), transform: nil),
                 C(0x080302, 0.88), blur: 5 * u, scale: scale)
    // Brass stem and weighted base.
    let base = CGMutablePath()
    base.move(to: CGPoint(x: cx - 88 * u, y: baseY))
    base.addCurve(to: CGPoint(x: cx - 30 * u, y: domeBase + 6 * u),
                  control1: CGPoint(x: cx - 84 * u, y: baseY - 40 * u),
                  control2: CGPoint(x: cx - 46 * u, y: domeBase + 34 * u))
    base.addLine(to: CGPoint(x: cx + 30 * u, y: domeBase + 6 * u))
    base.addCurve(to: CGPoint(x: cx + 88 * u, y: baseY),
                  control1: CGPoint(x: cx + 46 * u, y: domeBase + 34 * u),
                  control2: CGPoint(x: cx + 84 * u, y: baseY - 40 * u))
    base.addQuadCurve(to: CGPoint(x: cx - 88 * u, y: baseY),
                      control: CGPoint(x: cx, y: baseY + 30 * u))
    base.closeSubpath()
    fillGradient(ctx, base,
                 [(0, C(0x2A1708)), (0.24, C(0x7A5226)), (0.44, C(0xD8A65E)), (0.58, C(0x8A6030)),
                  (0.82, C(0x3A2410)), (1, C(0x1C1006))],
                 from: CGPoint(x: cx - 90 * u, y: 0), to: CGPoint(x: cx + 90 * u, y: 0))
    fillEllipse(ctx, ellipseRect(center: CGPoint(x: cx, y: baseY + 2 * u), rx: 88 * u, ry: 15 * u),
                C(0x150B03, 0.55))
    // Glass dome.
    let dome = CGMutablePath()
    dome.move(to: CGPoint(x: cx - domeW / 2, y: domeBase))
    dome.addCurve(to: CGPoint(x: cx, y: domeBase - domeH),
                  control1: CGPoint(x: cx - domeW * 0.54, y: domeBase - domeH * 0.52),
                  control2: CGPoint(x: cx - domeW * 0.34, y: domeBase - domeH * 0.98))
    dome.addCurve(to: CGPoint(x: cx + domeW / 2, y: domeBase),
                  control1: CGPoint(x: cx + domeW * 0.34, y: domeBase - domeH * 0.98),
                  control2: CGPoint(x: cx + domeW * 0.54, y: domeBase - domeH * 0.52))
    dome.addQuadCurve(to: CGPoint(x: cx - domeW / 2, y: domeBase),
                      control: CGPoint(x: cx, y: domeBase + 26 * u))
    dome.closeSubpath()
    fillGradient(ctx, dome,
                 [(0, C(0x5E3010, 0.97)), (0.30, C(0x9A5A26, 0.95)), (0.52, C(0xC98848, 0.97)),
                  (0.74, C(0x8A5022, 0.95)), (1, C(0x462208, 0.97))],
                 from: CGPoint(x: cx - domeW / 2, y: 0), to: CGPoint(x: cx + domeW / 2, y: 0))
    withClip(ctx, dome) {
        glow(ctx, center: bulb, radius: domeW * 0.78,
             [(0, C(0xFFD9A0, 1)), (0.20, C(0xE8A45E, 0.9)), (0.52, C(0xC47434, 0.38)),
              (1, C(0xF09A4E, 0))], squash: 1.18)
        // Filament and its supports, seen through the glass.
        stroke(ctx, linePath(CGPoint(x: cx, y: domeBase + 8 * u), CGPoint(x: cx, y: bulb.y + 44 * u)),
               C(0x4A2A12, 0.9), 9 * u)
        fill(ctx, rounded(CGRect(x: cx - 17 * u, y: bulb.y + 40 * u, width: 34 * u, height: 34 * u), 5 * u),
             C(0x5A3A1C))
        let fil = CGMutablePath()
        for i in 0...28 {
            let t = CGFloat(i) / 28
            let p = CGPoint(x: cx - 26 * u + t * 52 * u,
                            y: bulb.y + sin(t * .pi * 7) * 17 * u)
            if i == 0 { fil.move(to: p) } else { fil.addLine(to: p) }
        }
        stroke(ctx, fil, C(0xFFB35E, 0.55), 11 * u)
        stroke(ctx, fil, C(0xFFF6E2), 4.5 * u)
        for sx in [-26, 26] as [CGFloat] {
            stroke(ctx, linePath(CGPoint(x: cx + sx * u, y: bulb.y + 40 * u),
                                 CGPoint(x: cx + sx * u, y: bulb.y)), C(0x6E4420, 0.8), 3 * u)
        }
        // Fluting: ribs converge at the crown, each with a lit and a dark side.
        for i in -13...13 {
            let t = CGFloat(i) / 13
            let bx = cx + sin(t * 1.35) * domeW * 0.50
            let tx = cx + t * domeW * 0.10
            let rib = CGMutablePath()
            rib.move(to: CGPoint(x: tx, y: domeBase - domeH + abs(t) * 10 * u))
            rib.addCurve(to: CGPoint(x: bx, y: domeBase + 14 * u),
                         control1: CGPoint(x: cx + t * domeW * 0.44, y: domeBase - domeH * 0.90),
                         control2: CGPoint(x: bx + t * 8 * u, y: domeBase - domeH * 0.44))
            stroke(ctx, rib, C(0x5E3010, 0.34 - abs(t) * 0.08), 4.6 * u)
            withState(ctx) {
                ctx.translateBy(x: 4.5 * u, y: 0)
                stroke(ctx, rib, C(0xFFE8C2, 0.40 - abs(t) * 0.16), 2.6 * u)
            }
        }
        // Crown and foot shading, then a specular streak.
        fillGradient(ctx, CGRect(x: cx - domeW / 2, y: domeBase - domeH, width: domeW, height: domeH * 0.34),
                     [(0, C(0x4A2408, 0.55)), (1, C(0x4A2408, 0))])
        fillGradient(ctx, CGRect(x: cx - domeW / 2, y: domeBase - 44 * u, width: domeW, height: 60 * u),
                     [(0, C(0x3A1C06, 0)), (1, C(0x3A1C06, 0.62))])
        withState(ctx) {
            ctx.translateBy(x: cx - domeW * 0.30, y: domeBase - domeH * 0.62)
            ctx.rotate(by: 0.16)
            glow(ctx, center: .zero, radius: 90 * u,
                 [(0, C(0xFFF8E8, 0.55)), (1, C(0xFFF8E8, 0))], squash: 2.6)
        }
    }
    stroke(ctx, dome, C(0x3A1C06, 0.65), 2.4 * u)
    // Halo over everything near it, in screen blend so it adds light.
    glow(ctx, center: bulb, radius: domeW * 2.5,
         [(0, C(0xFFC98A, 0.50)), (0.35, C(0xE88F44, 0.22)), (1, C(0xE88F44, 0))],
         squash: 0.92, blend: .screen)
    glow(ctx, center: CGPoint(x: cx - 30 * u, y: baseY + 40 * u), radius: 330 * u,
         [(0, C(0xFFBE78, 0.42)), (1, C(0xFFBE78, 0))], squash: 0.20, blend: .screen)
}

/// A cylinder standing on a surface — knobs, arm bases, cue levers.
func drawCylinder(_ ctx: CGContext, center: CGPoint, rx: CGFloat, squash: CGFloat,
                  height: CGFloat, top: [CGColor], warm: Bool, knurled: Bool = false, u: CGFloat = 1) {
    let ry = rx * squash
    if height > 1 {
        let body = CGMutablePath()
        body.move(to: CGPoint(x: center.x - rx, y: center.y - height))
        body.addLine(to: CGPoint(x: center.x - rx, y: center.y))
        body.addQuadCurve(to: CGPoint(x: center.x + rx, y: center.y),
                          control: CGPoint(x: center.x, y: center.y + ry * 2))
        body.addLine(to: CGPoint(x: center.x + rx, y: center.y - height))
        body.closeSubpath()
        fillGradient(ctx, body,
                     [(0, C(0x1E1A16)), (0.26, warm ? C(0x6E5A44) : C(0x5C554A)),
                      (0.46, warm ? C(0xC8A87E) : C(0xB4AA98)), (0.66, C(0x4A4238)), (1, C(0x171310))],
                     from: CGPoint(x: center.x - rx, y: 0), to: CGPoint(x: center.x + rx, y: 0))
        if knurled {
            withClip(ctx, body) {
                var x = center.x - rx
                while x < center.x + rx {
                    stroke(ctx, linePath(CGPoint(x: x, y: center.y - height),
                                         CGPoint(x: x, y: center.y + ry)),
                           C(0x000000, 0.32), 1.6 * u)
                    x += 5 * u
                }
            }
        }
    }
    let cap = CGPoint(x: center.x, y: center.y - height)
    fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: cap, rx: rx, ry: ry), transform: nil),
                 top.enumerated().map { (CGFloat($0.offset) / CGFloat(max(top.count - 1, 1)), $0.element) },
                 from: CGPoint(x: cap.x - rx, y: cap.y - ry), to: CGPoint(x: cap.x + rx, y: cap.y + ry))
    stroke(ctx, CGPath(ellipseIn: ellipseRect(center: cap, rx: rx, ry: ry), transform: nil),
           C(0x000000, 0.38), 1.6 * u)
}

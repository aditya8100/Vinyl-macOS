import AppKit
import Foundation

// Turntable: the original view, looking down at the desk. Same record and
// tonearm code as the rooms, just far less foreshortening.

struct TopLayout {
    var size: CGSize, u: CGFloat
    var plinth: Quad
    var platter: Platter
    var sleeveCenter: CGPoint
    var sleeveSize: CGFloat
    var knob: CGPoint
    var led: CGPoint
    var badge: CGPoint
}

func rotatedQuad(center: CGPoint, w: CGFloat, h: CGFloat, angle: CGFloat) -> Quad {
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
        CGPoint(x: center.x + x * cos(angle) - y * sin(angle),
                y: center.y + x * sin(angle) + y * cos(angle))
    }
    return Quad(tl: p(-w / 2, -h / 2), tr: p(w / 2, -h / 2),
                br: p(w / 2, h / 2), bl: p(-w / 2, h / 2))
}

func topLayout(_ size: CGSize) -> TopLayout {
    let W = size.width, H = size.height, u = unit(size)
    let pw = 896 * u, ph = 694 * u
    let cx = W * 0.638, cy = H * 0.487
    let inset = 30 * u
    let plinth = Quad(tl: CGPoint(x: cx - pw / 2 + inset, y: cy - ph / 2),
                      tr: CGPoint(x: cx + pw / 2 - inset, y: cy - ph / 2),
                      br: CGPoint(x: cx + pw / 2, y: cy + ph / 2),
                      bl: CGPoint(x: cx - pw / 2, y: cy + ph / 2))
    let center = CGPoint(x: cx - 116 * u, y: cy - 6 * u)
    let platter = Platter(center: center, radius: 294 * u, squash: 0.905,
                          pivot: CGPoint(x: cx + 296 * u, y: cy - 238 * u),
                          rest: CGPoint(x: cx + 352 * u, y: cy + 30 * u))
    return TopLayout(size: size, u: u, plinth: plinth, platter: platter,
                     sleeveCenter: CGPoint(x: max(W * 0.222, 300 * u), y: H * 0.582),
                     sleeveSize: 574 * u,
                     knob: CGPoint(x: cx + 330 * u, y: cy + ph / 2 - 88 * u),
                     led: CGPoint(x: cx + 236 * u, y: cy + ph / 2 - 58 * u),
                     badge: CGPoint(x: cx - pw / 2 + 118 * u, y: cy + ph / 2 - 62 * u))
}

extension SceneRenderer {
    func paintTopDown(size: CGSize, scale: CGFloat, showBackground: Bool) -> CGImage? {
        let L = topLayout(size)
        let W = size.width, H = size.height, u = L.u
        guard showBackground else { return nil }
        return renderImage(size: size, scale: scale) { ctx in
            if showBackground {
                // Desk fills the frame, with just enough perspective that the
                // far boards are narrower than the near ones.
                let quad = Quad(tl: CGPoint(x: -W * 0.04, y: -H * 0.10),
                                tr: CGPoint(x: W * 1.04, y: -H * 0.10),
                                br: CGPoint(x: W * 1.24, y: H * 1.12),
                                bl: CGPoint(x: -W * 0.24, y: H * 1.12))
                if let wood = cachedTexture("desk-top", {
                    woodTexture(width: 1900, height: 1320, palette: .mahogany,
                                planks: 7, seed: 41, knots: 5)
                }), let t = warpInPoints(wood, to: quad, scale: scale) {
                    drawImage(ctx, t.0, in: t.1)
                }
                fillGradient(ctx, CGRect(origin: .zero, size: size),
                             [(0, C(0x2E1A0A, 0.30)), (0.45, C(0x2E1A0A, 0)), (1, C(0x1E0F04, 0.38))])
                glow(ctx, center: CGPoint(x: W * 0.24, y: H * 0.20), radius: W * 0.62,
                     [(0, C(0xFFDCAC, 0.36)), (1, C(0xFFDCAC, 0))], squash: 0.8, blend: .screen)
                drawBlinds(ctx, size: size, clip: CGRect(origin: .zero, size: size), u: u,
                           scale: scale, angle: 0.54, spacing: 238 * u,
                           shadow: 0.24, light: 0.13, fadeFrom: 0.2, fadeTo: 1.0)
                drawRecordBrush(ctx, center: CGPoint(x: W * 0.90, y: H * 0.90), u: u, scale: scale)
            }
            if showBackground {
                drawCup(ctx, center: CGPoint(x: W * 0.922, y: H * 0.150), u: u, scale: scale)
                drawFinish(ctx, size: size, scene: .turntable)
            }
        }
    }

    func topFurniture(size: CGSize, scale: CGFloat, showBackground: Bool) -> (CGImage, CGRect)? {
        let L = topLayout(size)
        let u = L.u
        let rect = L.plinth.bounds.insetBy(dx: -190 * u, dy: -170 * u)
            .intersection(CGRect(origin: .zero, size: size))
        guard let image = renderImage(size: rect.size, scale: scale, { ctx in
            ctx.translateBy(x: -rect.minX, y: -rect.minY)
            if !showBackground {
                drawSoftPath(ctx, L.plinth.moved(dx: 26 * u, dy: 44 * u).path,
                             C(0x000000, 0.42), blur: 36 * u, scale: scale)
            }
            drawTopPlinth(ctx, L, scale: scale)
        }) else { return nil }
        return (image, rect)
    }

    func drawTopPlinth(_ ctx: CGContext, _ L: TopLayout, scale: CGFloat) {
        let u = L.u, q = L.plinth
        drawSoftPath(ctx, q.moved(dx: 74 * u, dy: 66 * u).path,
                     C(0x140903, 0.48), blur: 40 * u, scale: scale)
        drawSoftPath(ctx, q.moved(dx: 22 * u, dy: 26 * u).path,
                     C(0x0D0502, 0.62), blur: 14 * u, scale: scale)
        // Tight occlusion where the case meets the desk, then its reflection.
        drawSoftPath(ctx, q.moved(dx: 6 * u, dy: 34 * u).path,
                     C(0x080302, 0.86), blur: 6 * u, scale: scale)
        drawSoftPath(ctx, polyPath([CGPoint(x: q.bl.x + 30 * u, y: q.bl.y + 40 * u),
                                    CGPoint(x: q.br.x - 10 * u, y: q.br.y + 40 * u),
                                    CGPoint(x: q.br.x + 90 * u, y: q.br.y + 170 * u),
                                    CGPoint(x: q.bl.x + 110 * u, y: q.bl.y + 176 * u)]),
                     C(0xF0D8B0, 0.12), blur: 30 * u, scale: scale)
        // Case edge visible along the front and the right.
        let edge = 38 * u
        for (quad, shade) in [
            (Quad(tl: q.bl, tr: q.br, br: CGPoint(x: q.br.x, y: q.br.y + edge),
                  bl: CGPoint(x: q.bl.x, y: q.bl.y + edge)), C(0x2E1F14)),
            (Quad(tl: q.br, tr: q.tr, br: CGPoint(x: q.tr.x, y: q.tr.y + edge * 0.8),
                  bl: CGPoint(x: q.br.x, y: q.br.y + edge)), C(0x20150D)),
        ] { fill(ctx, quad.path, shade) }
        if let plate = cachedTexture("plinth-brushed", {
            plinthTexture(width: 1500, height: 1160, base: C(0xCDC0AA), brushed: true)
        }), let t = warpInPoints(plate, to: q, scale: scale) {
            drawImage(ctx, t.0, in: t.1)
        }
        withClip(ctx, q.path) {
            fillGradient(ctx, CGPath(rect: q.bounds, transform: nil),
                         [(0, C(0xFFF3DA, 0.30)), (0.4, C(0xFFF3DA, 0)), (1, C(0x3A2410, 0.26))],
                         from: CGPoint(x: q.bounds.minX, y: q.bounds.minY),
                         to: CGPoint(x: q.bounds.maxX, y: q.bounds.maxY))
            // Sun falls across the deck in the same direction as the desk.
            withState(ctx) {
                ctx.translateBy(x: q.bounds.midX, y: q.bounds.midY)
                ctx.rotate(by: 0.54)
                fillGradient(ctx, CGRect(x: -q.bounds.width, y: -60 * u, width: q.bounds.width * 2, height: 210 * u),
                             [(0, C(0x4E3418, 0)), (0.5, C(0x4E3418, 0.20)), (1, C(0x4E3418, 0))])
            }
        }
        stroke(ctx, q.path, C(0x2A1B0C, 0.40), 2 * u)
        stroke(ctx, Quad(tl: CGPoint(x: q.tl.x + 8 * u, y: q.tl.y + 8 * u),
                         tr: CGPoint(x: q.tr.x - 8 * u, y: q.tr.y + 8 * u),
                         br: CGPoint(x: q.br.x - 8 * u, y: q.br.y - 8 * u),
                         bl: CGPoint(x: q.bl.x + 8 * u, y: q.bl.y - 8 * u)).path,
               C(0xFFFFFF, 0.35), 1.8 * u)
        for corner in [q.point(0.035, 0.045), q.point(0.965, 0.045),
                       q.point(0.035, 0.955), q.point(0.965, 0.955)] {
            fillEllipse(ctx, ellipseRect(center: corner, rx: 9 * u, ry: 8 * u), C(0x8E8271))
            fillEllipse(ctx, ellipseRect(center: corner, rx: 6 * u, ry: 5.4 * u), C(0xCFC2AC))
            stroke(ctx, linePath(CGPoint(x: corner.x - 4 * u, y: corner.y + 2 * u),
                                 CGPoint(x: corner.x + 4 * u, y: corner.y - 2 * u)), C(0x3E362C), 1.8 * u)
        }
        // Platter and mat.
        let p = L.platter, rimR = p.radius * 1.08
        drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(
            center: CGPoint(x: p.center.x + 18 * u, y: p.center.y + 22 * u),
            rx: rimR, ry: rimR * p.squash), transform: nil),
            C(0x140B04, 0.52), blur: 18 * u, scale: scale)
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: CGPoint(x: p.center.x, y: p.center.y + 12 * u),
                                                        rx: rimR, ry: rimR * p.squash), transform: nil),
                     [(0, C(0x4A4238)), (0.5, C(0x7E7463)), (1, C(0x2A251F))],
                     from: CGPoint(x: p.center.x - rimR, y: 0), to: CGPoint(x: p.center.x + rimR, y: 0))
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: p.center, rx: rimR, ry: rimR * p.squash), transform: nil),
                     [(0, C(0xEFE7D6)), (0.30, C(0xB4AA98)), (0.55, C(0xE4DCCB)),
                      (0.80, C(0x8E8271)), (1, C(0x574E40))],
                     from: CGPoint(x: p.center.x - rimR, y: p.center.y - rimR),
                     to: CGPoint(x: p.center.x + rimR, y: p.center.y + rimR))
        for i in 0..<144 {
            let a = CGFloat(i) / 144 * .pi * 2
            let rr = rimR * 0.965
            fillEllipse(ctx, ellipseRect(center: CGPoint(x: p.center.x + cos(a) * rr,
                                                         y: p.center.y + sin(a) * rr * p.squash),
                                         rx: 4 * u, ry: 3.8 * u), C(0x2A241C, 0.75))
        }
        fillEllipse(ctx, ellipseRect(center: p.center, rx: p.radius * 1.015, ry: p.radius * 1.015 * p.squash),
                    C(0x1B1713))
        drawCylinder(ctx, center: p.pivot, rx: 62 * u, squash: p.squash, height: 14 * u,
                     top: [C(0x4A4238), C(0x2A251F), C(0x171310)], warm: false, u: u)
        drawCylinder(ctx, center: CGPoint(x: p.pivot.x, y: p.pivot.y - 12 * u), rx: 42 * u,
                     squash: p.squash, height: 18 * u,
                     top: [C(0xDCD0BA), C(0x9B8E77), C(0x574E40)], warm: false, u: u)
        drawCylinder(ctx, center: p.rest, rx: 16 * u, squash: p.squash, height: 30 * u,
                     top: [C(0xE6DAC4), C(0x9B8E77), C(0x574E40)], warm: false, u: u)
        // Cueing lever and anti-skate dial.
        stroke(ctx, linePath(CGPoint(x: p.pivot.x + 66 * u, y: p.pivot.y + 58 * u),
                             CGPoint(x: p.pivot.x + 128 * u, y: p.pivot.y + 34 * u)), C(0x3A332A), 7 * u)
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: p.pivot.x + 132 * u, y: p.pivot.y + 32 * u),
                                     rx: 14 * u, ry: 11 * u), C(0x241F19))
        drawCylinder(ctx, center: CGPoint(x: p.pivot.x + 92 * u, y: p.pivot.y - 66 * u), rx: 24 * u,
                     squash: p.squash, height: 12 * u,
                     top: [C(0xCFC2AC), C(0x8E8271), C(0x574E40)], warm: false, knurled: true, u: u)
        // Big wooden speed knob, start key, badge, and the 45 adapter.
        drawCylinder(ctx, center: L.knob, rx: 52 * u, squash: p.squash, height: 24 * u,
                     top: [C(0xA87C50), C(0x7A5630), C(0x4A3016)], warm: false, knurled: true, u: u)
        stroke(ctx, linePath(CGPoint(x: L.knob.x, y: L.knob.y - 24 * u),
                             CGPoint(x: L.knob.x - 26 * u, y: L.knob.y - 24 * u - 20 * u)),
               C(0xFFF0D8, 0.9), 4 * u)
        for (label, a) in [("33", CGFloat(-2.35)), ("45", CGFloat(-0.75)), ("78", CGFloat(0.55))] {
            let q2 = CGPoint(x: L.knob.x + cos(a) * 82 * u, y: L.knob.y + sin(a) * 82 * u * p.squash - 10 * u)
            drawText(ctx, label, in: CGRect(x: q2.x - 24 * u, y: q2.y - 12 * u, width: 48 * u, height: 24 * u),
                     TextStyle(font: labelFont(19 * u, weight: .semibold), color: NS(0x4A3C28, 0.9),
                               alignment: .center))
        }
        let key = CGRect(x: L.led.x - 62 * u, y: L.led.y - 20 * u, width: 76 * u, height: 42 * u)
        withShadow(ctx, dy: 4 * u, blur: 8 * u, C(0x000000, 0.4)) {
            fillGradient(ctx, rounded(key, 8 * u),
                         [(0, C(0xE4DCCB)), (1, C(0xA99C87))],
                         from: CGPoint(x: key.minX, y: key.minY), to: CGPoint(x: key.minX, y: key.maxY))
        }
        drawText(ctx, "START", in: key.offsetBy(dx: 0, dy: 11 * u),
                 TextStyle(font: labelFont(15 * u, weight: .bold), color: NS(0x4A3C28),
                           tracking: 2.4 * u, alignment: .center))
        let badge = CGRect(x: L.badge.x - 78 * u, y: L.badge.y - 18 * u, width: 156 * u, height: 36 * u)
        fillGradient(ctx, rounded(badge, 6 * u), [(0, C(0x3A332A)), (1, C(0x171310))],
                     from: CGPoint(x: badge.minX, y: badge.minY), to: CGPoint(x: badge.minX, y: badge.maxY))
        drawText(ctx, "V I N Y L", in: badge.offsetBy(dx: 0, dy: 7 * u),
                 TextStyle(font: labelFont(18 * u, weight: .semibold), color: NS(0xE8D2AE),
                           tracking: 3.4 * u, alignment: .center))
        drawCylinder(ctx, center: CGPoint(x: q.point(0.09, 0.10).x, y: q.point(0.09, 0.10).y),
                     rx: 34 * u, squash: p.squash, height: 10 * u,
                     top: [C(0xDCD0BA), C(0x9B8E77), C(0x574E40)], warm: false, u: u)
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: q.point(0.09, 0.10).x, y: q.point(0.09, 0.10).y - 10 * u),
                                     rx: 12 * u, ry: 11 * u), C(0x241F19))
    }

    func drawCup(_ ctx: CGContext, center: CGPoint, u: CGFloat, scale: CGFloat) {
        let squash: CGFloat = 0.92
        drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(
            center: CGPoint(x: center.x + 42 * u, y: center.y + 40 * u), rx: 104 * u, ry: 96 * u * squash),
            transform: nil), C(0x140903, 0.46), blur: 22 * u, scale: scale)
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: center, rx: 104 * u, ry: 104 * u * squash), transform: nil),
                     [(0, C(0xF2EADD)), (0.6, C(0xD8CCB4)), (1, C(0xA8987C))],
                     from: CGPoint(x: center.x - 100 * u, y: center.y - 100 * u),
                     to: CGPoint(x: center.x + 100 * u, y: center.y + 100 * u))
        stroke(ctx, CGPath(ellipseIn: ellipseRect(center: center, rx: 82 * u, ry: 82 * u * squash), transform: nil),
               C(0x8A7A62, 0.45), 3 * u)
        // Handle, then the cup over it.
        let handle = CGMutablePath()
        handle.addArc(center: CGPoint(x: center.x + 82 * u, y: center.y + 6 * u), radius: 38 * u,
                      startAngle: -1.2, endAngle: 1.2, clockwise: false)
        stroke(ctx, handle, C(0xB4A488), 17 * u)
        stroke(ctx, handle, C(0xEDE6DA), 11 * u)
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: center, rx: 76 * u, ry: 76 * u * squash), transform: nil),
                     [(0, C(0xFBF6EC)), (0.55, C(0xE0D4BC)), (1, C(0xB09E82))],
                     from: CGPoint(x: center.x - 76 * u, y: center.y - 76 * u),
                     to: CGPoint(x: center.x + 76 * u, y: center.y + 76 * u))
        let coffee = ellipseRect(center: center, rx: 64 * u, ry: 64 * u * squash)
        fillGradient(ctx, CGPath(ellipseIn: coffee, transform: nil),
                     [(0, C(0x6E4426)), (0.45, C(0x3E2412)), (1, C(0x1E1006))],
                     from: CGPoint(x: center.x - 64 * u, y: center.y - 64 * u),
                     to: CGPoint(x: center.x + 64 * u, y: center.y + 64 * u))
        withClip(ctx, CGPath(ellipseIn: coffee, transform: nil)) {
            // Crema swirl and one window reflection.
            for i in 0..<7 {
                let r = CGFloat(12 + i * 8) * u
                let p = CGMutablePath()
                p.addArc(center: CGPoint(x: center.x - 8 * u, y: center.y), radius: r,
                         startAngle: CGFloat(i) * 0.7, endAngle: CGFloat(i) * 0.7 + 3.4, clockwise: false)
                stroke(ctx, p, C(0xC89868, 0.30 - CGFloat(i) * 0.03), 5 * u)
            }
            glow(ctx, center: CGPoint(x: center.x - 26 * u, y: center.y - 24 * u), radius: 34 * u,
                 [(0, C(0xFFF3DA, 0.55)), (1, C(0xFFF3DA, 0))], squash: 0.6)
        }
        stroke(ctx, CGPath(ellipseIn: coffee, transform: nil), C(0x7A5C3E, 0.6), 2.4 * u)
    }

    func drawRecordBrush(_ ctx: CGContext, center: CGPoint, u: CGFloat, scale: CGFloat) {
        withState(ctx) {
            ctx.translateBy(x: center.x, y: center.y)
            ctx.rotate(by: -0.38)
            drawSoftPath(ctx, rounded(CGRect(x: -118 * u, y: -14 * u, width: 260 * u, height: 52 * u), 12 * u),
                         C(0x120702, 0.46), blur: 14 * u, scale: scale)
            if let wood = cachedTexture("oak-small", {
                woodTexture(width: 1000, height: 260, palette: .oak, planks: 2, seed: 5, knots: 0)
            }) {
                withClip(ctx, rounded(CGRect(x: -140 * u, y: -30 * u, width: 280 * u, height: 60 * u), 14 * u)) {
                    drawImage(ctx, wood, in: CGRect(x: -140 * u, y: -80 * u, width: 280 * u, height: 170 * u))
                    fillGradient(ctx, CGRect(x: -140 * u, y: -30 * u, width: 280 * u, height: 60 * u),
                                 [(0, C(0xFFF0D8, 0.22)), (1, C(0x1E1004, 0.42))])
                }
            }
            // Velvet pad and a thumb groove.
            fillGradient(ctx, rounded(CGRect(x: -118 * u, y: -19 * u, width: 196 * u, height: 38 * u), 9 * u),
                         [(0, C(0x2E2230)), (0.5, C(0x17121C)), (1, C(0x0D0A10))],
                         from: CGPoint(x: 0, y: -19 * u), to: CGPoint(x: 0, y: 19 * u))
            var x = -112 * u
            while x < 72 * u {
                stroke(ctx, linePath(CGPoint(x: x, y: -17 * u), CGPoint(x: x + 3 * u, y: 17 * u)),
                       C(0x6E5A78, 0.20), 1.6 * u)
                x += 5 * u
            }
            drawText(ctx, "VINYL", in: CGRect(x: 86 * u, y: -9 * u, width: 52 * u, height: 18 * u),
                     TextStyle(font: labelFont(13 * u, weight: .bold), color: NS(0x4A3016, 0.85),
                               tracking: 2 * u, alignment: .center))
        }
    }

    /// A cover lying flat, with the shadow falling the way the sun does.
    func flatSleeve(center: CGPoint, size: CGFloat, angle: CGFloat, art: CGImage,
                    u: CGFloat, scale: CGFloat, dim: CGFloat = 0) -> (CGImage, CGRect)? {
        let quad = rotatedQuad(center: center, w: size, h: size * 0.91, angle: angle)
        let rect = quad.bounds.insetBy(dx: -140 * u, dy: -110 * u)
        guard let image = renderImage(size: rect.size, scale: scale, { ctx in
            ctx.translateBy(x: -rect.minX, y: -rect.minY)
            drawSoftPath(ctx, quad.moved(dx: 62 * u, dy: 58 * u).path,
                         C(0x140903, 0.46), blur: 30 * u, scale: scale)
            drawSoftPath(ctx, quad.moved(dx: 16 * u, dy: 18 * u).path,
                         C(0x0D0502, 0.52), blur: 11 * u, scale: scale)
            fill(ctx, quad.moved(dx: 0, dy: 7 * u).path, C(0x2A1C10))
            let px = Int(min(size * scale * 1.05, 1200))
            if let flat = sleeveImage(size: max(px, 300), art: art, warm: false, dim: dim, gloss: 0.75),
               let warped = warpInPoints(flat, to: quad, scale: scale) {
                drawImage(ctx, warped.0, in: warped.1)
            }
            // Sun raking across the jacket.
            withClip(ctx, quad.path) {
                withState(ctx) {
                    ctx.translateBy(x: center.x, y: center.y)
                    ctx.rotate(by: 0.54)
                    fillGradient(ctx, CGRect(x: -size, y: 40 * u, width: size * 2, height: 230 * u),
                                 [(0, C(0x3A2208, 0)), (0.5, C(0x3A2208, 0.24)), (1, C(0x3A2208, 0))])
                    fillGradient(ctx, CGRect(x: -size, y: -300 * u, width: size * 2, height: 200 * u),
                                 [(0, C(0xFFDCAC, 0)), (0.5, C(0xFFDCAC, 0.14)), (1, C(0xFFDCAC, 0))])
                }
            }
        }) else { return nil }
        return (image, rect)
    }

    func topPieces(size: CGSize, scale: CGFloat, _ input: SceneInput) -> ScenePieces {
        let L = topLayout(size)
        let W = size.width, H = size.height, u = L.u
        var under: [(CGImage, CGRect)] = []
        if let furniture = cachedLayer("furniture-top|\(Int(W))x\(Int(H))|\(scale)|\(input.showBackground)", {
            topFurniture(size: size, scale: scale, showBackground: input.showBackground)
        }) { under.append(furniture) }
        // The record you just took off, peeking out from under the new one.
        if let old = input.previousArt {
            if let l = cachedLayer("top-prev|\(input.artGeneration)|\(Int(W))x\(Int(H))|\(scale)", {
                flatSleeve(center: CGPoint(x: L.sleeveCenter.x - 34 * u, y: L.sleeveCenter.y + 40 * u),
                           size: L.sleeveSize * 0.99, angle: 0.055, art: old,
                           u: u, scale: scale, dim: 0.14)
            }) { under.append(l) }
        }
        let sleeve = cachedLayer("top-cur|\(input.artGeneration)|\(Int(W))x\(Int(H))|\(scale)") {
            flatSleeve(center: L.sleeveCenter, size: L.sleeveSize, angle: -0.07,
                       art: input.art, u: u, scale: scale)
        }
        let place = TextPlacement(
            wall: CGRect(x: 54 * u, y: H * 0.045, width: min(W * 0.46, 760 * u), height: H * 0.24),
            vellum: rotatedQuad(center: CGPoint(x: max(W * 0.185, 230 * u), y: H * 0.235),
                                w: 372 * u, h: 364 * u, angle: 0.065),
            subtitlesY: H * 0.905,
            nowPlaying: CGPoint(x: 62 * u, y: H - 186 * u),
            nowPlayingWidth: min(560 * u, W * 0.42),
            ink: NS(0xFFF1DC, 0.97), faintInk: NS(0xFFE2BC, 0.52),
            deskInk: NS(0xFFF1DC), warm: false)
        return ScenePieces(
            under: under, sleeve: sleeve, platter: L.platter, placement: place,
            warm: false, led: CGPoint(x: L.led.x + 34 * u, y: L.led.y),
            sleeveOffset: { t in CGPoint(x: -(1 - t) * 46 * u, y: (1 - t) * 20 * u) })
    }
}

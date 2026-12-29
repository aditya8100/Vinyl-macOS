import AppKit
import Foundation

// Listening Room and After Hours share one set of furniture and differ where
// it counts: the light, the picture, and what stands on the right of the desk.

struct RoomLayout {
    var size: CGSize, u: CGFloat, horizon: CGFloat
    var sleeve: Quad
    var standY: CGFloat
    var plinthTop: Quad
    var plinthFrontBottom: CGFloat
    var platter: Platter
    var frame: CGRect
    var propCX: CGFloat           // speaker or lamp
    var propBaseY: CGFloat
    var stackCenter: CGPoint
    var stackWidth: CGFloat
    var knob: CGPoint
    var led: CGPoint
}

func roomLayout(_ size: CGSize, _ scene: SceneKind) -> RoomLayout {
    let W = size.width, H = size.height, u = unit(size)
    let horizon = H * 0.525
    let sleeveW = 468 * u, sleeveH = 402 * u
    let deckCX = W * (scene == .afterHours ? 0.515 : 0.522)
    // The sleeve keeps a clear gap from the deck on every shape of display.
    // Anchoring both to frame fractions let them collide on squarer screens,
    // where the furniture stays the same size but the wall gets narrower.
    let scx = max(min(W * 0.198, deckCX - 314 * u - 54 * u - sleeveW / 2),
                  sleeveW / 2 + 36 * u)
    let sBottom = horizon + 192 * u
    let sTop = sBottom - sleeveH
    let sleeve = Quad(tl: CGPoint(x: scx - sleeveW / 2 + 20 * u, y: sTop + 16 * u),
                      tr: CGPoint(x: scx + sleeveW / 2 - 8 * u, y: sTop),
                      br: CGPoint(x: scx + sleeveW / 2, y: sBottom),
                      bl: CGPoint(x: scx - sleeveW / 2 + 4 * u, y: sBottom + 5 * u))
    let tcx = deckCX
    let pw = 628 * u
    let backY = horizon + 10 * u, frontY = horizon + 218 * u
    let inset = 40 * u
    let top = Quad(tl: CGPoint(x: tcx - pw / 2 + inset, y: backY),
                   tr: CGPoint(x: tcx + pw / 2 - inset, y: backY),
                   br: CGPoint(x: tcx + pw / 2, y: frontY),
                   bl: CGPoint(x: tcx - pw / 2, y: frontY))
    let center = CGPoint(x: tcx - 62 * u, y: (backY + frontY) / 2 + 12 * u)
    let platter = Platter(center: center, radius: 198 * u, squash: 0.405,
                          pivot: CGPoint(x: tcx + 212 * u, y: backY + 66 * u),
                          rest: CGPoint(x: tcx + 266 * u, y: backY + 138 * u))
    let frameW = (scene == .afterHours ? 386 : 408) * u
    let frameH = frameW * 0.78
    let frameCX = W * (scene == .afterHours ? 0.752 : 0.802)
    // The stack is sized and placed by the room left beside the deck, for
    // the same reason the sleeve is: a frame fraction collides on squarer
    // displays, and moving the deck right made that worse.
    let deckRight = tcx + pw / 2
    let stackW = min(352 * u, max(W - deckRight - 76 * u, 180 * u))
    let stackCX = min(max(W * (scene == .afterHours ? 0.778 : 0.728),
                          deckRight + 44 * u + stackW / 2),
                      W - stackW / 2 - 24 * u)
    return RoomLayout(
        size: size, u: u, horizon: horizon, sleeve: sleeve, standY: sBottom,
        plinthTop: top, plinthFrontBottom: frontY + 96 * u, platter: platter,
        frame: CGRect(x: frameCX - frameW / 2, y: max(horizon - 483 * u, 30 * u), width: frameW, height: frameH),
        propCX: W * (scene == .afterHours ? 0.892 : 0.856),
        propBaseY: horizon + (scene == .afterHours ? 187 : 176) * u,
        stackCenter: CGPoint(x: stackCX, y: horizon + 292 * u), stackWidth: stackW,
        knob: CGPoint(x: tcx + 244 * u, y: frontY - 26 * u),
        led: CGPoint(x: tcx + 192 * u, y: frontY - 20 * u))
}

extension SceneRenderer {
    func paintRoom(size: CGSize, scale: CGFloat, scene: SceneKind, showBackground: Bool) -> CGImage? {
        let L = roomLayout(size, scene)
        let W = size.width, H = size.height, u = L.u
        let night = scene == .afterHours
        guard showBackground else { return nil }
        return renderImage(size: size, scale: scale) { ctx in
            if showBackground {
              // Backdrop painted apart and softened a touch: a camera focused
              // on the deck wouldn't hold the far wall this sharp, and that
              // difference is a lot of what separates a photo from a drawing.
              let backdrop = renderImage(size: size, scale: scale) { ctx in
                paintWall(ctx, L, scene: scene, scale: scale)
                paintDesk(ctx, L, scene: scene, scale: scale)
                drawCable(ctx, L, warm: night, scale: scale)
                // The picture hangs on the wall, so it comes after both; its
                // shadow and backlight fall across the join.
                let art = night
                    ? cachedTexture("still-life") { stillLifePainting(width: 1000, height: 780) }
                    : cachedTexture("seascape") { seascapePrint(width: 1000, height: 780) }
                drawFramedPicture(ctx, rect: L.frame, art: art, u: u,
                                  tint: night ? C(0x2E1604, 0.46) : nil,
                                  scale: scale, backlight: night)
                if night {
                    drawLamp(ctx, cx: L.propCX, baseY: L.propBaseY, u: u, scale: scale)
                } else {
                    drawSpeaker(ctx, cx: L.propCX, baseY: L.propBaseY, u: u,
                                scale: scale, warm: false)
                }
              }
              if let backdrop, let soft = blurred(backdrop, radius: 0.75 * u * scale) {
                  drawImage(ctx, soft, in: CGRect(origin: .zero, size: size))
              }
            }
            if showBackground {
                // Light doesn't stop at objects. One pass of haze over the
                // whole room is what makes the pieces belong to each other.
                if night {
                    glow(ctx, center: CGPoint(x: W * 0.90, y: H * 0.44), radius: W * 0.62,
                         [(0, C(0xE88F44, 0.20)), (1, C(0xE88F44, 0))], squash: 0.9, blend: .screen)
                    fillGradient(ctx, CGRect(x: 0, y: 0, width: W, height: H),
                                 [(0, C(0x120702, 0.42)), (0.42, C(0x120702, 0)), (1, C(0x0D0502, 0.30))])
                } else {
                    glow(ctx, center: CGPoint(x: W * 0.10, y: H * 0.18), radius: W * 0.66,
                         [(0, C(0xFFF0D2, 0.26)), (1, C(0xFFF0D2, 0))], squash: 0.9, blend: .screen)
                    fillGradient(ctx, CGRect(x: 0, y: 0, width: W, height: H),
                                 [(0, C(0x4A2E14, 0.10)), (0.5, C(0x4A2E14, 0)), (1, C(0x2E1808, 0.20))])
                }
                drawFinish(ctx, size: size, scene: scene)
            }
        }
    }

    /// Stand and deck at full display scale, cropped to where they actually
    /// are. The backdrop behind them is soft and small; these carry the detail.
    func roomFurniture(size: CGSize, scale: CGFloat, scene: SceneKind,
                       showBackground: Bool) -> (CGImage, CGRect)? {
        let L = roomLayout(size, scene)
        let u = L.u, night = scene == .afterHours
        let left = max(L.sleeve.bl.x - 110 * u, 0)
        let right = min(L.plinthTop.br.x + 300 * u, size.width)
        let rect = CGRect(x: left, y: L.horizon - 30 * u, width: right - left,
                          height: L.plinthFrontBottom - L.horizon + 230 * u)
        guard let image = renderImage(size: rect.size, scale: scale, { ctx in
            ctx.translateBy(x: -rect.minX, y: -rect.minY)
            if !showBackground {
                drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(
                    center: CGPoint(x: (L.plinthTop.bl.x + L.plinthTop.br.x) / 2 + 20 * u,
                                    y: L.plinthFrontBottom + 26 * u),
                    rx: 400 * u, ry: 52 * u), transform: nil),
                    C(0x000000, 0.40), blur: 30 * u, scale: scale)
                drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(
                    center: CGPoint(x: (L.sleeve.bl.x + L.sleeve.br.x) / 2 + 14 * u, y: L.standY + 42 * u),
                    rx: 290 * u, ry: 38 * u), transform: nil),
                    C(0x000000, 0.36), blur: 26 * u, scale: scale)
            }
            drawStand(ctx, L, warm: night, scale: scale)
            drawPlinth(ctx, L, warm: night, scale: scale, cables: showBackground)
        }) else { return nil }
        return (image, rect)
    }

    /// Sun through venetian blinds: soft bars of shadow with brighter gaps,
    /// plus the heavier shadow of the window frame itself. Blurred as one
    /// layer and faded across the wall, because hard-edged stripes are the
    /// fastest way to make a painted room look like a diagram.
    func drawBlinds(_ ctx: CGContext, size: CGSize, clip: CGRect, u: CGFloat,
                    scale: CGFloat, angle: CGFloat, spacing: CGFloat,
                    shadow: CGFloat, light: CGFloat, fadeFrom: CGFloat = 0.05,
                    fadeTo: CGFloat = 0.92, offset: CGFloat = 0) {
        let layerScale = max(scale / 2, 0.5)
        guard let raw = renderImage(size: size, scale: layerScale, { c in
            withState(c) {
                c.translateBy(x: size.width / 2, y: size.height / 2)
                c.rotate(by: angle)
                let span = max(size.width, size.height) * 1.6
                var y = -span / 2 + offset.truncatingRemainder(dividingBy: spacing)
                var i = 0
                while y < span / 2 {
                    // Slats aren't perfectly even, and neither is the light.
                    let jitter = CGFloat(sin(Double(i) * 12.9898) * 0.5 + 0.5)
                    fill(c, CGRect(x: -span / 2, y: y, width: span, height: spacing * (0.34 + jitter * 0.10)),
                         C(0x5E4020, shadow * (0.72 + jitter * 0.38)))
                    fill(c, CGRect(x: -span / 2, y: y + spacing * 0.46, width: span, height: spacing * 0.30),
                         C(0xFFF3DA, light * (0.6 + jitter * 0.5)))
                    y += spacing; i += 1
                }
                // Window mullions and the ladder cords.
                for x in [-0.62, -0.20, 0.24, 0.66] as [CGFloat] {
                    fill(c, CGRect(x: x * size.width - 15 * u, y: -span / 2, width: 30 * u, height: span),
                         C(0x4E3418, shadow * 0.72))
                }
                for x in [-0.41, 0.02, 0.45] as [CGFloat] {
                    fill(c, CGRect(x: x * size.width - 2.5 * u, y: -span / 2, width: 5 * u, height: span),
                         C(0x4E3418, shadow * 0.8))
                }
            }
            // Fade the whole pattern out away from the window.
            c.setBlendMode(.destinationIn)
            fillGradient(c, CGRect(origin: .zero, size: size),
                         [(0, C(0x000000, 1)), (fadeFrom + 0.25, C(0x000000, 0.92)),
                          (fadeTo, C(0x000000, 0.14)), (1, C(0x000000, 0.05))],
                         vertical: false)
        }), let soft = blurred(raw, radius: 13 * u * layerScale) else { return }
        withClip(ctx, CGPath(rect: clip, transform: nil)) {
            drawImage(ctx, soft, in: CGRect(origin: .zero, size: size))
        }
    }

    func paintWall(_ ctx: CGContext, _ L: RoomLayout, scene: SceneKind, scale: CGFloat) {
        let W = L.size.width, H = L.size.height, u = L.u
        let wall = CGRect(x: 0, y: 0, width: W, height: L.horizon + 4 * u)
        if scene == .afterHours {
            fillGradient(ctx, wall, [(0, C(0x3A1E0A)), (0.38, C(0x74431E)),
                                     (0.78, C(0x8F5A2C)), (1, C(0x673C18))])
            // Lamp on the right, a second warmer room beyond the left edge.
            glow(ctx, center: CGPoint(x: W * 0.90, y: H * 0.42), radius: W * 0.54,
                 [(0, C(0xF0B070, 0.78)), (0.35, C(0xD9823E, 0.40)), (1, C(0xD9823E, 0))], squash: 0.95)
            glow(ctx, center: CGPoint(x: W * 0.02, y: H * 0.50), radius: W * 0.36,
                 [(0, C(0xF0A868, 0.55)), (1, C(0xF0A868, 0))], squash: 0.8)
            glow(ctx, center: CGPoint(x: W * 0.48, y: H * 0.02), radius: W * 0.5,
                 [(0, C(0x1E0F04, 0.55)), (1, C(0x1E0F04, 0))], squash: 0.55)
        } else {
            fillGradient(ctx, wall, [(0, C(0xD6C2A2)), (0.34, C(0xE9DCC2)),
                                     (0.80, C(0xE2D0B0)), (1, C(0xC8B08A))])
            glow(ctx, center: CGPoint(x: W * 0.08, y: H * 0.16), radius: W * 0.62,
                 [(0, C(0xFFF6E0, 0.85)), (1, C(0xFFF6E0, 0))], squash: 0.85)
            glow(ctx, center: CGPoint(x: W * 0.98, y: H * 0.10), radius: W * 0.44,
                 [(0, C(0xA8845C, 0.40)), (1, C(0xA8845C, 0))], squash: 0.9)
            drawBlinds(ctx, size: L.size, clip: wall, u: u, scale: scale,
                       angle: 0.37, spacing: 108 * u, shadow: 0.16, light: 0.15)
        }
        // Plaster isn't one colour. Broad, barely-there patches break it up.
        var rng = RNG(scene == .afterHours ? 81 : 80)
        withClip(ctx, CGPath(rect: wall, transform: nil)) {
            for _ in 0..<22 {
                let c = CGPoint(x: CGFloat(rng.range(0, W)), y: CGFloat(rng.range(0, L.horizon)))
                let warm = rng.next() > 0.5
                glow(ctx, center: c, radius: CGFloat(rng.range(90, 340)) * u,
                     [(0, withAlpha(warm ? C(0xB08A5C) : C(0xFFF2DC), CGFloat(rng.range(0.05, 0.13)))),
                      (1, C(0xFFFFFF, 0))], squash: 0.75)
            }
            addGrain(ctx, in: wall, alpha: 0.08)
        }
        // Where the desk meets the wall: a soft occlusion line, not a rule.
        fillGradient(ctx, CGRect(x: 0, y: L.horizon - 46 * u, width: W, height: 50 * u),
                     [(0, C(0x2A1808, 0)), (1, C(0x2A1808, scene == .afterHours ? 0.55 : 0.34))])
    }

    func paintDesk(_ ctx: CGContext, _ L: RoomLayout, scene: SceneKind, scale: CGFloat) {
        let W = L.size.width, H = L.size.height, u = L.u
        let night = scene == .afterHours
        // One warped plank top. The far edge is much narrower than the near
        // one, so the grain and the board seams converge by themselves.
        let quad = Quad(tl: CGPoint(x: -W * 0.06, y: L.horizon),
                        tr: CGPoint(x: W * 1.06, y: L.horizon),
                        br: CGPoint(x: W * 1.55, y: H + H * 0.22),
                        bl: CGPoint(x: -W * 0.55, y: H + H * 0.22))
        if let wood = cachedTexture("desk-\(night ? "night" : "day")", {
            woodTexture(width: 2400, height: 1500,
                        palette: night ? WoodPalette(base: C(0x6E3A18), light: C(0x9E6432),
                                                     dark: C(0x4A2510), deep: C(0x301606))
                                       : .mahogany,
                        planks: 6, seed: night ? 31 : 7, knots: 4)
        }), let warped = warpInPoints(wood, to: quad, scale: scale) {
            withClip(ctx, CGPath(rect: CGRect(x: 0, y: L.horizon, width: W,
                                              height: H - L.horizon), transform: nil)) {
                drawImage(ctx, warped.0, in: warped.1)
            }
        }
        let desk = CGRect(x: 0, y: L.horizon, width: W, height: H - L.horizon)
        withClip(ctx, CGPath(rect: desk, transform: nil)) {
            // Depth: the back of the desk is further from the window and the
            // foreground falls off toward the bottom of the frame.
            fillGradient(ctx, desk,
                         night ? [(0, C(0x1C0D04, 0.62)), (0.22, C(0x1C0D04, 0.12)),
                                  (0.62, C(0x1C0D04, 0)), (1, C(0x120702, 0.48))]
                               : [(0, C(0x2E1A0A, 0.40)), (0.20, C(0x2E1A0A, 0.06)),
                                  (0.60, C(0x2E1A0A, 0)), (1, C(0x241204, 0.34))])
            if night {
                glow(ctx, center: CGPoint(x: W * 0.86, y: H * 0.70), radius: W * 0.40,
                     [(0, C(0xFFBE78, 0.55)), (1, C(0xFFBE78, 0))], squash: 0.30, blend: .screen)
                glow(ctx, center: CGPoint(x: W * 0.04, y: H * 0.62), radius: W * 0.26,
                     [(0, C(0xE89A58, 0.30)), (1, C(0xE89A58, 0))], squash: 0.28, blend: .screen)
            } else {
                glow(ctx, center: CGPoint(x: W * 0.22, y: H * 0.72), radius: W * 0.52,
                     [(0, C(0xFFDCAC, 0.34)), (1, C(0xFFDCAC, 0))], squash: 0.34, blend: .screen)
                drawBlinds(ctx, size: L.size, clip: desk, u: u, scale: scale,
                           angle: 0.62, spacing: 132 * u, shadow: 0.20, light: 0.16,
                           fadeFrom: 0.1, fadeTo: 0.86, offset: 260 * u)
            }
            // Sheen along the front, the way varnish picks up a window.
            glow(ctx, center: CGPoint(x: W * (night ? 0.72 : 0.30), y: H * 0.94), radius: W * 0.46,
                 [(0, C(0xFFE0B0, night ? 0.16 : 0.20)), (1, C(0xFFE0B0, 0))],
                 squash: 0.16, blend: .screen)
            addGrain(ctx, in: desk, alpha: 0.05)
        }
        stroke(ctx, linePath(CGPoint(x: 0, y: L.horizon + 1.5 * u),
                             CGPoint(x: W, y: L.horizon + 1.5 * u)),
               C(0xFFE2BC, night ? 0.14 : 0.22), 2 * u)
    }

    /// The wooden ledge the sleeve leans in, with two brass pins holding it.
    func drawStand(_ ctx: CGContext, _ L: RoomLayout, warm: Bool, scale: CGFloat) {
        let u = L.u
        let left = L.sleeve.bl.x - 26 * u, right = L.sleeve.br.x + 26 * u
        let y = L.standY + 8 * u
        drawSoftPath(ctx, polyPath([CGPoint(x: left, y: y + 22 * u),
                                    CGPoint(x: right + (warm ? -50 : 130) * u, y: y + 52 * u),
                                    CGPoint(x: right + (warm ? 10 : 190) * u, y: y + 86 * u),
                                    CGPoint(x: left + 60 * u, y: y + 66 * u)]),
                     C(0x150903, 0.44), blur: 20 * u, scale: scale)
        drawSoftPath(ctx, CGPath(rect: CGRect(x: left - 4 * u, y: y + 34 * u,
                                              width: right - left + 12 * u, height: 14 * u), transform: nil),
                     C(0x080302, 0.82), blur: 5 * u, scale: scale)
        // Easel back, glimpsed behind the sleeve at both sides.
        for x in [left + 46 * u, right - 46 * u] {
            stroke(ctx, linePath(CGPoint(x: x, y: y + 26 * u),
                                 CGPoint(x: x + (x < L.size.width / 2 ? 16 : -16) * u, y: y - 150 * u)),
                   warm ? C(0x4A2E16) : C(0x6B4A2A), 13 * u)
        }
        let topQuad = Quad(tl: CGPoint(x: left + 18 * u, y: y - 18 * u),
                           tr: CGPoint(x: right - 18 * u, y: y - 18 * u),
                           br: CGPoint(x: right, y: y + 14 * u), bl: CGPoint(x: left, y: y + 14 * u))
        if let wood = cachedTexture("oak-small", {
            woodTexture(width: 1000, height: 260, palette: .oak, planks: 2, seed: 5, knots: 0)
        }) {
            if let t = warpInPoints(wood, to: topQuad, scale: scale) {
                drawImage(ctx, t.0, in: t.1)
                fill(ctx, topQuad.path, warm ? C(0x3A1C06, 0.38) : C(0xFFF0D8, 0.12))
            }
            withClip(ctx, CGPath(rect: CGRect(x: left, y: y + 14 * u, width: right - left,
                                              height: 30 * u), transform: nil)) {
                drawImage(ctx, wood, in: CGRect(x: left, y: y - 30 * u, width: right - left, height: 150 * u))
                fill(ctx, CGRect(x: left, y: y + 14 * u, width: right - left, height: 30 * u),
                     C(0x1E1004, warm ? 0.58 : 0.36))
            }
        }
        // Groove the sleeve sits in, lit front edge, and the pins.
        stroke(ctx, linePath(CGPoint(x: left + 14 * u, y: y - 2 * u), CGPoint(x: right - 14 * u, y: y - 2 * u)),
               C(0x1E1004, 0.72), 7 * u)
        stroke(ctx, linePath(CGPoint(x: left, y: y + 14 * u), CGPoint(x: right, y: y + 14 * u)),
               C(0xFFE2BC, warm ? 0.22 : 0.42), 2.4 * u)
        for x in [left + 62 * u, right - 62 * u] {
            drawCylinder(ctx, center: CGPoint(x: x, y: y + 10 * u), rx: 8 * u, squash: 0.45,
                         height: 40 * u, top: [C(0xF0D6A0), C(0xB08D54), C(0x6E5228)],
                         warm: warm, u: u)
        }
    }

    /// Mains and phono leads leaving the back of the deck. Real desks have
    /// cables, and their absence is a quiet tell that nothing here is real.
    func drawCable(_ ctx: CGContext, _ L: RoomLayout, warm: Bool, scale: CGFloat) {
        let u = L.u, top = L.plinthTop
        for (start, sag, tone) in [
            (CGPoint(x: top.tr.x - 70 * u, y: top.tr.y + 16 * u), 46 * u, C(0x1C1611)),
            (CGPoint(x: top.tr.x - 34 * u, y: top.tr.y + 12 * u), 78 * u, C(0x2E2117)),
        ] as [(CGPoint, CGFloat, CGColor)] {
            let end = CGPoint(x: L.size.width + 40 * u, y: L.horizon + 26 * u + sag * 0.3)
            let path = CGMutablePath()
            path.move(to: start)
            path.addCurve(to: CGPoint(x: (start.x + end.x) / 2, y: L.horizon + sag),
                          control1: CGPoint(x: start.x + 90 * u, y: start.y - 6 * u),
                          control2: CGPoint(x: start.x + 190 * u, y: L.horizon + sag + 18 * u))
            path.addCurve(to: end,
                          control1: CGPoint(x: (start.x + end.x) / 2 + 160 * u, y: L.horizon + sag - 22 * u),
                          control2: CGPoint(x: end.x - 180 * u, y: end.y + 26 * u))
            withState(ctx) {
                ctx.translateBy(x: (warm ? -7 : 10) * u, y: 10 * u)
                stroke(ctx, path, C(0x120702, 0.42), 8.5 * u)
            }
            stroke(ctx, path, tone, 5 * u)
            withState(ctx) {
                ctx.translateBy(x: -1.5 * u, y: -2 * u)
                stroke(ctx, path, C(0xE8C8A0, warm ? 0.20 : 0.28), 1.8 * u)
            }
        }
    }

    func drawPlinth(_ ctx: CGContext, _ L: RoomLayout, warm: Bool, scale: CGFloat, cables: Bool = true) {
        let u = L.u, top = L.plinthTop
        let floor = L.plinthFrontBottom + 10 * u
        let bottom = floor - 17 * u   // the case stands on feet, not on the desk
        _ = cables
        // Varnish reflection: the lit case smears a little way toward you,
        // which is most of what tells you the desk is polished wood.
        drawSoftPath(ctx, polyPath([CGPoint(x: top.bl.x + 18 * u, y: floor + 4 * u),
                                    CGPoint(x: top.br.x - 18 * u, y: floor + 4 * u),
                                    CGPoint(x: top.br.x + (warm ? 40 : 90) * u, y: floor + 118 * u),
                                    CGPoint(x: top.bl.x + (warm ? -30 : 40) * u, y: floor + 122 * u)]),
                     C(warm ? 0xE8A868 : 0xF0D8B0, warm ? 0.13 : 0.16), blur: 26 * u, scale: scale)
        // Cast shadow first and long, because the light is low in both rooms.
        let throwX: CGFloat = warm ? -190 * u : 230 * u
        drawSoftPath(ctx, polyPath([
            CGPoint(x: top.bl.x - 10 * u, y: bottom - 6 * u),
            CGPoint(x: top.br.x + throwX * 0.35, y: top.tr.y + 90 * u),
            CGPoint(x: top.br.x + throwX, y: bottom + 92 * u),
            CGPoint(x: top.bl.x + throwX * 0.55, y: bottom + 96 * u)]),
            C(0x120702, warm ? 0.50 : 0.40), blur: 34 * u, scale: scale)
        drawSoftPath(ctx, polyPath([CGPoint(x: top.bl.x - 8 * u, y: floor - 8 * u),
                                    CGPoint(x: top.br.x + 26 * u, y: floor - 8 * u),
                                    CGPoint(x: top.br.x + 74 * u, y: floor + 34 * u),
                                    CGPoint(x: top.bl.x + 22 * u, y: floor + 38 * u)]),
                     C(0x0D0502, 0.72), blur: 10 * u, scale: scale)
        // The dark line where light can't get under the case at all.
        drawSoftPath(ctx, CGPath(rect: CGRect(x: top.bl.x - 4 * u, y: floor - 13 * u,
                                              width: top.br.x - top.bl.x + 16 * u, height: 17 * u), transform: nil),
                     C(0x080302, 0.88), blur: 5 * u, scale: scale)
        // Walnut case: sides taper with the top, front carries the badge.
        let caseH = bottom - top.bl.y
        if let walnut = cachedTexture("case-wood", {
            woodTexture(width: 1400, height: 400,
                        palette: WoodPalette(base: C(0x4C3724), light: C(0x7A5C3E),
                                             dark: C(0x2E1F14), deep: C(0x1A110A)),
                        planks: 2, seed: 23, knots: 0)
        }) {
            let leftSide = Quad(tl: top.tl, tr: top.bl,
                                br: CGPoint(x: top.bl.x, y: bottom),
                                bl: CGPoint(x: top.tl.x, y: top.tl.y + caseH * 0.86))
            let rightSide = Quad(tl: top.br, tr: top.tr,
                                 br: CGPoint(x: top.tr.x, y: top.tr.y + caseH * 0.86),
                                 bl: CGPoint(x: top.br.x, y: bottom))
            for (quad, shade) in [(leftSide, warm ? 0.62 : 0.30), (rightSide, warm ? 0.28 : 0.52)] {
                if let t = warpInPoints(walnut, to: quad, scale: scale) {
                    drawImage(ctx, t.0, in: t.1)
                    fill(ctx, quad.path, C(0x140B04, shade))
                }
            }
            let front = CGRect(x: top.bl.x, y: top.bl.y, width: top.br.x - top.bl.x, height: caseH)
            withClip(ctx, CGPath(rect: front, transform: nil)) {
                drawImage(ctx, walnut, in: CGRect(x: front.minX, y: front.minY - caseH * 0.7,
                                                  width: front.width, height: caseH * 3.2))
                fillGradient(ctx, front,
                             [(0, C(0x140B04, warm ? 0.16 : 0.06)), (0.55, C(0x140B04, warm ? 0.30 : 0.18)),
                              (0.92, C(0x0D0502, warm ? 0.46 : 0.34)), (1, C(0x0D0502, 0.62))])
                // The case catches the window along its length.
                fillGradient(ctx, front,
                             [(0, C(0xFFDCAC, warm ? 0 : 0.20)), (0.45, C(0xFFDCAC, 0.02)),
                              (1, C(0xFFBE78, warm ? 0.22 : 0))], vertical: false)
            }
            stroke(ctx, linePath(CGPoint(x: front.minX, y: front.minY + 2 * u),
                                 CGPoint(x: front.maxX, y: front.minY + 2 * u)),
                   C(0xFFE2BC, 0.34), 2.4 * u)
            drawText(ctx, "V I N Y L",
                     in: CGRect(x: front.minX + 44 * u, y: front.minY + caseH * 0.40,
                                width: 220 * u, height: 26 * u),
                     TextStyle(font: labelFont(17 * u, weight: .semibold),
                               color: NS(0xE8D2AE, warm ? 0.62 : 0.78), tracking: 5 * u))
        }
        // Brass stringing between case and top plate, a lit lower arris, and
        // the feet. These three lines are what separate the deck from the desk.
        let frontRect = CGRect(x: top.bl.x, y: top.bl.y, width: top.br.x - top.bl.x, height: caseH)
        fillGradient(ctx, CGRect(x: frontRect.minX, y: frontRect.minY + 3 * u,
                                 width: frontRect.width, height: 6 * u),
                     [(0, C(0x6E5228)), (0.35, C(0xE8C88E)), (0.7, C(0xA8824E)), (1, C(0x57401E))],
                     vertical: false)
        stroke(ctx, linePath(CGPoint(x: frontRect.minX + 2 * u, y: bottom - 2 * u),
                             CGPoint(x: frontRect.maxX - 2 * u, y: bottom - 2 * u)),
               C(0xE8C8A0, warm ? 0.34 : 0.46), 2.6 * u)
        stroke(ctx, linePath(CGPoint(x: frontRect.minX, y: bottom + 1.5 * u),
                             CGPoint(x: frontRect.maxX, y: bottom + 1.5 * u)),
               C(0x080302, 0.9), 3 * u)
        for x in [top.bl.x + 58 * u, top.br.x - 58 * u] {
            drawCylinder(ctx, center: CGPoint(x: x, y: floor + 2 * u), rx: 23 * u,
                         squash: 0.34, height: 17 * u,
                         top: [C(0x3A332C), C(0x1E1A16), C(0x100E0C)], warm: warm, u: u)
            fillEllipse(ctx, ellipseRect(center: CGPoint(x: x, y: floor + 5 * u),
                                         rx: 24 * u, ry: 6 * u), C(0x080302, 0.72))
        }
        // Machined edge under the top plate.
        fill(ctx, top.moved(dx: 0, dy: 8 * u).path, C(0x33291E))
        fill(ctx, top.moved(dx: 0, dy: 4 * u).path, C(0x6E6152))
        // Cream top plate, slightly smaller than the case beneath it.
        if let plate = cachedTexture("plinth-\(warm ? "warm" : "day")", {
            plinthTexture(width: 1300, height: 900, base: warm ? C(0xB08E6A) : C(0xD9CEB8))
        }), let t = warpInPoints(plate, to: top, scale: scale) {
            drawImage(ctx, t.0, in: t.1)
        }
        withClip(ctx, top.path) {
            fillGradient(ctx, CGPath(rect: top.bounds, transform: nil),
                         [(0, C(0x2A1808, warm ? 0.34 : 0.16)), (0.35, C(0x2A1808, 0)),
                          (1, C(0x2A1808, warm ? 0.22 : 0.10))],
                         from: CGPoint(x: top.bounds.midX, y: top.bounds.minY),
                         to: CGPoint(x: top.bounds.midX, y: top.bounds.maxY))
            glow(ctx, center: CGPoint(x: warm ? top.br.x : top.bl.x, y: top.bounds.midY),
                 radius: 460 * u, [(0, C(0xFFDCAC, warm ? 0.30 : 0.26)), (1, C(0xFFDCAC, 0))],
                 squash: 0.42, blend: .screen)
        }
        stroke(ctx, top.path, C(0x2A1B0C, 0.34), 1.6 * u)
        // Platter: machined rim with strobe dots, then the mat the record hides.
        let p = L.platter
        let rimR = p.radius * 1.075
        drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(
            center: CGPoint(x: p.center.x + (warm ? -14 : 18) * u, y: p.center.y + 16 * u),
            rx: rimR, ry: rimR * p.squash), transform: nil),
            C(0x140B04, 0.68), blur: 9 * u, scale: scale)
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: CGPoint(x: p.center.x, y: p.center.y + 9 * u),
                                                        rx: rimR, ry: rimR * p.squash), transform: nil),
                     [(0, C(0x3E382F)), (0.5, C(0x6E6455)), (1, C(0x241F19))],
                     from: CGPoint(x: p.center.x - rimR, y: p.center.y),
                     to: CGPoint(x: p.center.x + rimR, y: p.center.y))
        fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: p.center, rx: rimR, ry: rimR * p.squash), transform: nil),
                     [(0, warm ? C(0xE8C79A) : C(0xE4DCCB)), (0.32, C(0xA99C87)),
                      (0.58, C(0xE0D4BC)), (0.80, C(0x7E7463)), (1, C(0x4E463B))],
                     from: CGPoint(x: p.center.x - rimR, y: p.center.y - rimR * p.squash),
                     to: CGPoint(x: p.center.x + rimR, y: p.center.y + rimR * p.squash))
        for i in 0..<108 {   // strobe dots around the rim
            let a = CGFloat(i) / 108 * .pi * 2
            let rr = rimR * 0.962
            let q = CGPoint(x: p.center.x + cos(a) * rr, y: p.center.y + sin(a) * rr * p.squash)
            fillEllipse(ctx, ellipseRect(center: q, rx: 3.4 * u, ry: 3.4 * u * max(p.squash, 0.5)),
                        C(0x2A241C, 0.72))
        }
        fillEllipse(ctx, ellipseRect(center: p.center, rx: p.radius * 1.012, ry: p.radius * 1.012 * p.squash),
                    C(0x1B1713))
        // Arm base, rest post, cue lever, speed knob.
        drawCylinder(ctx, center: p.pivot, rx: 38 * u, squash: p.squash, height: 12 * u,
                     top: [C(0x4A4238), C(0x2A251F), C(0x171310)], warm: warm, u: u)
        drawCylinder(ctx, center: CGPoint(x: p.pivot.x, y: p.pivot.y - 10 * u), rx: 25 * u,
                     squash: p.squash, height: 14 * u,
                     top: [C(0xCFC2AC), C(0x8E8271), C(0x4E463B)], warm: warm, u: u)
        drawCylinder(ctx, center: p.rest, rx: 10 * u, squash: p.squash, height: 26 * u,
                     top: [C(0xE6DAC4), C(0x9B8E77), C(0x574E40)], warm: warm, u: u)
        stroke(ctx, linePath(CGPoint(x: p.pivot.x + 52 * u, y: p.pivot.y + 30 * u),
                             CGPoint(x: p.pivot.x + 96 * u, y: p.pivot.y + 16 * u)),
               C(0x3A332A), 6 * u)
        fillEllipse(ctx, ellipseRect(center: CGPoint(x: p.pivot.x + 98 * u, y: p.pivot.y + 15 * u),
                                     rx: 10 * u, ry: 7 * u), C(0x241F19))
        drawCylinder(ctx, center: L.knob, rx: 23 * u, squash: p.squash, height: 17 * u,
                     top: warm ? [C(0xA87C50), C(0x6E4E2C), C(0x3E2A16)]
                               : [C(0xC9BBA2), C(0x8E8071), C(0x574E40)],
                     warm: warm, knurled: true, u: u)
        stroke(ctx, linePath(CGPoint(x: L.knob.x, y: L.knob.y - 17 * u),
                             CGPoint(x: L.knob.x + 14 * u, y: L.knob.y - 17 * u - 5 * u)),
               C(0x1E1812), 3 * u)
        for (label, dx) in [("33", -44 * u), ("45", 34 * u)] {
            drawText(ctx, label, in: CGRect(x: L.knob.x + dx, y: L.knob.y + 8 * u, width: 34 * u, height: 16 * u),
                     TextStyle(font: labelFont(13 * u, weight: .semibold),
                               color: NS(0x4A3C28, warm ? 0.7 : 0.85), alignment: .center))
        }
    }

    /// A sleeve standing up, shadow and all, as one cached layer.
    func standingSleeve(quad: Quad, art: CGImage, u: CGFloat, scale: CGFloat,
                        warm: Bool, dim: CGFloat = 0, gloss: CGFloat = 1) -> (CGImage, CGRect)? {
        let rect = quad.bounds.insetBy(dx: -160 * u, dy: -44 * u)
        guard let image = renderImage(size: rect.size, scale: scale, { ctx in
            ctx.translateBy(x: -rect.minX, y: -rect.minY)
            // Long soft cast, then the darker contact where it meets the ledge.
            drawSoftPath(ctx, quad.moved(dx: (warm ? -84 : 104) * u, dy: 52 * u).path,
                         C(0x1A0D04, warm ? 0.40 : 0.30), blur: 34 * u, scale: scale)
            drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(
                center: CGPoint(x: (quad.bl.x + quad.br.x) / 2 + (warm ? -10 : 26) * u, y: quad.bl.y + 22 * u),
                rx: (quad.br.x - quad.bl.x) * 0.58, ry: 30 * u), transform: nil),
                C(0x0D0502, 0.52), blur: 15 * u, scale: scale)
            // Board thickness showing at the opening edge.
            fill(ctx, Quad(tl: quad.tr, tr: CGPoint(x: quad.tr.x + 9 * u, y: quad.tr.y + 5 * u),
                           br: CGPoint(x: quad.br.x + 9 * u, y: quad.br.y + 5 * u), bl: quad.br).path,
                 warm ? C(0x7A5C3E) : C(0xC9B69A))
            let px = Int(min((quad.br.x - quad.bl.x) * scale * 1.05, 1200))
            if let flat = sleeveImage(size: max(px, 300), art: art, warm: warm, dim: dim, gloss: gloss),
               let warped = warpInPoints(flat, to: quad, scale: scale) {
                drawImage(ctx, warped.0, in: warped.1)
            }
        }) else { return nil }
        return (image, rect)
    }

    /// Records lying on the desk, the last thing you played on top.
    func recordStack(center: CGPoint, width: CGFloat, u: CGFloat, scale: CGFloat, warm: Bool,
                     top: CGImage?) -> (CGImage, CGRect)? {
        let w = width, h = width * 0.386
        func quad(dx: CGFloat, dy: CGFloat, skew: CGFloat) -> Quad {
            Quad(tl: CGPoint(x: center.x - w / 2 + 40 * u + dx, y: center.y - h / 2 + skew + dy),
                 tr: CGPoint(x: center.x + w / 2 - 22 * u + dx, y: center.y - h / 2 - skew * 0.6 + dy),
                 br: CGPoint(x: center.x + w / 2 + 10 * u + dx, y: center.y + h / 2 + dy),
                 bl: CGPoint(x: center.x - w / 2 - 8 * u + dx, y: center.y + h / 2 + 14 * u + dy))
        }
        let rect = quad(dx: 0, dy: 0, skew: 0).bounds.insetBy(dx: -130 * u, dy: -60 * u)
        guard let image = renderImage(size: rect.size, scale: scale, { ctx in
            ctx.translateBy(x: -rect.minX, y: -rect.minY)
            drawSoftPath(ctx, quad(dx: (warm ? -46 : 70) * u, dy: 34 * u, skew: 8 * u).path,
                         C(0x120702, 0.46), blur: 22 * u, scale: scale)
            let jackets: [(CGColor, CGFloat, CGFloat, CGFloat)] = [
                (C(0x31473F), -20 * u, 16 * u, 16 * u),
                (C(0xC9B69A), 18 * u, 9 * u, -8 * u),
                (C(0x6E3B34), -8 * u, 4 * u, 12 * u),
            ]
            for (color, dx, dy, skew) in jackets {
                let q = quad(dx: dx, dy: dy, skew: skew)
                // Edge of the board first, then the face a few points higher.
                fill(ctx, q.moved(dx: 0, dy: 7 * u).path, C(0x1E140C, 0.9))
                fillGradient(ctx, q.path,
                             [(0, mix(color, C(0x000000), 0.42)), (0.5, color),
                              (1, mix(color, warm ? C(0xE89A58) : C(0xFFF0D8), warm ? 0.22 : 0.16))],
                             from: q.tl, to: q.br)
                stroke(ctx, q.path, C(0x140B04, 0.6), 2 * u)
            }
            let q = quad(dx: 6 * u, dy: -4 * u, skew: 6 * u)
            fill(ctx, q.moved(dx: 0, dy: 8 * u).path, C(0x1A1108))
            if let top {
                let px = Int(min(w * scale * 1.1, 1100))
                if let flat = sleeveImage(size: max(px, 300), art: top, warm: warm,
                                          dim: warm ? 0.16 : 0.05, gloss: 0.6),
                   let warped = warpInPoints(flat, to: q, scale: scale) {
                    drawImage(ctx, warped.0, in: warped.1)
                }
            } else {
                fillGradient(ctx, q.path, [(0, C(0x24382F)), (1, C(0x3E5C4E))], from: q.tl, to: q.br)
            }
            stroke(ctx, q.path, C(0x140B04, 0.55), 2 * u)
        }) else { return nil }
        return (image, rect)
    }

    func roomPieces(size: CGSize, scale: CGFloat, _ input: SceneInput) -> ScenePieces {
        let L = roomLayout(size, input.scene)
        let W = size.width, H = size.height, u = L.u
        let night = input.scene == .afterHours
        var under: [(CGImage, CGRect)] = []
        if let furniture = cachedLayer("furniture|\(input.scene.rawValue)|\(Int(W))x\(Int(H))|\(scale)|\(input.showBackground)", {
            roomFurniture(size: size, scale: scale, scene: input.scene,
                          showBackground: input.showBackground)
        }) { under.append(furniture) }
        if input.showBackground, input.lyricsStyle != .vellum {
            if let stack = cachedLayer("stack|\(input.scene.rawValue)|\(input.artGeneration)|\(Int(W))x\(Int(H))|\(scale)", {
                recordStack(center: L.stackCenter, width: L.stackWidth, u: u, scale: scale, warm: night, top: input.previousArt)
            }) { under.append(stack) }
        }
        func sleeve(_ art: CGImage, _ tag: String) -> (CGImage, CGRect)? {
            cachedLayer("sleeve|\(input.scene.rawValue)|\(tag)|\(Int(W))x\(Int(H))|\(scale)") {
                standingSleeve(quad: L.sleeve, art: art, u: u, scale: scale, warm: night,
                               dim: night ? 0.10 : 0)
            }
        }
        let pins = cachedLayer("pins|\(input.scene.rawValue)|\(Int(W))x\(Int(H))|\(scale)") {
            let rect = CGRect(x: L.sleeve.bl.x - 20 * u, y: L.standY - 40 * u,
                              width: L.sleeve.br.x - L.sleeve.bl.x + 40 * u, height: 90 * u)
            guard let image = renderImage(size: rect.size, scale: scale, { ctx in
                ctx.translateBy(x: -rect.minX, y: -rect.minY)
                for x in [L.sleeve.bl.x + 36 * u, L.sleeve.br.x - 36 * u] {
                    drawCylinder(ctx, center: CGPoint(x: x, y: L.standY + 18 * u), rx: 8 * u,
                                 squash: 0.45, height: 40 * u,
                                 top: [C(0xF0D6A0), C(0xB08D54), C(0x6E5228)], warm: night, u: u)
                }
            }) else { return nil }
            return (image, rect)
        }
        let place = TextPlacement(
            wall: CGRect(x: W * 0.338, y: max(L.horizon - 475 * u, 24 * u), width: W * (night ? 0.292 : 0.342),
                         height: 368 * u),
            vellum: { () -> Quad in
                let cx = W * 0.748, w = 404 * u, h = 386 * u, bottom = min(H * 0.884, L.horizon + 390 * u)
                return Quad(tl: CGPoint(x: cx - w / 2 + 24 * u, y: bottom - h + 14 * u),
                            tr: CGPoint(x: cx + w / 2 - 6 * u, y: bottom - h),
                            br: CGPoint(x: cx + w / 2, y: bottom),
                            bl: CGPoint(x: cx - w / 2, y: bottom + 8 * u))
            }(),
            subtitlesY: H * 0.885,
            nowPlaying: CGPoint(x: 62 * u, y: H - 196 * u),
            nowPlayingWidth: min(560 * u, W * 0.42),
            ink: night ? NS(0xFFE7C6, 0.96) : NS(0x3E2C18, 0.92),
            faintInk: night ? NS(0xFFD9AE, 0.46) : NS(0x5E4830, 0.46),
            deskInk: NS(0xFFF1DC), warm: night)
        return ScenePieces(
            under: under,
            sleeve: sleeve(input.art, "cur\(input.artGeneration)"),
            outgoingSleeve: input.previousArt.flatMap { sleeve($0, "prev\(input.artGeneration - 1)") },
            overSleeve: pins, platter: L.platter, placement: place, warm: night, led: L.led,
            sleeveOffset: { t in CGPoint(x: 0, y: -(1 - t) * 16 * u) })
    }

    func vignette(_ ctx: CGContext, size: CGSize, strength: CGFloat) {
        glow(ctx, center: CGPoint(x: size.width / 2, y: size.height * 0.48),
             radius: max(size.width, size.height) * 0.78,
             [(0, C(0x0A0502, 0)), (0.58, C(0x0A0502, 0)), (1, C(0x0A0502, strength))],
             squash: size.height / max(size.width, 1) * 1.25)
    }
}

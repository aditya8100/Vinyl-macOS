import AppKit
import Foundation

/// The app icon is the same record the scenes use, on the same desk, so
/// there's nothing to keep in sync by hand. The seed picks the track-break
/// pattern; 3 is the one currently committed.
func appIcon(size: Int, seed: UInt64 = 3) -> CGImage? {
    let s = CGFloat(size), u = s / 1024
    return renderImage(size: CGSize(width: s, height: s)) { ctx in
        let box = CGRect(x: 0, y: 0, width: s, height: s)
        withClip(ctx, rounded(box.insetBy(dx: 14 * u, dy: 14 * u), 230 * u)) {
            if let wood = woodTexture(width: 1200, height: 1200, palette: .mahogany,
                                      planks: 5, seed: 41, knots: 2) {
                drawImage(ctx, wood, in: box)
            }
            fillGradient(ctx, box, [(0, C(0x2E1A0A, 0.22)), (0.5, C(0x2E1A0A, 0)),
                                    (1, C(0x1E0F04, 0.48))])
            glow(ctx, center: CGPoint(x: s * 0.24, y: s * 0.14), radius: s * 0.7,
                 [(0, C(0xFFDCAC, 0.42)), (1, C(0xFFDCAC, 0))], squash: 0.85, blend: .screen)
            let c = CGPoint(x: s * 0.47, y: s * 0.53)
            let r = s * 0.385
            drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(
                center: CGPoint(x: c.x + 30 * u, y: c.y + 42 * u), rx: r, ry: r), transform: nil),
                C(0x100702, 0.62), blur: 34 * u, scale: 1)
            if let art = defaultAlbumArt(),
               let disc = discImage(diameter: Int(r * 2), art: art, seed: seed) {
                withState(ctx) {
                    ctx.translateBy(x: c.x, y: c.y)
                    ctx.rotate(by: -0.5)
                    drawImage(ctx, disc, in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
                }
            }
            if let sheen = discSheen(diameter: Int(r * 2), warm: false, strength: 0.7) {
                drawImage(ctx, sheen, in: ellipseRect(center: c, rx: r, ry: r))
            }
            // Tonearm reaching in from the corner, pivot fully inside the frame.
            let pivot = CGPoint(x: s * 0.845, y: s * 0.175)
            let pdx = pivot.x - c.x, pdy = pivot.y - c.y
            let plen = max(hypot(pdx, pdy), 1)
            let stylus = CGPoint(x: c.x + pdx / plen * r * 0.62,
                                 y: c.y + pdy / plen * r * 0.62)
            for (w, a) in [(26 * u, 0.14), (14 * u, 0.22)] as [(CGFloat, CGFloat)] {
                stroke(ctx, linePath(CGPoint(x: pivot.x + 16 * u, y: pivot.y + 28 * u),
                                     CGPoint(x: stylus.x + 16 * u, y: stylus.y + 28 * u)),
                       C(0x0D0502, a), w)
            }
            drawCylinder(ctx, center: pivot, rx: 62 * u, squash: 0.94, height: 20 * u,
                         top: [C(0x4A4238), C(0x241F19), C(0x141110)], warm: false, u: u)
            let joint = CGPoint(x: pivot.x, y: pivot.y - 24 * u)
            stroke(ctx, linePath(joint, stylus), C(0x2E2924), 18 * u)
            stroke(ctx, linePath(joint, stylus), C(0xA99C87), 11 * u)
            stroke(ctx, linePath(CGPoint(x: joint.x - 3 * u, y: joint.y - 3 * u),
                                 CGPoint(x: stylus.x - 3 * u, y: stylus.y - 3 * u)),
                   C(0xFFF3DA, 0.95), 4 * u)
            // Counterweight stub behind the pivot.
            let bdx = joint.x - stylus.x, bdy = joint.y - stylus.y
            let blen = max(hypot(bdx, bdy), 1)
            let back = CGPoint(x: joint.x + bdx / blen * 62 * u,
                               y: joint.y + bdy / blen * 62 * u)
            stroke(ctx, linePath(joint, back), C(0x2E2924), 14 * u)
            fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: back, rx: 28 * u, ry: 26 * u), transform: nil),
                         [(0, C(0x8E8271)), (1, C(0x2A251F))],
                         from: CGPoint(x: back.x - 28 * u, y: back.y - 28 * u),
                         to: CGPoint(x: back.x + 28 * u, y: back.y + 28 * u))
            withState(ctx) {
                ctx.translateBy(x: stylus.x, y: stylus.y)
                ctx.rotate(by: atan2(stylus.y - joint.y, stylus.x - joint.x) + 0.34)
                withShadow(ctx, dx: 8 * u, dy: 12 * u, blur: 14 * u, C(0x000000, 0.5)) {
                    fillGradient(ctx, rounded(CGRect(x: -80 * u, y: -22 * u, width: 114 * u, height: 44 * u), 10 * u),
                                 [(0, C(0x3A342D)), (1, C(0x0C0A09))],
                                 from: CGPoint(x: 0, y: -22 * u), to: CGPoint(x: 0, y: 22 * u))
                }
                fillGradient(ctx, rounded(CGRect(x: 4 * u, y: -19 * u, width: 42 * u, height: 42 * u), 7 * u),
                             [(0, C(0xD98A4A)), (1, C(0x6E3A18))],
                             from: CGPoint(x: 0, y: -19 * u), to: CGPoint(x: 0, y: 23 * u))
            }
            fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: joint, rx: 34 * u, ry: 32 * u), transform: nil),
                         [(0, C(0xE6DAC4)), (0.5, C(0x8E8271)), (1, C(0x40392F))],
                         from: CGPoint(x: joint.x - 34 * u, y: joint.y - 34 * u),
                         to: CGPoint(x: joint.x + 34 * u, y: joint.y + 34 * u))
            addGrain(ctx, in: box, alpha: 0.05)
        }
    }
}

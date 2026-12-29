import AppKit
import Foundation

/// The app icon is the same record the scenes use, on the same desk, so
/// there's nothing to keep in sync by hand.
func appIcon(size: Int) -> CGImage? {
    let s = CGFloat(size), u = s / 1024
    return renderImage(size: CGSize(width: s, height: s)) { ctx in
        let box = CGRect(x: 0, y: 0, width: s, height: s)
        withClip(ctx, rounded(box.insetBy(dx: 18 * u, dy: 18 * u), 225 * u)) {
            if let wood = woodTexture(width: 1200, height: 1200, palette: .mahogany,
                                      planks: 5, seed: 41, knots: 2) {
                drawImage(ctx, wood, in: box)
            }
            fillGradient(ctx, box, [(0, C(0x2E1A0A, 0.18)), (0.5, C(0x2E1A0A, 0)),
                                    (1, C(0x1E0F04, 0.42))])
            glow(ctx, center: CGPoint(x: s * 0.24, y: s * 0.14), radius: s * 0.7,
                 [(0, C(0xFFDCAC, 0.42)), (1, C(0xFFDCAC, 0))], squash: 0.85, blend: .screen)
            let c = CGPoint(x: s * 0.475, y: s * 0.525)
            let r = s * 0.405
            drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(
                center: CGPoint(x: c.x + 34 * u, y: c.y + 46 * u), rx: r, ry: r), transform: nil),
                C(0x100702, 0.62), blur: 34 * u, scale: 1)
            if let art = defaultAlbumArt(),
               let disc = discImage(diameter: Int(r * 2), art: art, seed: 12) {
                withState(ctx) {
                    ctx.translateBy(x: c.x, y: c.y)
                    ctx.rotate(by: -0.5)
                    drawImage(ctx, disc, in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
                }
            }
            if let sheen = discSheen(diameter: Int(r * 2), warm: false, strength: 0.9) {
                drawImage(ctx, sheen, in: ellipseRect(center: c, rx: r, ry: r))
            }
            // Tonearm reaching in from the corner.
            let pivot = CGPoint(x: s * 0.90, y: s * 0.13)
            let stylus = CGPoint(x: c.x + r * 0.52, y: c.y + r * 0.40)
            for (w, a) in [(30 * u, 0.14), (16 * u, 0.22)] as [(CGFloat, CGFloat)] {
                stroke(ctx, linePath(CGPoint(x: pivot.x + 18 * u, y: pivot.y + 30 * u),
                                     CGPoint(x: stylus.x + 18 * u, y: stylus.y + 30 * u)),
                       C(0x0D0502, a), w)
            }
            drawCylinder(ctx, center: pivot, rx: 86 * u, squash: 0.94, height: 26 * u,
                         top: [C(0x4A4238), C(0x241F19), C(0x141110)], warm: false, u: u)
            let joint = CGPoint(x: pivot.x, y: pivot.y - 30 * u)
            stroke(ctx, linePath(joint, stylus), C(0x2E2924), 22 * u)
            stroke(ctx, linePath(joint, stylus), C(0xA99C87), 14 * u)
            stroke(ctx, linePath(CGPoint(x: joint.x - 4 * u, y: joint.y - 4 * u),
                                 CGPoint(x: stylus.x - 4 * u, y: stylus.y - 4 * u)),
                   C(0xFFF3DA, 0.95), 5 * u)
            withState(ctx) {
                ctx.translateBy(x: stylus.x, y: stylus.y)
                ctx.rotate(by: atan2(stylus.y - joint.y, stylus.x - joint.x) + 0.34)
                withShadow(ctx, dx: 8 * u, dy: 12 * u, blur: 14 * u, C(0x000000, 0.5)) {
                    fillGradient(ctx, rounded(CGRect(x: -96 * u, y: -27 * u, width: 138 * u, height: 54 * u), 12 * u),
                                 [(0, C(0x3A342D)), (1, C(0x0C0A09))],
                                 from: CGPoint(x: 0, y: -27 * u), to: CGPoint(x: 0, y: 27 * u))
                }
                fillGradient(ctx, rounded(CGRect(x: 6 * u, y: -24 * u, width: 50 * u, height: 52 * u), 8 * u),
                             [(0, C(0xD98A4A)), (1, C(0x6E3A18))],
                             from: CGPoint(x: 0, y: -24 * u), to: CGPoint(x: 0, y: 28 * u))
            }
            fillGradient(ctx, CGPath(ellipseIn: ellipseRect(center: joint, rx: 44 * u, ry: 42 * u), transform: nil),
                         [(0, C(0xE6DAC4)), (0.5, C(0x8E8271)), (1, C(0x40392F))],
                         from: CGPoint(x: joint.x - 44 * u, y: joint.y - 44 * u),
                         to: CGPoint(x: joint.x + 44 * u, y: joint.y + 44 * u))
            addGrain(ctx, in: box, alpha: 0.05)
        }
    }
}

import AppKit
import Foundation

/// Everything one frame of a scene needs to know. The renderer never reaches
/// back into the player or the settings, which is what lets the dev harness
/// paint scenes from a file and the app paint them from Spotify.
struct SceneInput {
    var scene: SceneKind
    var showBackground = true
    var showNowPlaying = true
    var showControls = true
    var lyricsStyle: LyricsStyle = .wall
    var track: Track? = nil
    var isPlaying = false
    var position: TimeInterval = 0
    var art: CGImage
    var previousArt: CGImage? = nil
    var artGeneration = 0
    var transition: Double = 1          // sleeve change, 0…1
    var lyrics: [LyricLine] = []
    var angle: CGFloat = 0              // platter rotation, radians
    var now: TimeInterval = ProcessInfo.processInfo.systemUptime
    var idleNote: String? = nil
    var snapArm = false                 // static renders put the arm in place at once

    var progress: Double {
        guard let t = track, t.duration > 0 else { return 0 }
        return min(max(position / t.duration, 0), 1)
    }
    var hasRecord: Bool { track != nil }
    var lyricIndex: Int? {
        guard !lyrics.isEmpty, track != nil else { return nil }
        var idx: Int? = nil
        for (i, l) in lyrics.enumerated() where l.time <= position + 0.05 { idx = i }
        return idx
    }
    /// How far into the current line we are, for the crossfade.
    var lyricAge: TimeInterval {
        guard let i = lyricIndex else { return 1 }
        return position - lyrics[i].time
    }
}

/// Where the platter and the tonearm sit, in screen points. Both scenes hand
/// the dynamic parts the same description, so the record and arm are drawn
/// by one piece of code whether you're across the room or looking down.
struct Platter {
    var center: CGPoint
    var radius: CGFloat
    var squash: CGFloat                 // ellipse height ÷ width
    var pivot: CGPoint
    var rest: CGPoint                   // where the stylus parks
    var armLength: CGFloat { radius * 1.36 }
}

/// Scene geometry is laid out against a 1920×1080 picture and scaled by `u`,
/// while anchors follow the real frame. That keeps the furniture the same
/// size on an ultrawide (it just spreads out) and stops it colliding on a
/// squarer or portrait display.
func unit(_ size: CGSize) -> CGFloat {
    min(size.height / 1080, size.width / 1760)
}

/// A scene taken apart into the pieces that move at different rates.
///
/// The app hands these to Core Animation, so the wall is painted once and a
/// turning record costs one GPU transform. The offscreen renderer stacks the
/// same pieces by hand, which keeps the test images honest.
struct ScenePieces {
    var background: CGImage? = nil
    var under: [(CGImage, CGRect)] = []       // record stack, previous cover
    var sleeve: (CGImage, CGRect)?
    var outgoingSleeve: (CGImage, CGRect)?    // only while a record changes
    var overSleeve: (CGImage, CGRect)?        // brass pins in front of the cover
    var platter: Platter
    var placement: TextPlacement
    var warm: Bool
    var led: CGPoint
    var sleeveOffset: (CGFloat) -> CGPoint = { _ in .zero }  // transition 0…1
}

/// Rooms are identical on identical displays, so they shouldn't be painted
/// or held twice.
private var sharedSceneImages: [String: CGImage] = [:]

final class SceneRenderer {
    private var backgroundKey = ""
    private var background: CGImage?
    // Shared across displays: two identical monitors need one sleeve, one
    // record, and one deck between them, not a set each.
    private static var layerCache: [String: (CGImage, CGRect)] = [:]
    private static var discCache: [String: CGImage] = [:]
    private var layerCache: [String: (CGImage, CGRect)] {
        get { Self.layerCache } set { Self.layerCache = newValue }
    }
    private var discCache: [String: CGImage] {
        get { Self.discCache } set { Self.discCache = newValue }
    }
    var armProgress: Double? = nil      // eased toward the target each frame
    private var armTime: TimeInterval = 0
    private var shownLyric: (key: String, since: TimeInterval)?
    var lyricLayer: (key: String, image: CGImage, rect: CGRect)?
    var outgoingLyric: (image: CGImage, rect: CGRect)?

    func invalidate() {
        backgroundKey = ""; background = nil
        layerCache.removeAll(); discCache.removeAll()
    }

    /// Backdrops cap at 2560 pixels wide. They're deliberately out of focus,
    /// while the furniture, sleeve, record, and type are separate layers at
    /// full display scale, so a 5K desktop doesn't hold a 60MB wall.
    func backgroundScale(size: CGSize, scale: CGFloat) -> CGFloat {
        min(scale, 2560 / max(size.width, 1))
    }

    func pieces(size: CGSize, scale: CGFloat, _ input: SceneInput) -> ScenePieces {
        let bgScale = backgroundScale(size: size, scale: scale)
        let key = "\(input.scene.rawValue)|\(Int(size.width))x\(Int(size.height))|\(bgScale)|\(input.showBackground)"
        if key != backgroundKey {
            backgroundKey = key
            layerCache.removeAll()
            if let shared = sharedSceneImages[key] { background = shared }
            else {
                background = input.scene.isRoom
                    ? paintRoom(size: size, scale: bgScale, scene: input.scene,
                                showBackground: input.showBackground)
                    : paintTopDown(size: size, scale: bgScale, showBackground: input.showBackground)
                if sharedSceneImages.count > 3 { sharedSceneImages.removeAll() }
                if let background { sharedSceneImages[key] = background }
            }
        }
        var result = input.scene.isRoom
            ? roomPieces(size: size, scale: scale, input)
            : topPieces(size: size, scale: scale, input)
        result.background = background
        releaseTextures()
        return result
    }

    /// Offscreen complete frame, for renders and tests.
    func draw(_ ctx: CGContext, size: CGSize, scale: CGFloat, _ input: SceneInput) {
        ctx.interpolationQuality = .medium
        let p = pieces(size: size, scale: scale, input)
        let u = unit(size)
        if let bg = p.background { drawImage(ctx, bg, in: CGRect(origin: .zero, size: size)) }
        for layer in p.under { drawImage(ctx, layer.0, in: layer.1) }
        let t = easeOut(CGFloat(input.transition))
        if t < 1, let old = p.outgoingSleeve {
            drawImage(ctx, old.0, in: old.1, alpha: 1 - t * 0.85)
        }
        if let sleeve = p.sleeve {
            let off = p.sleeveOffset(t)
            drawImage(ctx, sleeve.0, in: sleeve.1.offsetBy(dx: off.x, dy: off.y),
                      alpha: input.previousArt == nil ? 1 : max(t, 0.12))
        }
        if let over = p.overSleeve { drawImage(ctx, over.0, in: over.1) }
        drawRecord(ctx, platter: p.platter, u: u, scale: scale, input,
                   arm: resolvedArm(input), warm: p.warm)
        drawLED(ctx, at: p.led, u: u, playing: input.isPlaying, topDown: !input.scene.isRoom)
        drawLyrics(ctx, size: size, scale: scale, input, p.placement)
        drawNowPlaying(ctx, size: size, scale: scale, input, p.placement)
    }

    /// One photographic pass over everything physical: light falling off
    /// toward the corners, a little haze where the light is, and grain. It
    /// sits under the words, because nobody wants grain on their lyrics.
    func drawFinish(_ ctx: CGContext, size: CGSize, scene: SceneKind) {
        let W = size.width, H = size.height
        let night = scene == .afterHours
        do {
            // Corners lose light and a touch of colour.
            glow(ctx, center: CGPoint(x: W / 2, y: H * 0.47),
                 radius: max(W, H) * 0.80,
                 [(0, C(0x0A0502, 0)), (0.52, C(0x0A0502, 0)),
                  (0.82, C(0x0A0502, night ? 0.20 : 0.13)),
                  (1, C(0x0A0502, night ? 0.36 : 0.24))],
                 squash: H / max(W, 1) * 1.28)
            // Haze around the light source, and the opposite corner cooling.
            let lightX: CGFloat = night ? W * 0.90 : W * 0.10
            glow(ctx, center: CGPoint(x: lightX, y: H * (night ? 0.42 : 0.16)),
                 radius: W * 0.52,
                 [(0, C(night ? 0xFFBE78 : 0xFFF0D2, night ? 0.16 : 0.13)),
                  (1, C(0xFFBE78, 0))], squash: 0.9, blend: .screen)
            glow(ctx, center: CGPoint(x: W - lightX, y: H * 0.06), radius: W * 0.46,
                 [(0, C(0x2E3A44, night ? 0.16 : 0.10)), (1, C(0x2E3A44, 0))],
                 squash: 0.8)
            filmGrain(ctx, in: CGRect(origin: .zero, size: size),
                      strength: night ? 0.85 : 0.62)
        }
    }

    func drawLED(_ ctx: CGContext, at led: CGPoint, u: CGFloat, playing: Bool, topDown: Bool) {
        if playing {
            glow(ctx, center: led, radius: (topDown ? 34 : 26) * u,
                 [(0, C(0xFFB35E, 0.9)), (1, C(0xFFB35E, 0))],
                 squash: topDown ? 0.9 : 0.7, blend: .screen)
        }
        fillEllipse(ctx, ellipseRect(center: led, rx: (topDown ? 8 : 6) * u,
                                     ry: (topDown ? 7.4 : 4.4) * u),
                    playing ? C(0xFFD9A0) : C(0x3A2C1C))
    }

    func cachedLayer(_ key: String, _ make: () -> (CGImage, CGRect)?) -> (CGImage, CGRect)? {
        if let l = layerCache[key] { return l }
        guard let l = make() else { return nil }
        if layerCache.count > 16 { layerCache = layerCache.filter { $0.key.hasPrefix("furniture") } }
        layerCache[key] = l
        return l
    }
    func cachedDisc(_ key: String, _ make: () -> CGImage?) -> CGImage? {
        if let d = discCache[key] { return d }
        guard let d = make() else { return nil }
        if discCache.count > 6 { discCache.removeAll() }
        discCache[key] = d
        return d
    }

    /// The arm travels when a record starts, lifts back to its rest when the
    /// music stops, and otherwise tracks inward with the song. Easing it here
    /// means no caller has to animate anything.
    func resolvedArm(_ input: SceneInput) -> Double? {
        let target: Double? = input.hasRecord ? input.progress : nil
        if input.snapArm { armProgress = target; return target }
        let dt = armTime == 0 ? 0 : min(input.now - armTime, 0.5)
        armTime = input.now
        switch (armProgress, target) {
        case (nil, nil): return nil
        case (nil, let t?):
            // Coming off the rest: start at the lead-in and let it settle.
            armProgress = 0
            armProgress! += (t - armProgress!) * min(dt * 1.6 + 0.02, 1)
        case (_, nil):
            armProgress = nil           // parked; the lift isn't worth faking
            return nil
        case (let a?, let t?):
            let gap = t - a
            // Follow playback exactly, but glide through seeks and new tracks.
            armProgress = abs(gap) < 0.01 ? t : a + gap * min(dt * 2.2 + 0.01, 1)
        }
        return armProgress
    }

    /// The parts of a scene that actually change, so a turning record doesn't
    /// repaint a 5K wall thirty times a second. Deliberately generous:
    /// missing a shadow's edge would leave it smeared across the desk.
    func dynamicRects(size: CGSize, _ input: SceneInput)
        -> (record: CGRect, lyrics: CGRect, nowPlaying: CGRect) {
        let u = unit(size)
        let platter = input.scene.isRoom ? roomLayout(size, input.scene).platter
                                         : topLayout(size).platter
        let disc = ellipseRect(center: platter.center, rx: platter.radius * 1.16,
                               ry: platter.radius * platter.squash + 46 * u)
        let arm = CGRect(x: platter.pivot.x - 150 * u, y: platter.pivot.y - 130 * u,
                         width: 300 * u, height: 300 * u)
        let record = disc.union(arm).insetBy(dx: -24 * u, dy: -24 * u)
        let lyrics: CGRect
        switch input.lyricsStyle {
        case .off: lyrics = .zero
        case .subtitles:
            lyrics = CGRect(x: size.width * 0.08, y: size.height * 0.78,
                            width: size.width * 0.84, height: size.height * 0.20)
        case .wall:
            lyrics = input.scene.isRoom
                ? CGRect(x: size.width * 0.30, y: 0, width: size.width * 0.42, height: size.height * 0.55)
                : CGRect(x: 0, y: 0, width: size.width * 0.54, height: size.height * 0.34)
        case .vellum:
            lyrics = input.scene.isRoom
                ? CGRect(x: size.width * 0.56, y: size.height * 0.42,
                         width: size.width * 0.42, height: size.height * 0.56)
                : CGRect(x: 0, y: 0, width: size.width * 0.42, height: size.height * 0.50)
        }
        return (record, lyrics,
                CGRect(x: 0, y: size.height - 360 * u,
                       width: min(760 * u, size.width * 0.58), height: 360 * u))
    }

    func visible(_ ctx: CGContext, _ rect: CGRect) -> Bool {
        ctx.boundingBoxOfClipPath.intersects(rect)
    }

    /// Crossfade state for lyric lines, keyed by what's on screen.
    func lyricFade(_ key: String, now: TimeInterval, snap: Bool) -> (current: CGFloat, changed: Bool) {
        if snap { shownLyric = (key, now - 10); return (1, false) }
        if shownLyric?.key != key {
            let first = shownLyric == nil
            shownLyric = (key, now)
            return (first ? 1 : 0, !first)
        }
        return (clamp(CGFloat((now - (shownLyric?.since ?? now)) / 0.45)), false)
    }
}

import AppKit
import QuartzCore
import Darwin

/// The live scene, as Core Animation layers.
///
/// Painting a 5K room in software takes well over a hundred milliseconds, so
/// doing it thirty times a second was never an option. Instead each piece is
/// painted once and handed to the GPU: the record turns by transform alone,
/// the sleeve crossfades by opacity, and the only images that get repainted
/// are a lyric line and a clock that ticks once a second.
final class SceneView: NSView {
    let renderer = SceneRenderer()
    private var angle: CGFloat = 0

    private let backgroundLayer = CALayer()
    private var underLayers: [CALayer] = []
    private let outgoingSleeveLayer = CALayer()
    private let sleeveLayer = CALayer()
    private let overSleeveLayer = CALayer()
    private let previousDiscLayer = CALayer()
    private let discLayer = CALayer()
    private let sheenLayer = CALayer()
    private let armLayer = CALayer()
    private let outgoingLyricLayer = CALayer()
    private let lyricLayer = CALayer()
    private let nowPlayingLayer = CALayer()

    private var piecesKey = ""
    private var pieces: ScenePieces?
    private var armKey = ""
    private var clockKey = ""
    private var scale: CGFloat = 2

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        for l in [backgroundLayer, outgoingSleeveLayer, sleeveLayer, overSleeveLayer,
                  previousDiscLayer, discLayer, sheenLayer, armLayer,
                  outgoingLyricLayer, lyricLayer, nowPlayingLayer] {
            l.contentsGravity = .resize
            l.magnificationFilter = .linear
            l.minificationFilter = .linear
            layer?.addSublayer(l)
        }
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refresh(force: true)
    }
    override func setFrameSize(_ newSize: NSSize) {
        let changed = newSize != frame.size
        super.setFrameSize(newSize)
        if changed { refresh(force: true) }
    }

    private func makeInput() -> SceneInput {
        let p = PlayerController.shared
        let s = Settings.shared
        var input = SceneInput(
            scene: s.scene, showBackground: s.showBackground,
            showNowPlaying: s.showNowPlaying, lyricsStyle: s.lyricsStyle,
            track: p.playback.track, isPlaying: p.playback.isPlaying,
            position: p.playback.position(), art: p.currentArt,
            previousArt: p.artwork.previous, artGeneration: p.artwork.generation,
            lyrics: p.lyrics, angle: angle)
        input.transition = p.artwork.transition
        input.idleNote = p.idleNote
        input.showControls = s.showControls
        return input
    }

    /// Repaint whichever pieces the current state has invalidated.
    func refresh(force: Bool = false) {
        guard bounds.width > 10, bounds.height > 10 else { return }
        scale = window?.backingScaleFactor ?? 2
        let input = makeInput()
        let s = Settings.shared
        let key = [s.scene.rawValue, "\(Int(bounds.width))x\(Int(bounds.height))",
                   "\(scale)", "\(s.showBackground)", "\(input.artGeneration)",
                   s.lyricsStyle == .vellum ? "vellum" : "plain",
                   input.track?.album ?? ""].joined(separator: "|")
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if force || key != piecesKey {
            piecesKey = key
            armKey = ""; clockKey = ""
            // Painted furniture doesn't need every retina pixel; type does,
            // and that stays at full scale in its own small layers.
            install(renderer.pieces(size: bounds.size, scale: min(scale, 1.6), input), input)
            malloc_zone_pressure_relief(nil, 0)
        }
        updateDynamic(input)
        CATransaction.commit()
    }

    /// One animation tick. In the steady state this sets a transform and
    /// checks whether a second has gone by.
    func frame(_ newAngle: CGFloat) {
        angle = newAngle
        guard pieces != nil else { refresh(); return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        updateDynamic(makeInput())
        CATransaction.commit()
    }

    private func install(_ p: ScenePieces, _ input: SceneInput) {
        pieces = p
        place(backgroundLayer, p.background, CGRect(origin: .zero, size: bounds.size))
        backgroundLayer.isOpaque = p.background != nil
        for l in underLayers { l.removeFromSuperlayer() }
        underLayers = p.under.map { image, rect in
            let l = CALayer()
            l.contentsGravity = .resize
            place(l, image, rect)
            layer?.insertSublayer(l, above: backgroundLayer)
            return l
        }
        place(outgoingSleeveLayer, p.outgoingSleeve?.0, p.outgoingSleeve?.1 ?? .zero)
        place(sleeveLayer, p.sleeve?.0, p.sleeve?.1 ?? .zero)
        place(overSleeveLayer, p.overSleeve?.0, p.overSleeve?.1 ?? .zero)
        let images = renderer.recordImages(platter: p.platter, scale: scale, input, warm: p.warm)
        for (l, image) in [(previousDiscLayer, images.previous), (discLayer, images.current),
                           (sheenLayer, images.sheen)] {
            let d = p.platter.radius * 2
            l.contents = image
            l.contentsScale = image.map { CGFloat($0.width) / d } ?? scale
            l.bounds = CGRect(x: 0, y: 0, width: d, height: d)
            l.position = p.platter.center
            l.anchorPoint = CGPoint(x: 0.5, y: 0.5)
            l.isHidden = image == nil
        }
        sheenLayer.transform = CATransform3DMakeScale(1, p.platter.squash, 1)
    }

    private func place(_ layer: CALayer, _ image: CGImage?, _ rect: CGRect) {
        layer.contents = image
        layer.frame = rect
        layer.contentsScale = image.map { CGFloat($0.width) / max(rect.width, 1) } ?? scale
        layer.isHidden = image == nil || rect.isEmpty
        layer.transform = CATransform3DIdentity
    }

    private func updateDynamic(_ input: SceneInput) {
        guard let p = pieces else { return }
        let u = unit(bounds.size)
        let t = easeOut(CGFloat(input.transition))
        // Rotate first, then foreshorten into the platter's ellipse, or the
        // record would wobble like a coin settling.
        let spin = CATransform3DConcat(
            CATransform3DMakeRotation(angle, 0, 0, 1),
            CATransform3DMakeScale(1, p.platter.squash, 1))
        discLayer.transform = spin
        previousDiscLayer.transform = spin
        discLayer.opacity = Float(input.previousArt == nil ? 1 : max(t, 0.15))
        previousDiscLayer.opacity = Float(t < 1 ? 1 - t : 0)
        previousDiscLayer.isHidden = previousDiscLayer.opacity < 0.01
        outgoingSleeveLayer.opacity = Float(t < 1 ? 1 - t * 0.85 : 0)
        outgoingSleeveLayer.isHidden = outgoingSleeveLayer.opacity < 0.01 || p.outgoingSleeve == nil
        if t >= 1 {
            // The old sleeve and record have done their crossfade; holding
            // their layers for the rest of the song buys nothing.
            outgoingSleeveLayer.contents = nil
            previousDiscLayer.contents = nil
        }
        sleeveLayer.opacity = Float(input.previousArt == nil ? 1 : max(t, 0.12))
        if let rect = p.sleeve?.1 {
            let off = p.sleeveOffset(t)
            sleeveLayer.frame = rect.offsetBy(dx: off.x, dy: off.y)
        }
        // Tonearm: repaint only when it has moved enough to see, or when the
        // power lamp changes.
        let arm = renderer.resolvedArm(input)
        let newArmKey = "\(arm.map { Int($0 * 220) } ?? -1)|\(input.isPlaying)|\(piecesKey)"
        if newArmKey != armKey {
            armKey = newArmKey
            let rect = renderer.dynamicRects(size: bounds.size, input).record
                .union(CGRect(x: p.led.x - 60 * u, y: p.led.y - 60 * u, width: 120 * u, height: 120 * u))
            place(armLayer,
                  renderer.armImage(rect: rect, platter: p.platter, u: u, scale: scale,
                                    arm: arm, warm: p.warm, led: p.led,
                                    playing: input.isPlaying, topDown: !input.scene.isRoom),
                  rect)
        }
        let lyrics = renderer.lyricImages(size: bounds.size, scale: scale, input, p.placement)
        place(outgoingLyricLayer, lyrics.outgoing?.0, lyrics.outgoing?.1 ?? .zero)
        outgoingLyricLayer.opacity = Float(lyrics.outgoingAlpha)
        place(lyricLayer, lyrics.current?.0, lyrics.current?.1 ?? .zero)
        lyricLayer.opacity = Float(max(lyrics.fade, 0.001))
        // Clock and progress, once a second.
        let newClockKey = [input.track?.key ?? "idle", "\(Int(input.position))",
                           "\(input.isPlaying)", "\(input.showNowPlaying)",
                           input.idleNote ?? "", piecesKey].joined(separator: "|")
        if newClockKey != clockKey {
            clockKey = newClockKey
            let image = renderer.nowPlayingImage(size: bounds.size, scale: scale, input, p.placement)
            place(nowPlayingLayer, image?.0, image?.1 ?? .zero)
        }
    }
}

import AppKit
import Foundation

/// Where a scene wants its words, and what colour the light makes them.
struct TextPlacement {
    var wall: CGRect
    var vellum: Quad
    var subtitlesY: CGFloat
    var nowPlaying: CGPoint
    var nowPlayingWidth: CGFloat
    var ink: NSColor            // main lyric colour on the wall
    var faintInk: NSColor
    var deskInk: NSColor        // now-playing, over wood
    var warm: Bool
}

func clockText(_ t: TimeInterval) -> String {
    let s = max(Int(t.rounded()), 0)
    return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60)
                     : String(format: "%d:%02d", s / 60, s % 60)
}

extension SceneRenderer {
    func drawLyrics(_ ctx: CGContext, size: CGSize, scale: CGFloat,
                    _ input: SceneInput, _ place: TextPlacement) {
        guard visible(ctx, dynamicRects(size: size, input).lyrics) else { return }
        let layers = lyricImages(size: size, scale: scale, input, place)
        if let out = layers.outgoing {
            drawImage(ctx, out.0, in: out.1, alpha: layers.outgoingAlpha)
        }
        if let layer = layers.current {
            drawImage(ctx, layer.0, in: layer.1, alpha: max(layers.fade, 0.001))
        }
    }

    /// Current lyric image, the one fading out under it, and how far the
    /// change has got.
    func lyricImages(size: CGSize, scale: CGFloat, _ input: SceneInput,
                     _ place: TextPlacement)
        -> (current: (CGImage, CGRect)?, outgoing: (CGImage, CGRect)?,
            fade: CGFloat, outgoingAlpha: CGFloat) {
        guard input.lyricsStyle != .off, input.track != nil, !input.lyrics.isEmpty else {
            lyricLayer = nil; outgoingLyric = nil
            return (nil, nil, 1, 0)
        }
        let index = input.lyricIndex ?? -1
        let key = [input.scene.rawValue, input.lyricsStyle.rawValue, "\(index)",
                   input.track?.key ?? "", "\(Int(size.width))x\(Int(size.height))",
                   "\(scale)", "\(input.showBackground)"].joined(separator: "|")
        if lyricLayer?.key != key {
            outgoingLyric = lyricLayer.map { ($0.image, $0.rect) }
            lyricLayer = makeLyricLayer(size: size, scale: scale, input, place, index: index)
                .map { (key, $0.0, $0.1) }
        }
        let (fade, _) = lyricFade(key, now: input.now, snap: input.snapArm)
        if fade >= 1 { outgoingLyric = nil }
        // The vellum sheet itself shouldn't blink, so it stays put while the
        // new printing fades in over it.
        return (lyricLayer.map { ($0.image, $0.rect) }, outgoingLyric, fade,
                input.lyricsStyle == .vellum ? 1 : 1 - fade)
    }

    func nowPlayingImage(size: CGSize, scale: CGFloat, _ input: SceneInput,
                         _ place: TextPlacement) -> (CGImage, CGRect)? {
        guard input.showNowPlaying else { return nil }
        let rect = dynamicRects(size: size, input).nowPlaying
        guard let image = renderImage(size: rect.size, scale: scale, { ctx in
            ctx.translateBy(x: -rect.minX, y: -rect.minY)
            drawNowPlaying(ctx, size: size, scale: scale, input, place)
        }) else { return nil }
        return (image, rect)
    }

    func makeLyricLayer(size: CGSize, scale: CGFloat, _ input: SceneInput,
                        _ place: TextPlacement, index: Int) -> (CGImage, CGRect)? {
        switch input.lyricsStyle {
        case .off: return nil
        case .wall: return wallLyrics(size: size, scale: scale, input, place, index: index)
        case .vellum: return vellumLyrics(size: size, scale: scale, input, place, index: index)
        case .subtitles: return subtitleLyrics(size: size, scale: scale, input, place, index: index)
        }
    }

    func line(_ input: SceneInput, _ i: Int) -> String? {
        guard input.lyrics.indices.contains(i) else { return nil }
        let t = input.lyrics[i].text.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? nil : t
    }

    /// Painted on the wall: the line you're on in large italic, its neighbours
    /// barely there. During an intro the first line waits, faded, so the wall
    /// isn't blank for thirty seconds.
    func wallLyrics(size: CGSize, scale: CGFloat, _ input: SceneInput,
                    _ place: TextPlacement, index: Int) -> (CGImage, CGRect)? {
        let u = unit(size), box = place.wall
        let pad = 30 * u
        let rect = box.insetBy(dx: -pad, dy: -pad)
        guard let image = renderImage(size: rect.size, scale: scale, { ctx in
            ctx.translateBy(x: pad, y: pad)
            if !input.showBackground {
                // No wall to paint on, so the words get a soft dark wash of
                // their own rather than disappearing into someone's wallpaper.
                drawSoftPath(ctx, rounded(CGRect(x: 0, y: 0, width: box.width, height: box.height), 40 * u),
                             C(0x100906, 0.46), blur: 34 * u, scale: scale)
            }
            let ink = input.showBackground ? place.ink : NS(0xFFF1DC, 0.97)
            let faint = input.showBackground ? place.faintInk : NS(0xFFE2BC, 0.54)
            var rows: [(String, CGFloat, NSColor, Bool)] = []
            if index < 0 {
                if let first = line(input, 0) { rows.append((first, 30 * u, faint, false)) }
            } else {
                if let p = line(input, index - 1) { rows.append((p, 25 * u, faint, false)) }
                if let c = line(input, index) { rows.append((c, 43 * u, ink, true)) }
                if let n = line(input, index + 1) { rows.append((n, 27 * u, faint, false)) }
            }
            let widths = box.width - 20 * u
            var heights: [CGFloat] = []
            var styles: [TextStyle] = []
            for (text, base, color, main) in rows {
                let fitted = fittingSize(text, width: widths, base: base,
                                         minSize: base * 0.54,
                                         font: { serifFont($0, weight: main ? .medium : .regular, italic: true) })
                let st = TextStyle(font: serifFont(fitted, weight: main ? .medium : .regular, italic: true),
                                   color: color, alignment: .center, lineSpacing: 1.08,
                                   shadow: input.showBackground ? nil : (NS(0x000000, 0.6), 0, 2 * u, 8 * u))
                styles.append(st)
                heights.append(measureText(text, width: widths, st))
            }
            let gap = 20 * u
            var y = max((box.height - heights.reduce(0, +) - gap * CGFloat(max(rows.count - 1, 0))) / 2, 0)
            for i in rows.indices {
                drawText(ctx, rows[i].0,
                         in: CGRect(x: 10 * u, y: y, width: widths, height: heights[i] + 8 * u),
                         styles[i])
                if rows[i].3, rows.count > 1 {
                    // A hairline under the sung line, like a pencil mark.
                    let w = min(singleLineWidth(rows[i].0, styles[i]) * 0.32, widths * 0.4)
                    stroke(ctx, linePath(CGPoint(x: box.width / 2 - w / 2, y: y + heights[i] + 9 * u),
                                         CGPoint(x: box.width / 2 + w / 2, y: y + heights[i] + 9 * u)),
                           (ink.cgColor.copy(alpha: 0.45) ?? C(0x000000)), 2 * u)
                }
                y += heights[i] + gap + (rows[i].3 ? 10 * u : 0)
            }
        }) else { return nil }
        return (image, rect)
    }

    /// The lyric inner sleeve, propped up where you can read it. Printed flat
    /// and warped onto the sheet, so the type takes the same lean the paper does.
    func vellumLyrics(size: CGSize, scale: CGFloat, _ input: SceneInput,
                      _ place: TextPlacement, index: Int) -> (CGImage, CGRect)? {
        let u = unit(size)
        let flatW: CGFloat = 880, flatH: CGFloat = 900
        guard let flat = renderImage(size: CGSize(width: flatW, height: flatH), { ctx in
            if let paper = cachedTexture("vellum-paper", { paperTexture(width: 880, height: 900) }) {
                drawImage(ctx, paper, in: CGRect(x: 0, y: 0, width: flatW, height: flatH))
            }
            if place.warm {
                withState(ctx) { ctx.setBlendMode(.multiply); fill(ctx, CGRect(x: 0, y: 0, width: flatW, height: flatH), C(0xE4B98E)) }
            }
            // Ghost of the record through the vellum, and the thumb cutout.
            stroke(ctx, CGPath(ellipseIn: ellipseRect(center: CGPoint(x: flatW / 2, y: flatH / 2),
                                                      rx: flatW * 0.44, ry: flatW * 0.44), transform: nil),
                   C(0x8A6E4C, 0.20), 26)
            stroke(ctx, CGPath(ellipseIn: ellipseRect(center: CGPoint(x: flatW / 2, y: flatH / 2),
                                                      rx: flatW * 0.16, ry: flatW * 0.16), transform: nil),
                   C(0x8A6E4C, 0.14), 8)
            let margin: CGFloat = 62
            let title = (input.track?.title ?? "").uppercased()
            let titleSize = fittingSize(title, width: flatW - margin * 2, base: 30, minSize: 17,
                                        font: { labelFont($0, weight: .semibold) }, tracking: 5)
            drawText(ctx, title, in: CGRect(x: margin, y: 62, width: flatW - margin * 2, height: 44),
                     TextStyle(font: labelFont(titleSize, weight: .semibold), color: NS(0x4E3B26),
                               tracking: 5, alignment: .center))
            drawText(ctx, input.track?.artist ?? "",
                     in: CGRect(x: margin, y: 112, width: flatW - margin * 2, height: 36),
                     TextStyle(font: serifFont(27, italic: true), color: NS(0x7A6248), alignment: .center))
            stroke(ctx, linePath(CGPoint(x: flatW / 2 - 60, y: 172), CGPoint(x: flatW / 2 + 60, y: 172)),
                   C(0x8A6E4C, 0.7), 2.4)
            // A window of the song that keeps the sung line near the middle,
            // the way you'd hold the sleeve while it plays.
            let show = 7
            let anchor = max(index, 0)
            var start = anchor - 3
            start = min(max(start, 0), max(input.lyrics.count - show, 0))
            var y: CGFloat = 216
            for i in start..<min(start + show, input.lyrics.count) {
                guard let text = line(input, i) else { y += 30; continue }
                let current = i == index
                let distance = abs(i - anchor)
                let base: CGFloat = current ? 44 : 37
                let fitted = fittingSize(text, width: flatW - margin * 2, base: base,
                                         minSize: base * 0.68,
                                         font: { serifFont($0, weight: current ? .semibold : .regular, italic: current) })
                let alpha: CGFloat = current ? 1 : max(0.82 - CGFloat(distance) * 0.13, 0.34)
                let st = TextStyle(font: serifFont(fitted, weight: current ? .semibold : .regular, italic: current),
                                   color: NS(current ? 0x2E2012 : 0x5C4830, alpha),
                                   alignment: .center, lineSpacing: 1.05)
                let h = measureText(text, width: flatW - margin * 2, st)
                if current {
                    let w = min(singleLineWidth(text, st) + 44, flatW - margin * 1.5)
                    drawSoftPath(ctx, rounded(CGRect(x: flatW / 2 - w / 2, y: y - 6,
                                                     width: w, height: h + 14), 12),
                                 C(0xD8A65E, 0.42), blur: 9, scale: 1)
                }
                drawText(ctx, text, in: CGRect(x: margin, y: y, width: flatW - margin * 2, height: h + 6), st)
                y += h + 30
                if y > flatH - 90 { break }
            }
            drawText(ctx, "LYRICS  ·  LRCLIB", in: CGRect(x: margin, y: flatH - 62,
                                                          width: flatW - margin * 2, height: 26),
                     TextStyle(font: labelFont(16, weight: .semibold), color: NS(0x8A7256, 0.9),
                               tracking: 4, alignment: .center))
            // Edges: deckled shade, a crease, and the cutout at the top.
            fillGradient(ctx, CGRect(x: 0, y: 0, width: 40, height: flatH),
                         [(0, C(0x5E4020, 0.34)), (1, C(0x5E4020, 0))], vertical: false)
            fillGradient(ctx, CGRect(x: flatW - 40, y: 0, width: 40, height: flatH),
                         [(0, C(0x5E4020, 0)), (1, C(0x5E4020, 0.30))], vertical: false)
            fillGradient(ctx, CGRect(x: 0, y: flatH - 52, width: flatW, height: 52),
                         [(0, C(0x5E4020, 0)), (1, C(0x5E4020, 0.36))])
            stroke(ctx, linePath(CGPoint(x: flatW * 0.74, y: 0), CGPoint(x: flatW * 0.68, y: flatH)),
                   C(0xFFFFFF, 0.30), 5)
            ctx.setBlendMode(.destinationOut)
            fillEllipse(ctx, ellipseRect(center: CGPoint(x: flatW / 2, y: -6), rx: 74, ry: 44), C(0x000000))
            ctx.setBlendMode(.normal)
            stroke(ctx, rounded(CGRect(x: 1.5, y: 1.5, width: flatW - 3, height: flatH - 3), 6),
                   C(0x6E5232, 0.55), 3)
        }) else { return nil }
        let quad = place.vellum
        let rect = quad.bounds.insetBy(dx: -190 * u, dy: -70 * u)
        guard let image = renderImage(size: rect.size, scale: scale, { ctx in
            ctx.translateBy(x: -rect.minX, y: -rect.minY)
            drawSoftPath(ctx, quad.moved(dx: (place.warm ? -54 : 66) * u, dy: 40 * u).path,
                         C(0x120702, 0.42), blur: 26 * u, scale: scale)
            drawSoftPath(ctx, CGPath(ellipseIn: ellipseRect(
                center: CGPoint(x: (quad.bl.x + quad.br.x) / 2 + 20 * u, y: quad.bl.y + 18 * u),
                rx: (quad.br.x - quad.bl.x) * 0.56, ry: 26 * u), transform: nil),
                C(0x0D0502, 0.5), blur: 14 * u, scale: scale)
            if let warped = warpInPoints(flat, to: quad, scale: scale) {
                drawImage(ctx, warped.0, in: warped.1)
            }
        }) else { return nil }
        return (image, rect)
    }

    func subtitleLyrics(size: CGSize, scale: CGFloat, _ input: SceneInput,
                        _ place: TextPlacement, index: Int) -> (CGImage, CGRect)? {
        let u = unit(size)
        let current = index >= 0 ? line(input, index) : nil
        let next = line(input, max(index, 0) + (index >= 0 ? 1 : 0))
        guard current != nil || next != nil else { return nil }
        let maxW = min(size.width * 0.78, 1180 * u)
        var rows: [(String, TextStyle)] = []
        if let current {
            let fitted = fittingSize(current, width: maxW - 80 * u, base: 32 * u, minSize: 20 * u,
                                     font: { labelFont($0, weight: .semibold) })
            rows.append((current, TextStyle(font: labelFont(fitted, weight: .semibold),
                                            color: NS(0xFFF6E8), alignment: .center, lineSpacing: 1.1)))
        }
        if let next {
            let fitted = fittingSize(next, width: maxW - 80 * u, base: 21 * u, minSize: 15 * u,
                                     font: { labelFont($0, weight: .medium) })
            rows.append((next, TextStyle(font: labelFont(fitted, weight: .medium),
                                         color: NS(0xE8D2B4, 0.62), alignment: .center)))
        }
        let textW = rows.map { min(singleLineWidth($0.0, $0.1), maxW - 80 * u) }.max() ?? 200
        let heights = rows.map { measureText($0.0, width: maxW - 80 * u, $0.1) }
        let pillW = textW + 84 * u
        let pillH = heights.reduce(0, +) + 44 * u + (rows.count > 1 ? 8 * u : 0)
        let rect = CGRect(x: size.width / 2 - pillW / 2 - 40 * u, y: place.subtitlesY - pillH / 2 - 40 * u,
                          width: pillW + 80 * u, height: pillH + 80 * u)
        guard let image = renderImage(size: rect.size, scale: scale, { ctx in
            let pill = CGRect(x: 40 * u, y: 40 * u, width: pillW, height: pillH)
            withShadow(ctx, dy: 8 * u, blur: 26 * u, C(0x000000, 0.45)) {
                fill(ctx, rounded(pill, pillH * 0.34), C(0x14100C, 0.66))
            }
            stroke(ctx, rounded(pill, pillH * 0.34), C(0xFFE2BC, 0.18), 1.6 * u)
            var y = pill.minY + 21 * u
            for i in rows.indices {
                drawText(ctx, rows[i].0,
                         in: CGRect(x: pill.minX + 40 * u, y: y, width: pillW - 80 * u, height: heights[i] + 6 * u),
                         rows[i].1)
                y += heights[i] + 8 * u
            }
        }) else { return nil }
        return (image, rect)
    }

    /// Track and artist, set quietly on the desk. When the room is hidden it
    /// gains a card to sit on, because cream type on an unknown wallpaper is
    /// a coin flip.
    func drawNowPlaying(_ ctx: CGContext, size: CGSize, scale: CGFloat,
                        _ input: SceneInput, _ place: TextPlacement) {
        guard input.showNowPlaying, visible(ctx, dynamicRects(size: size, input).nowPlaying) else { return }
        let u = unit(size)
        var origin = place.nowPlaying
        let width = place.nowPlayingWidth
        let shadow: (NSColor, CGFloat, CGFloat, CGFloat) = (NS(0x100702, 0.72), 0, 2.5 * u, 10 * u)
        guard let track = input.track else {
            if !input.showBackground {
                drawSoftPath(ctx, rounded(CGRect(x: origin.x - 24 * u, y: origin.y - 18 * u,
                                                 width: width * 0.86, height: 104 * u), 20 * u),
                             C(0x120E0A, 0.62), blur: 6 * u, scale: scale)
            }
            drawText(ctx, "NOTHING PLAYING",
                     in: CGRect(x: origin.x, y: origin.y, width: width, height: 24 * u),
                     TextStyle(font: labelFont(16 * u, weight: .semibold),
                               color: place.deskInk.withAlphaComponent(0.72), tracking: 4.5 * u, shadow: shadow))
            drawText(ctx, input.idleNote ?? "Put a record on in Spotify or Apple Music.",
                     in: CGRect(x: origin.x, y: origin.y + 32 * u, width: width, height: 64 * u),
                     TextStyle(font: serifFont(27 * u, italic: true), color: place.deskInk,
                               lineSpacing: 1.12, shadow: shadow))
            return
        }
        let titleSize = fittingSize(track.title, width: width, base: 42 * u, minSize: 24 * u,
                                    font: { serifFont($0, weight: .medium, italic: true) })
        let title = TextStyle(font: serifFont(titleSize, weight: .medium, italic: true),
                              color: place.deskInk, lineSpacing: 1.05, shadow: shadow)
        let titleH = measureText(track.title, width: width, title)
        let byline = [track.artist, track.album].filter { !$0.isEmpty }.joined(separator: "  —  ")
        let bySize = fittingSize(byline, width: width, base: 20 * u, minSize: 14 * u,
                                 font: { labelFont($0, weight: .medium) }, tracking: 1.2 * u)
        let bylineStyle = TextStyle(font: labelFont(bySize, weight: .medium),
                                    color: place.deskInk.withAlphaComponent(0.88),
                                    tracking: 1.2 * u, lineSpacing: 1.12, shadow: shadow)
        // Long DJ-mix and soundtrack names wrap. Measure them instead of
        // assuming one line, or the progress bar lands across the second.
        let bylineH = measureText(byline, width: width, bylineStyle)
        let blockH = 28 * u + titleH + 8 * u + bylineH + 34 * u
        origin = CGPoint(x: origin.x,
                             y: min(origin.y, size.height - (input.showControls ? 84 : 34) * u - blockH))
        let cardH = blockH
        if !input.showBackground {
            drawSoftPath(ctx, rounded(CGRect(x: origin.x - 26 * u, y: origin.y - 22 * u,
                                             width: width + 52 * u, height: cardH + 30 * u), 22 * u),
                         C(0x120E0A, 0.62), blur: 6 * u, scale: scale)
        }
        // Eyebrow: where it's coming from, and whether the needle is moving.
        let state = input.isPlaying ? "NOW PLAYING" : "PAUSED"
        drawText(ctx, "\(state)  ·  \(track.source.title.uppercased())",
                 in: CGRect(x: origin.x + 2 * u, y: origin.y, width: width, height: 24 * u),
                 TextStyle(font: labelFont(15 * u, weight: .bold),
                           color: place.deskInk.withAlphaComponent(0.74), tracking: 4.2 * u, shadow: shadow))
        drawText(ctx, track.title,
                 in: CGRect(x: origin.x, y: origin.y + 28 * u, width: width, height: titleH + 8 * u), title)
        var y = origin.y + 28 * u + titleH + 8 * u
        drawText(ctx, byline, in: CGRect(x: origin.x + 2 * u, y: y, width: width, height: bylineH + 6 * u),
                 bylineStyle)
        y += bylineH + 18 * u
        // Progress as a hairline with the elapsed side lit.
        let barW = min(width * 0.72, 340 * u)
        stroke(ctx, linePath(CGPoint(x: origin.x + 2 * u, y: y), CGPoint(x: origin.x + 2 * u + barW, y: y)),
               C(0xFFE2BC, 0.28), 3 * u)
        let done = barW * CGFloat(input.progress)
        if done > 1 {
            stroke(ctx, linePath(CGPoint(x: origin.x + 2 * u, y: y), CGPoint(x: origin.x + 2 * u + done, y: y)),
                   C(0xFFE9C8, 0.95), 3 * u)
            fillEllipse(ctx, ellipseRect(center: CGPoint(x: origin.x + 2 * u + done, y: y),
                                         rx: 5.5 * u, ry: 5.5 * u), C(0xFFF3DC))
        }
        drawText(ctx, "\(clockText(input.position)) / \(clockText(track.duration))",
                 in: CGRect(x: origin.x + barW + 18 * u, y: y - 11 * u, width: 170 * u, height: 24 * u),
                 TextStyle(font: NSFont.monospacedDigitSystemFont(ofSize: 16 * u, weight: .medium),
                           color: place.deskInk.withAlphaComponent(0.78), shadow: shadow))
    }
}

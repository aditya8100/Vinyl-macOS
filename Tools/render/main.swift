import AppKit
import Foundation

// Offscreen scene renders for eyeballing. Usage:
//   Tools/run.sh Tools/render/main.swift OUTDIR ARPDIR [WxH] [only]
let args = CommandLine.arguments
let outDir = args[1], artDir = args[2]
var size = CGSize(width: 1920, height: 1080)
if args.count > 3, args[3].contains("x") {
    let p = args[3].split(separator: "x").compactMap { Double($0) }
    if p.count == 2 { size = CGSize(width: p[0], height: p[1]) }
}
let only = args.count > 4 ? args[4] : ""

func load(_ name: String) -> CGImage {
    let url = URL(fileURLWithPath: "\(artDir)/\(name).jpg")
    if let src = CGImageSourceCreateWithURL(url as CFURL, nil),
       let img = CGImageSourceCreateImageAtIndex(src, 0, nil) { return img }
    return defaultAlbumArt()!
}
let lyrics: [LyricLine] = [
    (147.6, "Ticking away the moments that make up a dull day"),
    (154.9, "You fritter and waste the hours in an offhand way"),
    (162.4, "Kicking around on a piece of ground in your hometown"),
    (169.5, "Waiting for someone or something to show you the way"),
    (176.8, "Tired of lying in the sunshine, staying home to watch the rain"),
    (184.0, "And you are young and life is long, and there is time to kill today"),
    (192.0, "And then one day you find ten years have got behind you"),
    (200.0, "No one told you when to run, you missed the starting gun"),
].map { LyricLine(time: $0.0, text: $0.1) }

struct Case {
    var name: String, scene: SceneKind, style: LyricsStyle = .wall
    var background = true, playing = true, track: Track?, art: CGImage, prev: CGImage?
    var position: TimeInterval = 175, angle: CGFloat = 0.8
}
let timeTrack = Track(source: .spotify, id: "t1", title: "Time", artist: "Pink Floyd",
                      album: "The Dark Side of the Moon", albumArtist: "Pink Floyd",
                      duration: 421, artworkURL: nil)
let flash = Track(source: .music, id: "t2", title: "Flashing Lights", artist: "Kanye West, Dwele",
                  album: "Graduation", albumArtist: "Kanye West", duration: 238, artworkURL: nil)
let cases: [Case] = [
    Case(name: "listening-wall", scene: .listeningRoom, track: flash,
         art: load("graduation"), prev: load("rumours"), position: 175, angle: 0.8),
    Case(name: "listening-vellum", scene: .listeningRoom, style: .vellum, track: timeTrack,
         art: load("darkside"), prev: load("graduation")),
    Case(name: "after-wall", scene: .afterHours, track: timeTrack,
         art: load("kindofblue"), prev: load("darkside"), angle: 2.4),
    Case(name: "after-subtitles", scene: .afterHours, style: .subtitles, track: timeTrack,
         art: load("rumours"), prev: load("kindofblue"), angle: 1.2),
    Case(name: "turntable-wall", scene: .turntable, track: flash,
         art: load("graduation"), prev: load("darkside"), angle: 0.5),
    Case(name: "turntable-vellum", scene: .turntable, style: .vellum, track: timeTrack,
         art: load("darkside"), prev: load("rumours")),
    Case(name: "listening-clear", scene: .listeningRoom, background: false, track: flash,
         art: load("graduation"), prev: nil),
    Case(name: "idle", scene: .listeningRoom, style: .wall, playing: false, track: nil,
         art: defaultAlbumArt()!, prev: nil, position: 0, angle: 0),
    Case(name: "long-names", scene: .afterHours, style: .off, playing: false,
         track: Track(source: .music, id: "long", title: "Repeat It (Mixed) [Extended Festival Version]",
                      artist: "Martin Garrix & Ed Sheeran",
                      album: "Race Day Rev-Up: Las Vegas (DJ Mix) — The Complete Official Formula One Sessions",
                      albumArtist: "Martin Garrix", duration: 202, artworkURL: nil),
         art: load("kindofblue"), prev: load("darkside"), position: 9),
    Case(name: "paused-after", scene: .afterHours, style: .off, playing: false, track: timeTrack,
         art: load("kindofblue"), prev: load("darkside"), position: 300),
]
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
for c in cases where only.isEmpty || c.name.contains(only) {
    let t0 = Date()
    let renderer = SceneRenderer()
    var input = SceneInput(scene: c.scene, showBackground: c.background, lyricsStyle: c.style,
                           track: c.track, isPlaying: c.playing, position: c.position,
                           art: c.art, previousArt: c.prev, artGeneration: 3,
                           lyrics: lyrics, angle: c.angle)
    input.snapArm = true
    // A checker behind transparent renders, so alpha can't hide mistakes.
    let image = renderImage(size: size, scale: 1) { ctx in
        if !c.background {
            let s = 60.0
            for y in stride(from: 0, to: size.height, by: s) {
                for x in stride(from: 0, to: size.width, by: s) {
                    let odd = (Int(x / s) + Int(y / s)) % 2 == 0
                    fill(ctx, CGRect(x: x, y: y, width: s, height: s),
                         odd ? C(0x3E5C6E) : C(0x2C4350))
                }
            }
        }
        renderer.draw(ctx, size: size, scale: 1, input)
    }!
    // Second frame is the one that matters for battery: everything cached.
    let t1 = Date()
    _ = renderImage(size: size, scale: 1) { ctx in renderer.draw(ctx, size: size, scale: 1, input) }
    let frame = Date().timeIntervalSince(t1) * 1000
    let url = URL(fileURLWithPath: "\(outDir)/\(c.name).png")
    print(c.name, writePNG(image, to: url) ? "ok" : "FAILED",
          String(format: "cold %.2fs  frame %.1fms", Date().timeIntervalSince(t0), frame))
}

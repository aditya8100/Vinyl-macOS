import AppKit
import Foundation
// Frame cost at a real 5K-ish backing size, full frame vs clipped to the record.
let size = CGSize(width: 2560, height: 1440)
let art = defaultAlbumArt()!
let track = Track(source: .spotify, id: "x", title: "Time", artist: "Pink Floyd",
                  album: "The Dark Side of the Moon", albumArtist: "Pink Floyd",
                  duration: 421, artworkURL: nil)
let lyrics = (0..<20).map { LyricLine(time: Double($0 * 10), text: "A lyric line number \($0) here") }
for scene in SceneKind.allCases {
    let renderer = SceneRenderer()
    var input = SceneInput(scene: scene, lyricsStyle: .wall, track: track, isPlaying: true,
                           position: 175, art: art, previousArt: art, artGeneration: 2,
                           lyrics: lyrics, angle: 0.5)
    input.snapArm = true
    let backing = makeContext(pixelWidth: Int(size.width * 2), pixelHeight: Int(size.height * 2))!
    backing.scaleBy(x: 2, y: 2)
    renderer.draw(backing, size: size, scale: 2, input)
    for (label, clip) in [("full", CGRect(origin: .zero, size: size)),
                          ("record", renderer.dynamicRects(size: size, input).record)] {
        let t0 = Date()
        let frames = 40
        for i in 0..<frames {
            input.angle = CGFloat(i) * 0.12
            withState(backing) {
                backing.clip(to: clip)
                renderer.draw(backing, size: size, scale: 2, input)
            }
        }
        print(scene.rawValue, label,
              String(format: "%.1fms/frame", Date().timeIntervalSince(t0) / Double(frames) * 1000),
              "rect", Int(clip.width), "x", Int(clip.height))
    }
}

import AppKit
import Foundation

// Renders the live layer tree offscreen. This is the check that catches
// flipped contents and a record transform applied in the wrong order,
// neither of which the software renderer can show.
let out = CommandLine.arguments[1]
let app = NSApplication.shared
app.setActivationPolicy(.accessory)

PlayerController.shared.demo = true
PlayerController.shared.poll()
// Give artwork and lyrics time to arrive down their normal paths.
RunLoop.main.run(until: Date().addingTimeInterval(4))

for scene in SceneKind.allCases {
    Settings.shared.scene = scene
    Settings.shared.lyricsStyle = scene == .turntable ? .vellum : .wall
    let view = SceneView(frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
    view.refresh(force: true)
    view.frame(0.85)
    // Steady-state tick cost: transforms and key checks only.
    let t0 = Date()
    for i in 0..<300 { view.frame(CGFloat(i) * 0.11) }
    let tick = Date().timeIntervalSince(t0) / 300 * 1000
    view.frame(0.85)
    let image = renderImage(size: view.bounds.size, scale: 1) { ctx in
        view.layer?.render(in: ctx)
    }!
    print(scene.rawValue, writePNG(image, to: URL(fileURLWithPath: "\(out)/layer-\(scene.rawValue).png")) ? "ok" : "FAILED",
          String(format: "tick %.3fms", tick),
          "sublayers", view.layer?.sublayers?.count ?? 0,
          "flipped", view.layer?.isGeometryFlipped ?? false)
}
print("demo track:", PlayerController.shared.playback.track?.title ?? "none",
      "| lyrics:", PlayerController.shared.lyrics.count,
      "| art:", PlayerController.shared.currentArt.width)

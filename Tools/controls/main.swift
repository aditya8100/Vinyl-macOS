import AppKit
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
PlayerController.shared.demo = true
PlayerController.shared.poll()
let view = ControlsView(frame: NSRect(x: 0, y: 0, width: 264, height: 56))
func click(_ name: String) {
    view.subviews.compactMap { $0 as? NSButton }
        .first { $0.identifier?.rawValue == name }?.performClick(nil)
    RunLoop.main.run(until: Date().addingTimeInterval(0.6))
    let p = PlayerController.shared.playback
    print(name, "->", p.track?.title ?? "none", "playing", p.isPlaying,
          "shuffle", p.shuffle, "repeat", p.repeatMode.rawValue)
}
print("start", PlayerController.shared.playback.track?.title ?? "none")
click("play"); click("play"); click("next"); click("previous")
click("shuffle"); click("repeat"); click("repeat"); click("repeat")
let image = renderImage(size: view.bounds.size, scale: 3) { ctx in
    fill(ctx, view.bounds, C(0x6E3A18))
    view.layer?.render(in: ctx)
}!
print(writePNG(image, to: URL(fileURLWithPath: CommandLine.arguments[1])) ? "png ok" : "png FAILED")
for b in view.subviews.compactMap({ $0 as? NSButton }) {
    print(b.identifier?.rawValue ?? "?", b.image?.size ?? .zero, b.frame, b.isEnabled, b.alphaValue)
}

import AppKit
// Contact sheet of the procedural materials.
let t0 = Date()
let items: [(String, CGImage?)] = [
    ("mahogany", woodTexture(width: 1400, height: 800)),
    ("walnut", woodTexture(width: 1400, height: 800, palette: .walnut, planks: 4, seed: 12)),
    ("seascape", seascapePrint(width: 900, height: 700)),
    ("still life", stillLifePainting(width: 900, height: 700)),
    ("default sleeve", defaultAlbumArt()),
    ("paper", paperTexture(width: 800, height: 600)),
]
print("textures \(String(format: "%.2f", Date().timeIntervalSince(t0)))s")
let sheet = renderImage(size: CGSize(width: 1500, height: 1150)) { ctx in
    fill(ctx, CGRect(x: 0, y: 0, width: 1500, height: 1150), C(0x22201D))
    let boxes = [CGRect(x: 20, y: 20, width: 720, height: 360),
                 CGRect(x: 760, y: 20, width: 720, height: 360),
                 CGRect(x: 20, y: 410, width: 480, height: 340),
                 CGRect(x: 520, y: 410, width: 480, height: 340),
                 CGRect(x: 1020, y: 410, width: 340, height: 340),
                 CGRect(x: 20, y: 780, width: 480, height: 340)]
    for (i, item) in items.enumerated() {
        if let img = item.1 { drawImage(ctx, img, in: boxes[i]) }
        else { drawText(ctx, "FAILED \(item.0)", in: boxes[i],
                        TextStyle(font: labelFont(24), color: .red)) }
        drawText(ctx, item.0, in: CGRect(x: boxes[i].minX, y: boxes[i].maxY + 4, width: 300, height: 24),
                 TextStyle(font: labelFont(15), color: NS(0xCCCCCC)))
    }
}!
print(writePNG(sheet, to: URL(fileURLWithPath: CommandLine.arguments[1])) ? "ok" : "FAILED")

import AppKit
// Orientation probe: red should be at the TOP of the warped quad, "TL" top-left,
// the drop shadow below the blue box, and text upright and readable.
let art = renderImage(size: CGSize(width: 400, height: 400)) { ctx in
    fill(ctx, CGRect(x: 0, y: 0, width: 400, height: 200), C(0xCC2222))
    fill(ctx, CGRect(x: 0, y: 200, width: 400, height: 200), C(0x2244CC))
    drawText(ctx, "TOP-LEFT", in: CGRect(x: 10, y: 10, width: 300, height: 50),
             TextStyle(font: labelFont(36, weight: .bold), color: .white))
    drawText(ctx, "bottom right", in: CGRect(x: 100, y: 350, width: 290, height: 40),
             TextStyle(font: serifFont(30, italic: true), color: .white, alignment: .right))
    fillEllipse(ctx, CGRect(x: 330, y: 20, width: 50, height: 50), C(0xFFDD00))
}!
let out = renderImage(size: CGSize(width: 900, height: 600)) { ctx in
    fill(ctx, CGRect(x: 0, y: 0, width: 900, height: 600), C(0xE8DCC8))
    // Leaning quad: top edge narrower and shifted right
    let q = Quad(tl: CGPoint(x: 140, y: 60), tr: CGPoint(x: 460, y: 40),
                 br: CGPoint(x: 500, y: 470), bl: CGPoint(x: 80, y: 480))
    if let w = perspectiveWarp(art, to: q) { drawImage(ctx, w.image, in: w.rect) }
    drawImage(ctx, art, in: CGRect(x: 600, y: 60, width: 160, height: 160))
    withShadow(ctx, dy: 14, blur: 18, C(0x000000, 0.55)) {
        fill(ctx, rounded(CGRect(x: 600, y: 300, width: 220, height: 90), 12), C(0x335577))
    }
    drawText(ctx, "Shadow should fall below this box",
             in: CGRect(x: 600, y: 430, width: 280, height: 60),
             TextStyle(font: serifFont(20, italic: true), color: NS(0x333333)))
    print("serif:", serifFont(20, italic: true).fontName,
          "| serif regular:", serifFont(20).fontName,
          "| system:", NSFont.systemFont(ofSize: 20).fontName)
}!
let url = URL(fileURLWithPath: CommandLine.arguments[1])
print(writePNG(out, to: url) ? "wrote \(url.path)" : "FAILED")

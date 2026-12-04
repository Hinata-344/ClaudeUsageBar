import Cocoa

// 使い方: MakeIcon <出力ディレクトリ> <SFシンボル名> <色1 hex> <色2 hex>
func hex(_ s: String) -> NSColor {
    let v = Int(s, radix: 16)!
    return NSColor(red: CGFloat((v >> 16) & 255) / 255, green: CGFloat((v >> 8) & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
}
let a = CommandLine.arguments
let dir = a[1], symbol = a[2], c1 = hex(a[3]), c2 = hex(a[4])

func draw(_ s: CGFloat) -> NSImage {
    NSImage(size: NSSize(width: s, height: s), flipped: false) { r in
        let k = s / 1024
        let body = NSBezierPath(roundedRect: r.insetBy(dx: 100 * k, dy: 100 * k), xRadius: 185 * k, yRadius: 185 * k)
        NSGradient(starting: c1, ending: c2)!.draw(in: body, angle: -90)
        // シンボルを白で描く
        let cfg = NSImage.SymbolConfiguration(pointSize: 400, weight: .regular)
        if let sym = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
            let t = sym.copy() as! NSImage
            t.lockFocus(); NSColor.white.set(); NSRect(origin: .zero, size: t.size).fill(using: .sourceAtop); t.unlockFocus()
            let maxW = 520 * k, maxH = 340 * k
            let sc = min(maxW / t.size.width, maxH / t.size.height)
            let w = t.size.width * sc, h = t.size.height * sc
            t.draw(in: NSRect(x: (s - w) / 2, y: 470 * k, width: w, height: h))
        }
        // バッテリーバー
        let track = NSRect(x: 280 * k, y: 290 * k, width: 464 * k, height: 56 * k)
        NSColor.white.withAlphaComponent(0.35).setFill()
        NSBezierPath(roundedRect: track, xRadius: 28 * k, yRadius: 28 * k).fill()
        var f = track; f.size.width = track.width * 0.75
        NSColor.white.setFill()
        NSBezierPath(roundedRect: f, xRadius: 28 * k, yRadius: 28 * k).fill()
        return true
    }
}
for (name, px) in [("16",16),("32",32),("64",64),("128",128),("256",256),("512",512),("1024",1024)] as [(String, Int)] {
    let rep = NSBitmapImageRep(data: draw(CGFloat(px)).tiffRepresentation!)!
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
}

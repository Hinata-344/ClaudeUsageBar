import Cocoa
// 使い方: MakeIcon <logo.png> <出力ディレクトリ>
let a = CommandLine.arguments
let logo = NSImage(contentsOfFile: a[1])!, dir = a[2]
func draw(_ s: CGFloat) -> NSImage {
    NSImage(size: NSSize(width: s, height: s), flipped: false) { r in
        let k = s / 1024
        let body = NSBezierPath(roundedRect: r.insetBy(dx: 100 * k, dy: 100 * k), xRadius: 185 * k, yRadius: 185 * k)
        NSGradient(starting: NSColor(red: 0.89, green: 0.50, blue: 0.38, alpha: 1),
                   ending: NSColor(red: 0.78, green: 0.38, blue: 0.27, alpha: 1))!.draw(in: body, angle: -90)
        let t = logo.copy() as! NSImage
        t.lockFocus(); NSColor.white.set(); NSRect(origin: .zero, size: t.size).fill(using: .sourceAtop); t.unlockFocus()
        let side = 340 * k
        t.draw(in: NSRect(x: (s - side) / 2, y: 470 * k, width: side, height: side))
        // 使用率バー2本(5h / 週)
        for (i, frac) in [0.35, 0.7].enumerated() {
            let track = NSRect(x: 280 * k, y: (330 - CGFloat(i) * 90) * k, width: 464 * k, height: 50 * k)
            NSColor.white.withAlphaComponent(0.35).setFill()
            NSBezierPath(roundedRect: track, xRadius: 25 * k, yRadius: 25 * k).fill()
            var f = track; f.size.width = track.width * CGFloat(frac)
            NSColor.white.setFill()
            NSBezierPath(roundedRect: f, xRadius: 25 * k, yRadius: 25 * k).fill()
        }
        return true
    }
}
for (name, px) in [("16",16),("32",32),("64",64),("128",128),("256",256),("512",512),("1024",1024)] as [(String, Int)] {
    let rep = NSBitmapImageRep(data: draw(CGFloat(px)).tiffRepresentation!)!
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
}

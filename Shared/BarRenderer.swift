import Cocoa

/// メニューバー用の共通バー描画（AirPods / ZMK で同じ見た目にする）
struct BarRow { var label: String; var level: Int?; var charging: Bool }

private func tinted(_ img: NSImage, _ color: NSColor) -> NSImage {
    let i = img.copy() as! NSImage
    i.lockFocus()
    color.set()
    NSRect(origin: .zero, size: i.size).fill(using: .sourceAtop)
    i.unlockFocus()
    i.isTemplate = false
    return i
}

private func levelColor(_ v: Int?, charging: Bool) -> NSColor {
    v == nil ? NSColor.labelColor.withAlphaComponent(0.4) : NSColor.labelColor
}

func makeBarImage(symbol: String, rows: [BarRow], dim: CGFloat, labelW: CGFloat = 8,
                  iconDraw: ((NSRect, NSColor) -> Void)? = nil) -> NSImage {
    let H: CGFloat = 22, iconW: CGFloat = 20
    let barW: CGFloat = 31, barH: CGFloat = 6
    let anyCharging = rows.contains { $0.charging }
    let font = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
    // "100%" が入る幅を実測して確保する
    let textW = ceil(NSAttributedString(string: "100%", attributes: [.font: font]).size().width) + 1
    let x0 = iconW, xBar = x0 + labelW + 2, xText = xBar + barW + 2
    let W = xText + textW + (anyCharging ? 9 : 1)
    let labelFont = NSFont.systemFont(ofSize: 9.5, weight: .bold)

    let img = NSImage(size: NSSize(width: W, height: H), flipped: false) { _ in
        let ink = NSColor.labelColor.withAlphaComponent(dim)
        let cfg = NSImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        if let draw = iconDraw {
            draw(NSRect(x: 1, y: (H - 15) / 2, width: iconW - 2, height: 15), ink)
        } else if let s = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
            let t = tinted(s, ink)
            // 縦横比を保ったまま枠(iconW x 16)に収める
            let sc = min(iconW / t.size.width, 16 / t.size.height)
            let w = t.size.width * sc, h = t.size.height * sc
            t.draw(in: NSRect(x: (iconW - w) / 2, y: (H - h) / 2, width: w, height: h))
        }
        for (i, row) in rows.prefix(2).enumerated() {
            let mid: CGFloat = rows.count == 1 ? H / 2 : (i == 0 ? 16.5 : 5.5)
            // ラベル
            let la: [NSAttributedString.Key: Any] = [.font: labelFont, .foregroundColor: NSColor.labelColor.withAlphaComponent(0.7 * dim)]
            let ls = NSAttributedString(string: row.label, attributes: la)
            ls.draw(at: NSPoint(x: x0, y: mid - ls.size().height / 2))
            // バー
            let track = NSRect(x: xBar, y: mid - barH / 2, width: barW, height: barH)
            NSColor.labelColor.withAlphaComponent(0.22 * dim).setFill()
            NSBezierPath(roundedRect: track, xRadius: 3, yRadius: 3).fill()
            if let v = row.level, v > 0 {
                var f = track
                f.size.width = max(barH, barW * CGFloat(min(max(v, 0), 100)) / 100)
                levelColor(v, charging: row.charging).withAlphaComponent(dim).setFill()
                NSBezierPath(roundedRect: f, xRadius: 3, yRadius: 3).fill()
            }
            // 数値(右寄せ)
            let ta: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
            let ts = NSAttributedString(string: row.level.map { "\($0)%" } ?? "--", attributes: ta)
            ts.draw(at: NSPoint(x: xText + textW - ts.size().width, y: mid - ts.size().height / 2))
            // 充電中の稲妻
            if row.charging {
                let bx = xText + textW + 1.5, w: CGFloat = 6.5, h: CGFloat = 9, by = mid - h / 2
                let pts: [(CGFloat, CGFloat)] = [(0.62, 1), (0.05, 0.42), (0.44, 0.42), (0.34, 0), (0.95, 0.6), (0.56, 0.6)]
                let p = NSBezierPath()
                for (k, q) in pts.enumerated() {
                    let pt = NSPoint(x: bx + q.0 * w, y: by + q.1 * h)
                    k == 0 ? p.move(to: pt) : p.line(to: pt)
                }
                p.close()
                NSColor.labelColor.withAlphaComponent(dim).setFill()
                p.fill()
            }
        }
        return true
    }
    img.isTemplate = false
    return img
}

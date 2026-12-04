import Cocoa
import ServiceManagement

// ---- データ取得 ----
struct Entry { let t: Date; let inp: Int; let out: Int; let cc: Int; let cr: Int
    var billable: Int { inp + out + cc }   // cache read は除く
}

final class UsageStore {
    let root = NSString(string: "~/.claude/projects").expandingTildeInPath
    var cache: [String: (mt: Date, size: Int, e: [String: Entry])] = [:]
    let iso: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
    let iso2 = ISO8601DateFormatter()

    func load(since: Date) -> [Entry] {
        let fm = FileManager.default
        guard let en = fm.enumerator(atPath: root) else { return [] }
        var merged: [String: Entry] = [:]
        var seen = Set<String>()
        for case let rel as String in en where rel.hasSuffix(".jsonl") {
            let p = root + "/" + rel
            guard let a = try? fm.attributesOfItem(atPath: p),
                  let mt = a[.modificationDate] as? Date, mt >= since else { continue }
            let size = (a[.size] as? Int) ?? 0
            seen.insert(p)
            if let c = cache[p], c.mt == mt, c.size == size { for (k, v) in c.e { merged[k] = v }; continue }
            let e = parse(p)
            cache[p] = (mt, size, e)
            for (k, v) in e { merged[k] = v }
        }
        cache = cache.filter { seen.contains($0.key) }
        return merged.values.filter { $0.t >= since }.sorted { $0.t < $1.t }
    }

    func parse(_ path: String) -> [String: Entry] {
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let s = String(data: data, encoding: .utf8) else { return [:] }
        var r: [String: Entry] = [:]
        for line in s.split(separator: "\n") where line.contains("\"usage\"") {
            guard let d = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
                  d["type"] as? String == "assistant",
                  let m = d["message"] as? [String: Any], let u = m["usage"] as? [String: Any],
                  let ts = d["timestamp"] as? String,
                  let t = iso.date(from: ts) ?? iso2.date(from: ts) else { continue }
            let id = (m["id"] as? String ?? UUID().uuidString) + ":" + (d["requestId"] as? String ?? "")
            let e = Entry(t: t, inp: u["input_tokens"] as? Int ?? 0, out: u["output_tokens"] as? Int ?? 0,
                          cc: u["cache_creation_input_tokens"] as? Int ?? 0, cr: u["cache_read_input_tokens"] as? Int ?? 0)
            if let old = r[id], old.out >= e.out { continue }   // ストリーミング途中の重複は最大値を採用
            r[id] = e
        }
        return r
    }
}

struct Snapshot {
    var block: [Entry] = []; var blockStart: Date?; var blockEnd: Date?
    var today = 0, week = 0, todayAll = 0
}

func sum(_ es: [Entry]) -> (inp: Int, out: Int, cc: Int, cr: Int, bill: Int) {
    es.reduce((0, 0, 0, 0, 0)) { ($0.0 + $1.inp, $0.1 + $1.out, $0.2 + $1.cc, $0.3 + $1.cr, $0.4 + $1.billable) }
}

func snapshot(_ all: [Entry], now: Date) -> Snapshot {
    var s = Snapshot()
    let hour: TimeInterval = 3600, span = 5 * hour
    // 5時間ブロック(ccusage方式: 最初のメッセージの時刻を切り捨てた正時から5時間)
    var start: Date?; var cur: [Entry] = []; var last: Date?
    func floorHour(_ d: Date) -> Date { Date(timeIntervalSince1970: floor(d.timeIntervalSince1970 / hour) * hour) }
    for e in all {
        if let st = start, let l = last, e.t >= st.addingTimeInterval(span) || e.t.timeIntervalSince(l) >= span {
            _ = st; start = nil; cur = []
        }
        if start == nil { start = floorHour(e.t) }
        cur.append(e); last = e.t
    }
    if let st = start, now < st.addingTimeInterval(span) {
        s.block = cur; s.blockStart = st; s.blockEnd = st.addingTimeInterval(span)
    }
    let cal = Calendar.current
    let sod = cal.startOfDay(for: now)
    let wk = now.addingTimeInterval(-7 * 24 * hour)
    for e in all {
        if e.t >= sod { s.today += e.billable; s.todayAll += e.billable + e.cr }
        if e.t >= wk { s.week += e.billable }
    }
    return s
}

func fmt(_ n: Int) -> String {
    let d = Double(n)
    if n >= 1_000_000 { return String(format: "%.1fM", d / 1e6) }
    if n >= 1_000 { return String(format: "%.1fK", d / 1e3) }
    return "\(n)"
}
func fmtRemain(_ t: TimeInterval) -> String {
    let m = max(0, Int(t / 60)); return m >= 60 ? "\(m / 60)h\(String(format: "%02d", m % 60))m" : "\(m)m"
}

// ---- サーバー側の使用率 ----
struct Meter { var pct: Double; var resets: Date? }
struct Server { var five: Meter?; var week: Meter?; var opus: Meter?; var sonnet: Meter?; var at = Date() }

func readToken() -> String? {
    let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
    p.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
    let pipe = Pipe(); p.standardOutput = pipe; p.standardError = Pipe()
    guard (try? p.run()) != nil else { return nil }
    let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
    guard let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
          let o = j["claudeAiOauth"] as? [String: Any] else { return nil }
    return o["accessToken"] as? String
}

func fetchServer() -> Server? {
    guard let tok = readToken() else { return nil }   // 毎回読む(Claude Code側が更新したトークンに追従)
    var req = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!, timeoutInterval: 15)
    req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
    req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
    var out: Server?
    let sem = DispatchSemaphore(value: 0)
    URLSession.shared.dataTask(with: req) { data, resp, _ in
        defer { sem.signal() }
        guard (resp as? HTTPURLResponse)?.statusCode == 200, let data,
              let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func m(_ k: String) -> Meter? {
            guard let o = j[k] as? [String: Any], let u = o["utilization"] as? Double else { return nil }
            return Meter(pct: u, resets: (o["resets_at"] as? String).flatMap { f.date(from: $0) })
        }
        out = Server(five: m("five_hour"), week: m("seven_day"), opus: m("seven_day_opus"), sonnet: m("seven_day_sonnet"))
    }.resume()
    _ = sem.wait(timeout: .now() + 20)
    return out
}

// Claude ロゴ(Resources/logo.png)
let logoImage: NSImage? = Bundle.main.url(forResource: "logo", withExtension: "png").flatMap { NSImage(contentsOf: $0) }
func drawAnthropicMark(_ r: NSRect, _ color: NSColor) {
    guard let src = logoImage else { return }
    // 実描画解像度で縮小+単色化する(事前に低解像度へ落とさない → 滲み防止)
    let side: CGFloat = 16
    let box = NSRect(x: 2, y: r.midY - side / 2, width: side, height: side).integral
    let tinted = NSImage(size: box.size, flipped: false) { rr in
        NSGraphicsContext.current?.imageInterpolation = .high
        src.draw(in: rr, from: .zero, operation: .sourceOver, fraction: 1)
        color.set()
        rr.fill(using: .sourceAtop)
        return true
    }
    tinted.draw(in: box)
}

// ---- UI ----
final class App: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let store = UsageStore()
    let q = DispatchQueue(label: "usage", qos: .utility)
    var snap = Snapshot()
    var server: Server?
    var failed = false
    var lastFetch = Date.distantPast

    func applicationDidFinishLaunching(_ n: Notification) {
        refresh()
        Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.refresh() }
    }

    func refresh(force: Bool = false) {
        let doFetch = force || Date().timeIntervalSince(lastFetch) >= 120
        if doFetch { lastFetch = Date() }
        q.async {
            let now = Date()
            let es = self.store.load(since: now.addingTimeInterval(-8 * 24 * 3600))
            let s = snapshot(es, now: now)
            let sv = doFetch ? fetchServer() : nil
            DispatchQueue.main.async {
                self.snap = s
                if doFetch { if let sv { self.server = sv; self.failed = false } else { self.failed = true } }
                self.render()
            }
        }
    }

    func render() {
        let now = Date()
        func pc(_ x: Meter?) -> Int? {
            guard let x else { return nil }
            return (x.resets ?? .distantFuture) <= now ? 0 : Int(x.pct.rounded())
        }
        let img = makeBarImage(symbol: "sparkle", rows: [
            BarRow(label: "5h", level: pc(server?.five), charging: false),
            BarRow(label: "W", level: pc(server?.week), charging: false)], dim: (failed || server == nil) ? 0.5 : 1,
            labelW: 14, iconDraw: drawAnthropicMark)
        item.button?.image = img
        item.button?.title = ""
        item.button?.imagePosition = .imageOnly

        let m = NSMenu()
        func add(_ s: String, bold: Bool = false) {
            let i = NSMenuItem(title: s, action: nil, keyEquivalent: ""); i.isEnabled = false
            if bold { i.attributedTitle = NSAttributedString(string: s, attributes: [.font: NSFont.boldSystemFont(ofSize: 13)]) }
            m.addItem(i)
        }
        let df = DateFormatter(); df.dateFormat = "M/d(E) H:mm"; df.locale = Locale(identifier: "ja_JP")
        func meter(_ name: String, _ x: Meter?) {
            guard let x else { return }
            let exp = (x.resets ?? .distantFuture) <= now
            let rem = x.resets.map { "\(fmtRemain($0.timeIntervalSince(now)))後 / \(df.string(from: $0))" } ?? ""
            add("\(name)  使用 \(exp ? 0 : Int(x.pct.rounded()))% ・ 残り \(exp ? 100 : 100 - Int(x.pct.rounded()))%")
            if !exp { add("   回復まで \(rem)") }
        }
        if server == nil { add(failed ? "使用率を取得できませんでした(Claude Codeにログインしているか確認)" : "取得中…", bold: true) }
        else {
            add("プランの使用率", bold: true)
            meter("5時間", server?.five)
            meter("週(全体)", server?.week)
            meter("週(Opus)", server?.opus)
            meter("週(Sonnet)", server?.sonnet)
            if failed { add("⚠︎ 最新の取得に失敗(前回の値を表示中)") }
        }
        m.addItem(.separator())
        add("ログ集計(参考)", bold: true)
        if snap.blockEnd != nil { let t = sum(snap.block); add("今の5時間ブロック \(fmt(t.bill)) tokens(出力 \(fmt(t.out)))") }
        add("今日 \(fmt(snap.today)) tokens / 直近7日 \(fmt(snap.week)) tokens")
        m.addItem(.separator())
        let r = NSMenuItem(title: "今すぐ更新", action: #selector(manual), keyEquivalent: "r"); r.target = self; m.addItem(r)
        let li = NSMenuItem(title: "ログイン時に起動", action: #selector(toggleLogin), keyEquivalent: "")
        li.target = self
        li.state = SMAppService.mainApp.status == .enabled ? .on : .off
        m.addItem(li)
        m.addItem(NSMenuItem(title: "終了", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = m
    }

    @objc func toggleLogin() {
        let svc = SMAppService.mainApp
        do {
            if svc.status == .enabled { try svc.unregister() } else { try svc.register() }
        } catch {
            let a = NSAlert(); a.messageText = "ログイン項目を変更できませんでした"; a.informativeText = error.localizedDescription
            NSApp.activate(ignoringOtherApps: true); a.runModal()
        }
        if svc.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        render()
    }

    @objc func manual() { refresh(force: true) }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let d = App(); app.delegate = d
app.run()

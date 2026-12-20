import Foundation
import IllariKit
import Ollin

/// Shared canvas chrome. Inspector parameters are inherited by each sketch.
@MainActor open class Study: Sketch {
    @Param("Config URL", group: "Connection") package var url =
        ProcessInfo.processInfo.environment["ILLARI_URL"] ?? "http://127.0.0.1:9001/config.json"
    @Param("Use App Default", group: "Transition") package var useDefault = true
    @Param(0...60, group: "Transition") package var seconds = 0.0
    package var duration: Double? { useDefault ? nil : seconds }
    package lazy var rig = Illari(url)
    package var live: Realtime { rig.realtime }
    package let mint = Color(hex: 0xA5F4CC), dim = Color(hex: 0xA1ABBC), ink = Color(hex: 0x10141C)
    package var tapped = false
    private var pages = [String: Int]()

    open override var canvasSize: CanvasSize { .size(1120, 820) }
    open override func setup() {
        extend(rig)
        noStroke()
    }
    open override func mousePressed() { tapped = true }
    open override func keyPressed() { if key == "r" { refresh() } }
    open func didReload() {}
    private func refresh() {
        rig.reload(url)
        rig.onReady { [weak self] _ in self?.didReload() }
    }
    package func begin(_ name: String) {
        background(ink)
        label("ILLARI    /    OLLIN", 32, 34, 15, mint)
        label(name, 30, 82, 36)
        if button("Reload   R", 946, 32, 142) { refresh() }
        label("Inspector    ·    Config URL & parameters", 577, 59, 17, dim)
        block(30, 112, 342, 570)
        block(390, 112, 700, 570)
    }
    package func finish() {
        if button(useDefault ? "✓  App default" : "App default", 30, 702, 170, useDefault) {
            useDefault.toggle()
        }
        label(String(format: "%.2f s", seconds), 218, 730, 18, dim)
        if let f = slider(300, 721, 250, seconds / 60) {
            seconds = f * 60
            useDefault = false
        }
        let status =
            rig.state == .ready
            ? "Config ready   ·   \(rig.lights.count) lights   /   \(rig.rooms.count) rooms"
            : rig.state == .loading ? "Loading configuration…" : "Configuration error"
        label(status, 583, 730, 18, mint)
        label("Stream   \(live.state)   /   \(live.reason)".short(53), 30, 783, 17, dim)
        label(
            (rig.diagnostic ?? "Requests are unconfirmed").short(54), 560, 783, 17,
            rig.diagnostic == nil ? dim : .orange)
        tapped = false
    }
    package func session(_ y: Double) {
        if button("Start", 414, y, 120, live.isReady) { live.start() }
        if button("Stop", 546, y, 120) { live.stop() }
        if button("Status", 678, y, 120) { live.status() }
        label(live.area.name.short(23), 820, y + 26, 17, dim)
    }
    package func label(_ text: String, _ x: Double, _ y: Double, _ size: Double = 20, _ tone: Color = .white) {
        fill(tone)
        textSize(size)
        drawText(text, x, y)
    }
    package func block(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ tone: Color = Color(hex: 0x191F2B))
    {
        fill(tone)
        drawRect(x, y, w, h, cornerRadius: 14)
    }
    package func inside(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> Bool {
        (x...x + w).contains(mouseX) && (y...y + h).contains(mouseY)
    }
    package func button(_ title: String, _ x: Double, _ y: Double, _ w: Double, _ active: Bool = false) -> Bool
    {
        let over = inside(x, y, w, 40)
        block(x, y, w, 40, active ? mint : Color(hex: over ? 0x414D61 : 0x293244))
        label(title, x + 13, y + 26, 17, active ? ink : .white)
        return over && tapped
    }
    package func slider(_ x: Double, _ y: Double, _ w: Double, _ f: Double) -> Double? {
        block(x, y - 3, w, 6, Color(hex: 0x414D61))
        block(x, y - 3, w * f, 6, mint)
        fill(.white)
        drawCircle(x + w * f, y, 7)
        if (mouseIsPressed || tapped) && inside(x, y - 15, w, 30) { return (mouseX - x) / w }
        return nil
    }
    /// Paginate long resource lists without assuming a particular installation.
    package func list(
        _ id: String, _ items: [String], _ y: Double, _ count: Int,
        selected: (Int) -> Bool = { _ in false }
    ) -> Int? {
        let last = max(0, (items.count - 1) / count)
        var page = min(pages[id, default: 0], last)
        if items.isEmpty { label("No eligible targets", 52, y + 26, 17, dim) }
        if last > 0 {
            let bottom = y + Double(count) * 46
            if button("‹", 52, bottom, 54) { page = max(0, page - 1) }
            if button("›", 296, bottom, 54) { page = min(last, page + 1) }
            pages[id] = page
            label("\(page+1) / \(last+1)", 173, bottom + 26, 16, dim)
        }
        for i in items.indices.dropFirst(page * count).prefix(count) {
            if button(items[i].short(29), 52, y + Double(i % count) * 46, 298, selected(i)) { return i }
        }
        return nil
    }
}

extension String {
    package func short(_ length: Int) -> String { count > length ? String(prefix(length - 1)) + "…" : self }
}

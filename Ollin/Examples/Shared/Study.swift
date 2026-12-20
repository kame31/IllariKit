import Foundation
import IllariKit
import Ollin

/// Each example inherits an Ollin inspector, a connection and two panels.
@MainActor open class Study: Sketch {
    @Param("Config URL", group: "Connection") package var url =
        ProcessInfo.processInfo.environment["ILLARI_URL"] ?? "http://127.0.0.1:9001/config.json"
    @Param("Use App Default", group: "Transition") package var useDefault = true
    @Param(0...60, group: "Transition") package var seconds = 0.0

    // Omitting the transition lets Illari choose its default. Zero means immediate.
    package var duration: Double? { useDefault ? nil : seconds }
    package lazy var rig = Illari(url)
    package var live: Realtime { rig.realtime }
    package var sidebar: Panel { Panel(Design.sidebar) }
    package var stage: Panel { Panel(Design.stage) }

    package var tapped = false
    var pages = [String: Int]()
    open override var canvasSize: CanvasSize { .size(Int(Design.width), Int(Design.height)) }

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
        background(.black)
        let header = Design.header
        label(name, in: header.left, size: Design.title, color: .white)
        label("IllariKit    /    Inspector  ⌘/", in: header.right.left)
        if button("Reload   R", in: header.column(5, of: 6)) { refresh() }
        for frame in [Design.sidebar, Design.stage] {
            block(frame, color: Design.panel, radius: Design.padding)
        }
    }

    package func finish() {
        let row = Design.transition
        if button("App default", in: row.column(0, of: 6), selected: useDefault) { useDefault.toggle() }
        let sliderBox = row.column(1, of: 3)
        if let value = slider("Transition", seconds, in: sliderBox, range: 0...60) {
            seconds = value
            useDefault = false
        }
        label(String(format: "%.2f s", seconds), in: row.column(1, of: 6), align: .center)
        label(connection, in: row.column(2, of: 3), align: .right)
        let reason = live.reason.isEmpty ? "" : "   /   " + live.reason
        label("Stream   \(live.state)" + reason, in: Design.status.left)
        label(rig.diagnostic ?? "Requests are unconfirmed", in: Design.status.right, align: .right)
        tapped = false
    }

    private var connection: String {
        switch rig.state {
        case .loading: return "Loading configuration…"
        case .error: return "Configuration error"
        case .ready: return "\(rig.lights.count) lights   /   \(rig.rooms.count) rooms"
        }
    }

    package func sessionControls(in row: CGRect) {
        if button("Start", in: row.column(0, of: 4), selected: live.isReady) { live.start() }
        if button("Stop", in: row.column(1, of: 4)) { live.stop() }
        if button("Status", in: row.column(2, of: 4)) { live.status() }
        label(live.hasArea ? live.area.name : "No area", in: row.column(3, of: 4), align: .right)
    }
}

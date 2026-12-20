import IllariKit
import Ollin
import Studio

@main final class GradientDesigner: Study {
    @Param var tint = Color.orange
    @Param(0...1) var brightness = 0.15
    @Param(0...1) var pointHue = 0.08

    enum Mode: String {
        case standard = "Standard"
        case realtime = "Realtime"
    }
    var mode = Mode.standard
    var light: Target?
    var editingLive = false

    // A stop keeps its color and position together. The two endpoints stay fixed.
    var stops: [IllariKit.GradientStop] = [.init(0, .red), .init(0.5, .orange), .init(1, .blue)]
    var selected = 1
    var dragging = false

    override func draw() {
        begin("03   Gradient designer")
        chooseLight()
        if mode == .realtime && !live.isReady { editingLive = false }
        showEditor()
        finish()
    }

    override func didReload() {
        editingLive = false
        if light?.lights.isEmpty == true { light = nil }
    }

    // MARK: - Edit the local curve

    var canMove: Bool { selected > 0 && selected < stops.count - 1 }
    let maximumStops = 64
    let precision = 10000.0

    func selectStop(_ index: Int) {
        selected = index
        let color = stops[index].hsl
        tint = color.color
        pointHue = color.hue
    }

    func addStop(at position: Double) {
        guard position > 0 && position < 1 else { return }
        guard stops.count < maximumStops,
            let index = stops.firstIndex(where: { $0.position > position })
        else { return }
        stops.insert(.init(position, tint), at: index)
        selectStop(index)
        sendEdit(.color)
    }

    func moveStop(to position: Double) {
        guard canMove else { return }
        let step = 1 / precision
        let lower = stops[selected - 1].position + step
        let upper = stops[selected + 1].position - step
        let bounded = min(upper, max(lower, position))
        let newPosition = (bounded * precision).rounded() / precision
        guard newPosition != stops[selected].position else { return }
        stops[selected] = .init(newPosition, hsl: stops[selected].hsl)
        sendEdit(.move)
    }

    func removeStop() {
        guard canMove else { return }
        sendEdit(.remove)
        stops.remove(at: selected)
        selectStop(selected - 1)
    }

    func changeHue() {
        let color = stops[selected].hsl
        let updated = HSL(pointHue, color.saturation, color.lightness)
        stops[selected] = .init(stops[selected].position, hsl: updated)
        tint = updated.color
        sendEdit(.hue)
    }

    func updateTint() {
        let stop = stops[selected]
        guard tint != stop.hsl.color else { return }
        stops[selected] = .init(stop.position, tint)
        pointHue = HSL(tint).hue
        sendEdit(.color)
        tint = stops[selected].hsl.color
    }

    // MARK: - Output to Illari

    func sendCurve() {
        guard let light, rig.state == .ready else { return }
        if mode == .realtime && !live.isReady { return }
        let gain = light.capabilities.brightness ? brightness : nil
        light.gradient(stops, brightness: gain, transition: duration)
        editingLive = true
    }

    enum Edit { case color, hue, remove, move }

    func sendEdit(_ edit: Edit) {
        // Point commands need a known curve. Wait for an explicit Send curve.
        guard editingLive, let light else { return }
        let position = stops[selected].position
        switch edit {
        case .color: light.point(position, tint, transition: duration)
        case .hue: light.setPoint(position, .init(hue: pointHue), transition: duration)
        case .remove: light.removePoint(position, transition: duration)
        case .move:
            // A point is addressed by position. Replacement clears the old position too.
            light.gradient(stops, transition: duration)
        }
    }

    func sendPower(_ enabled: Bool) {
        if enabled { light?.on(transition: duration) } else { light?.off(transition: duration) }
    }

    func sendBrightness() { light?.brightness(brightness, transition: duration) }
}

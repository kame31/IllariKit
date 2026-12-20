import Foundation
import IllariKit
import Ollin
import Studio

extension GradientDesigner {
    func chooseLight() {
        var panel = sidebar
        if let choice = choices([.standard, .realtime], current: mode, in: panel.nextRow()) {
            rig.cancelPendingUpdates()
            mode = choice
            light = nil
            editingLive = false
        }
        let lights = mode == .standard ? rig.lights : live.lights
        let strips = lights.filter { $0.capabilities.gradient }
        if let target = targetList(strips, in: panel.remaining, id: mode.rawValue, selected: light?.slug ?? "")
        {
            rig.cancelPendingUpdates()
            light = target
            editingLive = false
        }
    }

    func showEditor() {
        var panel = stage
        if mode == .realtime || live.state != .idle {
            sessionControls(in: panel.nextRow())
        } else {
            label("Choose a light and send the curve to enable live edits.", in: panel.nextRow())
        }

        let output = panel.bottomRow()
        let edits = panel.bottomRow()
        let help = panel.bottomRow()
        let strip = panel.remaining.insetBy(dx: Design.handle, dy: Design.handle)
        readPointer(in: strip)
        updateTint()
        drawStrip(in: strip)

        label("Click to add   ·   Drag to move   ·   Edit Tint in Inspector", in: help)
        if button("Set hue", in: edits.left.left) { changeHue() }
        if canMove && button("Remove", in: edits.left.right) { removeStop() }
        let state = editingLive ? "Live edits" : "Local preview"
        label("\(stops.count) stops   /   \(state)", in: edits.right, align: .right)

        if button("Send curve", in: output.left.left, selected: true) { sendCurve() }
        if light?.capabilities.brightness == true && button("Set gain", in: output.left.right) {
            sendBrightness()
        }
        if let enabled = powerButtons(in: output.right) { sendPower(enabled) }
    }

    func readPointer(in strip: CGRect) {
        let fraction = strip.fraction(at: mouseX)
        let position = (fraction * precision).rounded() / precision
        if tapped && inside(strip.insetBy(dx: -Design.handle, dy: -Design.handle)) {
            func distance(_ index: Int) -> Double { abs(strip.x(at: stops[index].position) - mouseX) }
            let nearest = stops.indices.min { distance($0) < distance($1) }
            if let nearest, distance(nearest) <= Design.handle {
                selectStop(nearest)
                dragging = canMove
            } else {
                addStop(at: position)
            }
        }
        if !mouseIsPressed { dragging = false }
        if dragging { moveStop(to: position) }
    }

    func drawStrip(in strip: CGRect) {
        // Blend between neighboring stops for a local preview.
        ramp(in: strip) { position in
            guard let next = stops.firstIndex(where: { $0.position > position }) else {
                return stops[stops.count - 1].hsl.color
            }
            let left = stops[next - 1]
            let right = stops[next]
            let fraction = (position - left.position) / (right.position - left.position)
            return Color.mix(left.hsl.color, right.hsl.color, fraction, in: .rgb)
        }
        for (index, stop) in stops.enumerated() {
            let x = strip.x(at: stop.position)
            fill(index == selected ? .white : .black)
            drawCircle(x, strip.maxY, Design.handle)
            fill(stop.hsl.color)
            drawCircle(x, strip.maxY, Design.handle * 0.7)
        }
    }
}

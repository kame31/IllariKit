import IllariKit
import Ollin
import Studio

@main final class GradientDesigner: Study {
    @Param var tint = Color.orange
    @Param(0...1) var gain = 0.15
    @Param(0...1) var pointHue = 0.08
    private var streaming = false, dragging = false
    private var slug = ""
    private var colors: [Color] = [.red, .orange, .blue]
    private var positions = [0.0, 0.5, 1.0]
    private var index = 1
    private var applied = false
    override func didReload() { applied = false }

    func choose(_ i: Int) {
        index = i
        tint = colors[i]
        pointHue = HSL(tint).hue
    }
    override func draw() {
        begin("03   Gradient designer")
        if button("Standard", 52, 134, 144, !streaming) {
            rig.cancelPendingUpdates()
            streaming = false
            applied = false
        }
        if button("Realtime", 206, 134, 144, streaming) {
            rig.cancelPendingUpdates()
            streaming = true
            applied = false
        }
        let lamps = (streaming ? live.lights : rig.lights).filter { $0.capabilities.gradient }
        if let i = list(
            "gradient", lamps.map { $0.name + " / " + $0.slug }, 198, 9, selected: { lamps[$0].slug == slug })
        {
            rig.cancelPendingUpdates()
            slug = lamps[i].slug
            applied = false
        }
        let light = lamps.first { $0.slug == slug }
        if streaming || live.state != .idle {
            session(134)
        } else {
            label("Select a strip, then send the curve to enable edits.", 414, 161, 19, dim)
        }
        if streaming && !live.isReady { applied = false }
        let x = 414.0
        let w = 648.0
        let p = min(1, max(0, (mouseX - x) / w))
        if tapped && inside(x, 214, w, 206) {
            let nearest = positions.indices.min { abs(positions[$0] - p) < abs(positions[$1] - p) }!
            if abs(positions[nearest] - p) < 0.022 {
                choose(nearest)
                dragging = true
            } else if positions.count < 64, let i = positions.firstIndex(where: { $0 > p }) {
                positions.insert((p * 10000).rounded() / 10000, at: i)
                colors.insert(tint, at: i)
                choose(i)
                if applied { light?.point(p, tint, transition: duration) }
            }
        }
        if !mouseIsPressed { dragging = false }
        if dragging && index > 0 && index < positions.count - 1 {
            let moved = min(positions[index + 1] - 0.0001, max(positions[index - 1] + 0.0001, p))
            if moved != positions[index] {
                positions[index] = (moved * 10000).rounded() / 10000
                // Replace the whole curve so the previous coordinate disappears.
                if applied { light?.gradient(stops, transition: duration) }
            }
        }
        if tint != colors[index] {
            colors[index] = tint
            if applied { light?.point(positions[index], tint, transition: duration) }
            pointHue = HSL(tint).hue
        }
        for i in 0..<216 {
            let u = Double(i) / 216
            let j = positions.lastIndex(where: { $0 <= u })!
            let f = (u - positions[j]) / (positions[j + 1] - positions[j])
            let a = colors[j]
            let b = colors[j + 1]
            func blend(_ a: Double, _ b: Double) -> Double { a + (b - a) * f }
            fill(Color(red: blend(a.red, b.red), green: blend(a.green, b.green), blue: blend(a.blue, b.blue)))
            drawRect(x + Double(i) * 3, 216, 3, 168)
        }
        for i in positions.indices {
            fill(i == index ? .white : ink)
            drawCircle(x + w * positions[i], 384, 15)
            fill(colors[i])
            drawCircle(x + w * positions[i], 384, 10)
        }
        label("Click to add   ·   Drag to move   ·   Inspector tint to recolor", 414, 442, 18, dim)
        if button("Set hue", 414, 468, 120) {
            let h = HSL(tint)
            colors[index] = HSL(pointHue, h.saturation, h.lightness).color
            tint = colors[index]
            if applied { light?.setPoint(positions[index], Mutation(hue: pointHue), transition: duration) }
        }
        if button("Remove", 546, 468, 120), index > 0, index < positions.count - 1 {
            if applied { light?.removePoint(positions[index], transition: duration) }
            positions.remove(at: index)
            colors.remove(at: index)
            choose(index - 1)
        }
        if button("Send curve", 414, 556, 158, true), let light, !streaming || live.isReady {
            light.gradient(stops, brightness: light.capabilities.brightness ? gain : nil, transition: duration)
            applied = true
        }
        if button("On", 590, 556, 90) { light?.on(transition: duration) }
        if button("Off", 698, 556, 90) { light?.off(transition: duration) }
        if light?.capabilities.brightness == true, button("Set gain", 806, 556, 120) {
            light?.brightness(gain, transition: duration)
        }
        label(
            "\(positions.count) stops    /    " + (applied ? "Live edits" : "Local preview"), 414, 650, 18, mint
        )
        finish()
    }
    var stops: [IllariKit.GradientStop] {
        zip(positions, colors).map { .init($0, $1) }
    }
}

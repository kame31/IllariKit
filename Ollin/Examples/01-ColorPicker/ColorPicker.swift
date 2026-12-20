import IllariKit
import Ollin
import OllinOSC
import Studio

@main final class ColorPicker: Study {
    @Param(0...1) var hue = 0.06
    @Param(0...1) var saturation = 0.8
    @Param(0...1) var lightness = 0.5
    @Param(0...1) var gain = 0.15
    @Param(1...40000) var kelvin = 2700.0
    @Param(0...65535, group: "Input") var inputPort = 0
    private var receiver: OSCReceiver?
    private var port = 0
    private var showRooms = false, whites = false
    private var picked = [String: Target]()
    private var previous = [Double]()
    private var context = ""

    func bindControls() {
        guard port != inputPort else { return }
        receiver?.stop()
        receiver = nil
        port = inputPort
        guard port > 0 else { return }
        let osc = OSCReceiver(port: port)
        osc.bind("/picker/hue", to: $hue)
        osc.bind("/picker/saturation", to: $saturation)
        osc.bind("/picker/lightness", to: $lightness)
        osc.bind("/picker/brightness", to: $gain)
        osc.bind("/picker/temperature", to: $kelvin, from: 1...40000)
        osc.bind("/picker/transition", to: $seconds, from: 0...60)
        receiver = osc
        do { try osc.start() } catch { print(error) }
    }
    func keyFor(_ target: Target) -> String { target.kind.rawValue + "/" + target.slug }
    override func didReload() { picked = picked.filter { !$0.value.lights.isEmpty } }

    override func draw() {
        begin("01   Color picker")
        bindControls()
        if button("Rooms", 52, 134, 144, showRooms) { showRooms = true }
        if button("Lights", 206, 134, 144, !showRooms) { showRooms = false }
        let items = showRooms ? rig.rooms : rig.lights
        let rows = items.map { (picked[keyFor($0)] == nil ? "☐  " : "☑  ") + $0.name + "   /   " + $0.slug }
        if let i = list("picker\(showRooms)", rows, 190, 7, selected: { picked[keyFor(items[$0])] != nil }) {
            rig.cancelPendingUpdates()
            let item = items[i]
            let id = keyFor(item)
            picked[id] = picked[id] == nil ? item : nil
        }
        if button("Select all", 52, 572, 144) {
            for item in items where !item.lights.isEmpty { picked[keyFor(item)] = item }
        }
        if button("Clear", 206, 572, 144) {
            rig.cancelPendingUpdates()
            picked.removeAll()
        }
        label("\(picked.count) selected", 52, 650, 18, mint)
        let targets = Array(picked.values)
        let choice = rig.select(targets)
        let ranges = targets.compactMap { $0.capabilities.kelvin }
        let low = Double(ranges.map(\.lowerBound).max() ?? 0)
        let high = Double(ranges.map(\.upperBound).min() ?? 0)
        let supportsCT = low > 0 && high >= low
        if button("Color", 414, 134, 114, !whites) {
            rig.cancelPendingUpdates()
            whites = false
        }
        if button("Temperature", 538, 134, 152, whites) {
            rig.cancelPendingUpdates()
            whites = true
        }
        if button("On", 860, 134, 96) { choice.on(transition: duration) }
        if button("Off", 966, 134, 96) { choice.off(transition: duration) }
        let start = 414.0
        let top = 198.0
        if whites {
            if supportsCT {
                kelvin = min(high, max(low, kelvin))
                for i in 0..<162 {
                    fill(Color(kelvin: low + (high - low) * Double(i) / 161))
                    drawRect(start + 4 * Double(i), top, 4, 236)
                }
                if let f = slider(start, 452, 648, (kelvin - low) / max(1, high - low)) {
                    kelvin = low + f * (high - low)
                }
                label("\(Int(low)) – \(Int(high)) K    /    \(Int(kelvin)) K", 414, 486)
            } else {
                label("Select targets with a common Kelvin range", 414, 305, 19, dim)
            }
        } else {
            for i in 0..<108 {
                for j in 0..<40 {
                    fill(HSL(Double(i) / 107, 1 - Double(j) / 39, lightness).color)
                    drawRect(start + Double(i) * 6, top + Double(j) * 6, 6, 6)
                }
            }
            if (tapped || mouseIsPressed) && inside(start, top, 648, 240) {
                hue = (mouseX - start) / 648
                saturation = 1 - (mouseY - top) / 240
            }
            fill(.black)
            drawCircle(start + hue * 648, top + (1 - saturation) * 240, 11)
            fill(.white)
            drawCircle(start + hue * 648, top + (1 - saturation) * 240, 7)
            label("Lightness", 414, 483, 17)
            if let f = slider(540, 477, 354, lightness) { lightness = f }
        }
        label("Brightness", 414, 532, 17)
        if let f = slider(540, 526, 354, gain) { gain = f }
        block(935, 500, 127, 56, whites ? Color(kelvin: kelvin) : HSL(hue, saturation, lightness).color)
        let controls = [hue, saturation, lightness, gain, kelvin]
        let current = picked.keys.sorted().joined(separator: ",") + String(whites)
        let changed =
            !previous.isEmpty && context == current
            && (previous[3] != gain
                || (whites ? previous[4] != kelvin : previous.prefix(3) != controls.prefix(3)))
        context = current
        let apply = button("Apply", 414, 580, 120, true)
        let canColor = whites ? supportsCT : targets.contains { $0.capabilities.color }
        label(canColor ? "Color + gain" : "Gain only", 556, 607, 17, dim)
        if (changed || apply) && !picked.isEmpty && rig.state == .ready {
            if !apply && previous[3] != gain && previous.prefix(3) == controls.prefix(3)
                && previous[4] == kelvin
            {
                choice.brightness(gain, transition: duration)
            } else if whites && supportsCT {
                choice.temperature(kelvin, brightness: gain, transition: duration)
            } else if !whites && canColor {
                choice.hsl(hue, saturation, lightness, brightness: gain, transition: duration)
            } else if apply {
                choice.brightness(gain, transition: duration)
            }
        }
        previous = controls
        label(
            receiver?.lastError
                ?? (port == 0
                    ? "Input off    /    Set Input Port in Inspector" : "OSC input    /    UDP \(port)"),
            414, 652, 16, dim)
        finish()
    }
}

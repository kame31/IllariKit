import IllariKit
import Ollin
import OllinOSC
import Studio

/// Try changing the starting color here. The inspector and OSC input edit these same values.
@main final class ColorPicker: Study {
    @Param(0...1) var hue = 0.06
    @Param(0...1) var saturation = 0.8
    @Param(0...1) var lightness = 0.5
    @Param(0...1) var brightness = 0.15
    @Param(1...40000) var kelvin = 2700.0
    @Param(0...65535, group: "Input") var inputPort = 0

    enum Browser: String {
        case lights = "Lights"
        case rooms = "Rooms"
    }
    enum Mode: String {
        case color = "Color"
        case temperature = "Temperature"
    }
    var browser = Browser.lights
    var mode = Mode.color
    var picked = [String: Target]()
    var receiver: OSCReceiver?
    var listeningPort = 0

    override func draw() {
        begin("01   Color picker")
        updateOSCInput()
        showTargets()
        showPicker()
        sendChanges()
        finish()
    }

    // A room and a light can share a slug. Remember both across browser tabs.
    func key(_ target: Target) -> String { target.kind.rawValue + "/" + target.slug }

    override func didReload() {
        picked = picked.filter { !$0.value.lights.isEmpty }
        resetPreview()
    }

    // Use only Kelvin values that all temperature-capable targets accept.
    var kelvinRange: ClosedRange<Double>? {
        let ranges = picked.values.compactMap { $0.capabilities.kelvin }
        guard let low = ranges.map(\.lowerBound).max(),
            let high = ranges.map(\.upperBound).min(), low <= high
        else { return nil }
        return Double(low)...Double(high)
    }

    // MARK: - Output to Illari

    enum Look: Equatable {
        case color(HSL)
        case temperature(Double)
        case brightnessOnly
    }

    var look: Look {
        switch mode {
        case .color:
            guard picked.values.contains(where: { $0.capabilities.color }) else { return .brightnessOnly }
            return .color(HSL(hue, saturation, lightness))
        case .temperature:
            return kelvinRange == nil ? .brightnessOnly : .temperature(kelvin)
        }
    }

    var apply = false
    var power: Bool?
    private var previousLook: Look?
    private var previousBrightness = 0.0

    func resetPreview() {
        rig.cancelPendingUpdates()
        previousLook = nil
    }

    func sendChanges() {
        // Selecting a light or switching modes must never apply the preview.
        let current = look
        defer {
            previousLook = current
            previousBrightness = brightness
            apply = false
            power = nil
        }
        guard rig.state == .ready, !picked.isEmpty else { return }
        let targets = rig.select(Array(picked.values))
        if let power {
            if power { targets.on(transition: duration) } else { targets.off(transition: duration) }
        }
        guard let previousLook else { return }
        if apply || current != previousLook {
            switch current {
            case .color(let color):
                targets.hsl(
                    color.hue, color.saturation, color.lightness, brightness: brightness, transition: duration)
            case .temperature(let value):
                targets.temperature(value, brightness: brightness, transition: duration)
            case .brightnessOnly:
                targets.brightness(brightness, transition: duration)
            }
        } else if brightness != previousBrightness {
            targets.brightness(brightness, transition: duration)
        }
    }
}

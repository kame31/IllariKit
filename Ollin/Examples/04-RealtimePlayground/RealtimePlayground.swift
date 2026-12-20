import Foundation
import IllariKit
import Ollin
import Studio

@main final class RealtimePlayground: Study {
    @Param(0...2) var speed = 0.1
    @Param(0...3) var spread = 0.8
    @Param(0...1) var saturation = 0.85
    @Param(0...1) var brightness = 0.15
    @Param var gradients = true

    enum Scope: String, CaseIterable {
        case all = "All"
        case one = "One"
        case room = "Room"
        case area = "Area"
    }

    var scope = Scope.all
    var selected: Target?
    var outside: Target?
    var playing = false
    var phase = 0.0

    override func draw() {
        begin("04   Realtime playground")
        showSidebar()
        let canvas = showPlayback()

        // Preview the wave locally even before a session starts.
        phase += deltaTime * speed
        drawWave(in: canvas)
        if playing && live.isReady { sendWave() }
        finish()
    }

    // MARK: - The animation

    /// Try changing this function. The preview and the lights use the same colors.
    func wave(at position: Double) -> Color {
        let turns = phase + spread * position
        let hue = turns - floor(turns)
        return HSL(hue, saturation, 0.5).color
    }

    var targets: [Target] {
        switch scope {
        case .all: return live.lights
        case .one, .room:
            if let selected { return [selected] }
            return []
        case .area: return live.hasArea ? [live.area] : []
        }
    }

    func pause() {
        playing = false
        rig.cancelPendingUpdates()
    }

    override func didReload() {
        pause()
        selected = nil
        outside = nil
    }

    // MARK: - Output to Illari

    func sendWave() {
        let lights = targets
        for (index, target) in lights.enumerated() {
            guard target.capabilities.brightness else { continue }
            let position = Double(index) / Double(lights.count)
            if gradients && target.kind == .light && target.capabilities.gradient {
                // Sample a short section of the same wave along the strip.
                let spacing = 0.07
                let colors = (0...4).map { wave(at: position + Double($0) * spacing) }
                target.gradient(colors, brightness: brightness, transition: duration)
            } else if target.lights.allSatisfy({ $0.capabilities.color }) {
                target.color(wave(at: position), brightness: brightness, transition: duration)
            }
        }
    }

    func setPower(_ enabled: Bool, for selection: Selection) {
        if enabled { selection.on(transition: duration) } else { selection.off(transition: duration) }
    }
}

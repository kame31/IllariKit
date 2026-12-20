import Foundation
import IllariKit
import Ollin
import Studio

@main final class RealtimePlayground: Study {
    @Param(0...2) var speed = 0.1
    @Param(0...3) var spread = 0.8
    @Param(0...1) var saturation = 0.85
    @Param(0...1) var gain = 0.15
    @Param var gradients = true
    private var mode = 0, selected = "", outside = ""
    private var playing = false, phase = 0.0
    override func didReload() { playing = false }

    func wave(_ position: Double) -> Color {
        let turns = phase + spread * position
        return HSL(turns - floor(turns), saturation, 0.5).color
    }
    override func draw() {
        begin("04   Realtime playground")
        session(134)
        phase += deltaTime * speed
        let members = live.lights
        let options = mode == 2 ? live.rooms : members
        for (i, title) in ["All", "One", "Room", "Area"].enumerated() {
            if button(title, 52 + Double(i) * 76, 134, 70, i == mode) {
                rig.cancelPendingUpdates()
                mode = i
                selected = ""
                playing = false
            }
        }
        let rows = options.map { $0.name + " / " + $0.slug }
        if let i = list("wave\(mode)", rows, 196, 5, selected: { options[$0].slug == selected }) {
            if mode == 1 || mode == 2 {
                rig.cancelPendingUpdates()
                selected = options[i].slug
                playing = false
            }
        }
        let disjoint = rig.lights.filter { lamp in
            !members.contains { $0.slug == lamp.slug } && lamp.capabilities.power
        }
        label("STANDARD   /   OUTSIDE AREA", 52, 496, 15, mint)
        if let i = list("outside", disjoint.map(\.name), 510, 1, selected: { disjoint[$0].slug == outside }) {
            outside = disjoint[i].slug
        }
        let lamp = disjoint.first { $0.slug == outside }
        if button("On", 52, 620, 142) { lamp?.on(transition: duration) }
        if button("Off", 207, 620, 142) { lamp?.off(transition: duration) }

        let targets =
            mode == 0
            ? members : mode == 3 && live.hasArea ? [live.area] : options.filter { $0.slug == selected }
        if !live.isReady { playing = false }
        if button(playing ? "Pause" : "Play", 414, 600, 108, playing), live.isReady && !targets.isEmpty {
            playing.toggle()
            if !playing { rig.cancelPendingUpdates() }
        }
        label("\(targets.count) targets    /    \(members.count) area members", 550, 627, 18, dim)
        if !targets.isEmpty && live.isReady {
            if button("On", 850, 600, 92) { live.select(targets).on(transition: duration) }
            if button("Off", 952, 600, 92) {
                playing = false
                live.select(targets).off(transition: duration)
            }
        }
        for i in 0..<108 {
            let u = Double(i) / 107
            let amplitude = 0.5 + 0.5 * sin((u * spread + phase) * 2 * .pi)
            let h = 50 + amplitude * 180
            block(414 + 6 * Double(i), 374 - h / 2, 4, h, wave(u))
        }
        for (i, target) in targets.enumerated() {
            let step = 648 / Double(targets.count)
            let u = Double(i) / Double(targets.count)
            block(414 + Double(i) * step, 520, max(2, step - 6), 42, wave(u))
            guard playing && live.isReady && target.capabilities.brightness else { continue }
            if gradients && target.kind == .light && target.capabilities.gradient {
                let samples = (0...4).map { wave(u + Double($0) * 0.07) }
                target.gradient(samples, brightness: gain, transition: duration)
            } else if target.lights.allSatisfy({ $0.capabilities.color }) {
                target.color(wave(u), brightness: gain, transition: duration)
            }
        }
        finish()
    }
}

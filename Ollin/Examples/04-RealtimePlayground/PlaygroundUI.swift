import Foundation
import IllariKit
import Ollin
import Studio

extension RealtimePlayground {
    // Split the sidebar between the stream and separate Standard controls.
    func showSidebar() {
        var panel = sidebar
        let power = panel.bottomRow()
        let navigation = panel.bottomRow()
        let outsideList = panel.bottomRow().union(navigation)
        label("Standard   /   Outside area", in: panel.bottomRow())
        showOutsideLights(in: outsideList, controls: power)
        chooseTargets(in: panel)
    }

    func chooseTargets(in sidebar: Panel) {
        var panel = sidebar
        if let choice = choices(Scope.allCases, current: scope, in: panel.nextRow()) {
            pause()
            selected = nil
            scope = choice
        }
        let items = scope == .room ? live.rooms : live.lights
        if let target = targetList(
            items, in: panel.remaining, id: scope.rawValue, selected: selected?.slug ?? "")
        {
            if scope == .one || scope == .room {
                pause()
                selected = target
            }
        }
    }

    func showOutsideLights(in listBox: CGRect, controls: CGRect) {
        let members = Set(live.lights.map(\.slug))
        let available = rig.lights.filter { $0.capabilities.power && !members.contains($0.slug) }
        if let lamp = targetList(available, in: listBox, id: "outside", selected: outside?.slug ?? "") {
            outside = lamp
        }
        if let enabled = powerButtons(in: controls), let outside {
            setPower(enabled, for: rig.select(outside))
        }
    }

    func showPlayback() -> Panel {
        var panel = stage
        sessionControls(in: panel.nextRow())
        let controls = panel.bottomRow()
        if !live.isReady { playing = false }
        if button(playing ? "Pause" : "Play", in: controls.left.left, selected: playing) {
            if playing { pause() } else if live.isReady && !targets.isEmpty { playing = true }
        }
        label("\(targets.count) targets", in: controls.left.right, align: .center)
        if live.isReady && !targets.isEmpty, let enabled = powerButtons(in: controls.right) {
            if !enabled { pause() }
            setPower(enabled, for: live.select(targets))
        }
        return panel
    }

    func drawWave(in space: Panel) {
        var panel = space
        let samples = panel.bottomRow()
        let box = panel.remaining
        let bars = Int(box.width / Design.barSpacing)
        let step = box.width / Double(bars)
        for index in 0..<bars {
            let position = Double(index) / Double(bars)
            let angle = (position * spread + phase) * 2 * .pi
            let height = box.height * (0.5 + Design.waveAmplitude * sin(angle))
            let rect = CGRect(
                x: box.x(at: position), y: box.midY - height / 2,
                width: step * Design.barFill, height: height)
            block(rect, color: wave(at: position), radius: step / 2)
        }
        let count = targets.count
        for index in 0..<count {
            let position = Double(index) / Double(count)
            block(samples.column(index, of: count), color: wave(at: position), radius: Design.handle)
        }
    }
}

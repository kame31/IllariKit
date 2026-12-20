import Foundation
import IllariKit
import Ollin
import Studio

extension ColorPicker {
    func showTargets() {
        var panel = sidebar
        if let tab = choices([.lights, .rooms], current: browser, in: panel.nextRow()) {
            browser = tab
        }
        let items = browser == .rooms ? rig.rooms : rig.lights
        let actions = panel.bottomRow()
        if button("Select all", in: actions.left) {
            for target in items where !target.lights.isEmpty { picked[key(target)] = target }
            resetPreview()
        }
        if button("Clear", in: actions.right) {
            picked.removeAll()
            resetPreview()
        }

        func checked(_ target: Target) -> Bool { picked[key(target)] != nil }
        func title(_ target: Target) -> String { (checked(target) ? "☑  " : "☐  ") + target.displayName }
        if let target = list(items, in: panel.remaining, id: browser.rawValue, title: title, selected: checked)
        {
            picked[key(target)] = checked(target) ? nil : target
            resetPreview()
        }
    }

    func showPicker() {
        var panel = stage
        let toolbar = panel.nextRow()
        if let choice = choices([.color, .temperature], current: mode, in: toolbar.left) {
            mode = choice
            resetPreview()
        }
        power = powerButtons(in: toolbar.right)

        label(inputStatus, in: panel.bottomRow())
        let actions = panel.bottomRow()
        let gainRow = panel.bottomRow()
        let editorRow = panel.bottomRow()
        switch mode {
        case .color:
            showSpectrum(in: panel.remaining)
            if let value = slider("Lightness", lightness, in: editorRow) { lightness = value }
        case .temperature:
            showTemperature(in: panel.remaining, controls: editorRow)
        }
        if let value = slider("Brightness", brightness, in: gainRow) { brightness = value }

        let preview = mode == .color ? HSL(hue, saturation, lightness).color : Color(kelvin: kelvin)
        block(actions.left.left, color: preview, radius: actions.height / 2)
        apply = button("Apply", in: actions.left.right, selected: true)
        let output = look == .brightnessOnly ? "Brightness only" : "Color + brightness"
        let summary = picked.isEmpty ? "Select lights or rooms" : "\(picked.count) selected   /   " + output
        label(summary, in: actions.right, align: .right)
    }

    func showSpectrum(in box: CGRect) {
        // Hue runs left to right. Full saturation is at the top.
        let rows = 48
        let height = box.height / Double(rows)
        for row in 0..<rows {
            let y = box.minY + Double(row) * height
            let strip = CGRect(x: box.minX, y: y, width: box.width, height: height)
            let strength = 1 - Double(row) / Double(rows - 1)
            ramp(in: strip) { hue in HSL(hue, strength, lightness).color }
        }
        if (tapped || mouseIsPressed) && inside(box) {
            hue = box.fraction(at: mouseX)
            saturation = (box.maxY - mouseY) / box.height
        }
        let x = box.x(at: hue)
        let y = box.maxY - saturation * box.height
        fill(.black)
        drawCircle(x, y, Design.handle)
        fill(.white)
        drawCircle(x, y, Design.handle / 2)
    }

    func showTemperature(in box: CGRect, controls: CGRect) {
        guard let range = kelvinRange else {
            label("Select lights with a shared Kelvin range", in: box, align: .center)
            return
        }
        kelvin = min(range.upperBound, max(range.lowerBound, kelvin))
        let span = range.upperBound - range.lowerBound
        ramp(in: box) { position in Color(kelvin: range.lowerBound + span * position) }
        if let value = slider("\(Int(kelvin)) K", kelvin, in: controls, range: range) { kelvin = value }
    }
}

import Foundation
import IllariKit
import Ollin

// Controls report gestures to the sketch. They never send lighting commands.
extension Study {
    package func block(_ box: CGRect, color: Color, radius: Double = 0) {
        fill(color)
        drawRect(box.minX, box.minY, box.width, box.height, cornerRadius: radius)
    }

    package func label(
        _ text: String, in box: CGRect, size: Double = Design.body,
        color: Color = Design.secondary, align: HorizontalTextAlign = .left
    ) {
        fill(color)
        textSize(size)
        textAlign(align, .middle)
        let x = align == .center ? box.midX : align == .right ? box.maxX : box.minX
        var line = text
        if textWidth(line) > box.width {
            while !line.isEmpty && textWidth(line + "…") > box.width { line.removeLast() }
            line += "…"
        }
        drawText(line, x, box.midY)
    }

    package func inside(_ box: CGRect) -> Bool {
        box.contains(CGPoint(x: mouseX, y: mouseY))
    }

    package func button(_ title: String, in box: CGRect, selected: Bool = false) -> Bool {
        let surface = inside(box) ? Design.hover : Design.button
        block(box, color: selected ? .white : surface, radius: box.height / 2)
        let inset = min(Design.gap, box.width / 12)
        label(title, in: box.insetBy(dx: inset, dy: 0), color: selected ? .black : .white, align: .center)
        return tapped && inside(box)
    }

    package func slider(
        _ title: String, _ value: Double, in row: CGRect,
        range: ClosedRange<Double> = 0...1
    ) -> Double? {
        let caption = row.divided(atDistance: 116, from: .minXEdge)
        label(title, in: caption.slice)
        let track = caption.remainder.insetBy(dx: Design.gap, dy: 0)
        let span = range.upperBound - range.lowerBound
        let fraction = span > 0 ? (value - range.lowerBound) / span : 0
        let bar = CGRect(x: track.minX, y: track.midY - 2, width: track.width, height: 4)
        block(bar, color: Design.hover)
        block(bar.divided(atDistance: fraction * bar.width, from: .minXEdge).slice, color: .white)
        fill(.white)
        drawCircle(track.x(at: fraction), track.midY, 8)
        guard (tapped || mouseIsPressed) && inside(caption.remainder) else { return nil }
        return range.lowerBound + span * track.fraction(at: mouseX)
    }

    /// Divide a toolbar evenly and return the chosen value, not its index.
    package func choices<Option: RawRepresentable & Equatable>(
        _ options: [Option], current: Option,
        in row: CGRect
    ) -> Option? where Option.RawValue == String {
        for (index, option) in options.enumerated() {
            let frame = row.column(index, of: options.count)
            if button(option.rawValue, in: frame, selected: current == option) { return option }
        }
        return nil
    }

    package func targetList(
        _ items: [Target], in box: CGRect, id: String,
        selected: String
    ) -> Target? {
        list(items, in: box, id: id, title: { $0.displayName }, selected: { $0.slug == selected })
    }

    /// Fit as many rows as possible, reserving navigation only when needed.
    package func list<Item>(
        _ items: [Item], in box: CGRect, id: String, columns: Int = 1,
        title: (Item) -> String, selected: (Item) -> Bool
    ) -> Item? {
        if items.isEmpty {
            if rig.state == .ready {
                label("No eligible targets", in: box, align: .center)
            }
            return nil
        }
        let step = Design.row + Design.gap
        let rows = max(1, Int((box.height + Design.gap) / step))
        let needsPages = items.count > rows * columns
        let capacity = max(1, needsPages ? rows - 1 : rows) * columns
        let last = (items.count - 1) / capacity
        var page = min(pages[id, default: 0], last)
        if needsPages {
            let controls = box.divided(atDistance: Design.row, from: .maxYEdge).slice
            if button("‹", in: controls.column(0, of: 3)) { page = max(0, page - 1) }
            if button("›", in: controls.column(2, of: 3)) { page = min(last, page + 1) }
            label("\(page+1) / \(last+1)", in: controls.column(1, of: 3), align: .center)
        }
        pages[id] = page
        let visible = items.dropFirst(page * capacity).prefix(capacity)
        for (index, item) in visible.enumerated() {
            let y = box.minY + Double(index / columns) * step
            let row = CGRect(x: box.minX, y: y, width: box.width, height: Design.row)
            if button(title(item), in: row.column(index % columns, of: columns), selected: selected(item)) {
                return item
            }
        }
        return nil
    }

    /// Draw a color ramp from a normalized sampling function.
    package func ramp(in box: CGRect, sample: (Double) -> Color) {
        let count = Int(box.width / Design.sampleWidth)
        let width = box.width / Double(count)
        for i in 0..<count {
            fill(sample(Double(i) / Double(count - 1)))
            drawRect(box.minX + Double(i) * width, box.minY, width, box.height)
        }
    }
}

extension Target {
    package var displayName: String { name + "   /   " + slug }
}

extension Study {
    package func powerButtons(in row: CGRect) -> Bool? {
        if button("On", in: row.left) { return true }
        if button("Off", in: row.right) { return false }
        return nil
    }
}

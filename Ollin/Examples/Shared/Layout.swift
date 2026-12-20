import Foundation
import Ollin

/// One grid and one grayscale palette for all four sketches.
package enum Design {
    static let width = 1120.0, height = 820.0
    static let margin = 30.0, padding = 22.0, gap = 10.0
    static let row = 42.0
    static let sidebarWidth = 350.0
    package static let title = 32.0, body = 17.0
    static let panel = Color(white: 0.085)
    static let button = Color(white: 0.16)
    static let hover = Color(white: 0.25)
    package static let secondary = Color(white: 0.70)
    package static let handle = 14.0
    package static let barSpacing = 6.0
    package static let waveAmplitude = 0.35
    package static let barFill = 0.7
    package static let sampleWidth = 4.0

    static let header = CGRect(x: margin, y: margin, width: width - 2 * margin, height: row)
    static let sidebar = CGRect(x: margin, y: header.maxY + padding, width: sidebarWidth, height: 566)
    static let stage = CGRect(
        x: sidebar.maxX + padding, y: sidebar.minY,
        width: width - margin - sidebar.maxX - padding, height: sidebar.height)
    static let transition = CGRect(x: margin, y: stage.maxY + padding, width: header.width, height: row)
    static let status = transition.offsetBy(dx: 0, dy: row + gap)
}

/// Reserve controls at either edge. The preview or list fills the remaining space.
package struct Panel {
    package private(set) var remaining: CGRect

    init(_ frame: CGRect) {
        remaining = frame.insetBy(dx: Design.padding, dy: Design.padding)
    }

    package mutating func nextRow() -> CGRect {
        let row = remaining.divided(atDistance: Design.row, from: .minYEdge).slice
        remaining = remaining.divided(atDistance: Design.row + Design.gap, from: .minYEdge).remainder
        return row
    }

    package mutating func bottomRow() -> CGRect {
        let row = remaining.divided(atDistance: Design.row, from: .maxYEdge).slice
        remaining = remaining.divided(atDistance: Design.row + Design.gap, from: .maxYEdge).remainder
        return row
    }
}

extension CGRect {
    package func column(_ index: Int, of count: Int) -> CGRect {
        let step = (width + Design.gap) / Double(count)
        return CGRect(x: minX + Double(index) * step, y: minY, width: step - Design.gap, height: height)
    }

    package var left: CGRect { column(0, of: 2) }
    package var right: CGRect { column(1, of: 2) }

    /// Convert pointer coordinates to the same 0...1 range as IllariKit.
    package func fraction(at x: Double) -> Double { min(1, max(0, (x - minX) / width)) }
    package func x(at fraction: Double) -> Double { minX + fraction * width }
}

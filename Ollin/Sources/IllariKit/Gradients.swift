import Foundation
import Ollin
import OllinOSC

/// A normalized position and its complete color.
public struct GradientStop: Equatable, Sendable {
    public let position: Double
    public let hsl: HSL
    /// Place an opaque RGB color on a light.
    public init(_ position: Double, _ color: Color) { self.init(position, hsl: HSL(color)) }
    /// Preserve hue even at zero saturation.
    public init(_ position: Double, hsl: HSL) {
        self.position = position
        self.hsl = hsl
    }
    static func key(_ p: Double) throws -> Int {
        try require((0...1).contains(p), "Position must be in 0...1")
        return Int((p * 10000).rounded())
    }
    static func argument(_ key: Int) -> OSCArgument { .float(Float(key) / 10000) }
}

/// A complete light-local curve. Use IllariKit.Gradient to disambiguate Ollin's paint type.
public struct Gradient: Sendable {
    public let stops: [GradientStop]
    /// Validate ordered stops including both endpoints.
    public init(_ stops: [GradientStop]) throws {
        try require(
            (2...64).contains(stops.count) && stops.first?.position == 0 && stops.last?.position == 1,
            "Expected 2...64 stops including 0 and 1")
        var previous = -1
        self.stops = try stops.map { stop in
            let key = try GradientStop.key(stop.position)
            try require(key > previous, "Gradient positions must increase after quantization")
            _ = try stop.hsl.arguments()
            previous = key
            return GradientStop(Double(key) / 10000, hsl: stop.hsl)
        }
    }
    /// Place colors at equal intervals.
    public init(colors: [Color]) throws {
        try self.init(
            colors.enumerated().map {
                GradientStop(Double($0.offset) / Double(max(1, colors.count - 1)), $0.element)
            })
    }
}

extension Target {
    /// Replace the curve using evenly spaced colors.
    public func gradient(
        _ colors: [Color], brightness: Double? = nil, power: Bool? = nil, transition: TimeInterval? = nil
    ) {
        do {
            try gradient(Gradient(colors: colors), brightness: brightness, power: power, transition: transition)
        } catch { owner?.report(String(describing: error)) }
    }
    /// Replace the curve at explicit positions.
    public func gradient(
        _ stops: [GradientStop], brightness: Double? = nil, power: Bool? = nil, transition: TimeInterval? = nil
    ) {
        do { try gradient(Gradient(stops), brightness: brightness, power: power, transition: transition) } catch
        { owner?.report(String(describing: error)) }
    }
    /// Send a validated curve, optionally with master gain or power.
    public func gradient(
        _ curve: Gradient, brightness: Double? = nil, power: Bool? = nil, transition: TimeInterval? = nil
    ) {
        do {
            let named = brightness != nil || power != nil
            let extra = Mutation(brightness: brightness, power: power)
            try extra.validate(capabilities, slug)
            var args: [OSCArgument] = named ? ["hsl", .int(Int32(curve.stops.count))] : []
            var keys = Set<Int>()
            for stop in curve.stops {
                let key = try GradientStop.key(stop.position)
                keys.insert(key)
                args.append(GradientStop.argument(key))
                args += try stop.hsl.arguments()
            }
            if named { args += try extra.arguments(named: true) }
            args += try Wire.time(transition, named: named)
            try emitGradient(named ? "set" : "hsl", args, keys, continuous: power == nil)
        } catch { owner?.report(String(describing: error)) }
    }

    /// Insert or replace a complete point.
    public func point(_ position: Double, _ color: Color, transition: TimeInterval? = nil) {
        edit(position, Mutation(hsl: HSL(color)), named: false, transition)
    }
    /// Change selected HSL components, or insert using Illari's current curve.
    public func setPoint(_ position: Double, _ update: Mutation, transition: TimeInterval? = nil) {
        edit(position, update, named: true, transition)
    }
    /// Remove an existing interior point.
    public func removePoint(_ position: Double, transition: TimeInterval? = nil) {
        edit(position, nil, named: false, transition)
    }
    private func edit(_ position: Double, _ update: Mutation?, named: Bool, _ t: TimeInterval?) {
        do {
            let key = try GradientStop.key(position)
            guard var keys = owner?.curves[slug] else {
                throw Invalid("Send a complete gradient before editing \(slug)")
            }
            var args = [GradientStop.argument(key)]
            if let update {
                try require(
                    update.color && update.brightness == nil && update.power == nil
                        && update.temperature == nil,
                    "Point edits accept HSL fields only")
                keys.insert(key)
                try require(keys.count <= 64, "At most 64 stops")
                args += try update.arguments(named: named)
            } else {
                try require(
                    key > 0 && key < 10000 && keys.remove(key) != nil, "Remove only a known interior point")
            }
            args += try Wire.time(t, named: named)
            try emitGradient(
                update == nil ? "point/remove" : named ? "point/set" : "point/hsl", args, keys,
                continuous: false)
        } catch { owner?.report(String(describing: error)) }
    }
    private func emitGradient(_ command: String, _ args: [OSCArgument], _ keys: Set<Int>, continuous: Bool)
        throws
    {
        let c = try checked()
        try require(kind == .light && capabilities.gradient, "Gradient requires a compatible individual light")
        let address = path(c, command, gradient: true)
        owner?.curves[slug] = keys
        owner?.outbox.enqueue(
            OSCMessage(address, arguments: args), key: continuous ? address : nil, members: members)
    }
}

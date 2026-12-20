import Foundation
import Ollin
import OllinOSC

/// Normalized sRGB HSL, independent of master brightness.
public struct HSL: Equatable, Sendable {
    public let hue, saturation, lightness: Double
    /// All components use 0...1.
    public init(_ hue: Double, _ saturation: Double, _ lightness: Double) {
        self.hue = hue
        self.saturation = saturation
        self.lightness = lightness
    }
    /// Ignore alpha. Out-of-gamut inputs are rejected at dispatch.
    public init(_ color: Color) {
        let r = color.red
        let g = color.green
        let b = color.blue
        guard [r, g, b].allSatisfy({ (0...1).contains($0) }) else {
            self.init(.nan, 0, 0)
            return
        }
        let hi = max(r, g, b)
        let lo = min(r, g, b)
        let delta = hi - lo
        let l = (hi + lo) / 2
        guard delta > 0 else {
            self.init(0, 0, l)
            return
        }
        let h = hi == r ? (g - b) / delta : (hi == g ? 2 + (b - r) / delta : 4 + (r - g) / delta)
        self.init((h < 0 ? h + 6 : h) / 6, min(1, delta / (1 - abs(2 * l - 1))), l)
    }
    /// Corresponding opaque Ollin preview color.
    public var color: Color {
        let a = saturation * min(lightness, 1 - lightness)
        func channel(_ n: Double) -> Double {
            let k = (n + hue * 12).truncatingRemainder(dividingBy: 12)
            return lightness - a * max(-1, min(k - 3, 9 - k, 1))
        }
        return Color(red: channel(0), green: channel(8), blue: channel(4))
    }
    func arguments() throws -> [OSCArgument] {
        try [Wire.unit(hue, 360), Wire.unit(saturation), Wire.unit(lightness)]
    }
}

enum Wire {
    static func unit(_ value: Double, _ scale: Double = 100) throws -> OSCArgument {
        try require((0...1).contains(value), "Expected a finite value in 0...1")
        return .float(Float(value * scale))
    }
    static func time(_ t: TimeInterval?, named: Bool = false) throws -> [OSCArgument] {
        guard let t else { return [] }
        try require((0...60).contains(t), "Transition must be in 0...60 seconds")
        return (named ? [.string("transition")] : []) + [.float(Float(t))]
    }
}

/// Named fields for one atomic update. Omitted values remain untouched.
public struct Mutation: Sendable {
    let hsl: HSL?
    let hue, saturation, lightness, temperature, brightness: Double?
    let power: Bool?
    /// Use one color model. A full HSL triple excludes partial components.
    public init(
        hsl: HSL? = nil, hue: Double? = nil, saturation: Double? = nil, lightness: Double? = nil,
        temperature: Double? = nil, brightness: Double? = nil, power: Bool? = nil
    ) {
        self.hsl = hsl
        self.hue = hue
        self.saturation = saturation
        self.lightness = lightness
        self.temperature = temperature
        self.brightness = brightness
        self.power = power
    }
    var partial: Bool { hue != nil || saturation != nil || lightness != nil }
    var color: Bool { hsl != nil || partial }
    func arguments(named: Bool) throws -> [OSCArgument] {
        try require(!(partial && hsl != nil) && !(color && temperature != nil), "Conflicting color fields")
        var result = [OSCArgument]()
        func append(_ key: String, _ args: [OSCArgument]) {
            if named { result.append(.string(key)) }
            result += args
        }
        if let hsl { try append("hsl", hsl.arguments()) }
        if let hue { try append("hue", [Wire.unit(hue, 360)]) }
        if let saturation { try append("saturation", [Wire.unit(saturation)]) }
        if let lightness { try append("lightness", [Wire.unit(lightness)]) }
        if let temperature { append("ct", [.float(Float(temperature))]) }
        if let brightness { try append("brightness", [Wire.unit(brightness)]) }
        if let power { append("power", [.int(power ? 1 : 0)]) }
        try require(!result.isEmpty, "No state fields")
        return result
    }
    func validate(_ caps: Capabilities, _ slug: String) throws {
        try require(
            (!color || caps.color) && (brightness == nil || caps.brightness) && (power == nil || caps.power),
            "Unsupported operation: \(slug)")
        if let temperature {
            guard let range = caps.kelvin, temperature >= Double(range.lowerBound),
                temperature <= Double(range.upperBound)
            else { throw Invalid("Kelvin outside supported range: \(slug)") }
        }
    }
}

/// Shared uniform operations on one target or an explicit selection.
@MainActor public protocol Controllable {
    var selection: Selection { get }
}

extension Controllable {
    /// Enable retained output.
    public func on(transition: TimeInterval? = nil) { send("on", Mutation(power: true), transition) }
    /// Disable output without replacing retained intent.
    public func off(transition: TimeInterval? = nil) { send("off", Mutation(power: false), transition) }
    /// Change hue in turns.
    public func hue(_ value: Double, transition: TimeInterval? = nil) {
        send("hue", Mutation(hue: value), transition)
    }
    /// Change saturation.
    public func saturation(_ value: Double, transition: TimeInterval? = nil) {
        send("saturation", Mutation(saturation: value), transition)
    }
    /// Change HSL lightness only.
    public func lightness(_ value: Double, transition: TimeInterval? = nil) {
        send("lightness", Mutation(lightness: value), transition)
    }
    /// Set master gain.
    public func brightness(_ value: Double, transition: TimeInterval? = nil) {
        send("brightness", Mutation(brightness: value), transition)
    }
    /// Short OSC alias for brightness.
    public func b(_ value: Double, transition: TimeInterval? = nil) {
        send("b", Mutation(brightness: value), transition)
    }
    /// Set normalized HSL and optionally master gain.
    public func hsl(
        _ h: Double, _ s: Double, _ l: Double, brightness: Double? = nil, transition: TimeInterval? = nil
    ) {
        send(
            brightness == nil ? "hsl" : "hslb", Mutation(hsl: HSL(h, s, l), brightness: brightness), transition)
    }
    /// Send an Ollin color with optional master gain.
    public func color(_ value: Color, brightness: Double? = nil, transition: TimeInterval? = nil) {
        send(brightness == nil ? "hsl" : "hslb", Mutation(hsl: HSL(value), brightness: brightness), transition)
    }
    /// Set normalized sRGB and optional master gain.
    public func rgb(
        _ r: Double, _ g: Double, _ b: Double, brightness: Double? = nil, transition: TimeInterval? = nil
    ) {
        color(Color(red: r, green: g, blue: b), brightness: brightness, transition: transition)
    }
    /// Set Kelvin with optional master gain.
    public func temperature(_ kelvin: Double, brightness: Double? = nil, transition: TimeInterval? = nil) {
        send(
            brightness == nil ? "ct" : "ctb", Mutation(temperature: kelvin, brightness: brightness), transition)
    }
    /// Send compatible named fields together.
    public func set(_ update: Mutation, transition: TimeInterval? = nil) { send("set", update, transition) }

    private func send(_ command: String, _ update: Mutation, _ t: TimeInterval?) {
        guard let owner = selection.owner, let config = owner.config else {
            selection.owner?.report("Configuration unavailable")
            return
        }
        do {
            let named = command == "set"
            let payload = try update.arguments(named: named)
            let fields = payload.compactMap {
                if case .string(let key) = $0 { return key }
                return nil
            }
            let args = try (update.power != nil && !named ? [] : payload) + Wire.time(t, named: named)
            for target in try selection.resolve() {
                do {
                    try update.validate(target.capabilities, target.slug)
                    if target.isRealtime && target.kind != .light {
                        for light in target.lights { try update.validate(light.capabilities, light.slug) }
                    }
                    let address = target.path(config, command)
                    let key = update.power == nil ? address + fields.joined(separator: ",") : nil
                    if update.color || update.temperature != nil {
                        for slug in target.members { owner.curves[slug] = nil }
                    }
                    owner.outbox.enqueue(
                        OSCMessage(address, arguments: args), key: key, members: target.members)
                } catch { owner.report(String(describing: error)) }
            }
        } catch { owner.report(String(describing: error)) }
    }
}

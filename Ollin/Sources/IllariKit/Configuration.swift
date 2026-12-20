import Darwin
import Foundation

/// Operations advertised for a light, or the union for a group.
public struct Capabilities: Codable, Equatable, Sendable {
    public let power, brightness, color, gradient: Bool
    public let colorTemperature: [Int]
    /// Inclusive Kelvin bounds, or nil for a target without CT.
    public var kelvin: ClosedRange<Int>? {
        guard colorTemperature.count == 2, colorTemperature[0] > 0,
            colorTemperature[1] >= colorTemperature[0]
        else { return nil }
        return colorTemperature[0]...colorTemperature[1]
    }
    var valid: Bool { colorTemperature.isEmpty || kelvin != nil }
    static let none = union([])
    static func union(_ members: [Self]) -> Self {
        let ranges = members.compactMap(\.kelvin)
        let bounds = ranges.isEmpty ? [] : [ranges.map(\.lowerBound).min()!, ranges.map(\.upperBound).max()!]
        return Self(
            power: members.contains(where: \.power), brightness: members.contains(where: \.brightness),
            color: members.contains(where: \.color), gradient: members.contains(where: \.gradient),
            colorTemperature: bounds)
    }
}

struct Invalid: Error, CustomStringConvertible {
    let description: String
    init(_ reason: String) { description = reason }
}
func require(_ condition: Bool, _ message: String) throws {
    if !condition { throw Invalid(message) }
}

protocol NamedResource {
    var name: String { get }
    var slug: String { get }
}
struct Lamp: Codable, NamedResource, Sendable {
    let name, slug: String
    let capabilities: Capabilities
}
struct Preset: Codable, NamedResource, Sendable {
    let name, slug: String
}
struct Group: Codable, NamedResource, Sendable {
    let name, slug: String
    let lights: [String]
    let scenes: [Preset]
    let capabilities: Capabilities
}
struct Area: Codable, NamedResource, Sendable {
    let name, slug: String
    let lights: [Lamp]
    let capabilities: Capabilities
}
struct Snapshot: Codable, Sendable {
    struct Stream: Codable, Sendable {
        let state: String
        let area: Area?
        enum CodingKeys: CodingKey { case state, area }
        func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(state, forKey: .state)
            try c.encode(area, forKey: .area)
        }
    }
    struct Addresses: Codable, Sendable {
        let light, room, scene, gradient: String
        let realtime, commands: [String: String]
    }
    let schemaVersion, oscPort: Int
    let ip: String
    let lights: [Lamp]
    let rooms: [Group]
    let realtime: Stream
    let addressing: Addresses
}

struct Configuration: Sendable {
    let data: Snapshot
    let lights, members: [String: Lamp]
    let rooms: [String: Group]
    var area: Area? { data.realtime.area }
    var paths: Snapshot.Addresses { data.addressing }

    init(_ bytes: Data) throws {
        let d = try JSONDecoder().decode(Snapshot.self, from: bytes)
        try require(d.schemaVersion == 1, "Unsupported schema version \(d.schemaVersion)")
        // Codable ignores extra keys. A round trip enforces closed objects and the required nullable area.
        let original = try JSONSerialization.jsonObject(with: bytes) as? NSDictionary
        let normalized = try JSONSerialization.jsonObject(with: JSONEncoder().encode(d))
        try require(
            original?.isEqual(normalized) == true, "Unknown configuration fields or missing realtime.area")
        var ip = in_addr()
        try require(
            !d.ip.utf8.contains(0) && inet_pton(AF_INET, d.ip, &ip) == 1 && ip.s_addr != 0
                && (1...65535).contains(d.oscPort), "Invalid OSC endpoint")
        let a = d.addressing
        let keys = "on off hue saturation lightness brightness b hsl ct hslb ctb set".components(
            separatedBy: " ")
        try require(
            a.light == "/light/{slug}/{command}" && a.room == "/room/{slug}/{command}"
                && a.scene == "/room/{room}/scene/{scene}/activate"
                && a.gradient == "/light/{slug}/gradient/{command}"
                && a.commands == Dictionary(uniqueKeysWithValues: keys.map { ($0, $0) })
                && a.realtime == [
                    "start": "/stream/start", "stop": "/stream/stop", "status": "/stream/status",
                    "area": "/stream/area/{command}", "light": "/stream" + a.light, "room": "/stream" + a.room,
                    "gradient": "/stream" + a.gradient,
                ], "Invalid v1 OSC templates or command map")
        let stream = d.realtime
        try require(
            ["idle", "starting", "active", "stopping", "error"].contains(stream.state)
                && !(stream.area == nil && stream.state == "active"), "Invalid Realtime snapshot")
        func index<T: NamedResource>(_ resources: [T], metadata: Bool = false) throws -> [String: T] {
            var result = [String: T]()
            for value in resources {
                let key = value.slug
                try require(
                    !value.name.isEmpty && key.utf8.count <= 48
                        && key.wholeMatch(of: /[a-z0-9]+(?:-[a-z0-9]+)*/) != nil
                        && (metadata || !key.allSatisfy(\.isNumber)) && result[key] == nil,
                    "Invalid name or duplicate/invalid slug: \(key)")
                result[key] = value
            }
            return result
        }
        let all = try index(d.lights)
        let members = try index(stream.area?.lights ?? [])
        for lamp in d.lights + Array(members.values) {
            try require(
                lamp.capabilities.valid && all[lamp.slug] != nil,
                "Invalid Kelvin range or unknown light: \(lamp.slug)")
        }
        for room in d.rooms {
            _ = try index(room.scenes)
            let caps = room.lights.compactMap { all[$0]?.capabilities }
            try require(
                caps.count == room.lights.count && Set(room.lights).count == caps.count
                    && .union(caps) == room.capabilities,
                "Inconsistent membership or capabilities: \(room.slug)")
        }
        if let area = stream.area {
            _ = try index([area], metadata: true)
            try require(
                .union(area.lights.map(\.capabilities)) == area.capabilities, "Inconsistent area capabilities")
        }
        self.data = d
        self.lights = all
        self.members = members
        self.rooms = try index(d.rooms)
    }

    @concurrent static func fetch(_ location: String) async throws -> Self {
        guard let url = URL(string: location), ["http", "https"].contains(url.scheme), url.host != nil else {
            throw Invalid("Expected an HTTP config.json URL")
        }
        let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        let (bytes, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw Invalid("Configuration HTTP status: \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
        return try Self(bytes)
    }
}

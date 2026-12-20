import Foundation
import OllinOSC

/// The address family of a discovered target.
public enum TargetKind: String, Sendable { case light, room, area }

/// A slug-based handle bound to an installation and membership.
@MainActor public struct Target: Controllable {
    weak var owner: Illari?
    public let kind: TargetKind
    public let slug: String
    public let isRealtime: Bool
    private let identity: UUID?
    private let membership: Set<String>
    private let areaID: String?
    public var selection: Selection { Selection(owner, [self], isRealtime) }

    init(_ owner: Illari?, _ kind: TargetKind, _ slug: String, _ realtime: Bool = false) {
        self.owner = owner
        self.kind = kind
        self.slug = slug
        self.isRealtime = realtime
        identity = owner?.identity
        areaID = owner?.config?.area?.slug
        switch kind {
        case .room: membership = Set(owner?.config?.rooms[slug]?.lights ?? [])
        case .area: membership = Set(owner?.config?.area?.lights.map(\.slug) ?? [])
        case .light: membership = [slug]
        }
    }
    private var config: Configuration? {
        guard identity == owner?.identity, let c = owner?.config else { return nil }
        if isRealtime && (areaID != c.area?.slug || !membership.isSubset(of: c.members.keys)) { return nil }
        switch kind {
        case .room: guard let room = c.rooms[slug], Set(room.lights) == membership else { return nil }
        case .area: guard c.area?.slug == slug, Set(c.members.keys) == membership else { return nil }
        case .light: guard c.lights[slug] != nil else { return nil }
        }
        return c
    }
    private var lamp: Lamp? { isRealtime ? config?.members[slug] : config?.lights[slug] }
    public var name: String {
        switch kind {
        case .light: return lamp?.name ?? slug
        case .room: return config?.rooms[slug]?.name ?? slug
        case .area: return config?.area?.name ?? slug
        }
    }
    public var capabilities: Capabilities {
        switch kind {
        case .light: return lamp?.capabilities ?? .none
        case .area: return config?.area?.capabilities ?? .none
        case .room:
            return isRealtime ? .union(lights.map(\.capabilities)) : config?.rooms[slug]?.capabilities ?? .none
        }
    }
    public var lights: [Target] {
        guard let config else { return [] }
        switch kind {
        case .light: return [self]
        case .room: return (config.rooms[slug]?.lights ?? []).map { Target(owner, .light, $0, isRealtime) }
        case .area: return config.area?.lights.map { Target(owner, .light, $0.slug, true) } ?? []
        }
    }
    public var scenes: [RoomScene] {
        guard kind == .room && !isRealtime else { return [] }
        return config?.rooms[slug]?.scenes.map { scene($0.slug) } ?? []
    }
    /// Look up a scene by its room-local slug.
    public func scene(_ slug: String) -> RoomScene { RoomScene(room: self, slug: slug) }
    func sceneName(_ key: String) -> String? {
        guard kind == .room && !isRealtime else { return nil }
        return config?.rooms[slug]?.scenes.first { $0.slug == key }?.name
    }
    var members: Set<String> { membership }
    func checked() throws -> Configuration {
        guard owner?.state == .ready, let config else {
            throw Invalid("Unknown, ineligible or stale \(kind.rawValue): \(slug)")
        }
        try require(!membership.isEmpty, "Empty target: \(slug)")
        if isRealtime {
            try require(owner?.realtime.isReady == true, "Realtime is not ready")
        } else if owner?.realtime.reserved == true {
            try require(
                membership.isDisjoint(with: config.members.keys), "Realtime ownership conflict: \(slug)")
        }
        return config
    }
    func path(_ c: Configuration, _ command: String, gradient: Bool = false) -> String {
        let template: String
        if isRealtime {
            template = c.paths.realtime[gradient ? "gradient" : kind.rawValue]!
        } else {
            template = gradient ? c.paths.gradient : (kind == .room ? c.paths.room : c.paths.light)
        }
        return template.replacingOccurrences(of: "{slug}", with: slug)
            .replacingOccurrences(of: "{command}", with: gradient ? command : c.paths.commands[command]!)
    }
}

/// A discrete Standard scene request. No physical state is inferred.
@MainActor public struct RoomScene {
    public let room: Target
    public let slug: String
    public var name: String { room.sceneName(slug) ?? slug }
    /// Recall the saved scene. Each invocation is preserved.
    public func activate(transition: TimeInterval? = nil) {
        guard let owner = room.owner else { return }
        do {
            let config = try room.checked()
            try require(room.sceneName(slug) != nil, "Unknown Standard scene: \(room.slug)/\(slug)")
            let address = config.paths.scene.replacingOccurrences(of: "{room}", with: room.slug)
                .replacingOccurrences(of: "{scene}", with: slug)
            let message = try OSCMessage(address, arguments: Wire.time(transition))
            for member in room.members { owner.curves[member] = nil }
            owner.outbox.enqueue(message, key: nil, members: room.members)
        } catch { owner.report(String(describing: error)) }
    }
}

/// One mode, one client, explicit targets. Overlaps are resolved at dispatch.
@MainActor public struct Selection: Controllable {
    weak var owner: Illari?
    public let targets: [Target]
    let realtime: Bool
    public var selection: Selection { self }
    init(_ owner: Illari?, _ targets: [Target], _ realtime: Bool) {
        self.owner = owner
        self.targets = targets
        self.realtime = realtime
    }
    func resolve() throws -> [Target] {
        try require(!targets.isEmpty, "Empty selection")
        // Validate every original scope before deduplicating. In particular,
        // never salvage the outside members of a stream-owned Standard room.
        for target in targets {
            try require(target.owner === owner && target.isRealtime == realtime, "Mixed clients or modes")
            _ = try target.checked()
        }
        var seen = Set<String>()
        var result = [Target]()
        for t in targets.sorted(by: {
            $0.members.count > $1.members.count
                || ($0.members.count == $1.members.count && $0.kind != .light && $1.kind == .light)
        }) {
            if seen.isDisjoint(with: t.members) {
                result.append(t)
            } else if !t.members.isSubset(of: seen) {
                result += t.lights.filter { !seen.contains($0.slug) }
            }
            seen.formUnion(t.members)
        }
        return result
    }
}

extension Illari {
    public var lights: [Target] { config?.data.lights.map { light($0.slug) } ?? [] }
    public var rooms: [Target] { config?.data.rooms.map { room($0.slug) } ?? [] }
    /// Address a Standard light by slug.
    public func light(_ slug: String) -> Target { Target(self, .light, slug) }
    /// Address a Standard room by slug.
    public func room(_ slug: String) -> Target { Target(self, .room, slug) }
    /// Select named lights, or all discovered lights without arguments.
    public func lights(_ slugs: String...) -> Selection { select(slugs.isEmpty ? lights : slugs.map(light)) }
    /// Select named rooms, or all discovered rooms without arguments.
    public func rooms(_ slugs: String...) -> Selection { select(slugs.isEmpty ? rooms : slugs.map(room)) }
    /// Combine Standard rooms and lights.
    public func select(_ targets: Target...) -> Selection { select(targets) }
    /// Select an explicit collection, including a filtered array.
    public func select(_ targets: [Target]) -> Selection { Selection(self, targets, false) }
}

extension Realtime {
    public var area: Target { Target(owner, .area, owner?.config?.area?.slug ?? "", true) }
    public var hasArea: Bool { owner?.config?.area != nil }
    public var lights: [Target] { area.lights }
    public var rooms: [Target] {
        owner?.config?.data.rooms.compactMap { group in
            let t = room(group.slug)
            return t.lights.isEmpty ? nil : t
        } ?? []
    }
    /// Address an area member.
    public func light(_ slug: String) -> Target { Target(owner, .light, slug, true) }
    /// Address a room wholly inside the area.
    public func room(_ slug: String) -> Target { Target(owner, .room, slug, true) }
    /// Select named members or all members.
    public func lights(_ slugs: String...) -> Selection { select(slugs.isEmpty ? lights : slugs.map(light)) }
    /// Select named rooms or all eligible rooms.
    public func rooms(_ slugs: String...) -> Selection { select(slugs.isEmpty ? rooms : slugs.map(room)) }
    /// Combine Realtime targets.
    public func select(_ targets: Target...) -> Selection { select(targets) }
    /// Select an explicit collection of Realtime targets.
    public func select(_ targets: [Target]) -> Selection { Selection(owner, targets, true) }
}

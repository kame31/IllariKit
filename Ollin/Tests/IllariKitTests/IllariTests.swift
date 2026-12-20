import Foundation
import OllinOSC
import Testing

@testable import IllariKit

private func snapshot(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> Configuration {
    let path = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent(
        "../../../Documentation/OSC/config.example.json")
    let data = try Data(contentsOf: path)
    var json = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    change(&json)
    return try Configuration(JSONSerialization.data(withJSONObject: json))
}

@MainActor private final class Recorder: Transport {
    let port = 54321
    var sent = [OSCMessage]()
    var closed = false
    func send(_ message: OSCMessage) {
        #expect(!closed)
        #expect(OSCMessage(data: message.encode()) == message)
        sent.append(message)
    }
    func close() { closed = true }
}

@MainActor private func client() throws -> (Illari, Recorder) {
    let rig = Illari("invalid")
    let output = Recorder()
    try rig.install(snapshot(), using: output)
    return (rig, output)
}

private func status(_ token: String, _ detail: String = "ok") -> OSCMessage {
    OSCMessage("/stream/status", .string(token), .string(detail))
}

@MainActor struct IllariTests {
    @Test func discovery() throws {
        let (rig, wire) = try client()
        #expect(wire.sent.isEmpty)
        #expect(rig.schemaVersion == 1)
        #expect(rig.lights.filter { $0.name == "Desk Lamp" }.count == 2)
        #expect(rig.room("study").lights.count == 3)
        #expect(rig.realtime.rooms.map(\.slug) == ["living-room"])
        #expect(rig.realtime.light("desk-lamp").capabilities.kelvin == 2100...6000)
        #expect(rig.light("desk-lamp").capabilities.kelvin == 2000...6500)
        #expect(rig.room("study").scenes.first?.name == "Focus")
        #expect(!rig.light("fan").capabilities.brightness)
        #expect(rig.realtime.area.capabilities.gradient)
    }

    @Test func invalidContracts() throws {
        let bad: [[String: Any]] = [
            ["schemaVersion": 2], ["ip": "0.0.0.0"], ["ip": "bad"], ["oscPort": 65536],
            ["extra": 1], ["realtime": ["state": "idle"]], ["realtime": ["state": "active", "area": NSNull()]],
            ["lights": []],
        ]
        for fields in bad {
            #expect(throws: (any Error).self) { try snapshot { $0.merge(fields) { _, new in new } } }
        }
        for issue in ["duplicate", "bounds", "alias", "membership", "path"] {
            #expect(throws: (any Error).self) {
                try snapshot { json in
                    var lights = json["lights"] as! [[String: Any]]
                    var caps = lights[0]["capabilities"] as! [String: Any]
                    switch issue {
                    case "duplicate": lights.append(lights[0])
                    case "bounds": caps["colorTemperature"] = [9000, 2000]
                    case "alias": lights[0]["slug"] = "123"
                    case "membership":
                        caps["gradient"] = true
                        caps["colorTemperature"] = [1000, 9000]
                    default:
                        var paths = json["addressing"] as! [String: Any]
                        paths["room"] = "/wrong"
                        json["addressing"] = paths
                    }
                    lights[0]["capabilities"] = caps
                    json["lights"] = lights
                }
            }
        }
    }

    @Test func reload() throws {
        let (rig, wire) = try client()
        let old = rig.room("living-room")
        let selection = rig.select(old, rig.light("desk-lamp"))
        old.on()
        try rig.install(snapshot())
        selection.off()
        rig.outbox.flush()
        #expect(wire.sent == [OSCMessage("/room/living-room/off")])
        try rig.install(snapshot { $0["rooms"] = [] })
        old.on()
        rig.outbox.flush()
        #expect(wire.sent.count == 1)
        #expect(rig.diagnostic != nil)
        let light = rig.light("desk-lamp")
        let replacement = Recorder()
        try rig.install(snapshot { $0["oscPort"] = 9011 }, using: replacement)
        light.on()
        rig.outbox.flush()
        #expect(replacement.sent.isEmpty && wire.closed)
    }

    @Test func colors() {
        #expect(HSL(.red) == HSL(0, 1, 0.5))
        #expect(HSL(.blue) == HSL(2.0 / 3, 1, 0.5))
        #expect(HSL(.white) == HSL(0, 0, 1))
        #expect(HSL(0.5, 1, 0.5).color == .cyan)
        #expect(abs(HSL(.orange).color.green - 165.0 / 255) < 0.00001)
    }

    @Test func uniform() throws {
        let (rig, wire) = try client()
        let l = rig.light("desk-lamp")
        l.on()
        l.off(transition: 0)
        l.hue(0.5)
        l.saturation(0.2)
        l.lightness(0.4)
        l.rgb(1, 0, 0, transition: 0.25)
        l.temperature(2700)
        l.brightness(0.2)
        l.b(0.4)
        l.color(.blue, brightness: 0.1)
        l.temperature(3500, brightness: 0.15, transition: 60)
        l.set(.init(hsl: HSL(0.5, 1, 0.3), brightness: 0.25, power: true), transition: 1.75)
        rig.outbox.flush()
        let expected: [(String, [OSCArgument])] = [
            ("on", []), ("off", [0.0]), ("hue", [180.0]), ("saturation", [20.0]), ("lightness", [40.0]),
            ("hsl", [0.0, 100.0, 50.0, 0.25]), ("ct", [2700.0]), ("brightness", [20.0]), ("b", [40.0]),
            ("hslb", [240.0, 100.0, 50.0, 10.0]), ("ctb", [3500.0, 15.0, 60.0]),
            ("set", ["hsl", 180.0, 100.0, 30.0, "brightness", 25.0, "power", 1, "transition", 1.75]),
        ]
        #expect(wire.sent == expected.map { OSCMessage("/light/desk-lamp/" + $0.0, arguments: $0.1) })
    }

    @Test func invalidCommands() throws {
        let (rig, wire) = try client()
        let l = rig.light("desk-lamp")
        l.set(.init())
        l.set(.init(hsl: HSL(1, 1, 1), hue: 0))
        l.set(.init(hue: 0, temperature: 2700))
        l.hue(.nan)
        l.lightness(2)
        l.temperature(7000)
        l.off(transition: 61)
        l.on(transition: -0.1)
        rig.light("fan").brightness(0)
        rig.light("unknown").on()
        rig.select([]).on()
        rig.select(l, rig.realtime.area).on()
        rig.room("study").scene("night").activate()
        rig.outbox.flush()
        #expect(wire.sent.isEmpty)
    }

    @Test func discrete() throws {
        let (rig, wire) = try client()
        let scene = rig.room("study").scene("focus")
        let lamp = rig.light("reading-lamp")
        lamp.brightness(0.05)
        scene.activate(transition: 2.5)
        scene.activate(transition: 2.5)
        lamp.brightness(0.05)
        rig.outbox.flush()
        let recall = OSCMessage("/room/study/scene/focus/activate", 2.5)
        let gain = OSCMessage("/light/reading-lamp/brightness", 5.0)
        #expect(wire.sent == [gain, recall, recall, gain])
    }

    @Test func gradients() throws {
        let (rig, wire) = try client()
        let l = rig.light("omniglow")
        l.removePoint(0.5)
        l.gradient([.red, .blue], transition: 0)
        l.gradient([.red, .blue], brightness: 0.2, power: false, transition: 1)
        l.point(0.50001, .red, transition: 0.25)
        l.setPoint(0.5, .init(hue: 0.5), transition: 0)
        l.removePoint(0.5, transition: 2)
        l.removePoint(0.5)
        l.removePoint(1)
        l.setPoint(0, .init(brightness: 1))
        rig.room("living-room").gradient([.red, .blue])
        rig.outbox.flush()
        let base = "/light/omniglow/gradient/"
        #expect(
            wire.sent == [
                OSCMessage(base + "hsl", 0.0, 0.0, 100.0, 50.0, 1.0, 240.0, 100.0, 50.0, 0.0),
                OSCMessage(
                    base + "set", "hsl", 2, 0.0, 0.0, 100.0, 50.0, 1.0, 240.0, 100.0, 50.0, "brightness", 20.0,
                    "power", 0, "transition", 1.0),
                OSCMessage(base + "point/hsl", 0.5, 0.0, 100.0, 50.0, 0.25),
                OSCMessage(base + "point/set", 0.5, "hue", 180.0, "transition", 0.0),
                OSCMessage(base + "point/remove", 0.5, 2.0),
            ])
        for stops in [
            [0.0], [0, 0.5], [0.2, 1], [0, 0.5, 0.50001, 1], [0, 0.7, 0.4, 1], [0, .infinity, 1],
        ] {
            #expect(throws: Invalid.self) { try IllariKit.Gradient(stops.map { .init($0, .red) }) }
        }
        l.gradient(Array(repeating: .red, count: 64))
        l.point(0.1, .blue)
        l.gradient(Array(repeating: .red, count: 65))
        rig.outbox.flush()
        #expect(wire.sent.count == 6 && wire.sent.last?.arguments.count == 256)
    }
}

extension IllariTests {
    @Test func stream() throws {
        let (rig, wire) = try client()
        let rt = rig.realtime
        let member = rt.light("omniglow")
        member.on()
        rig.light("desk-lamp").on()
        rt.start()
        rt.receive(status("idle"))
        rt.receive(status("starting"))
        member.off()
        rig.outbox.flush()
        #expect(wire.sent.map(\.address) == ["/stream/status", "/stream/start", "/stream/status"])
        #expect(wire.sent.first?.arguments == [.int(54321)])
        rt.receive(status("streaming", "new_reason"))
        #expect(rt.isReady && rt.reason == "new_reason")
        wire.sent.removeAll()
        rig.room("living-room").scene("night").activate()
        rig.room("living-room").on()
        rig.light("desk-lamp").off()
        rt.room("study").on()
        rt.light("fan").on()
        rt.area.temperature(6500)
        rig.room("study").off()
        rt.area.brightness(0.25)
        rt.room("living-room").on()
        member.gradient([.red, .blue])
        member.setPoint(0.2, .init(saturation: 0.1))
        rig.outbox.flush()
        #expect(
            wire.sent.map(\.address) == [
                "/room/study/off", "/stream/area/brightness", "/stream/room/living-room/on",
                "/stream/light/omniglow/gradient/hsl", "/stream/light/omniglow/gradient/point/set",
            ])
        member.on()
        rt.stop()
        rt.receive(status("streaming"))
        #expect(!rt.isReady && rt.state == .stopping)
        rig.outbox.flush()
        #expect(wire.sent.suffix(2).map(\.address) == ["/stream/stop", "/stream/status"])
        rt.receive(status("idle"))
        rig.light("desk-lamp").on()
        rig.outbox.flush()
        #expect(wire.sent.last?.address == "/light/desk-lamp/on")
    }

    @Test func foreignSessionAndUnknownStatus() throws {
        let (rig, wire) = try client()
        let rt = rig.realtime
        rt.start()
        rt.receive(status("streaming"))
        rt.stop()
        #expect(!rt.isReady)
        rt.receive(status("future", "custom"))
        rt.receive(OSCMessage("/stream/status", "streaming", 1))
        rt.receive(OSCMessage("/wrong", "idle", "ok"))
        #expect(rt.state == .unknown("future") && rt.reason == "custom")
        rt.status(includeReplyPort: false)
        #expect(wire.sent.last?.arguments == [])
        rig.shutdown()
        #expect(wire.sent.allSatisfy { $0.address == "/stream/status" })
        #expect(wire.closed)
    }

    @Test func timeoutAndRecovery() throws {
        let (rig, _) = try client()
        let rt = rig.realtime
        rt.start()
        rt.tick(ProcessInfo.processInfo.systemUptime + 11)
        #expect(rt.state == .error)
        rt.receive(status("idle"))
        rt.start()
        rt.receive(status("idle"))
        rt.receive(status("streaming"))
        #expect(rt.isReady)
        rt.tick(ProcessInfo.processInfo.systemUptime + 4)
        #expect(!rt.isReady && rt.state == .error)
        rt.receive(status("error", "area_busy"))
        #expect(rt.reason == "area_busy")
        rt.receive(status("idle"))
        #expect(rt.state == .idle)
    }

    @Test func coalescing() async throws {
        let (rig, wire) = try client()
        rig.maxSendRate = 30
        func updates() -> [OSCMessage] { wire.sent.filter { $0.address != "/stream/status" } }
        let l = rig.light("desk-lamp")
        for i in 0...100 {
            l.hue(Double(i) / 100)
            l.brightness(Double(i) / 200)
        }
        try await Task.sleep(for: .milliseconds(75))
        #expect(
            updates() == [
                OSCMessage("/light/desk-lamp/hue", 360.0), OSCMessage("/light/desk-lamp/brightness", 50.0),
            ])
        l.brightness(0.5)
        rig.outbox.flush()
        #expect(updates().count == 2)
        try await Task.sleep(for: .milliseconds(275))
        l.brightness(0.5)
        rig.outbox.flush()
        #expect(updates().count == 3)
    }

    @Test func cleanup() async throws {
        let wire = Recorder()
        weak var ref: Illari?
        do {
            let client = Illari("invalid")
            try client.install(snapshot(), using: wire)
            ref = client
            client.realtime.start()
            client.realtime.receive(status("idle"))
            client.realtime.receive(status("streaming"))
            client.realtime.area.on()
        }
        try await Task.sleep(for: .milliseconds(50))
        #expect(ref == nil && wire.closed)
        #expect(wire.sent.last?.address == "/stream/stop")
    }

    @Test func udpLoopback() async throws {
        let sink = OSCReceiver(port: 0)
        try sink.start()
        defer { sink.stop() }
        for _ in 0..<100 where sink.boundPort == nil { try await Task.sleep(for: .milliseconds(10)) }
        let port = try #require(sink.boundPort)
        let rig = Illari("invalid")
        try rig.install(
            snapshot {
                $0["ip"] = "127.0.0.1"
                $0["oscPort"] = port
            })
        defer { rig.shutdown() }
        let reply = try #require(rig.realtime.replyPort)
        rig.realtime.status()
        let sender = try UDP(
            snapshot {
                $0["ip"] = "127.0.0.1"
                $0["oscPort"] = reply
            }, replyPort: 0
        ) { _ in }
        defer { sender.close() }
        sender.send(status("streaming", "loopback"))
        for _ in 0..<100 {
            if sink.message("/stream/status") != nil && rig.realtime.reason == "loopback" { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(sink.message("/stream/status") == OSCMessage("/stream/status", .int(Int32(reply))))
        #expect(rig.realtime.reason == "loopback" && !rig.realtime.isReady)
    }
}

extension IllariTests {
    @Test func noAreaAndOverlappingRoom() throws {
        let (rig, wire) = try client()
        let config = try snapshot { json in
            var rooms = json["rooms"] as! [[String: Any]]
            rooms[0]["lights"] = ["desk-lamp", "omniglow", "reading-lamp"]
            json["rooms"] = rooms
        }
        try rig.install(config)
        #expect(rig.realtime.rooms.isEmpty)
        let room = rig.room("living-room")
        rig.realtime.receive(status("streaming"))
        room.on()
        room.scene("focus").activate()
        rig.select(room, rig.light("reading-lamp")).off()
        rig.outbox.flush()
        #expect(wire.sent.isEmpty)
        try rig.install(snapshot { $0["realtime"] = ["area": NSNull(), "state": "idle"] as [String: Any] })
        #expect(!rig.realtime.hasArea && rig.realtime.lights.isEmpty)
        rig.realtime.start()
        rig.rooms().on()
        rig.outbox.flush()
        #expect(wire.sent.map(\.address).sorted() == ["/room/living-room/on", "/room/study/on"])
    }

    @Test func parity() throws {
        let (rig, wire) = try client()
        let rt = rig.realtime
        rt.start()
        rt.receive(status("idle"))
        rt.receive(status("streaming"))
        for (target, base) in [
            (rt.area, "/stream/area"), (rt.room("living-room"), "/stream/room/living-room"),
            (rt.light("omniglow"), "/stream/light/omniglow"),
        ] {
            wire.sent.removeAll()
            target.on()
            target.off()
            target.hue(0.1)
            target.saturation(0.1)
            target.lightness(0.1)
            target.hsl(0.1, 0.2, 0.3)
            target.temperature(3100)
            target.brightness(0.1)
            target.b(0.1)
            target.hsl(0.1, 0.2, 0.3, brightness: 0.1)
            target.temperature(3400, brightness: 0.1)
            target.set(.init(temperature: 3000, power: true), transition: 0.1)
            rig.outbox.flush()
            #expect(
                wire.sent.map(\.address)
                    == [
                        "on", "off", "hue", "saturation", "lightness", "hsl", "ct", "brightness", "b", "hslb",
                        "ctb", "set",
                    ].map { base + "/" + $0 })
            #expect(wire.sent.last?.arguments == ["ct", 3000.0, "power", 1, "transition", 0.1])
        }
        let strip = rt.light("omniglow")
        wire.sent.removeAll()
        strip.gradient([.red, .blue], power: true)
        strip.point(0.3, .blue)
        strip.removePoint(0.3)
        rig.outbox.flush()
        #expect(
            wire.sent.map(\.address)
                == ["set", "point/hsl", "point/remove"].map { "/stream/light/omniglow/gradient/" + $0 })
    }

    @Test func cancelAndTimeout() throws {
        let (rig, wire) = try client()
        let rt = rig.realtime
        rt.start()
        rt.stop()
        rt.receive(status("idle"))
        #expect(!wire.sent.contains { $0.address == "/stream/start" })
        rt.start()
        rt.receive(status("idle"))
        rt.tick(ProcessInfo.processInfo.systemUptime + 11)
        rt.receive(status("streaming"))
        #expect(!rt.isReady)
        rt.stop()
        rt.receive(status("idle"))
        wire.sent.removeAll()
        rig.lights("desk-lamp", "omniglow").hue(0.2)
        rig.cancelPendingUpdates()
        rig.outbox.flush()
        #expect(wire.sent.isEmpty)
    }

    @Test func selectionAndCallback() throws {
        let rig = Illari("invalid")
        let wire = Recorder()
        var loads = 0
        rig.onReady { _ in loads += 1 }
        try rig.install(snapshot(), using: wire)
        try rig.install(snapshot())
        #expect(loads == 1)
        let room = rig.room("living-room")
        rig.select(room, room, rig.light("omniglow"), rig.light("fan")).on()
        rig.outbox.flush()
        #expect(wire.sent.map(\.address) == ["/room/living-room/on", "/light/fan/on"])
        wire.sent.removeAll()
        rig.select(rig.lights.filter { $0.capabilities.color }).color(.red)
        rig.outbox.flush()
        #expect(wire.sent.count == 2)
    }
}

extension IllariTests {
    @Test func socketFailureAfterFetch() async throws {
        let rig = Illari("invalid", replyPort: 65536)
        let fixture = try snapshot()
        rig.reload(nil, fetch: { _ in fixture })
        for _ in 0..<100 where rig.state == .loading {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(rig.state == .error("Invalid UDP reply port"))
        #expect(rig.schemaVersion == nil)
    }

    @Test func reloadWhileCheckingIdle() async throws {
        let (rig, wire) = try client()
        let fixture = try snapshot()
        rig.realtime.start()
        rig.reload(nil, fetch: { _ in fixture })
        rig.realtime.receive(status("idle"))
        for _ in 0..<100 where rig.state == .loading {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(rig.state == .ready)
        #expect(wire.sent.allSatisfy { $0.address == "/stream/status" })
    }
}

extension IllariTests {
    @Test func scriptDiscoveryAndFlush() async throws {
        let (rig, wire) = try client()
        let fixture = try snapshot()
        rig.reload(nil, fetch: { _ in fixture })
        try await rig.waitUntilReady()
        #expect(rig.state == .ready)
        rig.light("desk-lamp").on()
        rig.flush()
        #expect(wire.sent.last?.address == "/light/desk-lamp/on")

        rig.reload(nil, fetch: { _ in throw Invalid("No configuration") })
        await #expect(throws: Invalid.self) { try await rig.waitUntilReady() }
    }
}

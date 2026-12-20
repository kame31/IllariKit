import Foundation
import OllinOSC

/// Live OSC state, keeping future tokens intact.
public enum SessionState: Equatable, Sendable {
    case idle, starting, streaming, stopping, error
    case unknown(String)
    init(_ token: String) {
        switch token {
        case "idle": self = .idle
        case "starting": self = .starting
        case "streaming": self = .streaming
        case "stopping": self = .stopping
        case "error": self = .error
        default: self = .unknown(token)
        }
    }
}

/// Status monitoring and explicit session control for the selected area.
@MainActor public final class Realtime {
    weak var owner: Illari?
    private var monitor: Task<Void, Never>?
    private enum Request { case checkIdle, start, stop }
    private var request: Request?
    private var deadline = 0.0
    private var lastReply: Double?
    private var monitoringSince = 0.0
    private var suspended = false
    private var nextPoll = 0.0
    private(set) var initiated = false
    public private(set) var state: SessionState = .idle
    public private(set) var reason = ""
    public var replyPort: Int? { owner?.transport?.port }
    public var snapshotState: String? { owner?.config?.data.realtime.state }
    private var now: Double { ProcessInfo.processInfo.systemUptime }
    /// True only after a recent streaming reply to this client's start.
    public var isReady: Bool {
        initiated && !suspended && request == nil && state == .streaming && owner?.state == .ready
            && now - (lastReply ?? -.infinity) < 3
    }
    var reserved: Bool { state != .idle || request != nil || initiated }
    init() {}

    func configure(_ config: Configuration) {
        monitor?.cancel()
        monitoringSince = now
        lastReply = nil
        state = SessionState(config.data.realtime.state == "active" ? "streaming" : config.data.realtime.state)
        reason = "Discovery snapshot"
        guard config.area != nil else { return }
        nextPoll = 0
        monitor = Task { [weak self] in
            while !Task.isCancelled {
                guard self != nil else { return }
                self?.poll()
                do { try await Task.sleep(for: .milliseconds(100)) } catch { return }
            }
        }
    }

    private func fence() {
        guard let owner, let members = owner.config?.members.keys else { return }
        owner.outbox.cancel(Set(members))
        for slug in members { owner.curves[slug] = nil }
    }

    /// Check for idle before requesting streaming. Never take over an active session.
    public func start(timeout: TimeInterval = 10) {
        guard owner?.state == .ready, let config = owner?.config, !config.members.isEmpty,
            request == nil, !initiated, timeout.isFinite, timeout > 0
        else {
            owner?.report("Start needs a configured area, positive timeout and no pending session")
            return
        }
        suspended = false
        request = .checkIdle
        state = .starting
        reason = "Checking for idle"
        deadline = now + timeout
        fence()
        status()
    }
    func cancelPreflight() {
        guard request == .checkIdle else { return }
        request = nil
        state = .error
        reason = "Start cancelled"
    }

    /// Suspend output and request release only for a locally initiated session.
    public func stop() {
        if request == .checkIdle {
            cancelPreflight()
            status()
            return
        }
        guard initiated, request != .stop else {
            owner?.report("No local session to stop")
            return
        }
        fence()
        request = .stop
        deadline = now + 10
        state = .stopping
        reason = "Waiting for release"
        send("stop")
        status()
    }

    private func send(_ key: String, _ arguments: [OSCArgument] = []) {
        guard let path = owner?.config?.paths.realtime[key] else { return }
        owner?.transport?.send(OSCMessage(path, arguments: arguments))
    }
    /// Query Illari immediately, using the bound reply port by default.
    public func status(includeReplyPort: Bool = true) {
        guard let replyPort else {
            owner?.report("Load a configuration first")
            return
        }
        send("status", includeReplyPort ? [.int(Int32(replyPort))] : [])
        nextPoll = now + (request == nil ? (state == .idle ? 2 : 1) : 0.33)
    }
    private func poll() { tick(now) }
    func tick(_ time: Double) {
        if request != nil && time >= deadline {
            request = nil
            failure("Session request timed out")
        } else if request == nil && state == .streaming && time - (lastReply ?? monitoringSince) >= 3 {
            failure("Stale stream status")
        }
        if time >= nextPoll { status() }
    }
    private func failure(_ text: String) {
        fence()
        suspended = true
        state = .error
        reason = text
        owner?.report(text)
    }

    func receive(_ message: OSCMessage) {
        guard message.address == owner?.config?.paths.realtime["status"], message.arguments.count == 2,
            case .string(let token) = message.arguments[0], case .string(let detail) = message.arguments[1]
        else { return }
        if request != nil && now >= deadline { tick(now) }
        let incoming = SessionState(token)
        let wasReady = isReady
        let wasReserved = reserved
        lastReply = now
        reason = detail
        state = incoming
        if request == .checkIdle {
            request = nil
            if incoming == .idle {
                initiated = true
                request = .start
                state = .starting
                send("start")
                status()
            } else {
                owner?.report("Start declined: session is not idle (\(detail))")
            }
        } else if case .unknown = incoming {
            suspended = true
            request = nil
            owner?.report("Unknown stream state: \(token)")
        } else if incoming == .error {
            request = nil
            initiated = false
            owner?.report("Stream error: \(detail)")
        } else if request == .stop && incoming != .idle {
            state = .stopping
        } else if request == .start && (incoming == .starting || incoming == .idle) {
            state = .starting
        } else {
            if incoming == .idle { initiated = false }
            request = nil
        }
        if incoming == .idle && request == nil { suspended = false }
        if wasReserved != reserved || wasReady != isReady { fence() }
    }
    func shutdown(_ client: Illari) {
        monitor?.cancel()
        monitor = nil
        if initiated, request != .stop, let path = client.config?.paths.realtime["stop"] {
            client.transport?.send(OSCMessage(path))
        }
        initiated = false
        request = nil
        state = .idle
        lastReply = nil
    }
}

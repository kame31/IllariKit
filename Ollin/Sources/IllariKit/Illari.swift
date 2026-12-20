import AppKit
import Foundation
import Ollin
import OllinOSC

/// Discovery state. Ready means the snapshot validated, not that UDP reached Illari.
public enum LoadState: Equatable, Sendable {
    case loading, ready
    case error(String)
}

/// A sketch-scoped connection. Keep a strong reference and register it with extend.
@MainActor public final class Illari: SketchExtension {
    public private(set) var state: LoadState = .loading
    public private(set) var diagnostic: String?
    public private(set) var configurationURL: String
    public var schemaVersion: Int? { config?.data.schemaVersion }
    public var ip: String? { config?.data.ip }
    public var oscPort: Int? { config?.data.oscPort }
    public let realtime = Realtime()
    public var maxSendRate: Double {
        get { outbox.frequency }
        set {
            guard newValue.isFinite && newValue >= 1 else {
                report("Expected at least 1 Hz")
                return
            }
            outbox.frequency = newValue
        }
    }
    private let replyPort: Int
    private var loader: Task<Void, Never>?
    private var callbacks: [(Illari) -> Void] = []
    private weak var sketch: Sketch?
    private var attached = false
    private var termination: NSObjectProtocol?
    private(set) var config: Configuration?
    var transport: Transport?
    let outbox = Outbox()
    var curves = [String: Set<Int>]()
    var identity = UUID()

    /// Load a configuration asynchronously. Reply port zero requests a free port.
    public init(_ url: String, replyPort: Int = 0, maxSendRate: Double = 60) {
        configurationURL = url
        self.replyPort = replyPort
        realtime.owner = self
        self.maxSendRate = maxSendRate
        outbox.deliver = { [weak self] message in
            guard let self, self.state == .ready else { return }
            if message.address.hasPrefix("/stream/") && !self.realtime.isReady { return }
            self.transport?.send(message)
        }
        reload()
    }

    /// Wait for discovery in a script without a sketch or render loop.
    public func waitUntilReady() async throws {
        while state == .loading, let loader {
            await loader.value
            try Task.checkCancellation()
        }
        if case .error(let message) = state { throw Invalid(message) }
    }

    /// Dispatch pending OSC messages before a short-lived program exits.
    /// This does not wait for physical output or a network acknowledgement.
    public func flush() {
        outbox.flush()
    }

    /// Register the current sketch without changing lights.
    public func setup(_ sketch: Sketch) {
        // Ollin carries old extensions into a replacement instance and calls
        // setup again. Retire this client's resources before the new draw.
        if attached && self.sketch !== sketch {
            shutdown()
            return
        }
        if termination == nil {
            termination = NotificationCenter.default.addObserver(
                forName: NSApplication.willTerminateNotification,
                object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.shutdown() }
            }
        }
        self.sketch = sketch
        attached = true
    }
    /// Retire extensions carried over from a previous sketch instance.
    public func beforeDraw(_ sketch: Sketch) {
        if attached && self.sketch !== sketch { shutdown() }
    }

    /// Run once at the next successful load, or immediately if already ready.
    public func onReady(_ callback: @escaping (Illari) -> Void) {
        if state == .ready { callback(self) } else { callbacks.append(callback) }
    }

    /// Suspend output and replace discovery atomically on success.
    public func reload(_ url: String? = nil) {
        reload(url, fetch: Configuration.fetch)
    }

    func reload(_ url: String?, fetch: @escaping @Sendable (String) async throws -> Configuration) {
        let location = url ?? configurationURL
        guard location == configurationURL || !realtime.initiated else {
            report("Stop the stream before changing host")
            return
        }
        configurationURL = location
        realtime.cancelPreflight()
        loader?.cancel()
        outbox.cancel()
        state = .loading
        diagnostic = nil
        loader = Task { [weak self] in
            do {
                let value = try await fetch(location)
                guard !Task.isCancelled else { return }
                // Installation can fail after HTTP succeeds. Do not treat
                // a local socket or ownership error as a cancelled fetch.
                self?.loader = nil
                try self?.install(value)
            } catch {
                guard !Task.isCancelled else { return }
                self?.fail(String(describing: error))
            }
        }
    }

    func install(_ value: Configuration, using mock: Transport? = nil) throws {
        loader?.cancel()
        let same = ip == value.data.ip && oscPort == value.data.oscPort
        let sameArea =
            config?.area?.slug == value.area?.slug
            && Set(config?.members.keys.map { $0 } ?? []) == Set(value.members.keys)
        try require(
            !realtime.initiated || (same && sameArea),
            "Stop the current stream before switching endpoint or area")
        if !same || mock != nil {
            let generation = UUID()
            let receive: @MainActor (OSCMessage) -> Void = { [weak self] message in
                guard let self, self.identity == generation else { return }
                self.realtime.receive(message)
            }
            if let udp = transport as? UDP, mock == nil && replyPort != 0 {
                try udp.retarget(value, receive: receive)
            } else {
                let next = try mock ?? UDP(value, replyPort: replyPort, receive: receive)
                transport?.close()
                if let udp = next as? UDP {
                    udp.report = { [weak self] in self?.report($0) }
                }
                transport = next
            }
            identity = generation
        }
        config = value
        outbox.cancel()
        curves.removeAll()
        state = .ready
        diagnostic = nil
        realtime.configure(value)
        let ready = callbacks
        callbacks.removeAll()
        ready.forEach { $0(self) }
    }

    func report(_ message: String) { diagnostic = message }
    private func fail(_ message: String) {
        state = .error(message)
        report(message)
    }

    /// Abandon queued continuous edits when an interaction changes scope.
    public func cancelPendingUpdates() {
        for slug in outbox.cancelContinuous() { curves[slug] = nil }
    }

    /// Discard pending state, cancel discovery and release UDP resources.
    public func shutdown() {
        if let termination { NotificationCenter.default.removeObserver(termination) }
        termination = nil
        attached = false
        loader?.cancel()
        loader = nil
        callbacks.removeAll()
        outbox.cancel()
        realtime.shutdown(self)
        transport?.close()
        transport = nil
        config = nil
        curves.removeAll()
        state = .error("Closed")
    }
    isolated deinit { shutdown() }
}

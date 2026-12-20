import Foundation
import OllinOSC
import Darwin

@MainActor protocol Transport: AnyObject {
    var port: Int { get }
    func send(_ message: OSCMessage)
    func close()
}

// A single nonblocking IPv4 socket allows checking the status sender and
// advertising the actual bound reply port, including an OS-assigned port.
@MainActor final class UDP: Transport {
    private let descriptor: Int32
    private let destination: sockaddr_in
    private let source: DispatchSourceRead
    let port: Int

    init(_ config: Configuration, replyPort: Int, receive: @escaping @MainActor (OSCMessage) -> Void) throws {
        try require((0...65535).contains(replyPort), "Invalid UDP reply port")
        var remote = sockaddr_in()
        remote.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        remote.sin_family = sa_family_t(AF_INET)
        remote.sin_port = UInt16(config.data.oscPort).bigEndian
        remote.sin_addr.s_addr = inet_addr(config.data.ip)
        var local = remote
        local.sin_addr.s_addr = INADDR_ANY
        local.sin_port = UInt16(replyPort).bigEndian
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { throw Invalid("Cannot open OSC socket") }
        var length = socklen_t(local.sin_len)
        let bound = withUnsafeMutablePointer(to: &local) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, length) == 0 && getsockname(fd,$0,&length) == 0
            }
        }
        guard bound, fcntl(fd,F_SETFL,O_NONBLOCK) == 0, local.sin_port != remote.sin_port else {
            Darwin.close(fd)
            throw Invalid("Cannot bind OSC reply port \(replyPort). Choose a free port distinct from Illari.")
        }
        descriptor = fd
        port = Int(UInt16(bigEndian:local.sin_port))
        destination = remote
        let reader = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        source = reader
        reader.setCancelHandler { Darwin.close(fd) }
        reader.setEventHandler { [weak self] in
            guard let self, !self.source.isCancelled else { return }
            var buffer = [UInt8](repeating: 0, count: 65536)
            for _ in 0..<32 {
                var peer = sockaddr_in()
                var size = socklen_t(MemoryLayout<sockaddr_in>.size)
                let n = withUnsafeMutablePointer(to:&peer) { ptr in
                    ptr.withMemoryRebound(to:sockaddr.self,capacity:1) {
                        recvfrom(fd,&buffer,65536,0,$0,&size)
                    }
                }
                guard n >= 0 else { break }
                if peer.sin_addr.s_addr == self.destination.sin_addr.s_addr,
                   let message = OSCMessage(data: Data(buffer.prefix(n))) { receive(message) }
            }
        }
        reader.resume()
    }

    func send(_ message: OSCMessage) {
        guard !source.isCancelled else { return }
        var address = destination
        let size = socklen_t(address.sin_len)
        message.encode().withUnsafeBytes { bytes in
            withUnsafePointer(to:&address) { ptr in
                ptr.withMemoryRebound(to:sockaddr.self,capacity:1) {
                    _ = sendto(descriptor, bytes.baseAddress, bytes.count, 0, $0, size)
                }
            }
        }
    }
    func close() { source.cancel() }
    isolated deinit { close() }
}

/// Coalesce identical field sets within a continuous run. Discrete calls
/// seal the run so that state cannot move across a scene or power change.
@MainActor final class Outbox {
    struct Entry {
        let message: OSCMessage
        let key: String?
        let members: Set<String>
    }
    private var pending = [Entry]()
    private var recent = [String:(Entry, Double)]()
    private var timer: Task<Void,Never>?
    private var lastFlush = -Double.infinity
    var frequency = 60.0
    var deliver: ((OSCMessage) -> Void)?
    var now: Double { ProcessInfo.processInfo.systemUptime }

    func enqueue(_ message: OSCMessage, key: String?, members: Set<String>) {
        if let key {
            // Moving a replacement past a partial color or point edit can
            // change its basis. Keep both when a dependent write intervenes.
            for i in pending.indices.reversed() {
                let old = pending[i]
                if old.key == nil { break }
                if old.key == key { pending.remove(at:i); break }
                if !old.members.isDisjoint(with:members) &&
                   ![old.message.address,message.address].contains(where: { $0.hasSuffix("/brightness") || $0.hasSuffix("/b") }) { break }
            }
        }
        pending.append(Entry(message:message,key:key,members:members))
        guard timer == nil else { return }
        let delay = max(0, lastFlush + 1/frequency - now)
        timer = Task { [weak self] in
            try? await Task.sleep(for:.seconds(delay))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    func flush() {
        timer?.cancel()
        timer = nil
        lastFlush = now
        for item in pending {
            if let key = item.key, let (old,time) = recent[key], old.message == item.message, lastFlush-time < 0.25 { continue }
            recent = recent.filter { $0.value.0.members.isDisjoint(with:item.members) && lastFlush-$0.value.1 < 0.25 }
            if let key = item.key { recent[key] = (item,lastFlush) }
            deliver?(item.message)
        }
        pending.removeAll(keepingCapacity:true)
    }
    func cancel(_ affected: Set<String>? = nil) {
        recent.removeAll()
        if let affected { pending.removeAll { !$0.members.isDisjoint(with:affected) } }
        else { pending.removeAll() }
        if pending.isEmpty { timer?.cancel(); timer = nil }
    }
}

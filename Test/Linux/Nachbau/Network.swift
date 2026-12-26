import Foundation
public enum NWError: Error { case posix(Int32) }
public final class NWParameters { public static var tcp: NWParameters { .init() }; public var allowLocalEndpointReuse = false }
public struct IPv4Address { public let isLoopback: Bool }
public struct IPv6Address { public let isLoopback: Bool; public var asIPv4: IPv4Address? { nil } }
public enum NWEndpoint { public enum Host { case ipv4(IPv4Address), ipv6(IPv6Address), name(String) }; public struct Port { let w: UInt16; public init?(rawValue: UInt16) { w = rawValue } }; case hostPort(host: Host, port: Port) }
public struct NWPath { public let remoteEndpoint: NWEndpoint? }
/// Mit dieser Umgebungsvariable tut der Test so, als käme die Anfrage aus dem WLAN.
nonisolated(unsafe) public var ausDemWLAN = false
public final class NWListener { public enum State { case ready, failed(NWError), cancelled }; let s: Int32; public var newConnectionHandler: ((NWConnection) -> Void)?; public var stateUpdateHandler: ((State) -> Void)?
    public init(using p: NWParameters, on port: NWEndpoint.Port) throws {
        s = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0); var an: Int32 = 1; setsockopt(s, SOL_SOCKET, SO_REUSEADDR, &an, 4)
        var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = port.w.bigEndian
        let r = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, 16) } }; guard r == 0, listen(s, 16) == 0 else { throw NWError.posix(errno) } }
    public func start(queue: DispatchQueue) { Thread.detachNewThread { [s] in while true { let c = accept(s, nil, nil); if c < 0 { return }; queue.async { self.newConnectionHandler?(NWConnection(c)) } } } }
    public func cancel() { shutdown(s, 2); close(s) } }
public final class NWConnection { public enum State { case ready, failed(NWError), cancelled }; public enum ContentContext { case defaultMessage, finalMessage }; public enum SendCompletion { case contentProcessed((NWError?) -> Void) }
    let c: Int32; var q = DispatchQueue.main; let raus = DispatchQueue(label: "raus"), rein = DispatchQueue(label: "rein"); var zu = false; public var stateUpdateHandler: ((State) -> Void)?
    init(_ c: Int32) { self.c = c }
    public var endpoint: NWEndpoint { .hostPort(host: .ipv4(.init(isLoopback: !ausDemWLAN)), port: .init(rawValue: 1)!) }; public var currentPath: NWPath? { nil }
    public func start(queue: DispatchQueue) { q = queue }
    public func cancel() { q.async { if !self.zu { self.zu = true; shutdown(self.c, 2); self.stateUpdateHandler?(.cancelled); self.raus.async { close(self.c) } } } }
    public func receive(minimumIncompleteLength: Int, maximumLength m: Int, completion f: @escaping (Data?, ContentContext?, Bool, NWError?) -> Void) {
        rein.async { var b = [UInt8](repeating: 0, count: m); let n = recv(self.c, &b, m, 0); self.q.async { n > 0 ? f(Data(b[..<n]), nil, false, nil) : f(nil, nil, true, n < 0 ? .posix(errno) : nil) } } }
    public func send(content: Data?, contentContext: ContentContext = .defaultMessage, isComplete: Bool = true, completion: SendCompletion) {
        raus.async { var fehler: NWError?; if let d = content { d.withUnsafeBytes { p in var i = 0; while i < d.count { let n = Glibc.send(self.c, p.baseAddress! + i, d.count - i, 0x4000); if n <= 0 { fehler = .posix(errno); break }; i += n } } }
            if contentContext == .finalMessage { shutdown(self.c, 1) }; if case .contentProcessed(let f) = completion { self.q.async { f(fehler) } } } }
}
import Glibc

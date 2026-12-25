import Foundation

struct Fehler: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

/// Eine offene Verbindung zum iPhone, egal ob übers Kabel oder direkt.
final class Leitung {
    private let fd: Int32
    private var rest = Data()

    init(_ fd: Int32) {
        self.fd = fd
        var an: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &an, socklen_t(MemoryLayout<Int32>.size))
        zeitlimit(120)
    }

    deinit { close(fd) }

    func zeitlimit(_ sekunden: Int) {
        var t = timeval(tv_sec: sekunden, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &t, socklen_t(MemoryLayout<timeval>.size))
    }

    func schreiben(_ daten: Data) throws {
        try daten.withUnsafeBytes { p in
            var los = 0
            while los < daten.count {
                let n = send(fd, p.baseAddress! + los, daten.count - los, 0)
                if n < 0, errno == EINTR { continue }
                guard n > 0 else { throw Fehler("Die Verbindung zum iPhone ist abgerissen.") }
                los += n
            }
        }
    }

    /// Liest höchstens so viel. Leer heißt: Gegenseite ist fertig.
    func lesen(_ hoechstens: Int = 1 << 20) throws -> Data {
        if !rest.isEmpty {
            let stueck = rest.prefix(hoechstens)
            rest = Data(rest.dropFirst(stueck.count))
            return Data(stueck)
        }
        var puffer = Data(count: min(hoechstens, 1 << 20))
        while true {
            let n = puffer.withUnsafeMutableBytes { recv(fd, $0.baseAddress!, $0.count, 0) }
            if n < 0, errno == EINTR { continue }
            guard n >= 0 else { throw Fehler("Die Verbindung zum iPhone ist abgerissen.") }
            return puffer.prefix(n)
        }
    }

    func genau(_ anzahl: Int) throws -> Data {
        var alles = Data()
        while alles.count < anzahl {
            let neu = try lesen(anzahl - alles.count)
            guard !neu.isEmpty else { throw Fehler("Die Verbindung zum iPhone ist abgerissen.") }
            alles += neu
        }
        return alles
    }

    func zeile() throws -> String {
        var alles = Data()
        while true {
            let neu = try lesen(4096)
            guard !neu.isEmpty else { throw Fehler("Die Verbindung zum iPhone ist abgerissen.") }
            alles += neu
            if let ende = alles.range(of: Data("\r\n".utf8)) {
                rest = Data(alles[ende.upperBound...]) + rest
                return String(decoding: alles[..<ende.lowerBound], as: UTF8.self)
            }
            guard alles.count < 65_536 else { throw Fehler("Unverständliche Antwort vom iPhone.") }
        }
    }
}

/// Spricht mit „usbmuxd“, dem Dienst von macOS, der iPhones am Kabel verwaltet.
enum Kabel {
    static let port: UInt16 = 51877
    static let ort = ProcessInfo.processInfo.environment["UMZUG_MUX"] ?? "/var/run/usbmuxd"

    static func geraete() throws -> [Int] {
        let l = try dienst()
        let antwort = try fragen(l, ["MessageType": "ListDevices"])
        let liste = antwort["DeviceList"] as? [[String: Any]] ?? []
        return liste.compactMap { g in
            let was = g["Properties"] as? [String: Any]
            // Geräte, die nur im WLAN gesehen werden, zählen nicht als angesteckt.
            guard was?["ConnectionType"] as? String != "Network" else { return nil }
            return g["DeviceID"] as? Int
        }
    }

    /// Öffnet eine Leitung zum Webserver der iPhone-App. Nil heißt: iPhone ist da, aber die App wartet nicht.
    static func verbinden(_ geraet: Int) throws -> Leitung? {
        let l = try dienst()
        let antwort = try fragen(l, ["MessageType": "Connect", "DeviceID": geraet, "PortNumber": Int(port.bigEndian)])
        return antwort["Number"] as? Int == 0 ? l : nil
    }

    private static func dienst() throws -> Leitung {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw Fehler("macOS lässt keine Verbindung zu.") }
        var adresse = sockaddr_un()
        adresse.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &adresse.sun_path) { ziel in
            ziel.copyBytes(from: ort.utf8.prefix(ziel.count - 1))
        }
        let ok = withUnsafePointer(to: &adresse) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        guard ok == 0 else { close(fd); throw Fehler("Der iPhone-Dienst von macOS antwortet nicht.") }
        return Leitung(fd)
    }

    private static func fragen(_ l: Leitung, _ frage: [String: Any]) throws -> [String: Any] {
        var alles = frage
        alles["ClientVersionString"] = "Umzug"
        alles["ProgName"] = "Umzug"
        alles["kLibUSBMuxVersion"] = 3
        let inhalt = try PropertyListSerialization.data(fromPropertyList: alles, format: .xml, options: 0)
        var kopf = Data()
        for zahl in [UInt32(inhalt.count + 16), 1, 8, 1] { withUnsafeBytes(of: zahl.littleEndian) { kopf += Data($0) } }
        try l.schreiben(kopf + inhalt)
        let antwortKopf = try l.genau(16)
        let laenge = antwortKopf.prefix(4).enumerated().reduce(0) { $0 + Int($1.element) << (8 * $1.offset) }
        guard laenge >= 16, laenge < 10_000_000 else { throw Fehler("Der iPhone-Dienst antwortet unverständlich.") }
        let antwort = try l.genau(laenge - 16)
        return try PropertyListSerialization.propertyList(from: antwort, format: nil) as? [String: Any] ?? [:]
    }
}

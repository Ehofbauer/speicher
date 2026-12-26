import CryptoKit
import Foundation
import Network
import UIKit

/// Ein kleiner Webserver am iPhone. Der Mac-Helfer holt sich die Dateien damit übers Kabel, ein Browser übers WLAN.
/// Er läuft nur, solange die Seite „Auf den Computer“ offen ist, und gibt nur die ausgewählten Dateien her.
final class Dienst: @unchecked Sendable {
    static let port: UInt16 = 51877

    struct Angebot {
        let stueck: String
        let ordner: String
        let teil: Teil
    }

    enum Ereignis {
        case verbunden(kabel: Bool)
        case menge(String, Int64)
        case zurueck(String, Int64)
        case fertig(String, geprueft: Bool)
        case gescheitert(String, String)
        case fehlt(String)
        case ende(da: Int, soll: Int)
        case gesperrt
    }

    private enum Stand: Int { case offen, geladen, geprueft }

    let code = String(format: "%04d", Int.random(in: 0...9999))
    private let angebote: [Angebot]
    private let namen: [String]
    private let melden: (Ereignis) -> Void
    private let bild: (String, CGFloat) async -> Data?
    private let netz = DispatchQueue(label: "umzug.netz")
    private let schloss = NSLock()
    private var horcher: NWListener?
    private var verbindungen: [ObjectIdentifier: NWConnection] = [:]
    private var staende: [Stand]
    private var summen: [Int: String] = [:]
    private var ohneLaenge: Set<Int> = []
    private var falsch = 0
    private var zu = false

    init(_ angebote: [Angebot], bild: @escaping (String, CGFloat) async -> Data?, melden: @escaping (Ereignis) -> Void) {
        self.angebote = angebote
        self.melden = melden
        self.bild = bild
        staende = Array(repeating: .offen, count: angebote.count)
        // Gleiche Namen im selben Ordner bekommen eine Nummer.
        var vergeben: Set<String> = []
        namen = angebote.map { a in
            let stamm = (a.teil.name as NSString).deletingPathExtension
            let endung = (a.teil.name as NSString).pathExtension
            var name = a.teil.name
            var n = 2
            while !vergeben.insert((a.ordner + "/" + name).lowercased()).inserted {
                name = endung.isEmpty ? "\(stamm) \(n)" : "\(stamm) \(n).\(endung)"
                n += 1
            }
            return name
        }
    }

    func starten() throws {
        try horchen(versuch: 0)
    }

    /// iOS schließt den Anschluss manchmal, etwa wenn man kurz die App wechselt. Dann geht er von selbst wieder auf.
    private func horchen(versuch: Int) throws {
        let art = NWParameters.tcp
        art.allowLocalEndpointReuse = true
        let horcher = try NWListener(using: art, on: NWEndpoint.Port(rawValue: Self.port)!)
        horcher.newConnectionHandler = { [weak self] in self?.annehmen($0) }
        horcher.stateUpdateHandler = { [weak self, weak horcher] stand in
            guard case .failed = stand, let self else { return }
            horcher?.cancel()
            netz.asyncAfter(deadline: .now() + min(3, 0.4 * Double(versuch + 1))) {
                guard !self.istZu else { return }
                try? self.horchen(versuch: versuch + 1)
            }
        }
        horcher.start(queue: netz)
        self.horcher = horcher
    }

    func beenden() {
        let offen = schloss.withLock { () -> [NWConnection] in
            zu = true
            defer { verbindungen = [:] }
            return Array(verbindungen.values)
        }
        horcher?.cancel()
        offen.forEach { $0.cancel() }
    }

    private var istZu: Bool { schloss.withLock { zu } }

    // MARK: Anfragen

    private func annehmen(_ v: NWConnection) {
        schloss.withLock { verbindungen[ObjectIdentifier(v)] = v }
        v.stateUpdateHandler = { [weak self, weak v] stand in
            guard let v else { return }
            switch stand {
            case .cancelled: _ = self?.schloss.withLock { self?.verbindungen.removeValue(forKey: ObjectIdentifier(v)) }
            case .failed: v.cancel()
            default: break
            }
        }
        v.start(queue: netz)
        kopfLesen(v, Data())
    }

    private func kopfLesen(_ v: NWConnection, _ bisher: Data) {
        v.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] neu, _, ende, fehler in
            guard let self else { return v.cancel() }
            let alles = bisher + (neu ?? Data())
            if let schluss = alles.range(of: Data("\r\n\r\n".utf8)) {
                beantworten(v, String(decoding: alles[..<schluss.lowerBound], as: UTF8.self))
            } else if ende || fehler != nil || alles.count > 32_768 {
                v.cancel()
            } else { kopfLesen(v, alles) }
        }
    }

    private static func istKabel(_ v: NWConnection) -> Bool {
        guard case .hostPort(let host, _) = v.currentPath?.remoteEndpoint ?? v.endpoint else { return false }
        switch host {
        case .ipv4(let a): return a.isLoopback
        case .ipv6(let a): return a.isLoopback || a.asIPv4?.isLoopback == true
        default: return false
        }
    }

    private func beantworten(_ v: NWConnection, _ kopf: String) {
        let zeile = kopf.split(separator: "\r\n", maxSplits: 1).first?.split(separator: " ") ?? []
        guard zeile.count >= 2 else { return antwort(v, 400, "Unverständlich") }
        let verb = String(zeile[0])
        let weg = String(zeile[1]).split(separator: "?")[0].split(separator: "/").map(String.init)
        let kabel = Self.istKabel(v)

        // Übers Kabel darf der Helfer den Code abholen, dafür muss man das iPhone in der Hand haben.
        if weg == ["hallo"], kabel {
            return json(v, ["app": "Umzug", "geraet": UIDevice.current.model, "code": code, "dateien": angebote.count])
        }
        if weg.isEmpty || weg[0] == "favicon.ico" { return antwort(v, 404, "Bitte die ganze Adresse vom iPhone abtippen, mit den vier Ziffern am Ende.") }
        guard weg[0] == code else {
            let zuViele = schloss.withLock { () -> Bool in falsch += 1; return falsch == 15 }
            if zuViele { melden(.gesperrt) }
            return antwort(v, 403, "Der Code stimmt nicht. Schau noch einmal am iPhone nach.")
        }
        melden(.verbunden(kabel: kabel))
        switch (verb, weg.count > 1 ? weg[1] : "", weg.count > 2 ? Int(weg[2]) : nil) {
        case ("GET", "", _):
            let seite = Bundle.main.url(forResource: "seite", withExtension: "html").flatMap { try? Data(contentsOf: $0) } ?? Data()
            senden(v, 200, "text/html; charset=utf-8", seite)
        case ("GET", "liste", _):
            let staende: [Stand] = schloss.withLock { self.staende }
            json(v, ["dateien": angebote.enumerated().map { i, a in
                ["n": i, "name": namen[i], "ordner": a.ordner, "bytes": a.teil.bytes ?? 0, "zeit": a.teil.datum.timeIntervalSince1970, "stand": staende[i].rawValue] as [String: Any]
            }])
        case ("GET", "datei", let n?) where angebote.indices.contains(n):
            ausliefern(v, n)
        case ("GET", "bild", let n?) where angebote.indices.contains(n):
            let kante = CGFloat(min(1600, max(60, weg.count > 3 ? Int(weg[3]) ?? 200 : 200)))
            Task.detached(priority: .utility) { [self] in
                if let daten = await bild(angebote[n].stueck, kante) { senden(v, 200, "image/jpeg", daten) } else { antwort(v, 404, "Kein Bild") }
            }
        case ("POST", "da", let n?) where angebote.indices.contains(n) && weg.count > 3:
            let stimmt = schloss.withLock { summen[n] == weg[3].lowercased() }
            guard stimmt else { return antwort(v, 409, "Prüfsumme stimmt nicht") }
            setzen(n, .geprueft)
            antwort(v, 200, "ok")
        case ("POST", "weg", let n?) where angebote.indices.contains(n):
            // Bei der Endkontrolle am Computer nicht mehr gefunden: wieder anbieten.
            schloss.withLock { staende[n] = .offen }
            melden(.fehlt(angebote[n].stueck))
            antwort(v, 200, "ok")
        case ("POST", "ende", let da?) where weg.count > 3 && Int(weg[3]) != nil:
            melden(.ende(da: da, soll: Int(weg[3])!))
            antwort(v, 200, "ok")
        case ("POST", "fehler", let n?) where angebote.indices.contains(n):
            let text = weg.count > 3 ? weg[3].removingPercentEncoding ?? "" : ""
            melden(.gescheitert(angebote[n].stueck, text.isEmpty ? "Am Computer ist etwas schiefgegangen." : String(text.prefix(200))))
            antwort(v, 200, "ok")
        default:
            antwort(v, 404, "Gibt es nicht")
        }
    }

    private func setzen(_ n: Int, _ neu: Stand) {
        let erstes = schloss.withLock { () -> Bool in
            defer { if neu.rawValue > staende[n].rawValue { staende[n] = neu } }
            return staende[n] == .offen
        }
        if erstes { melden(.fertig(angebote[n].stueck, geprueft: neu == .geprueft)) }
    }

    // MARK: Datei ausliefern

    private func ausliefern(_ v: NWConnection, _ n: Int) {
        let angebot = angebote[n]
        let vomHelfer = Self.istKabel(v)
        let laenge = schloss.withLock { ohneLaenge.contains(n) } ? nil : angebot.teil.bytes
        let name = namen[n].addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: ".-_"))) ?? "datei"
        var kopf = "HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nCache-Control: no-store\r\nConnection: close\r\n"
        kopf += "Content-Disposition: attachment; filename*=UTF-8''\(name)\r\n"
        kopf += laenge.map { "Content-Length: \($0)\r\n\r\n" } ?? "Transfer-Encoding: chunked\r\n\r\n"

        Task.detached(priority: .userInitiated) { [self] in
            var summe = SHA256()
            var geschickt: Int64 = 0
            var gemeldet: Int64 = 0
            var puffer = Data()
            let bremse = UserDefaults.standard.integer(forKey: "langsam")
            func raus() throws {
                guard !puffer.isEmpty else { return }
                if istZu { throw CancellationError() }
                if bremse > 0 { usleep(UInt32(bremse) * 1000) }
                try warten(v, laenge == nil ? Data("\(String(puffer.count, radix: 16))\r\n".utf8) + puffer + Data("\r\n".utf8) : puffer)
                geschickt += Int64(puffer.count)
                puffer.removeAll(keepingCapacity: true)
                if geschickt - gemeldet >= 4_000_000 {
                    melden(.menge(angebot.stueck, geschickt - gemeldet))
                    gemeldet = geschickt
                }
            }
            do {
                try await imHintergrund { try self.warten(v, Data(kopf.utf8)) }
                try await angebot.teil.lesen { stueck in
                    summe.update(data: stueck)
                    puffer.append(stueck)
                    if puffer.count >= 1 << 20 { try raus() }
                }
                try raus()
                if let laenge, laenge != geschickt {
                    // Die gemeldete Größe war falsch. Beim nächsten Versuch ohne Längenangabe.
                    schloss.withLock { _ = ohneLaenge.insert(n) }
                    throw UmzugFehler("Größe stimmt nicht")
                }
                let hex = summe.finalize().map { String(format: "%02x", $0) }.joined()
                schloss.withLock { summen[n] = hex }
                melden(.menge(angebot.stueck, geschickt - gemeldet))
                gemeldet = geschickt
                if laenge == nil { try warten(v, Data("0\r\n\r\n".utf8)) }
                v.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { fehler in
                    // Der Browser kann nicht zurückmelden. Hat er alles abgenommen, gilt es als geladen.
                    if fehler == nil, !vomHelfer { self.setzen(n, .geladen) }
                    self.netz.asyncAfter(deadline: .now() + 5) { v.cancel() }
                })
            } catch {
                melden(.zurueck(angebot.stueck, gemeldet))
                v.cancel()
            }
        }
    }

    /// Schickt ein Paket und wartet, bis es angenommen ist. So staut sich nichts im Arbeitsspeicher.
    private func warten(_ v: NWConnection, _ daten: Data) throws {
        let ampel = DispatchSemaphore(value: 0)
        let ergebnis = Schachtel()
        v.send(content: daten, completion: .contentProcessed { ergebnis.fehler = $0; ampel.signal() })
        guard ampel.wait(timeout: .now() + 90) == .success else { throw UmzugFehler("Der Computer antwortet nicht mehr.") }
        if let fehler = ergebnis.fehler { throw fehler }
    }

    private final class Schachtel: @unchecked Sendable { var fehler: NWError? }

    private func json(_ v: NWConnection, _ inhalt: [String: Any]) {
        senden(v, 200, "application/json", (try? JSONSerialization.data(withJSONObject: inhalt)) ?? Data())
    }

    private func antwort(_ v: NWConnection, _ nummer: Int, _ text: String) {
        senden(v, nummer, "text/plain; charset=utf-8", Data(text.utf8))
    }

    private func senden(_ v: NWConnection, _ nummer: Int, _ art: String, _ inhalt: Data) {
        let kopf = "HTTP/1.1 \(nummer) \(nummer == 200 ? "OK" : "Fehler")\r\nContent-Type: \(art)\r\nContent-Length: \(inhalt.count)\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
        v.send(content: Data(kopf.utf8) + inhalt, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
            self.netz.asyncAfter(deadline: .now() + 2) { v.cancel() }
        })
    }
}

enum Netz {
    /// Die Adresse im WLAN.
    static func adresse() -> String? {
        var liste: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&liste) == 0 else { return nil }
        defer { freeifaddrs(liste) }
        var gefunden: [String: String] = [:]
        var zeiger = liste
        while let p = zeiger {
            defer { zeiger = p.pointee.ifa_next }
            guard let ort = p.pointee.ifa_addr, ort.pointee.sa_family == UInt8(AF_INET) else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(ort, socklen_t(ort.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            gefunden[String(cString: p.pointee.ifa_name)] = String(cString: text)
        }
        // en0 ist das WLAN, bridge100 der eigene Hotspot.
        return gefunden["en0"] ?? gefunden["bridge100"]
    }
}

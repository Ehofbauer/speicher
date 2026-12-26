import CryptoKit
import Foundation

struct Angebot: Decodable, Identifiable {
    let n: Int
    let name: String
    let ordner: String
    let bytes: Int64
    let zeit: Double
    let stand: Int
    var id: Int { n }
}

/// Holt Dateien vom iPhone, prüft sie und meldet dem iPhone die Prüfsumme zurück.
struct Empfang {
    /// Alles landet in diesem einen Ordner, nur unbearbeitete Originale bekommen einen Unterordner.
    static let ordner = "Vom iPhone"

    let leitung: () throws -> Leitung
    let code: String

    struct Hallo: Decodable { let app: String; let code: String; let dateien: Int }
    private struct Liste: Decodable { let dateien: [Angebot] }

    static func anklopfen(_ leitung: @escaping () throws -> Leitung) throws -> Empfang {
        let hallo = try JSONDecoder().decode(Hallo.self, from: text(try leitung(), "GET", "/hallo"))
        guard hallo.app == "Umzug" else { throw Fehler("Am iPhone antwortet eine andere App.") }
        return Empfang(leitung: leitung, code: hallo.code)
    }

    func liste() throws -> [Angebot] {
        try JSONDecoder().decode(Liste.self, from: Self.text(try leitung(), "GET", "/\(code)/liste")).dateien
    }

    private static func anfrage(_ l: Leitung, _ verb: String, _ weg: String) throws -> [String: String] {
        try l.schreiben(Data("\(verb) \(weg) HTTP/1.1\r\nHost: iphone\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".utf8))
        let status = try l.zeile().split(separator: " ")
        var kopf: [String: String] = [:]
        while true {
            let z = try l.zeile()
            if z.isEmpty { break }
            let teile = z.split(separator: ":", maxSplits: 1)
            if teile.count == 2 { kopf[teile[0].lowercased()] = teile[1].trimmingCharacters(in: .whitespaces) }
        }
        guard status.count > 1, status[1] == "200" else { throw Fehler("Das iPhone hat abgelehnt (\(status.dropFirst().first ?? "?")).") }
        return kopf
    }

    private static func text(_ l: Leitung, _ verb: String, _ weg: String) throws -> Data {
        l.zeitlimit(10)
        let kopf = try anfrage(l, verb, weg)
        return try l.genau(Int(kopf["content-length"] ?? "0") ?? 0)
    }

    /// Lädt eine Datei. Erst wenn die Kopie auf der Platte stimmt, bekommt sie ihren Namen.
    func holen(_ a: Angebot, nach wurzel: URL, abgebrochen: () -> Bool, fortschritt: (Int) -> Void) throws -> URL {
        var ordner = wurzel.appendingPathComponent(Self.ordner, isDirectory: true)
        if !a.ordner.isEmpty { ordner.appendPathComponent(a.ordner.replacingOccurrences(of: "/", with: "-"), isDirectory: true) }
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        let halb = ordner.appendingPathComponent(".\(UUID().uuidString).umzug")
        do {
            let l = try leitung()
            let kopf = try Self.anfrage(l, "GET", "/\(code)/datei/\(a.n)")
            FileManager.default.createFile(atPath: halb.path, contents: nil)
            let datei = try FileHandle(forWritingTo: halb)
            defer { try? datei.close() }
            func nimm(_ d: Data) throws {
                if abgebrochen() { throw CancellationError() }
                try datei.write(contentsOf: d)
                fortschritt(d.count)
            }
            if kopf["transfer-encoding"] == "chunked" {
                while true {
                    guard var offen = Int(try l.zeile(), radix: 16) else { throw Fehler("Unverständliche Antwort vom iPhone.") }
                    if offen == 0 { break }
                    while offen > 0 {
                        let d = try l.lesen(min(offen, 1 << 20))
                        guard !d.isEmpty else { throw Fehler("Die Verbindung zum iPhone ist abgerissen.") }
                        try nimm(d)
                        offen -= d.count
                    }
                    _ = try l.zeile()
                }
            } else {
                var offen = Int64(kopf["content-length"] ?? "") ?? -1
                while offen > 0 {
                    let d = try l.lesen(Int(min(offen, 1 << 20)))
                    guard !d.isEmpty else { throw Fehler("Die Verbindung zum iPhone ist abgerissen.") }
                    try nimm(d)
                    offen -= Int64(d.count)
                }
            }
            try datei.synchronize()

            let summe = try Self.pruefsumme(halb, abgebrochen)
            let fertig = Self.freierName(a.name, in: ordner)
            try FileManager.default.moveItem(at: halb, to: fertig)
            do {
                // Das iPhone vergleicht mit dem Original und gibt nur bei Gleichheit sein Okay.
                _ = try Self.text(try leitung(), "POST", "/\(code)/da/\(a.n)/\(summe)")
            } catch {
                try? FileManager.default.removeItem(at: fertig)
                throw error
            }
            let zeit = Date(timeIntervalSince1970: a.zeit)
            try? FileManager.default.setAttributes([.creationDate: zeit, .modificationDate: zeit], ofItemAtPath: fertig.path)
            return fertig
        } catch {
            try? FileManager.default.removeItem(at: halb)
            let ns = error as NSError
            if ns.domain == NSCocoaErrorDomain, ns.code == NSFileWriteOutOfSpaceError { throw Fehler("Hier ist kein Platz mehr frei.") }
            throw error
        }
    }

    /// Standbild als JPEG. Nil, wenn es keines gibt.
    func bild(_ a: Angebot, kante: Int) -> Data? {
        guard let l = try? leitung() else { return nil }
        return try? Self.text(l, "GET", "/\(code)/bild/\(a.n)/\(kante)")
    }

    static func laenge(_ url: URL) -> Int64? {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value
    }

    /// Geht am Schluss alle geholten Dateien noch einmal durch und sagt dem iPhone, was fehlt. Nur was da ist, darf dort gelöscht werden.
    func endkontrolle(_ alle: [Angebot], _ orte: [Int: URL], _ laengen: [Int: Int64]) throws -> [Angebot] {
        let fehlt = alle.filter { a in orte[a.n].map { Self.laenge($0) != laengen[a.n] } ?? false }
        for a in fehlt { _ = try Self.text(try leitung(), "POST", "/\(code)/weg/\(a.n)") }
        _ = try Self.text(try leitung(), "POST", "/\(code)/ende/\(alle.count - fehlt.count)/\(alle.count)")
        return fehlt
    }

    func fehlerMelden(_ a: Angebot, _ text: String) {
        let sauber = text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        if let l = try? leitung() { _ = try? Self.text(l, "POST", "/\(code)/fehler/\(a.n)/\(sauber)") }
    }

    static func pruefsumme(_ url: URL, _ abgebrochen: () -> Bool = { false }) throws -> String {
        let datei = try FileHandle(forReadingFrom: url)
        defer { try? datei.close() }
        _ = fcntl(datei.fileDescriptor, F_NOCACHE, 1)
        var summe = SHA256()
        while true {
            if abgebrochen() { throw CancellationError() }
            let weiter = try autoreleasepool { () -> Bool in
                guard let d = try datei.read(upToCount: 1 << 20), !d.isEmpty else { return false }
                summe.update(data: d)
                return true
            }
            if !weiter { break }
        }
        return summe.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func freierName(_ name: String, in ordner: URL) -> URL {
        // Der Name kommt von außen, also darf er nie aus dem Ordner hinausführen.
        let sicher = name.replacingOccurrences(of: "/", with: "-")
        let stamm = (sicher as NSString).deletingPathExtension
        let endung = (sicher as NSString).pathExtension
        var versuch = ordner.appendingPathComponent(sicher)
        var n = 2
        while FileManager.default.fileExists(atPath: versuch.path) {
            versuch = ordner.appendingPathComponent(endung.isEmpty ? "\(stamm) \(n)" : "\(stamm) \(n).\(endung)")
            n += 1
        }
        return versuch
    }
}

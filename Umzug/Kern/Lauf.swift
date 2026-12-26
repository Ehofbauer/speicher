import Foundation
import Observation
import UIKit

/// Ein Umzug von Anfang bis Ende: Ziel wählen, übertragen, prüfen, am iPhone löschen.
@MainActor @Observable
final class Lauf {
    enum Schritt { case ziel, stick, computer, ergebnis, geschafft }
    enum Stand: Equatable { case wartet, laeuft, geladen, drueben, fehler(String) }

    let stuecke: [Stueck]
    private let lager: Lager
    var schritt = Schritt.ziel
    private(set) var stand: [String: Stand] = [:]
    private(set) var kopiert: Int64 = 0
    private(set) var zielname = ""
    private let kennung = UUID()
    /// Ergebnis der letzten Kontrolle, wenn alles übertragen ist.
    private(set) var endkontrolle: (da: Int, soll: Int)?
    /// Wie viele Dateien ein Stück im Hauptordner und bei den Originalen ergibt.
    private var zahlen: [String: (haupt: Int, originale: Int)] = [:]
    @ObservationIgnored private var mengen: [String: Int64] = [:]
    var mitOriginalen = UserDefaults.standard.object(forKey: "originaleMit") as? Bool ?? true {
        didSet { UserDefaults.standard.set(mitOriginalen, forKey: "originaleMit") }
    }
    private(set) var befreit: Int64 = 0
    private(set) var uebrig = 0
    private(set) var loescht = false
    private(set) var verbindung: Verbindung?
    private(set) var adresse: String?
    var hinweis: String?

    enum Verbindung { case kabel, wlan }

    @ObservationIgnored private var auftrag: Task<Void, Never>?
    @ObservationIgnored private let stopp = Schalter()
    @ObservationIgnored private var dienst: Dienst?
    @ObservationIgnored private var teileOffen: [String: Int] = [:]
    @ObservationIgnored private var hintergrund = UIBackgroundTaskIdentifier.invalid

    init(_ stuecke: [Stueck], _ lager: Lager) {
        self.stuecke = stuecke
        self.lager = lager
        for s in stuecke { stand[s.id] = .wartet }
    }

    var bytes: Int64 { stuecke.reduce(0) { $0 + $1.bytes } }
    var anteil: Double { bytes > 0 ? min(1, Double(kopiert) / Double(bytes)) : 0 }
    var bearbeitete: Int { stuecke.filter(\.bearbeitet).count }
    /// So viele Dateien müssen drüben liegen. Damit kann man selbst nachzählen.
    var dateienDrueben: (haupt: Int, originale: Int) {
        drueben.reduce((0, 0)) { ($0.0 + (zahlen[$1.id]?.haupt ?? 1), $0.1 + (zahlen[$1.id]?.originale ?? 0)) }
    }
    var drueben: [Stueck] { stuecke.filter { stand[$0.id] == .drueben } }
    /// Im Browser geladen, aber ohne Prüfsumme.
    var geladen: [Stueck] { stuecke.filter { stand[$0.id] == .geladen } }
    var fehler: [(Stueck, String)] {
        stuecke.compactMap { s in if case .fehler(let text) = stand[s.id] { (s, text) } else { nil } }
    }

    private func teile(_ s: Stueck) throws -> [Teil] {
        let teile: [Teil] = switch s.ort {
        case .mediathek: try Mediathek.teile(s, mitOriginalen: mitOriginalen)
        case .datei(let url): [Ordnerlager.teil(s, url)]
        case .beispiel: [Beispiel.teil(s)]
        }
        zahlen[s.id] = (teile.filter { !$0.istOriginal }.count, teile.filter(\.istOriginal).count)
        return teile
    }

    private func wachBleiben(_ an: Bool) {
        UIApplication.shared.isIdleTimerDisabled = an
        if an, hintergrund == .invalid {
            hintergrund = UIApplication.shared.beginBackgroundTask { [weak self] in
                Task { @MainActor in self?.hintergrundEnde() }
            }
        } else if !an { hintergrundEnde() }
    }

    private func hintergrundEnde() {
        guard hintergrund != .invalid else { return }
        UIApplication.shared.endBackgroundTask(hintergrund)
        hintergrund = .invalid
    }

    // MARK: USB-Stick

    func aufStick(_ url: URL) {
        let zugriff = url.startAccessingSecurityScopedResource()
        do {
            let ziel = try Ziel.pruefen(url, fuer: stuecke)
            aufStick(ziel) { if zugriff { url.stopAccessingSecurityScopedResource() } }
        } catch {
            if zugriff { url.stopAccessingSecurityScopedResource() }
            hinweis = error.localizedDescription
        }
    }

    private func aufStick(_ ziel: Ziel, danach: @escaping () -> Void) {
        zielname = ziel.name
        schritt = .stick
        stopp.aus()
        wachBleiben(true)
        let stopp = stopp
        auftrag = Task {
            await Task.detached { ziel.resteEntfernen() }.value
            var kopien: [Ziel.Kopie] = []
            endkontrolle = nil
            for s in stuecke where stand[s.id] != .drueben {
                if stopp.istAn { break }
                stand[s.id] = .laeuft
                let vorher = kopiert
                let zaehler = Zaehler { neu in Task { @MainActor in if self.stand[s.id] == .laeuft { self.kopiert = min(vorher + neu, vorher + s.bytes) } } }
                defer { zaehler.schluss() }
                do {
                    var neue: [Ziel.Kopie] = []
                    for teil in try teile(s) {
                        let ort = try await Task.detached(priority: .userInitiated) {
                            try await ziel.kopieren(teil, abgebrochen: { stopp.istAn }) { zaehler.dazu($0) }
                        }.value
                        neue.append(.init(stueck: s.id, ort: ort, bytes: Ziel.laenge(ort) ?? -1))
                    }
                    kopien += neue
                    kopiert = vorher + s.bytes
                    stand[s.id] = .drueben
                    lager.merken(s, ziel: "\(ziel.name), \(Zielordner.haupt)", umzug: kennung, computer: false)
                } catch is CancellationError {
                    kopiert = vorher
                    stand[s.id] = .fehler("Abgebrochen")
                } catch {
                    kopiert = vorher
                    stand[s.id] = .fehler(error.localizedDescription)
                    // Stick weg oder voll: der Rest würde genauso scheitern.
                    if !FileManager.default.isWritableFile(atPath: ziel.wurzel.path) { break }
                }
            }
            for s in stuecke where stand[s.id] == .wartet { stand[s.id] = .fehler("Nicht mehr drangekommen") }
            let alle = kopien
            if !alle.isEmpty, let fehlt = await Task.detached(operation: { ziel.endkontrolle(alle) }).value {
                for id in Set(fehlt.map(\.stueck)) { nichtGefunden(id) }
                endkontrolle = (alle.count - fehlt.count, alle.count)
            }
            danach()
            wachBleiben(false)
            schritt = .ergebnis
        }
    }

    private func nichtGefunden(_ id: String) {
        stand[id] = .fehler("Bei der Endkontrolle nicht gefunden. Das Original bleibt am iPhone.")
        mengen[id] = 0
        lager.vergessen(id)
    }

    func abbrechen() {
        stopp.an()
        if schritt == .computer { computerBeenden(); schritt = drueben.isEmpty && geladen.isEmpty ? .ziel : .ergebnis }
    }

    /// Noch einmal für alles, was nicht geklappt hat.
    func nochEinmal() {
        for s in stuecke where stand[s.id] != .drueben { stand[s.id] = .wartet }
        mengen = Dictionary(uniqueKeysWithValues: drueben.map { ($0.id, $0.bytes) })
        kopiert = drueben.reduce(0) { $0 + $1.bytes }
        schritt = .ziel
    }

    // MARK: Computer

    func anComputer() {
        do {
            var angebote: [Dienst.Angebot] = []
            for s in stuecke where stand[s.id] != .drueben {
                let teile = try teile(s)
                teileOffen[s.id] = teile.count
                for t in teile { angebote.append(.init(stueck: s.id, ordner: t.istOriginal ? Zielordner.originale : "", teil: t)) }
            }
            // Über die Hauptschlange, damit die Reihenfolge stimmt.
            let nachId = Dictionary(uniqueKeysWithValues: stuecke.map { ($0.id, $0) })
            let dienst = Dienst(angebote, bild: { id, kante in
                guard let s = nachId[id] else { return nil }
                return await Lager.vorschaubild(s, kante: kante)
            }) { [weak self] ereignis in
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.verarbeiten(ereignis) } }
            }
            try dienst.starten()
            self.dienst = dienst
            adresse = Netz.adresse().map { "http://\($0):\(Dienst.port)/\(dienst.code)" }
            zielname = "Computer"
            endkontrolle = nil
            schritt = .computer
            wachBleiben(true)
        } catch { hinweis = "Die Verbindung lässt sich gerade nicht öffnen: \(error.localizedDescription)" }
    }

    private func computerBeenden() {
        dienst?.beenden()
        dienst = nil
        verbindung = nil
        wachBleiben(false)
    }

    /// Was nicht mitkommt (Standbilder, abgewählte Originale), zählt mit dem fertigen Stück als erledigt.
    private func zusammenzaehlen() {
        kopiert = min(bytes, stuecke.reduce(0) { $0 + min($1.bytes, max(0, mengen[$1.id] ?? 0)) })
    }

    private func verarbeiten(_ ereignis: Dienst.Ereignis) {
        guard schritt == .computer else { return }
        switch ereignis {
        case .verbunden(let kabel):
            // Wer schon übers Kabel lädt, bleibt beim Kabel.
            if kabel || verbindung == nil { verbindung = kabel ? .kabel : .wlan }
        case .menge(let id, let neu):
            if stand[id] == .wartet { stand[id] = .laeuft }
            if case .fehler = stand[id] { stand[id] = .laeuft }
            mengen[id, default: 0] += neu
            zusammenzaehlen()
        case .zurueck(let id, let menge):
            mengen[id, default: 0] -= menge
            zusammenzaehlen()
            if stand[id] == .laeuft { stand[id] = .wartet }
        case .fertig(let id, let geprueft):
            guard stand[id] != .drueben, stand[id] != .geladen else { break }
            teileOffen[id, default: 1] -= 1
            if teileOffen[id, default: 0] <= 0, let s = stuecke.first(where: { $0.id == id }) {
                stand[id] = geprueft ? .drueben : .geladen
                mengen[id] = s.bytes
                zusammenzaehlen()
                if geprueft { lager.merken(s, ziel: "Computer, \(Zielordner.haupt)", umzug: kennung, computer: true) }
            }
        case .gescheitert(let id, let text):
            stand[id] = .fehler(text)
        case .fehlt(let id):
            nichtGefunden(id)
            teileOffen[id] = max(0, teileOffen[id] ?? 0) + 1
        case .ende(let da, let soll):
            endkontrolle = (da, soll)
        case .gesperrt:
            hinweis = "Zu viele falsche Codes. Die Verbindung wurde zur Sicherheit geschlossen."
            abbrechen()
        }
        let offen = stuecke.contains { stand[$0.id] == .wartet || stand[$0.id] == .laeuft }
        if !offen, fehler.isEmpty, schritt == .computer {
            Task {
                // Kurz offen lassen, damit der Computer seine Endkontrolle noch melden kann.
                for _ in 0..<(verbindung == .kabel ? 60 : 1) where endkontrolle == nil { try? await Task.sleep(for: .seconds(0.25)) }
                try? await Task.sleep(for: .seconds(1))
                guard schritt == .computer, fehler.isEmpty, !stuecke.contains(where: { stand[$0.id] == .wartet || stand[$0.id] == .laeuft }) else { return }
                computerBeenden()
                schritt = .ergebnis
            }
        }
    }

    /// Der Benutzer hat im Browser-Fall selbst nachgeschaut.
    func geladenBestaetigen() {
        for s in geladen {
            stand[s.id] = .drueben
            lager.merken(s, ziel: "Computer, Downloads", umzug: kennung, computer: true)
        }
    }

    // MARK: Löschen

    func amIPhoneLoeschen() async {
        guard !loescht else { return }
        loescht = true
        defer { loescht = false }
        let dran = drueben
        do {
            let weg = try await lager.loeschen(dran)
            befreit = dran.filter { weg.contains($0.id) }.reduce(0) { $0 + $1.bytes }
            uebrig = dran.count - weg.count
            schritt = .geschafft
        } catch {
            hinweis = "Es wurde nichts gelöscht. Die Kopien sind drüben, das Löschen kannst du jederzeit auf der Startseite nachholen."
        }
    }

    func schliessen() {
        stopp.an()
        computerBeenden()
    }

    #if DEBUG
    /// Für Fotos: springt direkt in einen Zustand.
    func zeigen(_ bild: String) {
        zielname = "SANDISK"
        switch bild {
        case "laeuft":
            for (i, s) in stuecke.enumerated() { stand[s.id] = i < 1 ? .drueben : i == 1 ? .laeuft : .wartet }
            kopiert = Int64(Double(bytes) * 0.62)
            schritt = .stick
        case "computer":
            adresse = "http://192.168.0.24:\(Dienst.port)/4821"
            schritt = .computer
        case "ergebnis", "teils":
            for (i, s) in stuecke.enumerated() { stand[s.id] = bild == "teils" && i == 1 ? .fehler("Der Stick ist voll.") : .drueben }
            endkontrolle = (4, 4)
            schritt = .ergebnis
        case "geschafft":
            befreit = bytes
            schritt = .geschafft
        default: break
        }
    }
    #endif
}

/// Abbruch, den auch Hintergrund-Threads sofort sehen.
final class Schalter: @unchecked Sendable {
    private let schloss = NSLock()
    private var wert = false
    var istAn: Bool { schloss.withLock { wert } }
    func an() { schloss.withLock { wert = true } }
    func aus() { schloss.withLock { wert = false } }
}

/// Zählt mit und meldet höchstens zehnmal pro Sekunde.
final class Zaehler: @unchecked Sendable {
    private let schloss = NSLock()
    private var summe: Int64 = 0
    private var zuletzt = Date.distantPast
    private var zu = false
    private let melden: (Int64) -> Void
    init(_ melden: @escaping (Int64) -> Void) { self.melden = melden }

    func dazu(_ n: Int) {
        let jetzt: Int64? = schloss.withLock {
            summe += Int64(n)
            guard !zu, zuletzt.timeIntervalSinceNow < -0.1 else { return nil }
            zuletzt = .now
            return summe
        }
        if let jetzt { melden(jetzt) }
    }

    func schluss() { schloss.withLock { zu = true } }
}

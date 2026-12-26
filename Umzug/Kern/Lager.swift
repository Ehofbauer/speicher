import Foundation
import Observation
import Photos

/// Der gemeinsame Stand der App: was da ist, was ausgewählt ist, wie viel Platz frei ist.
@MainActor @Observable
final class Lager {
    private(set) var zugriff = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    private(set) var alle: [Stueck] = []
    private(set) var summen: [Art: Int64] = [:]
    private(set) var anzahlen: [Art: Int] = [:]
    private(set) var gesamt: Int64 = 1
    private(set) var frei: Int64 = 0
    private(set) var sucht = false
    private(set) var geprueft = 0
    private(set) var zuPruefen = 0
    private(set) var nurCloud = 0
    private(set) var ordner: [Ordner] = Ordnerlager.laden()
    private(set) var verlauf: [Eintrag] = Verlaufsdatei.laden()
    var auswahl: Set<String> = [] { didSet { if auswahl.isEmpty { zuWenig = false; vorDemVorschlag = nil } } }
    /// Der Vorschlag hat den Wunsch nicht erreicht.
    private(set) var zuWenig = false
    /// Was ausgewählt war, bevor ein Vorschlag geöffnet wurde. Nil heißt: gerade kein Vorschlag offen.
    @ObservationIgnored private var vorDemVorschlag: Set<String>?

    @ObservationIgnored private var medien: [Stueck] = []
    @ObservationIgnored private var dateien: [Stueck] = []
    @ObservationIgnored private var suche: Task<Void, Never>?
    @ObservationIgnored private var letzteSuche = Date.distantPast
    let istBeispiel = Beispiel.an
    var reihung = Reihung(rawValue: UserDefaults.standard.string(forKey: "reihung") ?? "") ?? .groesse {
        didSet { UserDefaults.standard.set(reihung.rawValue, forKey: "reihung") }
    }

    init() { platzMessen() }

    var gewaehlt: [Stueck] { auswahl.isEmpty ? [] : reihung.sortieren(alle.filter { auswahl.contains($0.id) }) }
    var darfLesen: Bool { zugriff == .authorized || zugriff == .limited }
    var beweglich: Int64 { summen.values.reduce(0, +) }
    /// Schon drüben, aber noch am iPhone.
    var wartend: [Eintrag] {
        let da = Set(alle.map(\.id))
        return verlauf.filter { !$0.geloescht && da.contains($0.stueck) }
    }

    func platzMessen() {
        if istBeispiel { gesamt = 128_000_000_000; frei = Beispiel.frei; return }
        let w = try? URL(filePath: NSHomeDirectory()).resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey])
        gesamt = Int64(max(1, w?.volumeTotalCapacity ?? 1))
        frei = max(w?.volumeAvailableCapacityForImportantUsage ?? 0, 0)
        if frei == 0 { frei = Int64(w?.volumeAvailableCapacity ?? 0) }
    }

    func erlauben() async {
        zugriff = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        suchen()
    }

    /// Beim Zurückkommen in die App: neu messen und höchstens jede Minute neu suchen.
    func aufwachen() {
        zugriff = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        platzMessen()
        if !sucht, letzteSuche.timeIntervalSinceNow < -60 { suchen() }
    }

    func suchen() {
        letzteSuche = .now
        if istBeispiel {
            if medien.isEmpty { medien = Beispiel.stuecke }
            return ordnen()
        }
        suche?.cancel()
        sucht = true
        geprueft = 0
        let listen = ordner
        let darf = darfLesen
        suche = Task {
            let gefunden = await Task.detached(priority: .userInitiated) { Ordnerlager.durchsuchen(listen) }.value
            guard !Task.isCancelled else { return }
            dateien = gefunden
            ordnen()
            if darf {
                let sammler = Sammler()
                await Mediathek.durchsuchen { neu, geprueft, zuPruefen, cloud in
                    let bisher = await sammler.dazu(neu)
                    await MainActor.run {
                        guard !Task.isCancelled else { return }
                        // Beim ersten Mal wächst die Liste mit, später wird sie erst am Ende getauscht.
                        if self.medien.count <= bisher.count || geprueft == zuPruefen { self.medien = bisher }
                        (self.geprueft, self.zuPruefen, self.nurCloud) = (geprueft, zuPruefen, cloud)
                        self.ordnen()
                    }
                }
            }
            guard !Task.isCancelled else { return }
            platzMessen()
            sucht = false
        }
    }

    private func ordnen() {
        alle = (medien + dateien).sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
        summen = [:]
        anzahlen = [:]
        for s in alle {
            summen[s.art, default: 0] += s.bytes
            anzahlen[s.art, default: 0] += 1
        }
        if !sucht || geprueft == zuPruefen { auswahl.formIntersection(alle.map(\.id)) }
    }

    /// Nimmt die größten Stücke, bis genug Platz zusammenkommt. Fotos kommen erst ganz am Schluss dran.
    func vorschlagen(_ wunsch: Int64) {
        var summe: Int64 = 0
        var neu: Set<String> = []
        for s in alle.filter({ $0.art != .foto }) + alle.filter({ $0.art == .foto }) {
            if summe >= wunsch { break }
            neu.insert(s.id)
            summe += s.bytes
        }
        let vorher = vorDemVorschlag ?? auswahl
        auswahl = neu
        vorDemVorschlag = neu.isEmpty ? nil : vorher
        zuWenig = summe < wunsch
    }

    /// Zurück aus einem Vorschlag, ohne ihn zu verwenden: Die Auswahl ist wieder wie vorher.
    func vorschlagVerwerfen() {
        guard let vorher = vorDemVorschlag else { return }
        vorDemVorschlag = nil
        auswahl = vorher
        zuWenig = false
    }

    func umschalten(_ s: Stueck) {
        if auswahl.remove(s.id) == nil { auswahl.insert(s.id) }
    }

    func ordnerDazu(_ url: URL) throws {
        let neu = try Ordnerlager.neu(url)
        ordner.append(neu)
        Ordnerlager.sichern(ordner)
        suchen()
    }

    func ordnerWeg(_ o: Ordner) {
        ordner.removeAll { $0.id == o.id }
        Ordnerlager.sichern(ordner)
        Ordnerlager.schliessen(o.id)
        suchen()
    }

    func merken(_ s: Stueck, ziel: String, umzug: UUID, computer: Bool) {
        verlauf.removeAll { $0.stueck == s.id && !$0.geloescht }
        let neu = Eintrag(stueck: s.id, name: s.name, art: s.art, bytes: s.bytes, datum: s.datum, ziel: ziel, umzug: umzug, computer: computer, dauer: s.dauer)
        verlauf.insert(neu, at: 0)
        Verlaufsdatei.sichern(verlauf)
        Task.detached(priority: .utility) {
            if let bild = await Self.vorschaubild(s, kante: 220) { Verlaufsdatei.bildSichern(neu.id, bild) }
        }
    }

    /// Die Kopie ist doch nicht da: Dann darf das Original auch später nicht zum Löschen angeboten werden.
    func vergessen(_ stueck: String) {
        verlauf.removeAll { $0.stueck == stueck && !$0.geloescht }
        Verlaufsdatei.sichern(verlauf)
    }

    nonisolated static func vorschaubild(_ s: Stueck, kante: CGFloat) async -> Data? {
        switch s.ort {
        case .mediathek: await Mediathek.vorschaubild(s.id, kante: kante)
        case .datei(let url): await Ordnerlager.vorschaubild(url, kante: kante)
        case .beispiel: nil
        }
    }

    func verlaufLeeren() {
        let bleiben = Set(wartend.map(\.id))
        verlauf.removeAll { !bleiben.contains($0.id) }
        Verlaufsdatei.bilderAufraeumen(verlauf)
        Verlaufsdatei.sichern(verlauf)
    }

    /// Löscht am iPhone und gibt die frei gewordenen Bytes zurück. Fragt bei Fotos über iOS nach.
    func loeschen(_ stuecke: [Stueck]) async throws -> Set<String> {
        var weg: Set<String> = []
        let ausMediathek = stuecke.filter { $0.ort == .mediathek }
        var fehler: Error?
        if !ausMediathek.isEmpty {
            do { weg.formUnion(try await Mediathek.loeschen(ausMediathek)) } catch { fehler = error }
        }
        // Wer bei den Fotos „Nicht löschen“ sagt, meint auch die Dateien.
        if fehler == nil {
            let andere = stuecke.filter { $0.ort != .mediathek }
            weg.formUnion(await Task.detached { Ordnerlager.loeschen(andere) }.value)
            for s in andere { if case .beispiel = s.ort { weg.insert(s.id) } }
        }
        medien.removeAll { weg.contains($0.id) }
        dateien.removeAll { weg.contains($0.id) }
        auswahl.subtract(weg)
        for i in verlauf.indices where weg.contains(verlauf[i].stueck) { verlauf[i].geloescht = true }
        Verlaufsdatei.sichern(verlauf)
        ordnen()
        platzMessen()
        if let fehler { throw fehler }
        return weg
    }
}

private actor Sammler {
    private var alles: [Stueck] = []
    func dazu(_ neu: [Stueck]) -> [Stueck] { alles += neu; return alles }
}

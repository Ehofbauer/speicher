import AppKit
import SwiftUI

@main
enum Start {
    static func main() {
        // Für die automatischen Tests: „Umzug --holen <Ordner>“ lädt ohne Fenster.
        if let i = CommandLine.arguments.firstIndex(of: "--holen"), CommandLine.arguments.count > i + 1 {
            exit(ohneFenster(URL(fileURLWithPath: CommandLine.arguments[i + 1])))
        }
        UmzugMacApp.main()
    }

    private static func ohneFenster(_ ziel: URL) -> Int32 {
        do {
            guard let geraet = try Kabel.geraete().first else { print("kein iPhone"); return 2 }
            let empfang = try Empfang.anklopfen {
                guard let l = try Kabel.verbinden(geraet) else { throw Fehler("App wartet nicht") }
                return l
            }
            var ok = true
            let alle = try empfang.liste()
            var orte: [Int: URL] = [:], laengen: [Int: Int64] = [:]
            for a in alle where a.stand != 2 {
                do {
                    let ort = try empfang.holen(a, nach: ziel, abgebrochen: { false }, fortschritt: { _ in })
                    (orte[a.n], laengen[a.n]) = (ort, Empfang.laenge(ort) ?? -1)
                    print("ok", ort.path)
                } catch {
                    print("fehler", a.name, error.localizedDescription)
                    empfang.fehlerMelden(a, error.localizedDescription)
                    ok = false
                }
            }
            if ok { print("fehlt", try empfang.endkontrolle(alle, orte, laengen).count) }
            return ok ? 0 : 1
        } catch { print("fehler", error.localizedDescription); return 1 }
    }
}

struct UmzugMacApp: App {
    @StateObject private var helfer = Helfer()

    var body: some Scene {
        Window("Umzug", id: "umzug") {
            HelferView().environmentObject(helfer).frame(minWidth: 460, minHeight: 600)
        }
        .defaultSize(width: 540, height: 760)
        .windowResizability(.contentMinSize)
    }
}

@MainActor
final class Helfer: ObservableObject {
    enum Lage: Equatable { case keins, appZu, bereit, laedt, fertig }
    enum Stand: Equatable { case offen, laeuft, da, fehler(String) }

    @Published var lage = Lage.keins
    @Published var angebote: [Angebot] = []
    @Published var stand: [Int: Stand] = [:]
    @Published var geladen: Int64 = 0
    @Published var hinweis: String?
    @Published var bilder: [Int: NSImage] = [:]
    @Published var gross: GrossesBild?
    @Published var sticks: [URL] = []
    private var orte: [Int: URL] = [:]
    private var laengen: [Int: Int64] = [:]
    @Published var ziel: URL {
        didSet { UserDefaults.standard.set(ziel.path, forKey: "ziel") }
    }

    private var empfang: Empfang?
    private var wache: Task<Void, Never>?
    private let stopp = Stopp()

    init() {
        let gemerkt = UserDefaults.standard.string(forKey: "ziel").map { URL(fileURLWithPath: $0) }
        let standard = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        ziel = gemerkt.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil } ?? standard
        if let bild = UserDefaults.standard.string(forKey: "bild") { zeigen(bild) } else {
            wache = Task { [weak self] in
                while !Task.isCancelled {
                    await self?.schauen()
                    try? await Task.sleep(nanoseconds: 1_200_000_000)
                }
            }
        }
    }

    var bytes: Int64 { angebote.reduce(0) { $0 + $1.bytes } }
    var offen: [Angebot] { angebote.filter { stand[$0.n] != .da } }
    var fehler: Int { stand.values.filter { if case .fehler = $0 { true } else { false } }.count }

    private func schauen() async {
        guard lage != .laedt else { return }
        sticksSuchen()
        let gefunden = await Task.detached { () -> (Lage, Empfang?, [Angebot]) in
            guard let geraet = try? Kabel.geraete().first else { return (.keins, nil, []) }
            guard let e = try? Empfang.anklopfen({
                guard let l = try Kabel.verbinden(geraet) else { throw Fehler("App wartet nicht") }
                return l
            }), let liste = try? e.liste(), !liste.isEmpty else { return (.appZu, nil, []) }
            return (.bereit, e, liste)
        }.value
        guard lage != .laedt else { return }
        if gefunden.0 == .bereit {
            // Neuer Code heißt: am iPhone wurde neu gestartet.
            if empfang?.code != gefunden.1?.code || lage != .fertig {
                let neu = empfang?.code != gefunden.1?.code
                if neu { stand = [:]; geladen = 0; orte = [:]; bilder = [:] }
                empfang = gefunden.1
                angebote = gefunden.2
                // Was das iPhone schon als angekommen kennt, muss nicht noch einmal kommen.
                if neu { for a in angebote where a.stand == 2 { stand[a.n] = .da; geladen += a.bytes } }
                if neu, let e = gefunden.1 { bilderLaden(e, gefunden.2) }
                lage = .bereit
            }
        } else if lage != .fertig || gefunden.0 == .keins { lage = gefunden.0 }
    }

    struct GrossesBild: Identifiable { let id = UUID(); let name: String; let bild: NSImage }

    /// Holt die kleinen Bilder nacheinander, damit das Kabel frei bleibt.
    private func bilderLaden(_ e: Empfang, _ alle: [Angebot]) {
        Task {
            for a in alle {
                guard empfang?.code == e.code else { return }
                if let d = await Task.detached(operation: { e.bild(a, kante: 160) }).value, let b = NSImage(data: d), empfang?.code == e.code { bilder[a.n] = b }
            }
        }
    }

    /// Schon da: im normalen Programm öffnen. Noch am iPhone: großes Standbild zeigen.
    func anschauen(_ a: Angebot) {
        if let ort = orte[a.n], FileManager.default.fileExists(atPath: ort.path) { NSWorkspace.shared.open(ort); return }
        guard let e = empfang else { return }
        Task {
            if let d = await Task.detached(operation: { e.bild(a, kante: 1400) }).value, let b = NSImage(data: d) { gross = GrossesBild(name: a.name, bild: b) } else {
                hinweis = "Davon gibt es kein Vorschaubild. Nach dem Holen kannst du es mit einem Klick öffnen."
            }
        }
    }

    private func sticksSuchen() {
        let felder: [URLResourceKey] = [.volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsReadOnlyKey, .volumeIsInternalKey]
        let da = (FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: felder, options: [.skipHiddenVolumes]) ?? []).filter {
            guard let w = try? $0.resourceValues(forKeys: Set(felder)) else { return false }
            return w.volumeIsReadOnly != true && w.volumeIsInternal != true && (w.volumeIsEjectable == true || w.volumeIsRemovable == true)
        }
        if da != sticks { sticks = da }
    }

    var ordnerDa: Int { angebote.filter { $0.ordner.isEmpty }.count }
    var originaleDa: Int { angebote.count - ordnerDa }

    func holen() {
        guard let empfang else { return }
        let frei = (try? ziel.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? 0
        let brauche = offen.reduce(0) { $0 + $1.bytes }
        if frei > 0, frei < brauche + 50_000_000 {
            hinweis = "Dort sind nur \(groesse(frei)) frei, gebraucht werden \(groesse(brauche)). Such einen anderen Ordner aus, zum Beispiel auf einer externen Platte."
            return
        }
        lage = .laedt
        stopp.wert = false
        let ziel = ziel
        let stopp = stopp
        let wach = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Holt Dateien vom iPhone")
        Task {
            defer { ProcessInfo.processInfo.endActivity(wach) }
            for a in offen {
                if stopp.wert { break }
                stand[a.n] = .laeuft
                let vorher = geladen
                do {
                    orte[a.n] = try await Task.detached(priority: .userInitiated) {
                        var summe: Int64 = 0
                        var zuletzt = Date.distantPast
                        return try empfang.holen(a, nach: ziel, abgebrochen: { stopp.wert }) { n in
                            summe += Int64(n)
                            if zuletzt.timeIntervalSinceNow < -0.1 {
                                zuletzt = Date()
                                let jetzt = summe
                                Task { @MainActor in if self.stand[a.n] == .laeuft { self.geladen = vorher + jetzt } }
                            }
                        }
                    }.value
                    laengen[a.n] = orte[a.n].flatMap(Empfang.laenge) ?? -1
                    stand[a.n] = .da
                    geladen = vorher + a.bytes
                } catch is CancellationError {
                    stand[a.n] = .offen
                    geladen = vorher
                } catch {
                    stand[a.n] = .fehler(error.localizedDescription)
                    geladen = vorher
                    await Task.detached { empfang.fehlerMelden(a, error.localizedDescription) }.value
                }
            }
            if offen.isEmpty {
                let (alle, wo, wieLang) = (angebote, orte, laengen)
                // Ist das iPhone schon weg, bleibt es bei der Prüfung jeder einzelnen Datei.
                for a in await Task.detached(operation: { (try? empfang.endkontrolle(alle, wo, wieLang)) ?? [] }).value {
                    orte[a.n] = nil
                    geladen -= a.bytes
                    stand[a.n] = .fehler("Bei der Endkontrolle nicht gefunden. Hol sie noch einmal.")
                }
            }
            lage = offen.isEmpty ? .fertig : .bereit
            if lage == .fertig { NSApp.requestUserAttention(.informationalRequest) }
        }
    }

    func abbrechen() { stopp.wert = true }

    func ordnerWaehlen() {
        let feld = NSOpenPanel()
        feld.canChooseDirectories = true
        feld.canChooseFiles = false
        feld.canCreateDirectories = true
        feld.directoryURL = ziel
        feld.prompt = "Hierher"
        if feld.runModal() == .OK, let url = feld.url { ziel = url }
    }

    private func zeigen(_ bild: String) {
        angebote = [("IMG_4127.MOV", "", 4_830), ("IMG_3988.MOV", "", 3_410), ("RPReplay_Final1764.MP4", "", 2_260), ("Kurzfilm Rohschnitt v3.mov", "", 1_720)]
            .enumerated().map { Angebot(n: $0, name: $1.0, ordner: $1.1, bytes: $1.2 * 1_000_000, zeit: 0, stand: 0) }
        switch bild {
        case "bereit": lage = .bereit
        case "laedt": lage = .laedt; stand = [0: .da, 1: .laeuft]; geladen = 6_900_000_000
        case "fertig": lage = .fertig; stand = [0: .da, 1: .da, 2: .da, 3: .da]
        case "appzu": lage = .appZu
        default: lage = .keins
        }
    }
}

final class Stopp: @unchecked Sendable {
    private let schloss = NSLock()
    private var w = false
    var wert: Bool {
        get { schloss.withLock { w } }
        set { schloss.withLock { w = newValue } }
    }
}

func groesse(_ b: Int64) -> String {
    let f = ByteCountFormatter()
    f.countStyle = .file
    return f.string(fromByteCount: b)
}

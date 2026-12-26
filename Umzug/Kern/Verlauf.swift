import Foundation

/// Eine Datei, die umgezogen ist. So findet man sie später wieder.
struct Eintrag: Codable, Identifiable {
    var id = UUID()
    var stueck: String
    var name: String
    var art: Art
    var bytes: Int64
    var datum: Date
    var ziel: String
    var wann = Date.now
    var geloescht = false
    // Seit 1.1. Ältere Einträge haben das nicht.
    var umzug: UUID?
    var computer: Bool?
    var dauer: Double?
}

/// Alles, was in einem Durchgang gewandert ist.
struct Umzugsgruppe: Identifiable {
    let id: String
    let eintraege: [Eintrag]

    var wann: Date { eintraege.map(\.wann).max() ?? .now }
    var bytes: Int64 { eintraege.reduce(0) { $0 + $1.bytes } }
    var nochDa: Int { eintraege.filter { !$0.geloescht }.count }
    var istComputer: Bool { eintraege.first.map { $0.computer ?? $0.ziel.hasPrefix("Computer") } ?? false }
    /// Vor dem ersten Komma steht der Name des Ziels.
    var ziel: String {
        let name = eintraege.first?.ziel.components(separatedBy: ",").first ?? ""
        return istComputer ? "Computer" : name
    }

    /// Neueste zuerst. Alte Einträge ohne Kennung kommen nach Tag und Ziel zusammen.
    static func bilden(_ alle: [Eintrag], kalender: Calendar = .current) -> [Umzugsgruppe] {
        Dictionary(grouping: alle) { e in
            e.umzug?.uuidString ?? "\(Int(kalender.startOfDay(for: e.wann).timeIntervalSince1970)) \(e.ziel.hasPrefix("Computer") ? "Computer" : e.ziel.components(separatedBy: ",")[0])"
        }
        .map { Umzugsgruppe(id: $0.key, eintraege: $0.value.sorted { $0.bytes > $1.bytes }) }
        .sorted { $0.wann > $1.wann }
    }
}

enum Verlaufsdatei {
    private static let ort = URL.applicationSupportDirectory.appending(path: "verlauf.json")
    private static let bilder = URL.applicationSupportDirectory.appending(path: "verlauf-bilder", directoryHint: .isDirectory)

    static func laden() -> [Eintrag] {
        guard let daten = try? Data(contentsOf: ort) else { return [] }
        return (try? JSONDecoder().decode([Eintrag].self, from: daten)) ?? []
    }

    static func sichern(_ eintraege: [Eintrag]) {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(eintraege).write(to: ort, options: .atomic)
    }

    static func bild(_ id: UUID) -> URL { bilder.appending(path: id.uuidString + ".jpg") }

    /// Ein winziges Standbild bleibt da, auch wenn das Original schon weg ist.
    static func bildSichern(_ id: UUID, _ daten: Data) {
        try? FileManager.default.createDirectory(at: bilder, withIntermediateDirectories: true)
        try? daten.write(to: bild(id))
    }

    static func bilderAufraeumen(_ bleiben: [Eintrag]) {
        let namen = Set(bleiben.map { $0.id.uuidString + ".jpg" })
        for datei in (try? FileManager.default.contentsOfDirectory(at: bilder, includingPropertiesForKeys: nil)) ?? [] where !namen.contains(datei.lastPathComponent) {
            try? FileManager.default.removeItem(at: datei)
        }
    }
}

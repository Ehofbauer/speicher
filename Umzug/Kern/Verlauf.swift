import Foundation

/// Was wohin gewandert ist. So findet man es später wieder.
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
}

enum Verlaufsdatei {
    private static let ort = URL.applicationSupportDirectory.appending(path: "verlauf.json")

    static func laden() -> [Eintrag] {
        guard let daten = try? Data(contentsOf: ort) else { return [] }
        return (try? JSONDecoder().decode([Eintrag].self, from: daten)) ?? []
    }

    static func sichern(_ eintraege: [Eintrag]) {
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try? JSONEncoder().encode(eintraege).write(to: ort, options: .atomic)
    }
}

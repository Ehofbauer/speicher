import Foundation
import Photos

/// Wonach die App sortiert. Jede Art ist eine Zeile auf der Startseite.
enum Art: String, Codable, CaseIterable, Identifiable {
    case video, foto, aufnahme, screenshot, datei

    var id: String { rawValue }

    var name: String {
        switch self {
        case .video: "Videos"
        case .aufnahme: "Bildschirmvideos"
        case .foto: "Fotos"
        case .screenshot: "Screenshots"
        case .datei: "Dateien"
        }
    }

    var symbol: String {
        switch self {
        case .video: "video.fill"
        case .aufnahme: "iphone"
        case .foto: "photo.fill"
        case .screenshot: "camera.viewfinder"
        case .datei: "doc.fill"
        }
    }
}

/// Etwas am iPhone, das man rüberspielen kann.
struct Stueck: Identifiable, Hashable {
    enum Ort: Hashable {
        case mediathek
        case datei(URL)
        case beispiel(Int)
    }

    let id: String
    let art: Art
    let name: String
    let bytes: Int64
    let datum: Date
    var dauer: Double = 0
    /// Geschnitten oder bearbeitet: Es gibt zusätzlich ein unverändertes Original.
    var bearbeitet = false
    let ort: Ort

    static func == (a: Stueck, b: Stueck) -> Bool { a.id == b.id && a.bytes == b.bytes }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Eine einzelne Datei eines Stücks. Ein Live Photo besteht zum Beispiel aus Bild und Video.
struct Teil {
    let name: String
    let bytes: Int64?
    let datum: Date
    /// Die Fassung von vor dem Bearbeiten. Sie kommt in einen eigenen Unterordner, damit im Hauptordner genau das liegt, was man am iPhone sieht.
    var istOriginal = false
    /// Liefert den Inhalt stückweise. Der Empfänger darf bremsen, indem er wartet.
    let lesen: (@escaping (Data) throws -> Void) async throws -> Void
}

enum Zielordner {
    static let haupt = "Vom iPhone"
    static let originale = "Unbearbeitete Originale"
}

/// Reihenfolge in den Listen. Der Computer bekommt die Dateien in derselben Reihenfolge.
enum Reihung: String, CaseIterable {
    case groesse = "Größte zuerst", name = "Nach Name", neu = "Neueste zuerst", alt = "Älteste zuerst"

    func sortieren(_ liste: [Stueck]) -> [Stueck] {
        switch self {
        case .groesse: liste.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
        case .name: liste.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        case .neu: liste.sorted { $0.datum > $1.datum }
        case .alt: liste.sorted { $0.datum < $1.datum }
        }
    }
}

struct UmzugFehler: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

extension Int64 {
    /// Kurz und gut lesbar: 4210000000 wird zu „4,2 GB“, 53700000 zu „54 MB“.
    var alsGroesse: String {
        let b = Double(Swift.max(0, self))
        let (wert, einheit, stellen) = b >= 999_500_000 ? (b / 1e9, "GB", 1) : b >= 999_500 ? (b / 1e6, "MB", 0) : ((b / 1e3).rounded(.up), "KB", 0)
        return wert.formatted(.number.precision(.fractionLength(0...stellen))) + "\u{00A0}" + einheit
    }
}

extension Double {
    /// 754 Sekunden werden zu „12:34“.
    var alsLaenge: String {
        let s = Int(rounded())
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

/// „1 Datei“, „4 Dateien“
func anzahl(_ n: Int) -> String { n == 1 ? "1 Datei" : "\(n) Dateien" }

import Foundation
import Photos

/// Wonach die App sortiert. Jede Art ist ein Karton auf der Startseite.
enum Art: String, Codable, CaseIterable, Identifiable {
    case video, aufnahme, foto, screenshot, datei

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

    /// Für schmale Kartons.
    var kurz: String { self == .aufnahme ? "Bildschirm" : name }

    var symbol: String {
        switch self {
        case .video: "video.fill"
        case .aufnahme: "record.circle"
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
    let ort: Ort

    static func == (a: Stueck, b: Stueck) -> Bool { a.id == b.id && a.bytes == b.bytes }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// Eine einzelne Datei eines Stücks. Ein Live Photo besteht zum Beispiel aus Bild und Video.
struct Teil {
    let name: String
    let bytes: Int64?
    let datum: Date
    /// Liefert den Inhalt stückweise. Der Empfänger darf bremsen, indem er wartet.
    let lesen: (@escaping (Data) throws -> Void) async throws -> Void
}

struct UmzugFehler: LocalizedError {
    let text: String
    init(_ text: String) { self.text = text }
    var errorDescription: String? { text }
}

extension Int64 {
    /// 4210000000 wird zu „4,21 GB“, mit geschütztem Leerzeichen.
    var alsGroesse: String {
        Swift.max(0, self).formatted(.byteCount(style: .file, allowedUnits: [.kb, .mb, .gb, .tb], spellsOutZero: false))
            .replacingOccurrences(of: " ", with: "\u{00A0}")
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

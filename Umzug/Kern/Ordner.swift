import Foundation
import QuickLookThumbnailing
import UIKit

/// Ein Ordner aus der Dateien-App, den man der App einmal gezeigt hat.
struct Ordner: Codable, Identifiable {
    var id = UUID()
    var name: String
    var lesezeichen: Data
}

enum Ordnerlager {
    private static let schluessel = "ordner"
    private static let schluss = NSLock()
    /// Offene Zugriffe bleiben offen, solange die App läuft.
    nonisolated(unsafe) private static var offen: [UUID: URL] = [:]

    static func laden() -> [Ordner] {
        guard let daten = UserDefaults.standard.data(forKey: schluessel) else { return [] }
        return (try? JSONDecoder().decode([Ordner].self, from: daten)) ?? []
    }

    static func sichern(_ ordner: [Ordner]) {
        UserDefaults.standard.set(try? JSONEncoder().encode(ordner), forKey: schluessel)
    }

    static func neu(_ url: URL) throws -> Ordner {
        let zugriff = url.startAccessingSecurityScopedResource()
        defer { if zugriff { url.stopAccessingSecurityScopedResource() } }
        guard Ziel.gleichesLaufwerk(url) else { throw UmzugFehler("Dieser Ordner liegt nicht am iPhone, sondern auf einem anderen Laufwerk.") }
        return Ordner(name: url.lastPathComponent, lesezeichen: try url.bookmarkData())
    }

    static func url(_ ordner: Ordner) -> URL? {
        schluss.withLock {
            if let da = offen[ordner.id] { return da }
            var veraltet = false
            guard let url = try? URL(resolvingBookmarkData: ordner.lesezeichen, bookmarkDataIsStale: &veraltet) else { return nil }
            _ = url.startAccessingSecurityScopedResource()
            offen[ordner.id] = url
            return url
        }
    }

    static func schliessen(_ id: UUID) {
        schluss.withLock { offen.removeValue(forKey: id)?.stopAccessingSecurityScopedResource() }
    }

    /// Alle Dateien ab 1 MB, auch in Unterordnern.
    static func durchsuchen(_ ordner: [Ordner]) -> [Stueck] {
        let felder: Set<URLResourceKey> = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey, .ubiquitousItemDownloadingStatusKey]
        var gefunden: [String: Stueck] = [:]
        for eintrag in ordner {
            guard let wurzel = url(eintrag),
                  let alle = FileManager.default.enumerator(at: wurzel, includingPropertiesForKeys: Array(felder), options: [.skipsHiddenFiles]) else { continue }
            for case let datei as URL in alle {
                guard let w = try? datei.resourceValues(forKeys: felder), w.isRegularFile == true,
                      let groesse = w.fileSize, groesse >= 1_000_000,
                      w.ubiquitousItemDownloadingStatus != .notDownloaded else { continue }
                let id = "datei:" + datei.standardizedFileURL.path
                gefunden[id] = Stueck(id: id, art: .datei, name: datei.lastPathComponent, bytes: Int64(groesse),
                                      datum: w.contentModificationDate ?? .distantPast, ort: .datei(datei))
            }
        }
        return Array(gefunden.values)
    }

    static func teil(_ stueck: Stueck, _ url: URL) -> Teil {
        Teil(name: stueck.name, bytes: stueck.bytes, datum: stueck.datum) { abgeben in
            try await imHintergrund {
                let datei = try FileHandle(forReadingFrom: url)
                defer { try? datei.close() }
                while let stueck = try datei.read(upToCount: 1 << 20), !stueck.isEmpty { try abgeben(stueck) }
            }
        }
    }

    static func vorschaubild(_ url: URL, kante: CGFloat) async -> Data? {
        let anfrage = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: kante, height: kante), scale: 1, representationTypes: .thumbnail)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: anfrage).uiImage.jpegData(compressionQuality: 0.8)
    }

    static func loeschen(_ stuecke: [Stueck]) -> Set<String> {
        var weg: Set<String> = []
        for stueck in stuecke {
            guard case .datei(let url) = stueck.ort else { continue }
            var frisch = url
            frisch.removeAllCachedResourceValues()
            // Wurde die Datei inzwischen verändert, bleibt sie da.
            guard let w = try? frisch.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]),
                  Int64(w.fileSize ?? -1) == stueck.bytes,
                  abs((w.contentModificationDate ?? .distantPast).timeIntervalSince(stueck.datum)) < 2 else { continue }
            var fehler: NSError?
            NSFileCoordinator().coordinate(writingItemAt: frisch, options: .forDeleting, error: &fehler) { ort in
                if (try? FileManager.default.removeItem(at: ort)) != nil { weg.insert(stueck.id) }
            }
        }
        return weg
    }
}

/// Blockierende Arbeit außerhalb der Swift-Threads.
func imHintergrund<T>(_ arbeit: @escaping () throws -> T) async throws -> T {
    try await withCheckedThrowingContinuation { weiter in
        DispatchQueue.global(qos: .userInitiated).async { weiter.resume(with: Result { try arbeit() }) }
    }
}

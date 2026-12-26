import CryptoKit
import Foundation

/// Kopiert auf einen USB-Stick und prüft jede Datei, bevor sie als „drüben“ gilt.
struct Ziel {
    let wurzel: URL
    let name: String

    private static let felder: Set<URLResourceKey> = [.volumeIdentifierKey, .volumeAvailableCapacityKey, .volumeMaximumFileSizeKey, .volumeIsReadOnlyKey, .volumeLocalizedNameKey]

    static func gleichesLaufwerk(_ url: URL) -> Bool {
        let hier = try? URL(filePath: NSHomeDirectory()).resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier
        let dort = try? url.resourceValues(forKeys: [.volumeIdentifierKey]).volumeIdentifier
        guard let hier, let dort else { return false }
        return hier.isEqual(dort)
    }

    /// Schaut vorher nach, was schiefgehen könnte, statt mittendrin zu scheitern.
    static func pruefen(_ url: URL, fuer stuecke: [Stueck]) throws -> Ziel {
        guard !gleichesLaufwerk(url) else {
            throw UmzugFehler("Dieser Ordner liegt am iPhone selbst, da wird nichts frei. Tipp unten auf „Durchsuchen“ und such dort deinen Stick aus.")
        }
        var frisch = url
        frisch.removeAllCachedResourceValues()
        let w = try? frisch.resourceValues(forKeys: felder)
        if w?.volumeIsReadOnly == true {
            throw UmzugFehler("Auf diesen Stick kann das iPhone nicht schreiben, wahrscheinlich ist er mit NTFS formatiert. Formatier ihn am Computer mit ExFAT. Achtung, dabei wird der Stick leer.")
        }
        let gesamt = stuecke.reduce(0) { $0 + $1.bytes }
        if let frei = w?.volumeAvailableCapacity, frei > 0 || w?.volumeMaximumFileSize != nil, Int64(frei) < gesamt + 5_000_000 {
            throw UmzugFehler("Am Stick sind nur \(Int64(frei).alsGroesse) frei, du brauchst \(gesamt.alsGroesse). Wähl weniger aus oder nimm einen größeren Stick.")
        }
        if let grenze = w?.volumeMaximumFileSize, grenze > 0, let zuGross = stuecke.first(where: { $0.bytes > Int64(grenze) }) {
            throw UmzugFehler("„\(zuGross.name)“ hat \(zuGross.bytes.alsGroesse), dieser Stick nimmt aber höchstens \(Int64(grenze).alsGroesse) pro Datei (FAT32). Formatier ihn am Computer mit ExFAT. Achtung, dabei wird der Stick leer.")
        }
        return Ziel(wurzel: url, name: w?.volumeLocalizedName ?? url.lastPathComponent)
    }

    /// Entfernt halbe Dateien, die beim Herausziehen des Sticks liegen geblieben sind.
    func resteEntfernen() {
        let wo = wurzel.appending(path: Zielordner.haupt, directoryHint: .isDirectory)
        guard let alle = FileManager.default.enumerator(at: wo, includingPropertiesForKeys: nil) else { return }
        for case let datei as URL in alle where datei.lastPathComponent.hasPrefix(".") && datei.pathExtension == "umzug" {
            try? FileManager.default.removeItem(at: datei)
        }
    }

    /// Kopiert, liest die Kopie noch einmal vom Stick und vergleicht. Erst dann bekommt die Datei ihren richtigen Namen.
    func kopieren(_ teil: Teil, abgebrochen: @escaping () -> Bool, fortschritt: @escaping (Int) -> Void) async throws -> URL {
        let ordner = wurzel.appending(path: Zielordner.haupt + (teil.istOriginal ? "/" + Zielordner.originale : ""), directoryHint: .isDirectory)
        let bremse = UserDefaults.standard.integer(forKey: "langsam")
        do {
            try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        } catch { throw Self.verstaendlich(error) }
        let halb = ordner.appending(path: ".\(UUID().uuidString).umzug")
        do {
            FileManager.default.createFile(atPath: halb.path, contents: nil)
            let datei = try FileHandle(forWritingTo: halb)
            var summe = SHA256()
            do {
                try await teil.lesen { stueck in
                    if abgebrochen() { throw CancellationError() }
                    summe.update(data: stueck)
                    try datei.write(contentsOf: stueck)
                    if bremse > 0 { usleep(UInt32(bremse) * 1000) }
                    fortschritt(stueck.count)
                }
                try datei.synchronize()
                try datei.close()
            } catch {
                try? datei.close()
                throw error
            }
            let soll = Data(summe.finalize())
            let ist = try await imHintergrund { try Self.pruefsumme(halb, abgebrochen) }
            guard soll == ist else { throw UmzugFehler("Die Kopie am Stick stimmt nicht mit dem Original überein. Das Original bleibt am iPhone.") }
            let fertig = Self.freierName(teil.name, in: ordner)
            try FileManager.default.moveItem(at: halb, to: fertig)
            try? FileManager.default.setAttributes([.creationDate: teil.datum, .modificationDate: teil.datum], ofItemAtPath: fertig.path)
            return fertig
        } catch {
            try? FileManager.default.removeItem(at: halb)
            throw Self.verstaendlich(error)
        }
    }

    /// Eine fertige Kopie, die bei der Endkontrolle noch einmal gesucht wird.
    struct Kopie { let stueck: String; let ort: URL; let bytes: Int64 }

    static func laenge(_ url: URL) -> Int64? {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value
    }

    /// Geht am Schluss alle Kopien noch einmal durch. Nil heißt: Der Stick ist gar nicht mehr da.
    func endkontrolle(_ kopien: [Kopie]) -> [Kopie]? {
        guard FileManager.default.fileExists(atPath: wurzel.path) else { return nil }
        return kopien.filter { Self.laenge($0.ort) != $0.bytes }
    }

    /// Liest am Zwischenspeicher vorbei, also wirklich vom Stick.
    static func pruefsumme(_ url: URL, _ abgebrochen: () -> Bool) throws -> Data {
        let datei = try FileHandle(forReadingFrom: url)
        defer { try? datei.close() }
        _ = fcntl(datei.fileDescriptor, F_NOCACHE, 1)
        var summe = SHA256()
        while true {
            if abgebrochen() { throw CancellationError() }
            let weiter = try autoreleasepool { () -> Bool in
                guard let stueck = try datei.read(upToCount: 1 << 20), !stueck.isEmpty else { return false }
                summe.update(data: stueck)
                return true
            }
            if !weiter { return Data(summe.finalize()) }
        }
    }

    /// Überschreibt nie etwas: aus IMG_1.MOV wird „IMG_1 2.MOV“.
    static func freierName(_ name: String, in ordner: URL) -> URL {
        let stamm = (name as NSString).deletingPathExtension
        let endung = (name as NSString).pathExtension
        var versuch = ordner.appending(path: name)
        var n = 2
        while FileManager.default.fileExists(atPath: versuch.path) {
            versuch = ordner.appending(path: endung.isEmpty ? "\(stamm) \(n)" : "\(stamm) \(n).\(endung)")
            n += 1
        }
        return versuch
    }

    static func verstaendlich(_ fehler: Error) -> Error {
        if fehler is UmzugFehler || fehler is CancellationError { return fehler }
        let ns = fehler as NSError
        let tiefer = ns.userInfo[NSUnderlyingErrorKey] as? NSError
        let nummer = [ns, tiefer].compactMap { $0 }.first { $0.domain == NSPOSIXErrorDomain }?.code
        if nummer == Int(ENOSPC) || (ns.domain == NSCocoaErrorDomain && ns.code == NSFileWriteOutOfSpaceError) {
            return UmzugFehler("Der Stick ist voll.")
        }
        if nummer == Int(EFBIG) { return UmzugFehler("Diese Datei ist zu groß für den Stick (FAT32 nimmt höchstens 4 GB).") }
        if [ENXIO, EIO, ENODEV, ENOENT, EBADF, ENOTCONN, ESTALE].map(Int.init).contains(nummer ?? 0)
            || (ns.domain == NSCocoaErrorDomain && [NSFileNoSuchFileError, NSFileReadNoSuchFileError, NSFileWriteUnknownError].contains(ns.code)) {
            return UmzugFehler("Der Stick war plötzlich weg. Steck ihn wieder an und versuch es noch einmal.")
        }
        if ns.domain == NSCocoaErrorDomain, [NSFileWriteNoPermissionError, NSFileWriteVolumeReadOnlyError].contains(ns.code) {
            return UmzugFehler("Auf diesen Stick darf das iPhone nicht schreiben.")
        }
        return UmzugFehler(ns.localizedDescription)
    }
}

import Foundation
import Photos

/// Alles, was direkt mit der Fotos-App zu tun hat.
enum Mediathek {
    /// Diese Teile werden mitgenommen: Originale, Live-Video, RAW und die bearbeitete Fassung.
    private static let originale: Set<PHAssetResourceType> = [.photo, .video, .audio, .alternatePhoto, .pairedVideo]
    private static let bearbeitet: Set<PHAssetResourceType> = [.fullSizePhoto, .fullSizeVideo, .fullSizePairedVideo]

    /// Größe und „liegt am Gerät“ stehen nicht offiziell in der Schnittstelle. Fehlt der Wert einmal, stürzt nichts ab.
    private static func wert(_ quelle: PHAssetResource, _ name: String) -> Any? {
        guard quelle.responds(to: NSSelectorFromString(name)) || class_getInstanceVariable(type(of: quelle), "_" + name) != nil else { return nil }
        return quelle.value(forKey: name)
    }

    static func bytes(_ quelle: PHAssetResource) -> Int64? {
        (wert(quelle, "fileSize") as? NSNumber)?.int64Value
    }

    private static func istAmGeraet(_ quelle: PHAssetResource) -> Bool {
        (wert(quelle, "locallyAvailable") as? NSNumber)?.boolValue ?? true
    }

    private static func quellen(_ asset: PHAsset) -> [PHAssetResource] {
        PHAssetResource.assetResources(for: asset).filter { originale.contains($0.type) || bearbeitet.contains($0.type) }
    }

    /// Geht die Mediathek durch, Videos zuerst. Gibt zwischendurch Pakete ab, damit man sofort etwas sieht.
    static func durchsuchen(paket: (_ neu: [Stueck], _ geprueft: Int, _ gesamt: Int, _ nurCloud: Int) async -> Void) async {
        let wahl = PHFetchOptions()
        wahl.includeAssetSourceTypes = [.typeUserLibrary, .typeiTunesSynced]
        wahl.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let videos = PHAsset.fetchAssets(with: .video, options: wahl)
        let bilder = PHAsset.fetchAssets(with: .image, options: wahl)
        let gesamt = videos.count + bilder.count
        var neu: [Stueck] = []
        var geprueft = 0
        var cloud = 0
        for liste in [videos, bilder] {
            for i in 0..<liste.count {
                if Task.isCancelled { return }
                autoreleasepool {
                    let asset = liste.object(at: i)
                    let teile = quellen(asset)
                    if teile.isEmpty || !teile.allSatisfy(istAmGeraet) { cloud += 1 } else { neu.append(stueck(asset, teile)) }
                }
                geprueft += 1
                if geprueft % 250 == 0 || (liste === videos && i == liste.count - 1) {
                    await paket(neu, geprueft, gesamt, cloud)
                    neu = []
                }
            }
        }
        await paket(neu, geprueft, gesamt, cloud)
    }

    private static func stueck(_ asset: PHAsset, _ teile: [PHAssetResource]) -> Stueck {
        let name = teile.first { $0.type == .photo || $0.type == .video }?.originalFilename ?? teile[0].originalFilename
        let art: Art = if asset.mediaType == .video { name.hasPrefix("RPReplay") ? .aufnahme : .video } else {
            asset.mediaSubtypes.contains(.photoScreenshot) ? .screenshot : .foto
        }
        return Stueck(id: asset.localIdentifier, art: art, name: name, bytes: teile.reduce(0) { $0 + (bytes($1) ?? 0) },
                      datum: asset.creationDate ?? .distantPast, dauer: asset.duration, ort: .mediathek)
    }

    static func asset(_ id: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }

    static func teile(_ stueck: Stueck) throws -> [Teil] {
        guard let asset = asset(stueck.id) else { throw UmzugFehler("Nicht mehr in der Mediathek") }
        let quellen = quellen(asset)
        guard !quellen.isEmpty else { throw UmzugFehler("Lässt sich nicht lesen") }
        let stamm = (stueck.name as NSString).deletingPathExtension
        return quellen.map { quelle in
            let endung = (quelle.originalFilename as NSString).pathExtension
            let name = bearbeitet.contains(quelle.type) ? "\(stamm) bearbeitet.\(endung)" : "\(stamm).\(endung)"
            return Teil(name: name, bytes: bytes(quelle), datum: stueck.datum) { try await lesen(quelle, $0) }
        }
    }

    private static func lesen(_ quelle: PHAssetResource, _ abgeben: @escaping (Data) throws -> Void) async throws {
        let wahl = PHAssetResourceRequestOptions()
        wahl.isNetworkAccessAllowed = false
        let einmal = Einmal()
        try await withCheckedThrowingContinuation { (weiter: CheckedContinuation<Void, Error>) in
            let nummer = PHAssetResourceManager.default().requestData(for: quelle, options: wahl) { stueck in
                guard !einmal.istVorbei else { return }
                do { try abgeben(stueck) } catch { einmal.los { weiter.resume(throwing: error) } }
            } completionHandler: { fehler in
                einmal.los { if let fehler { weiter.resume(throwing: fehler) } else { weiter.resume() } }
            }
            einmal.danach { PHAssetResourceManager.default().cancelDataRequest(nummer) }
        }
    }

    /// Löscht mit der Rückfrage von iOS. Gibt zurück, was wirklich weg ist.
    static func loeschen(_ stuecke: [Stueck]) async throws -> Set<String> {
        var passend: [PHAsset] = []
        for stueck in stuecke {
            // Hat sich das Bild seit dem Kopieren geändert, bleibt es sicherheitshalber da.
            guard let asset = asset(stueck.id), quellen(asset).reduce(0, { $0 + (bytes($1) ?? 0) }) == stueck.bytes else { continue }
            passend.append(asset)
        }
        guard !passend.isEmpty else { return [] }
        try await PHPhotoLibrary.shared().performChanges { PHAssetChangeRequest.deleteAssets(passend as NSArray) }
        return Set(passend.map(\.localIdentifier))
    }
}

/// Sorgt dafür, dass ein Ergebnis nur einmal gemeldet wird, auch bei Abbruch mittendrin.
final class Einmal: @unchecked Sendable {
    private let schloss = NSLock()
    private var vorbei = false
    private var aufraeumen: (() -> Void)?

    var istVorbei: Bool { schloss.withLock { vorbei } }

    func los(_ aktion: () -> Void) {
        let (erster, rest): (Bool, (() -> Void)?) = schloss.withLock {
            if vorbei { return (false, nil) }
            vorbei = true
            return (true, aufraeumen)
        }
        if erster { aktion(); rest?() }
    }

    func danach(_ aktion: @escaping () -> Void) {
        let sofort = schloss.withLock { () -> Bool in
            if !vorbei { aufraeumen = aktion }
            return vorbei
        }
        if sofort { aktion() }
    }
}

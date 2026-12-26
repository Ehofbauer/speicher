import CryptoKit
import Foundation
import Network
import Photos

setvbuf(stdout, nil, _IOLBF, 0)
var schlecht = 0
func pruefe(_ was: String, _ ok: Bool, _ mehr: String = "") { print(ok ? "ok    " : "FEHLER", was, ok ? "" : mehr); if !ok { schlecht += 1 } }
func zufall(_ n: Int) -> Data { var g = SystemRandomNumberGenerator(); var d = Data(capacity: n + 8); while d.count < n { withUnsafeBytes(of: g.next() as UInt64) { d.append(contentsOf: $0) } }; return d.prefix(n) }
func hash(_ d: Data) -> String { var s = SHA256(); s.update(data: d); return s.finalize().map { String(format: "%02x", $0) }.joined() }
func liste(_ o: String) -> [String: String] {
    var aus: [String: String] = [:]
    let w = URL(filePath: o)
    for case let u as URL in FileManager.default.enumerator(at: w, includingPropertiesForKeys: nil)! where !u.hasDirectoryPath {
        aus[String(u.path.dropFirst(w.path.count + 1))] = hash(try! Data(contentsOf: u))
    }
    return aus
}
func holen(_ befehl: String, _ ziel: String) async -> Int32 {
    await withCheckedContinuation { w in
        let p = Process(); p.executableURL = URL(filePath: "/bin/bash"); p.arguments = ["-c", "\(befehl) '\(ziel)'"]
        p.terminationHandler = { w.resume(returning: $0.terminationStatus) }; try! p.run()
    }
}
func warte(_ s: Double = 60, _ bis: @MainActor () -> Bool) async -> Bool {
    let ende = Date().addingTimeInterval(s)
    while Date() < ende { if await bis() { return true }; try? await Task.sleep(for: .milliseconds(50)) }
    return false
}

let ort = CommandLine.arguments[1], helfer = CommandLine.arguments[2]
let geschnitten = zufall(3_000_000), ungeschnitten = zufall(5_000_000), standbild = zufall(40_000), gross = zufall(150_000_000)
func mediathek() -> [PHAsset] {
    [PHAsset("a", .video, [.init(.video, "IMG_2.MOV", zufall(1_000_000))]),
     PHAsset("b", .video, [.init(.video, "RPReplay_1.MP4", ungeschnitten), .init(.fullSizeVideo, "FullSizeRender.mov", geschnitten), .init(.fullSizePhoto, "FullSizeRender.jpeg", standbild), .init(.adjustmentData, "Adjustments.plist", zufall(200))]),
     PHAsset("c", .image, [.init(.photo, "IMG_10.HEIC", zufall(90_000)), .init(.fullSizePhoto, "FullSizeRender.jpg", zufall(80_000))]),
     PHAsset("d", .image, [.init(.photo, "IMG_3.HEIC", zufall(70_000)), .init(.pairedVideo, "IMG_3.MOV", zufall(60_000))]),
     PHAsset("e", .image, [.init(.photo, "IMG_4.HEIC", zufall(70_001)), .init(.pairedVideo, "IMG_4.MOV", zufall(60_001)), .init(.fullSizePhoto, "FullSizeRender.jpg", zufall(70_002)), .init(.fullSizePairedVideo, "FullSizeRender.mov", zufall(60_002))]),
     PHAsset("f", .video, [.init(.video, "IMG_2.MOV", zufall(1_100_000))]),
     PHAsset("g", .video, [.init(.video, "Gross.MOV", gross)])]
}
func soll(_ m: [PHAsset], _ id: String, _ t: PHAssetResourceType) -> String { hash(m.first { $0.localIdentifier == id }!.teile.first { $0.type == t }!.inhalt) }

@MainActor func alles() async {
    UserDefaults.standard.removeObject(forKey: "originaleMit"); UserDefaults.standard.removeObject(forKey: "reihung")
    try? FileManager.default.removeItem(atPath: ort)
    for ziel in ["stick", "kabel", "ohne"] {
        print("==", ziel)
        let m = mediathek(); PHAsset.alle = m
        try! FileManager.default.createDirectory(atPath: "\(ort)/\(ziel)", withIntermediateDirectories: true)
        let lager = Lager(); lager.suchen()
        pruefe("Mediathek gelesen", await warte { lager.alle.count == 7 && !lager.sucht }, "\(lager.alle.count)")
        pruefe("Bearbeitete erkannt", Set(lager.alle.filter(\.bearbeitet).map(\.id)) == ["b", "c", "e"])
        lager.auswahl = Set(lager.alle.map(\.id)); lager.reihung = .name
        pruefe("Nach Name sortiert", lager.gewaehlt.map(\.name) == ["Gross.MOV", "IMG_2.MOV", "IMG_2.MOV", "IMG_3.HEIC", "IMG_4.HEIC", "IMG_10.HEIC", "RPReplay_1.MP4"], "\(lager.gewaehlt.map(\.name))")
        let lauf = Lauf(lager.gewaehlt, lager)
        lauf.mitOriginalen = ziel != "ohne"
        if ziel == "stick" { lauf.aufStick(URL(filePath: "\(ort)/stick")) } else {
            lauf.anComputer()
            pruefe("Helfer fertig", await holen(helfer, "\(ort)/\(ziel)") == 0)
        }
        pruefe("Ergebnis erreicht", await warte { lauf.schritt == .ergebnis }, "\(lauf.schritt) \(lauf.stand)")
        pruefe("Alle geprüft", lauf.drueben.count == 7, "\(lauf.fehler)")
        pruefe("Fortschritt am Ende 100 %", lauf.anteil == 1, "\(lauf.anteil)")
        let da = liste("\(ort)/\(ziel)")
        var haupt = ["RPReplay_1.mov": hash(geschnitten), "Gross.MOV": hash(gross), "IMG_10.jpg": soll(m, "c", .fullSizePhoto), "IMG_3.HEIC": soll(m, "d", .photo), "IMG_3.MOV": soll(m, "d", .pairedVideo), "IMG_4.jpg": soll(m, "e", .fullSizePhoto), "IMG_4.mov": soll(m, "e", .fullSizePairedVideo)]
        let doppelt = Set([soll(m, "a", .video), soll(m, "f", .video)])
        pruefe("Gleiche Namen bekommen eine Nummer", Set([da["Vom iPhone/IMG_2.MOV"], da["Vom iPhone/IMG_2 2.MOV"]].compactMap { $0 }) == doppelt)
        haupt["IMG_2.MOV"] = da["Vom iPhone/IMG_2.MOV"]; haupt["IMG_2 2.MOV"] = da["Vom iPhone/IMG_2 2.MOV"]
        var erwartet = Dictionary(uniqueKeysWithValues: haupt.map { ("Vom iPhone/\($0)", $1) })
        if ziel != "ohne" {
            for (n, id, t) in [("RPReplay_1.MP4", "b", PHAssetResourceType.video), ("IMG_10.HEIC", "c", .photo), ("IMG_4.HEIC", "e", .photo), ("IMG_4.MOV", "e", .pairedVideo)] { erwartet["Vom iPhone/Unbearbeitete Originale/\(n)"] = soll(m, id, t) }
        }
        pruefe("Genau die richtigen Dateien, bitgleich, ohne Standbild", da == erwartet, "\(Set(da.keys).symmetricDifference(erwartet.keys))")
        let k = lauf.endkontrolle
        pruefe("Endkontrolle vollständig", k != nil && k!.da == k!.soll && k!.soll == erwartet.count, "\(String(describing: k))")
        let z = lauf.dateienDrueben
        pruefe("Angezeigte Anzahl stimmt", z.haupt == 9 && z.originale == (ziel == "ohne" ? 0 : 4), "\(z)")

        PHPhotoLibrary.ablehnen = true
        await lauf.amIPhoneLoeschen()
        pruefe("Abgelehnt: nichts gelöscht", PHAsset.alle.count == 7 && lauf.schritt == .ergebnis && lager.wartend.count == 7)
        PHPhotoLibrary.ablehnen = false
        m[0].teile = [.init(.video, "IMG_2.MOV", zufall(999))] // inzwischen verändert
        await lauf.amIPhoneLoeschen()
        pruefe("Verändertes bleibt am iPhone", PHAsset.alle.map(\.localIdentifier) == ["a"] && lauf.uebrig == 1, "\(PHAsset.alle.map(\.localIdentifier))")
        let gruppe = Umzugsgruppe.bilden(lager.verlauf)[0]
        pruefe("Verlauf als eine Gruppe", gruppe.eintraege.count == 7 && gruppe.istComputer == (ziel != "stick") && gruppe.nochDa == 1, "\(gruppe.eintraege.count) \(gruppe.ziel)")
        try? await Task.sleep(for: .milliseconds(200))
        pruefe("Bildchen im Verlauf", gruppe.eintraege.allSatisfy { FileManager.default.fileExists(atPath: Verlaufsdatei.bild($0.id).path) })
        lager.verlaufLeeren()
        lauf.schliessen()
    }
    print("== Datei verschwindet vor der Endkontrolle")
    do {
        PHAsset.alle = mediathek(); let lager = Lager(); lager.suchen(); _ = await warte { lager.alle.count == 7 && !lager.sucht }
        lager.auswahl = ["a", "b", "g"]; lager.reihung = .groesse; lager.verlaufLeeren()
        let lauf = Lauf(lager.gewaehlt, lager); lauf.mitOriginalen = true; lauf.anComputer()
        try! FileManager.default.createDirectory(atPath: "\(ort)/weg", withIntermediateDirectories: true)
        _ = await holen("UMZUG_VERLIEREN=0 \(helfer)", "\(ort)/weg")
        pruefe("Fehlende gemeldet", await warte(5) { lauf.fehler.count == 1 } && lauf.fehler[0].0.id == "g" && lauf.schritt == .computer, "\(lauf.stand) \(lauf.schritt)")
        pruefe("Fehlende nicht löschbar", !lauf.drueben.contains { $0.id == "g" } && !lager.wartend.contains { $0.stueck == "g" } && lager.wartend.count == 2)
        _ = await holen(helfer, "\(ort)/weg")
        pruefe("Nachgeholt, jetzt alles da", await warte { lauf.schritt == .ergebnis } && lauf.drueben.count == 3 && lauf.endkontrolle?.da == lauf.endkontrolle?.soll, "\(lauf.stand)")
        lager.verlaufLeeren(); lauf.schliessen()
    }
    print("== Browser und Bilder")
    PHAsset.alle = mediathek(); let lager = Lager(); lager.suchen(); _ = await warte { lager.alle.count == 7 && !lager.sucht }
    lager.auswahl = ["b", "d"]; lager.reihung = .groesse
    let lauf = Lauf(lager.gewaehlt, lager); lauf.mitOriginalen = false; ausDemWLAN = true
    lauf.anComputer()
    let code = await holen("curl -sf http://127.0.0.1:51877/hallo -o", "/dev/null")
    pruefe("Code wird übers WLAN nicht verraten", code != 0)
    let c = String(lauf.adresse?.suffix(4) ?? "")
    pruefe("Falscher Code abgewiesen", await holen("curl -sf http://127.0.0.1:51877/xxxx/liste -o", "/dev/null") != 0)
    pruefe("Vorschaubild", await holen("curl -sf http://127.0.0.1:51877/\(c)/bild/0/300 -o", "\(ort)/bild") == 0 && (try? String(contentsOfFile: "\(ort)/bild", encoding: .utf8)) == "JPEG b 300", (try? String(contentsOfFile: "\(ort)/bild", encoding: .utf8)) ?? "")
    for i in 0..<3 { _ = await holen("curl -sf http://127.0.0.1:51877/\(c)/datei/\(i) -o", "\(ort)/web\(i)") }
    pruefe("Browser: geladen, aber nicht geprüft", await warte(5) { lauf.schritt == .ergebnis } && lauf.geladen.count == 2 && lauf.drueben.isEmpty, "\(lauf.stand)")
    lauf.geladenBestaetigen(); pruefe("Bestätigt", lauf.drueben.count == 2)
    lauf.schliessen(); ausDemWLAN = false

    print("== Vorschlag")
    lager.auswahl = ["a"]
    lager.vorschlagen(100_000_000); pruefe("Vorschlag gewählt", lager.auswahl.contains("g") && !lager.auswahl.contains("a"))
    lager.vorschlagen(200_000_000); lager.vorschlagVerwerfen(); pruefe("Zurück: Auswahl wie vorher", lager.auswahl == ["a"], "\(lager.auswahl)")
    lager.vorschlagVerwerfen(); pruefe("Zweimal zurück schadet nicht", lager.auswahl == ["a"])

    print("== Alter Verlauf aus 1.0")
    let alt = #"[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","stueck":"x","name":"A.MOV","art":"video","bytes":5,"datum":1,"ziel":"Computer übers Kabel, Vom iPhone/Videos","wann":2,"geloescht":true},{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FE","stueck":"y","name":"B.MP4","art":"aufnahme","bytes":6,"datum":1,"ziel":"Computer, Ordner Downloads","wann":3,"geloescht":false},{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FD","stueck":"z","name":"C.MP4","art":"aufnahme","bytes":6,"datum":1,"ziel":"SANDISK, Vom iPhone/Videos/C.MP4","wann":3,"geloescht":false}]"#
    let g = Umzugsgruppe.bilden((try? JSONDecoder().decode([Eintrag].self, from: Data(alt.utf8))) ?? [])
    pruefe("Lesbar und gruppiert", g.count == 2 && Set(g.map(\.ziel)) == ["Computer", "SANDISK"], "\(g.map(\.ziel))")
}
await alles()
print(schlecht == 0 ? "ALLES BESTANDEN" : "\(schlecht) FEHLER")
exit(schlecht == 0 ? 0 : 1)

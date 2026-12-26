import XCTest

/// Tippt wie ein echter Benutzer durch die installierte App. Der Mac daneben (pruefen.py) spielt Stick und Computer.
final class BedienungTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "at.ehofbauer.umzug")
    private let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = false }

    private func foto(_ name: String) {
        try? XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.85)?.write(to: URL(filePath: "/tmp/fotos/\(name).jpg"))
    }

    private func start(_ extra: [String] = []) {
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_AT", "-hatStart", "1"] + extra
        app.launch()
    }

    private func tipp(_ name: String, warten: Double = 12) {
        let ziel = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        guard ziel.waitForExistence(timeout: warten) else { foto("FEHLT-\(name.prefix(12))"); return XCTFail("Knopf fehlt: \(name)") }
        // Die Seite darunter kann einen gleichnamigen Knopf haben, also den nehmen, den man wirklich antippen kann.
        let passende = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name))
        for _ in 0..<7 {
            for i in 0..<min(passende.count, 5) where passende.element(boundBy: i).isHittable { return passende.element(boundBy: i).tap() }
            app.swipeUp()
        }
        foto("VERDECKT-\(name.prefix(12))")
        XCTFail("Knopf verdeckt: \(name)")
    }

    private func siehtText(_ text: String, warten: Double = 40) {
        let da = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch.waitForExistence(timeout: warten)
        if !da { foto("FEHLT-\(text.prefix(12))") }
        XCTAssertTrue(da, "Text fehlt: \(text)")
    }

    /// Sagt dem Mac Bescheid und wartet auf seine Antwort.
    private func mac(_ auftrag: String, inhalt: String = "", warten: Double = 90) {
        try? FileManager.default.removeItem(atPath: "/tmp/umzug/\(auftrag).antwort")
        try! inhalt.write(toFile: "/tmp/umzug/\(auftrag).auftrag", atomically: true, encoding: .utf8)
        let ende = Date().addingTimeInterval(warten)
        while Date() < ende {
            if let antwort = try? String(contentsOfFile: "/tmp/umzug/\(auftrag).antwort", encoding: .utf8) {
                if antwort != "ok" { foto("MAC-\(auftrag)") }
                return XCTAssertEqual(antwort, "ok", auftrag)
            }
            usleep(200_000)
        }
        XCTFail("Mac antwortet nicht: \(auftrag)")
    }

    private func waehle(_ name: String) {
        let zeile = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND NOT label ENDSWITH 'anschauen'", name)).firstMatch
        guard zeile.waitForExistence(timeout: 25) else { foto("FEHLT-\(name.prefix(12))"); return XCTFail("Zeile fehlt: \(name)") }
        for _ in 0..<8 where !zeile.isHittable { app.swipeUp() }
        zeile.tap()
    }

    private func imSystemLoeschen(_ knopf: String = "Löschen") {
        for ort in [system, app] {
            let k = ort.buttons.matching(NSPredicate(format: "label == %@ OR label == %@", knopf, knopf == "Löschen" ? "Delete" : "Don’t Allow")).firstMatch
            if k.waitForExistence(timeout: 8) { return k.tap() }
        }
        foto("FEHLT-systemfrage")
        XCTFail("iOS hat nicht gefragt")
    }

    func test1ErsterStart() {
        app.resetAuthorizationStatus(for: .photos)
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_AT"]
        app.launch()
        siehtText("Dein iPhone ist voll?")
        foto("01-willkommen")
        tipp("Zugriff auf Fotos erlauben")
        sleep(2)
        foto("02-frage")
        let ja = system.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Vollen Zugriff' OR label CONTAINS[c] 'Full Access' OR label CONTAINS[c] 'alle Fotos'")).firstMatch
        XCTAssertTrue(ja.waitForExistence(timeout: 8))
        ja.tap()
        siehtText("Größte Dateien")
        sleep(2)
        foto("03-start-echt")
    }

    func test2StickUndLoeschen() {
        start(["-ziel", "/Volumes/STICK", "-ordner", "/tmp/umzug/ordner"])
        siehtText("Größte Dateien")
        foto("09-start-ordner")
        tipp("Dateien,", warten: 3)
        waehle("Projektdatei.mov")
        app.navigationBars.buttons.firstMatch.tap()
        tipp("Alle ansehen")
        tipp("Alle auswählen")
        foto("10-liste-echt")
        tipp("Rüberspielen")
        foto("11-wohin")
        tipp("Auf den USB-Stick")
        siehtText("Alles drüben", warten: 90)
        siehtText("Endkontrolle: 11 von 11 Dateien da", warten: 5)
        foto("12-alles-drueben")
        mac("stick-pruefen")
        // Zuerst ablehnen: es darf nichts verschwinden.
        tipp("Vom iPhone löschen")
        sleep(2)
        foto("13-ios-fragt")
        imSystemLoeschen("Nicht erlauben")
        siehtText("Es wurde nichts gelöscht", warten: 10)
        tipp("OK")
        mac("ordner-noch-da")
        tipp("Vom iPhone löschen")
        imSystemLoeschen()
        siehtText("ausgezogen", warten: 20)
        foto("14-geschafft")
        mac("ordner-leer")
        tipp("Fertig")
        sleep(2)
        foto("15-start-danach")
        XCTAssertFalse(app.staticTexts["Größte Dateien"].exists, "Es ist noch etwas da")
        tipp("Verlauf")
        sleep(1)
        foto("16-verlauf")
        let karte = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Vom iPhone gelöscht'")).firstMatch
        XCTAssertTrue(karte.waitForExistence(timeout: 5))
        karte.tap()
        siehtText("Noch am iPhone", warten: 5)
        sleep(1)
        foto("17-umzug")
    }

    /// Wer aus einem Vorschlag zurückgeht, hat nichts mehr ausgewählt.
    func test8VorschlagZurueck() {
        start(["-demo", "1"])
        tipp("5 Gigabyte freimachen")
        siehtText("Tipp auf alles", warten: 5)
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        foto("18-nach-vorschlag")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'ausgewählt'")).firstMatch.exists)
    }

    func test3StickWeg() {
        start(["-ziel", "/Volumes/STICK", "-langsam", "250"])
        tipp("Alle ansehen", warten: 30)
        tipp("Alle auswählen")
        tipp("Rüberspielen")
        tipp("Auf den USB-Stick")
        siehtText("Spielt auf", warten: 10)
        sleep(4)
        foto("20-laeuft")
        mac("stick-raus")
        siehtText("Der Stick war plötzlich weg", warten: 60)
        foto("21-stick-weg")
        mac("stick-rein")
        // Nur das Fehlende noch einmal, danach behalten.
        tipp(app.buttons["Rest noch einmal versuchen"].exists ? "Rest noch einmal" : "Noch einmal versuchen")
        tipp("Auf den USB-Stick")
        siehtText("Alles drüben", warten: 120)
        mac("stick-pruefen")
        tipp("Am iPhone behalten")
        siehtText("schon drüben, aber noch am iPhone")
        foto("22-noch-da")
        XCTAssertTrue(app.staticTexts["Größte Dateien"].exists)
    }

    func test4Abbrechen() {
        start(["-ziel", "/Volumes/STICK", "-langsam", "250"])
        tipp("Alle ansehen", warten: 30)
        tipp("Alle auswählen")
        tipp("Rüberspielen")
        tipp("Auf den USB-Stick")
        sleep(2)
        tipp("Abbrechen")
        siehtText("Abgebrochen", warten: 20)
        foto("23-abgebrochen")
        mac("keine-reste")
    }

    func test5StickZuKlein() {
        start(["-ziel", "/Volumes/MINI"])
        tipp("Alle ansehen", warten: 30)
        tipp("Alle auswählen")
        tipp("Rüberspielen")
        tipp("Auf den USB-Stick")
        siehtText("frei, du brauchst", warten: 10)
        foto("24-zu-klein")
        app.terminate()
        // FAT32 und eine Datei über 4 GB
        start(["-demo", "1", "-ziel", "/Volumes/ALTSTICK"])
        waehle("IMG_4127.MOV")
        tipp("Rüberspielen")
        tipp("Auf den USB-Stick")
        siehtText("FAT32", warten: 10)
        foto("25-fat32")
        app.terminate()
        // Ziel am iPhone selbst
        start(["-demo", "1", "-ziel", "/tmp/umzug"])
        waehle("IMG_4127.MOV")
        tipp("Rüberspielen")
        tipp("Auf den USB-Stick")
        siehtText("liegt am iPhone selbst", warten: 10)
        tipp("OK")
    }

    func test6Kabel() {
        start()
        tipp("Alle ansehen", warten: 30)
        tipp("Alle auswählen")
        tipp("Rüberspielen")
        tipp("Auf den Computer")
        siehtText("Jetzt am Computer")
        // Einmal hinaus und wieder hinein, und kurz die App wechseln.
        let zurueck = app.buttons.matching(NSPredicate(format: "label == 'Zurück'"))
        let unten = (0..<zurueck.count).map { zurueck.element(boundBy: $0) }.max { $0.frame.minY < $1.frame.minY }
        unten?.tap()
        siehtText("Wohin damit?", warten: 5)
        tipp("Auf den Computer")
        siehtText("Jetzt am Computer")
        XCUIDevice.shared.press(.home)
        sleep(6)
        app.activate()
        sleep(3)
        foto("30-computer-echt")
        mac("kabel-holen", warten: 120)
        siehtText("Alles drüben", warten: 20)
        siehtText("Endkontrolle: 4 von 4 Dateien da", warten: 5)
        foto("31-kabel-fertig")
        tipp("Am iPhone behalten")
    }

    /// Derselbe Ablauf mit dem Kern des Windows-Programms.
    func test6Windows() {
        start()
        tipp("Alle ansehen", warten: 30)
        tipp("Alle auswählen")
        tipp("Rüberspielen")
        tipp("Auf den Computer")
        siehtText("Jetzt am Computer")
        mac("windows-holen", warten: 120)
        siehtText("Alles drüben", warten: 20)
        tipp("Am iPhone behalten")
    }

    func test7Browser() {
        start()
        tipp("Alle ansehen", warten: 30)
        tipp("Alle auswählen")
        tipp("Rüberspielen")
        tipp("Auf den Computer")
        let adresse = app.staticTexts.matching(NSPredicate(format: "label CONTAINS ':51877/'")).firstMatch
        XCTAssertTrue(adresse.waitForExistence(timeout: 8))
        mac("browser", inhalt: adresse.label, warten: 120)
        siehtText("Ist alles am Computer?", warten: 20)
        foto("32-browser-fertig")
        tipp("Ja, alles da")
        siehtText("Alles drüben")
        tipp("Vom iPhone löschen")
        imSystemLoeschen()
        siehtText("ausgezogen", warten: 20)
        tipp("Fertig")
    }

    /// Ein sehr großes Video, einmal auf den Stick und einmal übers Kabel. Der Mac misst dabei den Arbeitsspeicher.
    func test9Riesig() {
        start(["-ziel", "/Volumes/STICK", "-langsam", "15"])
        waehle("Riesig.mov")
        tipp("Rüberspielen")
        tipp("Auf den USB-Stick")
        siehtText("Alles drüben", warten: 240)
        mac("riesig-stick")
        tipp("Am iPhone behalten")
        app.terminate()
        start()
        waehle("Riesig.mov")
        tipp("Rüberspielen")
        tipp("Auf den Computer")
        siehtText("Jetzt am Computer")
        mac("riesig-kabel", warten: 180)
        siehtText("Alles drüben", warten: 20)
        // Kopien sind da, also auf der Startseite nachträglich löschen.
        tipp("Am iPhone behalten")
        let spaeter = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'vom iPhone löschen'")).firstMatch
        XCTAssertTrue(spaeter.waitForExistence(timeout: 10))
        spaeter.tap()
        imSystemLoeschen()
        siehtText("Gelöscht. Fotos und Videos", warten: 20)
        foto("50-spaeter-geloescht")
    }

    func test8Auswahlfenster() {
        start(["-demo", "1"])
        waehle("IMG_4127.MOV")
        tipp("Rüberspielen")
        tipp("Auf den USB-Stick")
        sleep(4)
        foto("40-dateien-fenster")
        let suchen = app.buttons.matching(NSPredicate(format: "label == 'Durchsuchen'")).firstMatch
        if suchen.exists { suchen.tap(); sleep(2); foto("41-durchsuchen"); suchen.tap(); sleep(2); foto("42-durchsuchen") }
    }
}

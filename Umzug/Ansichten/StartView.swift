import SwiftUI
import UniformTypeIdentifiers

enum Seite: Hashable { case art(Art), alle, auswahl, verlauf }

/// Ein laufender Umzug als eigene Vollbildseite.
struct Umzugsblatt: Identifiable {
    let id = UUID()
    let lauf: Lauf
}

struct StartView: View {
    @Environment(Lager.self) private var lager
    @Environment(\.openURL) private var oeffneURL
    @AppStorage("hatStart") private var hatStart = false
    @ScaledMetric(relativeTo: .largeTitle) private var gross = 42.0
    @State private var weg: [Seite] = []
    @State private var blatt: Umzugsblatt?
    @State private var infoOffen = false
    @State private var ordnerOffen = false
    @State private var hinweis: String?
    @State private var vorschau: Stueck?
    @State private var loescht = false

    var body: some View {
        Group {
            if hatStart || lager.istBeispiel { haupt } else {
                WillkommenView { ohne in
                    Task {
                        if !ohne { await lager.erlauben() }
                        hatStart = true
                        lager.suchen()
                    }
                }
            }
        }
        .task {
            if hatStart || lager.istBeispiel { lager.suchen() }
            #if DEBUG
            if let pfad = UserDefaults.standard.string(forKey: "ordner"), lager.ordner.isEmpty { try? lager.ordnerDazu(URL(filePath: pfad)) }
            if let bild = UserDefaults.standard.string(forKey: "bild") { zeigen(bild) }
            #endif
        }
    }

    private var haupt: some View {
        NavigationStack(path: $weg) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(alignment: .top) {
                        kopf
                        Spacer()
                        Button { weg.append(.verlauf) } label: {
                            Image(systemName: "clock.arrow.circlepath").font(.title3).frame(width: 48, height: 48).foregroundStyle(Farbe.tinte).background(Farbe.karte, in: .circle)
                        }
                        .accessibilityLabel("Verlauf")
                    }
                    if lager.alle.isEmpty && !lager.sucht && !lager.darfLesen { gesperrt }
                    Laderaum(hoehe: 360) { weg.append(.art($0)) } info: { infoOffen = true }
                    if !lager.wartend.isEmpty { nochDa }
                    if lager.sucht { fortschritt }
                    if !lager.alle.isEmpty { platzSchaffen; groesste }
                    ordner
                }
                .padding(16)
            }
            .background(Farbe.papier)
            .foregroundStyle(Farbe.tinte)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Seite.self) { ListenView(seite: $0, rueber: starten) }
            .safeAreaInset(edge: .bottom, spacing: 0) { Auswahlleiste { weg.append(.auswahl) } rueber: { starten() } }
            .refreshable { lager.suchen(); try? await Task.sleep(for: .seconds(0.6)) }
        }
        .fullScreenCover(item: $blatt, onDismiss: { if lager.auswahl.isEmpty { weg = [] } }) { RueberView(lauf: $0.lauf).environment(lager) }
        .sheet(isPresented: $infoOffen) { AppsInfoView() }
        .sheet(item: $vorschau) { VorschauView(stueck: $0) }
        .fileImporter(isPresented: $ordnerOffen, allowedContentTypes: [.folder]) { ergebnis in
            guard case .success(let url) = ergebnis else { return }
            do { try lager.ordnerDazu(url) } catch { hinweis = error.localizedDescription }
        }
        .alert("Hinweis", isPresented: .init(get: { hinweis != nil }, set: { if !$0 { hinweis = nil } })) { Button("OK") {} } message: { Text(hinweis ?? "") }
    }

    private func starten() {
        let stuecke = lager.gewaehlt
        guard !stuecke.isEmpty else { return }
        blatt = Umzugsblatt(lauf: Lauf(stuecke, lager))
    }

    private var kopf: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(lager.frei.alsGroesse) frei").font(.system(size: gross, weight: .bold)).tracking(-1.6).lineLimit(1).minimumScaleFactor(0.6).monospacedDigit().contentTransition(.numericText()).accessibilityAddTraits(.isHeader)
            Text("von \(lager.gesamt.alsGroesse) am iPhone").foregroundStyle(Farbe.leise)
        }
    }

    private var gesperrt: some View {
        Zettel {
            Text("Umzug darf deine Fotos nicht sehen").font(.headline)
            Text("Erlaube in den Einstellungen unter „Fotos“ den vollen Zugriff, damit du Videos und Fotos rüberspielen kannst.").foregroundStyle(Farbe.leise)
            Button("Einstellungen öffnen") { oeffneURL(URL(string: UIApplication.openSettingsURLString)!) }.buttonStyle(Hauptknopf())
        }
    }

    private var nochDa: some View {
        let eintraege = lager.wartend
        let menge = eintraege.reduce(0) { $0 + $1.bytes }
        return Zettel {
            Text("\(anzahl(eintraege.count)) schon drüben, aber noch am iPhone").font(.headline)
            Text("Die Kopien sind geprüft. Lösch die Originale, dann \(eintraege.count == 1 ? "wird" : "werden") \(menge.alsGroesse) frei.").foregroundStyle(Farbe.leise)
            Button("Vom iPhone löschen") {
                let ids = Set(eintraege.map(\.stueck))
                loescht = true
                Task {
                    let dran = lager.alle.filter { ids.contains($0.id) }
                    do {
                        let weg = try await lager.loeschen(dran)
                        hinweis = weg.count < dran.count
                            ? "\(anzahl(dran.count - weg.count)) wurde seit dem Rüberspielen verändert und bleibt deshalb da. Spiel sie noch einmal rüber."
                            : "Gelöscht. Fotos und Videos liegen noch 30 Tage in der Fotos-App unter „Zuletzt gelöscht“. Leer das Album, dann ist der Platz sofort frei."
                    } catch {}
                    loescht = false
                }
            }
            .buttonStyle(Hauptknopf())
            .disabled(loescht)
        }
    }

    private var fortschritt: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(lager.zuPruefen == 0 ? "Schaut nach, was da ist" : "\(lager.geprueft) von \(lager.zuPruefen) angeschaut").font(.subheadline).foregroundStyle(Farbe.leise).monospacedDigit()
            ProgressView(value: Double(lager.geprueft), total: Double(max(1, lager.zuPruefen))).tint(Farbe.blau)
        }
    }

    private var platzSchaffen: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Wie viel Platz brauchst du?").font(.aufdruck(.title2)).tracking(-0.4).accessibilityAddTraits(.isHeader)
            HStack(spacing: 8) {
                ForEach([5, 10, 20], id: \.self) { gb in
                    Button {
                        lager.vorschlagen(Int64(gb) * 1_000_000_000)
                        weg.append(.auswahl)
                    } label: {
                        Text("\(gb)\u{00A0}GB").font(.aufdruck(.title3)).frame(maxWidth: .infinity, minHeight: 54).background(Farbe.karte, in: .rect(cornerRadius: 18))
                    }
                    .buttonStyle(KartonDruck())
                    .accessibilityLabel("\(gb) Gigabyte freimachen")
                }
            }
            Text("Umzug sucht dir die größten Sachen dafür heraus. Du entscheidest, was wirklich mitkommt.").font(.subheadline).foregroundStyle(Farbe.leise)
        }
    }

    private var groesste: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text("Die größten Brocken").font(.aufdruck(.title2)).tracking(-0.4).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Alle ansehen") { weg.append(.alle) }.font(.subheadline.weight(.semibold)).foregroundStyle(Farbe.knopf).frame(minHeight: 44)
            }
            VStack(spacing: 0) {
                ForEach(lager.alle.prefix(6)) { s in
                    if s.id != lager.alle.first?.id { Farbe.linie.frame(height: 1) }
                    Stueckzeile(stueck: s, istAn: lager.auswahl.contains(s.id)) { lager.umschalten(s) } vorschau: { vorschau = s }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Farbe.karte, in: .rect(cornerRadius: 22))
        }
    }

    private var ordner: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ordner aus „Dateien“").font(.aufdruck(.title2)).tracking(-0.4).accessibilityAddTraits(.isHeader)
            Text("Die sieht Umzug erst, wenn du sie ihm einmal zeigst. Am schnellsten: „Auf meinem iPhone“ wählen und auf „Öffnen“ tippen.").font(.subheadline).foregroundStyle(Farbe.leise)
            ForEach(lager.ordner) { o in
                HStack {
                    Image(systemName: "folder.fill").foregroundStyle(Farbe.blau)
                    Text(o.name)
                    Spacer()
                    Button("Entfernen") { lager.ordnerWeg(o) }.font(.subheadline.weight(.semibold)).foregroundStyle(Farbe.knopf).frame(minHeight: 44).accessibilityLabel("\(o.name) aus Umzug entfernen")
                }
            }
            Button { ordnerOffen = true } label: { Label("Ordner dazugeben", systemImage: "folder.badge.plus") }
                .buttonStyle(Nebenknopf())
                .background(Farbe.karte, in: .rect(cornerRadius: 18))
            if lager.nurCloud > 0 {
                Text("\(lager.nurCloud) Fotos und Videos liegen im Original nur in iCloud. Sie brauchen hier kaum Platz und fehlen deshalb in der Liste.").font(.footnote).foregroundStyle(Farbe.leise)
            }
        }
    }

    #if DEBUG
    private func zeigen(_ bild: String) {
        let vier = Array(lager.alle.prefix(4))
        switch bild {
        case "start", "willkommen": break
        case "gewaehlt": lager.auswahl = Set(vier.prefix(2).map(\.id))
        case "liste": lager.auswahl = Set(vier.prefix(3).map(\.id)); weg = [.art(.video)]
        case "vorschlag": lager.vorschlagen(10_000_000_000); weg = [.auswahl]
        case "info": infoOffen = true
        case "verlauf":
            for (i, s) in lager.alle.prefix(7).enumerated() { lager.merken(s, ziel: i % 3 == 0 ? "Computer übers Kabel, Vom iPhone/\(s.art.name)" : "SANDISK, Vom iPhone/\(s.art.name)/\(s.name)") }
            weg = [.verlauf]
        default:
            let lauf = Lauf(vier, lager)
            lauf.zeigen(bild)
            blatt = Umzugsblatt(lauf: lauf)
        }
    }
    #endif
}

/// Leiste unten, sobald etwas ausgewählt ist.
struct Auswahlleiste: View {
    @Environment(Lager.self) private var lager
    var ansehen: (() -> Void)?
    let rueber: () -> Void

    init(_ ansehen: (() -> Void)? = nil, rueber: @escaping () -> Void) {
        self.ansehen = ansehen
        self.rueber = rueber
    }

    var body: some View {
        let stuecke = lager.gewaehlt
        if !stuecke.isEmpty {
            VStack(spacing: 10) {
                HStack {
                    Text("\(stuecke.count) ausgewählt").font(.subheadline.weight(.semibold)).monospacedDigit().contentTransition(.numericText())
                    Spacer()
                    if let ansehen { Button("Ansehen", action: ansehen).font(.subheadline.weight(.semibold)).foregroundStyle(Farbe.knopf).frame(minHeight: 36) }
                    Button("Leeren") { lager.auswahl = [] }.font(.subheadline.weight(.semibold)).foregroundStyle(Farbe.knopf).frame(minHeight: 36).padding(.leading, 10)
                }
                Button("\(stuecke.reduce(0) { $0 + $1.bytes }.alsGroesse) rüberspielen", action: rueber).buttonStyle(Hauptknopf())
                    .accessibilityLabel("Rüberspielen, \(stuecke.count) Stück")
            }
            .foregroundStyle(Farbe.tinte)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background { Farbe.karte.ignoresSafeArea() }
            .overlay(alignment: .top) { Farbe.linie.frame(height: 1) }
            .transition(.move(edge: .bottom))
        }
    }
}

struct WillkommenView: View {
    let weiter: (_ ohneFotos: Bool) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(spacing: 6) {
                    HStack(spacing: 6) { Kartonflaeche(farbe: Farbe.karton(.foto)).frame(width: 112); Kartonflaeche(farbe: Farbe.karton(.aufnahme)) }.frame(width: 236, height: 70)
                    Kartonflaeche(farbe: Farbe.karton(.video), ecke: 18).frame(width: 236, height: 112)
                }
                .padding(.top, 36)
                Text("Dein iPhone ist voll? Dann zieht was aus.").font(.aufdruck(.largeTitle)).tracking(-1).accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: 16) {
                    punkt("magnifyingglass", "Umzug zeigt dir, welche Videos, Fotos und Dateien am meisten Platz brauchen.")
                    punkt("externaldrive.fill", "Du spielst sie auf einen USB-Stick oder den Computer rüber.")
                    punkt("checkmark.shield.fill", "Jede Kopie wird geprüft. Erst dann fragt Umzug, ob das Original vom iPhone weg soll.")
                }
                Text("Alles passiert auf deinen eigenen Geräten, nichts geht ins Internet.").foregroundStyle(Farbe.leise)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 4) {
                Button("Zugriff auf Fotos erlauben") { weiter(false) }.buttonStyle(Hauptknopf())
                Button("Nur Dateien verwenden") { weiter(true) }.buttonStyle(Nebenknopf())
            }
            .padding(.horizontal, 24)
            .background(Farbe.papier)
        }
        .foregroundStyle(Farbe.tinte)
        .background(Farbe.papier)
    }

    private func punkt(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: symbol).foregroundStyle(Farbe.blau).frame(width: 26)
            Text(text)
        }
    }
}

/// Ehrlich erklärt, wo eine App bei iOS nicht hinkommt.
struct AppsInfoView: View {
    @Environment(\.dismiss) private var zu

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("iOS lässt keine App in andere Apps hineinschauen. Diesen Teil kann Umzug also nur anzeigen, aufräumen musst du ihn selbst.").fixedSize(horizontal: false, vertical: true)
                    Text("So findest du die Platzfresser").font(.aufdruck(.title2)).tracking(-0.4).accessibilityAddTraits(.isHeader)
                    schritt("Einstellungen, Allgemein, iPhone-Speicher", "Dort stehen alle Apps nach Größe. „App auslagern“ macht Platz und behält deine Daten.")
                    schritt("WhatsApp", "Einstellungen, Speicher und Daten, Speicher verwalten. Dort liegen oft viele GB an alten Videos.")
                    schritt("TikTok, Instagram, Spotify", "Diese Apps sammeln Zwischenspeicher. Den leerst du in der jeweiligen App oder indem du sie neu installierst.")
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(Farbe.tinte)
            .background(Farbe.papier)
            .navigationTitle("Apps und iOS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { zu() } } }
        }
        .presentationDetents([.large])
    }

    private func schritt(_ titel: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titel).font(.headline)
            Text(text).foregroundStyle(Farbe.leise).fixedSize(horizontal: false, vertical: true)
        }
    }
}

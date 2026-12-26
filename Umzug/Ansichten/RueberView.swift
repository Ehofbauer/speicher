import SwiftUI

/// Der Umzug Schritt für Schritt: Wohin, übertragen, prüfen, löschen.
struct RueberView: View {
    @State var lauf: Lauf
    @Environment(Lager.self) private var lager
    @Environment(\.dismiss) private var zu
    @Environment(\.openURL) private var oeffneURL
    @State private var stickOffen = false
    @State private var direktLoeschen = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    switch lauf.schritt {
                    case .ziel: ziel
                    case .stick: stick
                    case .computer: computer
                    case .ergebnis: ergebnis
                    case .geschafft: geschafft
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Farbe.papier)
            .foregroundStyle(Farbe.tinte)
            .safeAreaInset(edge: .bottom, spacing: 0) { if lauf.schritt != .ziel { fuss } }
            .toolbar {
                if lauf.schritt == .ziel {
                    ToolbarItem(placement: .topBarLeading) { Button("Abbrechen") { schliessen() } }
                }
            }
            .toolbarBackground(Farbe.papier, for: .navigationBar)
        }
        .animation(.snappy, value: lauf.schritt)
        .fileImporter(isPresented: $stickOffen, allowedContentTypes: [.folder]) { if case .success(let url) = $0 { lauf.aufStick(url) } }
        .alert("Das geht so nicht", isPresented: .init(get: { lauf.hinweis != nil }, set: { if !$0 { lauf.hinweis = nil } })) { Button("OK") {} } message: { Text(lauf.hinweis ?? "") }
        .sensoryFeedback(.success, trigger: lauf.schritt) { _, neu in neu == .geschafft || (neu == .ergebnis && lauf.fehler.isEmpty) }
        .onDisappear { lauf.schliessen() }
    }

    private func schliessen() { lauf.schliessen(); zu() }

    private func ueberschrift(_ text: String, _ unter: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.aufdruck(.largeTitle)).tracking(-1).accessibilityAddTraits(.isHeader)
            if let unter { Text(unter).foregroundStyle(Farbe.leise) }
        }
    }

    // MARK: Wohin

    @ViewBuilder private var ziel: some View {
        ueberschrift("Wohin damit?", "\(anzahl(lauf.stuecke.filter { lauf.stand[$0.id] != .drueben }.count)), \((lauf.bytes - lauf.drueben.reduce(0) { $0 + $1.bytes }).alsGroesse)")
        wahl("externaldrive.fill", "Auf den USB-Stick", "Stick anstecken. Dann unten auf „Durchsuchen“, bis „Speicherorte“ da steht, Stick antippen und „Öffnen“.") {
            #if DEBUG
            if let pfad = UserDefaults.standard.string(forKey: "ziel") { return lauf.aufStick(URL(filePath: pfad)) }
            #endif
            stickOffen = true
        }
        wahl("laptopcomputer", "Auf den Computer", "MacBook oder Windows-PC, mit Kabel oder ohne im selben WLAN.") { lauf.anComputer() }
        if lauf.bearbeitete > 0 {
            Toggle(isOn: $lauf.mitOriginalen) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Unbearbeitete Originale mitnehmen").font(.headline)
                    Text(lauf.mitOriginalen
                         ? "\(lauf.bearbeitete) Stück hast du geschnitten oder bearbeitet. Die Fassung davor kommt in einen eigenen Unterordner."
                         : "Es kommt nur mit, was du am iPhone siehst. Nach dem Löschen ist die Fassung vor dem Schneiden weg.").font(.subheadline).foregroundStyle(Farbe.leise)
                }
            }
            .tint(Farbe.blau)
            .padding(18)
            .background(Farbe.karte, in: .rect(cornerRadius: 22))
        }
        Button("Ohne Kopie löschen") { direktLoeschen = true }
            .buttonStyle(Nebenknopf(farbe: Farbe.warnung))
            .confirmationDialog("Wirklich ohne Kopie löschen?", isPresented: $direktLoeschen, titleVisibility: .visible) {
                Button("\(anzahl(lauf.stuecke.count)) löschen", role: .destructive) {
                    Task { if (try? await lager.loeschen(lauf.stuecke)) != nil { schliessen() } }
                }
                Button("Abbrechen", role: .cancel) {}
            } message: { Text("Fotos und Videos liegen danach noch 30 Tage unter „Zuletzt gelöscht“. Dateien aus Ordnern sind sofort weg.") }
    }

    private func wahl(_ symbol: String, _ titel: String, _ text: String, _ aktion: @escaping () -> Void) -> some View {
        Button(action: aktion) {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.title2).foregroundStyle(.white).frame(width: 52, height: 52).background(Farbe.blau, in: .rect(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 3) {
                    Text(titel).font(.aufdruck(.title2))
                    Text(text).font(.subheadline).foregroundStyle(Farbe.leise)
                }
                Spacer(minLength: 0)
            }
            .multilineTextAlignment(.leading)
            .padding(18)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
            .background(Farbe.karte, in: .rect(cornerRadius: 22))
        }
        .buttonStyle(Antippen())
    }

    // MARK: Läuft

    @ViewBuilder private var stick: some View {
        ueberschrift("Spielt auf \(lauf.zielname)", "Lass den Stick stecken und die App offen.")
        Fahrt(anteil: lauf.anteil, ziel: "externaldrive.fill")
        menge
        Standliste(lauf: lauf)
    }

    private var menge: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(lauf.anteil.formatted(.percent.precision(.fractionLength(0)))).font(.aufdruck(.title)).contentTransition(.numericText())
            Spacer()
            Text("\(lauf.kopiert.alsGroesse) von \(lauf.bytes.alsGroesse)").foregroundStyle(Farbe.leise)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var computer: some View {
        if lauf.verbindung == nil {
            ueberschrift("Jetzt am Computer", "Such dir einen Weg aus. Umzug merkt selbst, welchen du nimmst.")
            Zettel {
                Label("Mit Kabel", systemImage: "cable.connector").font(.aufdruck(.title2))
                nummer(1, "iPhone am Mac oder PC anstecken und bei „Vertrauen“ zustimmen.")
                nummer(2, "Am Computer das Programm „Umzug“ öffnen.")
                nummer(3, "Dort auf „Holen“ klicken.")
            }
            Zettel {
                Label("Ohne Kabel im WLAN", systemImage: "wifi").font(.aufdruck(.title2))
                if let adresse = lauf.adresse {
                    Text("Öffne am Mac oder PC einen Browser und tipp das ein:")
                    Text(adresse.replacingOccurrences(of: "http://", with: "")).font(.title3.weight(.bold)).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1).textSelection(.enabled)
                } else {
                    Text("Das iPhone ist gerade in keinem WLAN. Verbinde es mit demselben WLAN wie den Computer.").foregroundStyle(Farbe.leise)
                }
            }
        } else {
            ueberschrift("Spielt auf den Computer", lauf.verbindung == .kabel ? "Lass das Kabel stecken und die App offen." : "Bleib im WLAN und lass die App offen.")
            Fahrt(anteil: lauf.anteil, ziel: "laptopcomputer")
            menge
            Standliste(lauf: lauf)
        }
    }

    private func nummer(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n).").font(.aufdruck(.headline)).foregroundStyle(Farbe.blau)
            Text(text)
        }
    }

    // MARK: Ergebnis

    @ViewBuilder private var ergebnis: some View {
        let da = lauf.drueben
        if !lauf.geladen.isEmpty {
            ueberschrift("Ist alles am Computer?", "Der Browser hat \(anzahl(lauf.geladen.count)) abgeholt. Schau in den Ordner Downloads, bevor du hier weitermachst.")
        } else if da.isEmpty {
            ueberschrift("Nichts übertragen", "Am iPhone ist noch alles da.")
        } else {
            ueberschrift(lauf.fehler.isEmpty ? "Alles drüben" : "\(da.count) von \(lauf.stuecke.count) drüben",
                         "\(da.reduce(0) { $0 + $1.bytes }.alsGroesse), jede Kopie ist geprüft.")
            Fahrt(anteil: 1, ziel: lauf.zielname == "Computer" ? "laptopcomputer" : "externaldrive.fill")
        }
        if !da.isEmpty, lauf.geladen.isEmpty { nachzaehlen }
        Standliste(lauf: lauf)
        if !da.isEmpty, lauf.geladen.isEmpty {
            Text("Verwendest du iCloud-Fotos? Dann verschwinden gelöschte Fotos auch dort und auf deinen anderen Geräten. Die Kopie bleibt.").font(.footnote).foregroundStyle(Farbe.leise)
        }
    }

    /// Damit man ohne Rechnen prüfen kann, ob wirklich alles da ist.
    private var nachzaehlen: some View {
        let z = lauf.dateienDrueben
        return Zettel {
            if let k = lauf.endkontrolle {
                Label(k.da == k.soll ? "Endkontrolle: \(k.da) von \(k.soll) Dateien da" : "Endkontrolle: nur \(k.da) von \(k.soll) Dateien da",
                      systemImage: k.da == k.soll ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.headline).foregroundStyle(k.da == k.soll ? Farbe.gut : Farbe.warnung)
            } else { Text("Zum Nachzählen").font(.headline) }
            zaehlzeile("Neu im Ordner „\(Zielordner.haupt)“", z.haupt)
            if z.originale > 0 { zaehlzeile("Neu im Unterordner „\(Zielordner.originale)“", z.originale) }
            if z.haupt > lauf.drueben.count { Text("Live Photos bestehen aus zwei Dateien, Bild und Video.").font(.footnote).foregroundStyle(Farbe.leise) }
        }
    }

    private func zaehlzeile(_ text: String, _ n: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text).foregroundStyle(Farbe.leise)
            Spacer(minLength: 12)
            Text(anzahl(n)).font(.body.weight(.semibold)).monospacedDigit().layoutPriority(1)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var geschafft: some View {
        ueberschrift("\(lauf.befreit.alsGroesse) ausgezogen", lauf.uebrig == 0 ? "Alles liegt drüben und ist nicht mehr in deiner Mediathek." : "\(anzahl(lauf.uebrig)) hat sich inzwischen geändert und bleibt sicherheitshalber am iPhone.")
        if lauf.stuecke.contains(where: { $0.ort == .mediathek || lager.istBeispiel }) {
            Zettel {
                Text("Ein Schritt noch, damit der Platz sofort frei ist").font(.aufdruck(.title2))
                Text("iOS hebt Gelöschtes 30 Tage auf. So leerst du es gleich:").foregroundStyle(Farbe.leise)
                nummer(1, "Fotos öffnen und ganz hinunter zu „Zuletzt gelöscht“.")
                nummer(2, "„Auswählen“ antippen.")
                nummer(3, "Unten „Alle löschen“.")
                Button("Fotos öffnen") { oeffneURL(URL(string: "photos-redirect://")!) }.buttonStyle(Hauptknopf())
            }
        }
    }

    // MARK: Knöpfe unten

    @ViewBuilder private var fuss: some View {
        VStack(spacing: 2) {
            switch lauf.schritt {
            case .ziel: EmptyView()
            case .stick: Button("Abbrechen") { lauf.abbrechen() }.buttonStyle(Nebenknopf())
            case .computer: Button(lauf.verbindung == nil ? "Zurück" : "Abbrechen") { lauf.abbrechen() }.buttonStyle(Nebenknopf())
            case .ergebnis:
                if !lauf.geladen.isEmpty {
                    Button("Ja, alles da") { lauf.geladenBestaetigen() }.buttonStyle(Hauptknopf())
                    Button("Nein, am iPhone lassen") { schliessen() }.buttonStyle(Nebenknopf())
                } else if !lauf.drueben.isEmpty {
                    Button("Vom iPhone löschen") { Task { await lauf.amIPhoneLoeschen(); if lauf.schritt == .geschafft { lager.auswahl = [] } } }.buttonStyle(Hauptknopf()).disabled(lauf.loescht)
                    if !lauf.fehler.isEmpty { Button("Rest noch einmal versuchen") { lauf.nochEinmal() }.buttonStyle(Nebenknopf()) }
                    Button("Am iPhone behalten") { lager.auswahl = []; schliessen() }.buttonStyle(Nebenknopf())
                } else {
                    Button("Noch einmal versuchen") { lauf.nochEinmal() }.buttonStyle(Hauptknopf())
                    Button("Schließen") { schliessen() }.buttonStyle(Nebenknopf())
                }
            case .geschafft: Button("Fertig") { schliessen() }.buttonStyle(Nebenknopf())
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .background(Farbe.papier)
    }
}

/// Ein Karton wandert vom iPhone zum Ziel. Wie weit er ist, zeigt den echten Fortschritt.
struct Fahrt: View {
    let anteil: Double
    let ziel: String

    var body: some View {
        GeometryReader { g in
            let strecke = g.size.width - 56 - 64 - 64
            ZStack(alignment: .bottomLeading) {
                Capsule().fill(Farbe.linie).frame(height: 4)
                Capsule().fill(Farbe.blau).frame(width: anteil >= 1 ? g.size.width : 64 + max(0, strecke + 56) * anteil, height: 4)
                Image(systemName: "iphone").font(.system(size: 44)).frame(width: 56).padding(.bottom, 10)
                Kartonflaeche(farbe: Farbe.paket, ecke: 9).frame(width: 56, height: 44).padding(.bottom, 8).offset(x: 64 + strecke * anteil)
                Image(systemName: ziel).font(.system(size: 40)).frame(width: 64).padding(.bottom, 12).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: 76)
        .animation(.linear(duration: 0.25), value: anteil)
        .accessibilityHidden(true)
    }
}

struct Standliste: View {
    let lauf: Lauf

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(lauf.stuecke) { s in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    zeichen(lauf.stand[s.id] ?? .wartet).frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).lineLimit(1).truncationMode(.middle)
                        if case .fehler(let text) = lauf.stand[s.id] { Text(text).font(.footnote).foregroundStyle(Farbe.warnung) }
                    }
                    Spacer(minLength: 8)
                    Text(s.bytes.alsGroesse).font(.aufdruck(.body, .bold)).monospacedDigit()
                }
                .padding(.vertical, 13)
                .accessibilityElement(children: .combine)
                if s.id != lauf.stuecke.last?.id { Farbe.linie.frame(height: 1) }
            }
        }
        .padding(.horizontal, 14)
        .background(Farbe.karte, in: .rect(cornerRadius: 22))
    }

    @ViewBuilder private func zeichen(_ stand: Lauf.Stand) -> some View {
        switch stand {
        case .wartet: Image(systemName: "circle.dashed").foregroundStyle(Farbe.leise).accessibilityLabel("Wartet")
        case .laeuft: ProgressView().controlSize(.small).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }.accessibilityLabel("Wird übertragen")
        case .geladen: Image(systemName: "arrow.down.circle").accessibilityLabel("Geladen")
        case .drueben: Image(systemName: "checkmark.circle.fill").foregroundStyle(Farbe.gut).accessibilityLabel("Drüben und geprüft")
        case .fehler: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Farbe.warnung).accessibilityLabel("Fehler")
        }
    }
}

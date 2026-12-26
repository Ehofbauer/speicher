import SwiftUI

private enum F {
    static let papier = zwei(0xF2F3F7, 0x0B0C10), karte = zwei(0xFFFFFF, 0x191B22), tinte = zwei(0x0C0D11, 0xF4F5F8)
    static let leise = zwei(0x636874, 0xA3A8B5), linie = zwei(0xE4E6EC, 0x2C2F39), gut = zwei(0x15803F, 0x4CD07D), warnung = zwei(0xC81E2B, 0xFF8585)
    static let blau = farbe(0x0A6CFF), karton = farbe(0xFF9F0A)

    private static func farbe(_ h: UInt32) -> Color { Color(red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255) }
    private static func zwei(_ hell: UInt32, _ dunkel: UInt32) -> Color {
        Color(NSColor(name: nil) { NSColor(farbe($0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dunkel : hell)) })
    }
}

struct HelferView: View {
    @EnvironmentObject private var h: Helfer

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            switch h.lage {
            case .keins:
                warten("Steck dein iPhone an", "Nimm ein Kabel, entsperr das iPhone und stimm bei „Diesem Computer vertrauen?“ zu.", nil)
            case .appZu:
                warten("iPhone ist angesteckt", "Öffne dort die App Umzug, wähl aus, was weg soll, und tipp auf „Rüberspielen“ und dann „Auf den Computer“.", 0.0)
            case .bereit, .laedt, .fertig:
                inhalt
            }
        }
        .padding(26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(F.papier)
        .foregroundStyle(F.tinte)
        .animation(.easeOut(duration: 0.25), value: h.lage)
        .sheet(item: $h.gross) { g in
            VStack(spacing: 14) {
                Image(nsImage: g.bild).resizable().scaledToFit().frame(maxWidth: 560, maxHeight: 560).clipShape(RoundedRectangle(cornerRadius: 12))
                Text("Standbild vom iPhone. Sobald die Datei geholt ist, öffnet sie ein Klick auf den Namen.").foregroundStyle(F.leise)
                Button("Fertig") { h.gross = nil }.keyboardShortcut(.cancelAction)
            }
            .padding(20)
        }
        .alert("Hinweis", isPresented: .init(get: { h.hinweis != nil }, set: { if !$0 { h.hinweis = nil } })) { Button("OK") {} } message: { Text(h.hinweis ?? "") }
    }

    private func dateien(_ n: Int) -> String { n == 1 ? "1 Datei" : "\(n) Dateien" }

    private func titel(_ text: String, _ unter: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.system(size: 32, weight: .bold)).tracking(-0.8).accessibilityAddTraits(.isHeader)
            Text(unter).font(.title3).foregroundStyle(F.leise).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func warten(_ a: String, _ b: String, _ anteil: Double?) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            titel(a, b)
            Fahrt(anteil: anteil).padding(.top, 30)
            Spacer()
        }
    }

    @ViewBuilder private var inhalt: some View {
        let n = h.angebote.count
        switch h.lage {
        case .fertig: titel("Alles da", "\(dateien(h.ordnerDa)) im Ordner „\(Empfang.ordner)“\(h.originaleDa > 0 ? ", dazu \(h.originaleDa) unbearbeitete Originale im Unterordner" : ""). Endkontrolle: \(n) von \(n) da. Klick auf einen Namen, um es anzuschauen.")
        case .laedt: titel("Holt vom iPhone", "Lass das Kabel stecken und die App am iPhone offen.")
        default: titel("\(n == 1 ? "1 Datei wartet" : "\(n) Dateien warten")", h.fehler > 0 ? "Nicht alles hat geklappt. Klick noch einmal auf „Holen“." : "Zusammen \(groesse(h.bytes)).")
        }
        Fahrt(anteil: h.lage == .fertig ? 1 : h.bytes > 0 ? min(1, Double(h.geladen) / Double(h.bytes)) : 0)
        if h.lage == .laedt { Text("\(groesse(h.geladen)) von \(groesse(h.bytes))").monospacedDigit().foregroundStyle(F.leise) }
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(h.angebote) { a in
                    Button { h.anschauen(a) } label: {
                        HStack(spacing: 14) {
                            ZStack {
                                F.blau
                                if let b = h.bilder[a.n] { Image(nsImage: b).resizable().scaledToFill() }
                                if ["mov", "mp4", "m4v"].contains((a.name as NSString).pathExtension.lowercased()) {
                                    Image(systemName: "play.fill").font(.system(size: 12)).foregroundStyle(.white).frame(width: 26, height: 26).background(.black.opacity(0.45), in: Circle())
                                }
                            }
                            .frame(width: 50, height: 50)
                            .clipShape(RoundedRectangle(cornerRadius: 11))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(a.name).fontWeight(.semibold).lineLimit(1).truncationMode(.middle)
                                Text((a.ordner.isEmpty ? "" : "Original, ") + Date(timeIntervalSince1970: a.zeit).formatted(date: .abbreviated, time: .omitted)).font(.callout).foregroundStyle(F.leise)
                                if case .fehler(let t) = h.stand[a.n] { Text(t).font(.callout).foregroundStyle(F.warnung) }
                            }
                            Spacer()
                            Text(groesse(a.bytes)).fontWeight(.semibold).monospacedDigit()
                            zeichen(h.stand[a.n] ?? .offen).frame(width: 20)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 8)
                    .accessibilityLabel("\(a.name), \(groesse(a.bytes)), anschauen")
                    if a.n != h.angebote.last?.n { Rectangle().fill(F.linie).frame(height: 1) }
                }
            }
            .padding(.horizontal, 14)
            .background(F.karte, in: RoundedRectangle(cornerRadius: 16))
        }
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(h.lage == .bereit ? "Hier wird gespeichert" : "Speicherort").foregroundStyle(F.leise)
                    Text(h.ziel.lastPathComponent).font(.system(size: 19, weight: .bold)).lineLimit(1).truncationMode(.middle).help(h.ziel.path)
                    Text("im Ordner „\(Empfang.ordner)“").foregroundStyle(F.leise)
                }
                Spacer()
                if h.lage == .bereit { Button("Ändern") { h.ordnerWaehlen() }.controlSize(.large) }
            }
            // Ein angesteckter Stick lässt sich mit einem Klick nehmen.
            if h.lage == .bereit {
                ForEach(h.sticks.filter { !h.ziel.path.hasPrefix($0.path) }, id: \.self) { stick in
                    Button("Lieber auf den Stick „\(stick.lastPathComponent)“") { h.ziel = stick }.buttonStyle(.link)
                }
            }
        }
        .padding(16)
        .background(F.karte, in: RoundedRectangle(cornerRadius: 16))
        switch h.lage {
        case .bereit: Button(h.offen.count == h.angebote.count ? "Holen" : "Rest holen") { h.holen() }.buttonStyle(Blauknopf()).keyboardShortcut(.defaultAction)
        case .laedt: Button("Abbrechen") { h.abbrechen() }.controlSize(.large).frame(maxWidth: .infinity)
        default: Button("Im Finder zeigen") { NSWorkspace.shared.open(h.ziel.appendingPathComponent(Empfang.ordner)) }.buttonStyle(Blauknopf())
        }
    }

    @ViewBuilder private func zeichen(_ s: Helfer.Stand) -> some View {
        switch s {
        case .offen: Image(systemName: "circle.dashed").foregroundStyle(F.leise)
        case .laeuft: ProgressView().controlSize(.small)
        case .da: Image(systemName: "checkmark.circle.fill").foregroundStyle(F.gut)
        case .fehler: Image(systemName: "exclamationmark.circle.fill").foregroundStyle(F.warnung)
        }
    }
}

private struct Blauknopf: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
            .background(F.blau, in: RoundedRectangle(cornerRadius: 12))
            .brightness(configuration.isPressed ? -0.1 : 0)
    }
}

private struct Fahrt: View {
    /// Nil: noch kein iPhone da, also auch kein Karton.
    let anteil: Double?

    var body: some View {
        GeometryReader { g in
            let strecke = g.size.width - 50 - 80 - 60
            ZStack(alignment: .bottomLeading) {
                Capsule().fill(F.linie).frame(height: 4)
                if let anteil, anteil > 0 { Capsule().fill(F.blau).frame(width: anteil >= 1 ? g.size.width : 56 + (strecke + 56) * anteil, height: 4) }
                Image(systemName: "iphone").font(.system(size: 46)).frame(width: 50).opacity(anteil == nil ? 0.35 : 1).padding(.bottom, 10)
                if let anteil {
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(F.karton)
                        Rectangle().fill(.white.opacity(0.26)).frame(height: 7)
                        Rectangle().fill(.white.opacity(0.85)).frame(width: 10, height: 27).padding(.leading, 11)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 9)).frame(width: 56, height: 44).padding(.bottom, 8).offset(x: 56 + strecke * anteil)
                }
                Image(systemName: "laptopcomputer").font(.system(size: 50)).padding(.bottom, 10).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .frame(height: 74)
        .animation(.linear(duration: 0.25), value: anteil)
        .accessibilityHidden(true)
    }
}

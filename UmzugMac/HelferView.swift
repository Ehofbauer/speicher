import SwiftUI

private enum F {
    static let papier = zwei(0xDFE8EE, 0x0F1C2B), karte = zwei(0xF6F9FB, 0x1A2A3C), tinte = zwei(0x13263A, 0xEDF3F7)
    static let leise = zwei(0x4D6175, 0xA3B5C6), linie = zwei(0xC3D0DA, 0x2C4056), gut = zwei(0x14735A, 0x6FD0AE), warnung = zwei(0xB3261E, 0xFF9C8F)
    static let karton = zwei(0xCF9A5B, 0xD5A264), kante = zwei(0xA4713A, 0xA8763F), deckel = zwei(0xDDB07A, 0xE2B884), stift = farbe(0x24160A), band = farbe(0xE0523B)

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
        .alert("Zu wenig Platz", isPresented: .init(get: { h.hinweis != nil }, set: { if !$0 { h.hinweis = nil } })) { Button("OK") {} } message: { Text(h.hinweis ?? "") }
    }

    private func titel(_ text: String, _ unter: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.system(size: 32, weight: .heavy).width(.condensed)).accessibilityAddTraits(.isHeader)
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
        case .fertig: titel("Alles da", "\(n == 1 ? "Die Datei ist" : "Alle \(n) Dateien sind") geprüft. Am iPhone kannst du die Originale jetzt löschen.")
        case .laedt: titel("Holt vom iPhone", "Lass das Kabel stecken und die App am iPhone offen.")
        default: titel("\(n == 1 ? "1 Datei wartet" : "\(n) Dateien warten")", h.fehler > 0 ? "Nicht alles hat geklappt. Klick noch einmal auf „Holen“." : "Zusammen \(groesse(h.bytes)).")
        }
        Fahrt(anteil: h.lage == .fertig ? 1 : h.bytes > 0 ? min(1, Double(h.geladen) / Double(h.bytes)) : 0)
        if h.lage == .laedt { Text("\(groesse(h.geladen)) von \(groesse(h.bytes))").monospacedDigit().foregroundStyle(F.leise) }
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(h.angebote) { a in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        zeichen(h.stand[a.n] ?? .offen).frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.name).lineLimit(1).truncationMode(.middle)
                            if case .fehler(let t) = h.stand[a.n] { Text(t).font(.callout).foregroundStyle(F.warnung) }
                        }
                        Spacer()
                        Text(groesse(a.bytes)).fontWeight(.semibold).monospacedDigit()
                    }
                    .padding(.vertical, 9)
                    Rectangle().fill(F.linie).frame(height: 1)
                }
            }
        }
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Kommt nach").font(.callout).foregroundStyle(F.leise)
                Text("\(h.ziel.lastPathComponent), Ordner „Vom iPhone“").fontWeight(.medium).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            switch h.lage {
            case .bereit:
                Button("Ändern") { h.ordnerWaehlen() }
                Button("Holen") { h.holen() }.buttonStyle(Kartonknopf()).keyboardShortcut(.defaultAction)
            case .laedt: Button("Abbrechen") { h.abbrechen() }
            default: Button("Im Finder zeigen") { NSWorkspace.shared.open(h.ziel.appendingPathComponent("Vom iPhone")) }.buttonStyle(Kartonknopf())
            }
        }
    }

    @ViewBuilder private func zeichen(_ s: Helfer.Stand) -> some View {
        switch s {
        case .offen: Image(systemName: "square.dashed").foregroundStyle(F.leise)
        case .laeuft: ProgressView().controlSize(.small)
        case .da: Image(systemName: "checkmark.square.fill").foregroundStyle(F.gut)
        case .fehler: Image(systemName: "exclamationmark.square.fill").foregroundStyle(F.warnung)
        }
    }
}

private struct Kartonknopf: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.headline).foregroundStyle(F.stift).padding(.horizontal, 22).frame(minHeight: 38)
            .background {
                RoundedRectangle(cornerRadius: 7).fill(F.kante).offset(y: configuration.isPressed ? 0 : 3)
                RoundedRectangle(cornerRadius: 7).fill(F.karton)
            }
            .offset(y: configuration.isPressed ? 3 : 0)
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
                if let anteil, anteil > 0 { Capsule().fill(F.kante).frame(width: anteil >= 1 ? g.size.width : 56 + (strecke + 56) * anteil, height: 4) }
                Image(systemName: "iphone").font(.system(size: 46)).frame(width: 50).opacity(anteil == nil ? 0.35 : 1).padding(.bottom, 10)
                if let anteil {
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(F.karton)
                        Rectangle().fill(F.deckel).frame(height: 5)
                        Rectangle().fill(F.band).frame(width: 9, height: 30).padding(.leading, 9)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 3)).frame(width: 56, height: 42).padding(.bottom, 8).offset(x: 56 + strecke * anteil)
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

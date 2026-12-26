import SwiftUI
import UniformTypeIdentifiers

/// Überblick: ein schmaler Balken für den ganzen Speicher, darunter jede Kategorie als Zeile zum Hineintippen.
struct Kategorien: View {
    @Environment(Lager.self) private var lager
    @Environment(\.dynamicTypeSize) private var schrift
    let oeffnen: (Art) -> Void
    let info: () -> Void

    private var fest: Int64 { max(0, lager.gesamt - lager.frei - lager.beweglich) }
    /// „Dateien“ bleibt immer stehen, damit man dort Ordner dazugeben kann.
    private var arten: [Art] {
        Art.allCases.filter { (lager.summen[$0] ?? 0) > 0 || $0 == .datei }.sorted { (lager.summen[$0] ?? 0) > (lager.summen[$1] ?? 0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            balken.padding(.vertical, 16)
            ForEach(arten) { art in
                Button { oeffnen(art) } label: {
                    zeile(art.name, unter(art), lager.summen[art] ?? 0) { Artsymbol(art: art) }
                }
                .buttonStyle(Antippen())
                Farbe.linie.frame(height: 1).padding(.leading, 54)
            }
            Button(action: info) {
                zeile("Apps und iOS", "Selbst aufräumen", fest) {
                    Image(systemName: "square.grid.2x2.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(Farbe.leise)
                        .frame(width: 40, height: 40).background(Farbe.fest, in: .rect(cornerRadius: 11))
                }
            }
            .buttonStyle(Antippen())
        }
        .padding(.horizontal, 16)
        .background(Farbe.karte, in: .rect(cornerRadius: 22))
        .animation(.snappy, value: lager.summen)
    }

    private func unter(_ art: Art) -> String {
        let n = lager.anzahlen[art] ?? 0
        if art == .datei, lager.ordner.isEmpty, n == 0 { return "Ordner auswählen" }
        return "\(n.formatted()) Stück"
    }

    private func zeile(_ titel: String, _ unter: String, _ bytes: Int64, @ViewBuilder _ symbol: () -> some View) -> some View {
        HStack(spacing: 14) {
            symbol()
            // Bei sehr großer Schrift rutscht die Größe unter den Namen.
            let anordnung = schrift.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 1)) : AnyLayout(HStackLayout(spacing: 8))
            anordnung {
                VStack(alignment: .leading, spacing: 1) {
                    Text(titel).font(.body.weight(.semibold))
                    Text(unter).font(.footnote).foregroundStyle(Farbe.leise)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if bytes > 0 { Text(bytes.alsGroesse).font(.body.weight(.semibold)).monospacedDigit().lineLimit(1).layoutPriority(1) }
            }
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Farbe.leise.opacity(0.7))
        }
        .padding(.vertical, 11)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// Feste Reihenfolge, damit eine Farbe immer an derselben Stelle steht. Leer heißt frei.
    private var balken: some View {
        GeometryReader { g in
            let teile = Art.allCases.compactMap { a in (lager.summen[a] ?? 0) > 0 ? (Farbe.art(a), lager.summen[a]!) : nil } + [(Farbe.leise.opacity(0.45), fest)]
            let platz = g.size.width - CGFloat(teile.count) * 2
            HStack(spacing: 2) {
                ForEach(Array(teile.enumerated()), id: \.offset) { _, t in
                    t.0.frame(width: max(3, platz * CGFloat(t.1) / CGFloat(max(1, lager.gesamt))))
                }
                Spacer(minLength: 0)
            }
            .frame(width: g.size.width, alignment: .leading)
            .background(Farbe.fest)
            .clipShape(.rect(cornerRadius: 7))
        }
        .frame(height: 18)
        .accessibilityHidden(true)
    }
}

/// Ordner aus der Dateien-App zeigen und wieder entfernen.
struct OrdnerVerwaltung: View {
    @Environment(Lager.self) private var lager
    @State private var offen = false
    @State private var hinweis: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if lager.ordner.isEmpty {
                Text("Welche Ordner soll Umzug anschauen?").font(.headline)
                Text("Tipp auf „Auf meinem iPhone“ und dann auf „Öffnen“, so sieht Umzug alles auf einmal.").foregroundStyle(Farbe.leise)
            }
            ForEach(lager.ordner) { o in
                HStack {
                    Image(systemName: "folder.fill").foregroundStyle(Farbe.art(.datei))
                    Text(o.name).lineLimit(1)
                    Spacer()
                    Button("Entfernen") { lager.ordnerWeg(o) }.font(.subheadline.weight(.semibold)).foregroundStyle(Farbe.knopf).frame(minHeight: 44).accessibilityLabel("\(o.name) aus Umzug entfernen")
                }
            }
            if lager.ordner.isEmpty {
                Button("Ordner auswählen") { offen = true }.buttonStyle(Hauptknopf())
            } else {
                Button("Weiteren Ordner auswählen") { offen = true }.buttonStyle(Nebenknopf())
            }
        }
        .padding(16)
        .background(Farbe.karte, in: .rect(cornerRadius: 22))
        .fileImporter(isPresented: $offen, allowedContentTypes: [.folder]) { ergebnis in
            guard case .success(let url) = ergebnis else { return }
            do { try lager.ordnerDazu(url) } catch { hinweis = error.localizedDescription }
        }
        .alert("Das geht so nicht", isPresented: .init(get: { hinweis != nil }, set: { if !$0 { hinweis = nil } })) { Button("OK") {} } message: { Text(hinweis ?? "") }
    }
}

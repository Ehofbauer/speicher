import SwiftUI

/// Der Speicher als Laderaum: unten fest verbaut Apps und iOS, darauf die Kartons, oben die freie Luft.
/// Die Kartons sind untereinander verhältnismäßig groß. Apps und iOS bleiben klein, weil man dort nichts tun kann.
struct Laderaum: View {
    @Environment(Lager.self) private var lager
    let hoehe: CGFloat
    let oeffnen: (Art) -> Void
    let info: () -> Void
    @ScaledMetric(relativeTo: .body) private var mindest = 50.0
    @Environment(\.dynamicTypeSize) private var schrift

    private struct Reihe: Identifiable {
        let arten: [Art]
        var hoehe: CGFloat
        var id: String { arten.map(\.rawValue).joined() }
    }

    private var fest: Int64 { max(0, lager.gesamt - lager.frei - lager.beweglich) }

    var body: some View {
        let (reihen, boden, luft) = aufteilen()
        VStack(spacing: 3) {
            Color.clear.frame(height: luft)
            ForEach(reihen) { reihe in
                GeometryReader { g in HStack(spacing: 3) {
                    ForEach(reihe.arten) { art in
                        Button { oeffnen(art) } label: {
                            Karton(art: art, bytes: lager.summen[art] ?? 0, anzahl: lager.anzahlen[art] ?? 0, flach: reihe.hoehe < 84)
                        }
                        .buttonStyle(KartonDruck())
                        .frame(width: max(0, anteil(art, reihe) * (g.size.width - CGFloat(reihe.arten.count - 1) * 3)))
                    }
                } }
                .frame(height: reihe.hoehe)
            }
            Button(action: info) {
                HStack(spacing: 8) {
                    Text("Apps und iOS").font(.aufdruck(.headline, .bold))
                    Image(systemName: "info.circle").font(.footnote)
                    Spacer()
                    Text(fest.alsGroesse).font(.aufdruck(.headline, .bold)).monospacedDigit()
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Farbe.tinte)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Farbe.fest, in: .rect(cornerRadius: 4))
            }
            .buttonStyle(.plain)
            .frame(height: boden)
            .accessibilityHint("Erklärt, was die App hier nicht löschen darf")
        }
        .padding(8)
        .background(Farbe.karte, in: .rect(cornerRadii: .init(topLeading: 22, bottomLeading: 12, bottomTrailing: 12, topTrailing: 22)))
        .animation(.spring(duration: 0.6, bounce: 0.18), value: lager.summen)
    }

    private func anteil(_ art: Art, _ reihe: Reihe) -> CGFloat {
        guard reihe.arten.count > 1 else { return 1 }
        let summe = reihe.arten.reduce(0.0) { $0 + Double(lager.summen[$1] ?? 0) }
        // Schmäler als ein Drittel wäre die Schrift nicht mehr lesbar.
        return min(0.64, max(0.36, Double(lager.summen[art] ?? 0) / max(1, summe)))
    }

    private func aufteilen() -> ([Reihe], CGFloat, CGFloat) {
        let da = Art.allCases.filter { (lager.summen[$0] ?? 0) > 0 }.sorted { lager.summen[$0]! < lager.summen[$1]! }
        // Kleine Kartons oben zu zweit nebeneinander, der größte unten allein.
        var gruppen: [[Art]] = []
        // Bei sehr großer Schrift bekommt jeder Karton eine eigene Zeile.
        var rest = schrift.isAccessibilitySize ? [] : da
        if schrift.isAccessibilitySize { gruppen = da.map { [$0] } }
        else if rest.count % 2 == 0, rest.count > 1 { let gross = rest.removeLast(); let zweiter = rest.removeLast(); gruppen = [[zweiter], [gross]] }
        else if let gross = rest.popLast() { gruppen = [[gross]] }
        while rest.count > 1 { gruppen.insert([rest.removeLast(), rest.removeLast()], at: 0) }
        if let letzter = rest.popLast() { gruppen.insert([letzter], at: 0) }

        let boden = max(48, mindest * 0.9)
        let luft = min(80, max(8, Double(hoehe) * Double(lager.frei) / Double(max(1, lager.gesamt))))
        let raum = max(Double(hoehe) - boden - luft - Double(gruppen.count + 1) * 3, mindest * Double(gruppen.count))
        let summe = max(1, Double(lager.beweglich))
        var hoehen = gruppen.map { g in raum * g.reduce(0.0) { $0 + Double(lager.summen[$1] ?? 0) } / summe }
        // Was zu klein zum Antippen wäre, wird angehoben. Den Platz dafür geben die großen Kartons anteilig her.
        let klein = hoehen.indices.filter { hoehen[$0] < mindest }
        let gross = hoehen.indices.filter { hoehen[$0] >= mindest }
        let uebrig = raum - Double(klein.count) * mindest
        let summeGross = max(1, gross.reduce(0) { $0 + hoehen[$1] })
        for i in klein { hoehen[i] = mindest }
        for i in gross { hoehen[i] = max(mindest, uebrig * hoehen[i] / summeGross) }
        return (zip(gruppen, hoehen).map { Reihe(arten: $0, hoehe: $1) }, boden, luft)
    }
}

/// Ein Umzugskarton mit farbigem Klebeband.
struct Karton: View {
    let art: Art
    let bytes: Int64
    let anzahl: Int
    var flach = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Kartonflaeche(band: Farbe.band(art))
            Group {
                if flach {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) { titel; Spacer(minLength: 8); groesse }
                        VStack(alignment: .leading, spacing: 0) { titel; groesse }
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        titel
                        Spacer(minLength: 0)
                        Text(bytes.alsGroesse).font(.aufdruck(.title))
                        Text(anzahl == 1 ? "1 Stück" : "\(anzahl) Stück").font(.footnote.weight(.medium))
                    }
                    .padding(.vertical, 10)
                }
            }
            .padding(.leading, 26)
            .padding(.trailing, 10)
        }
        .foregroundStyle(Farbe.stift)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(art.name), \(bytes.alsGroesse), \(anzahl) Stück")
    }

    private var titel: some View { Text(art.name).font(.aufdruck(.headline, .bold)) }
    private var groesse: some View { Text(bytes.alsGroesse).font(.aufdruck(.headline)).monospacedDigit() }
}

/// Karton von vorne: Deckelkante oben, Klebeband links herunter.
struct Kartonflaeche: View {
    let band: Color

    var body: some View {
        Canvas { bild, groesse in
            let r = CGRect(origin: .zero, size: groesse)
            bild.clip(to: Path(roundedRect: r, cornerRadius: 4))
            bild.fill(Path(r), with: .color(Farbe.karton))
            bild.fill(Path(CGRect(x: 0, y: 0, width: r.width, height: 5)), with: .color(Farbe.deckel))
            bild.fill(Path(CGRect(x: 0, y: r.height - 3, width: r.width, height: 3)), with: .color(Farbe.kante))
            // Klebeband mit gezackter Abrisskante.
            let ende = min(r.height, max(26, r.height * 0.72))
            var streifen = Path()
            streifen.move(to: CGPoint(x: 9, y: 0))
            streifen.addLine(to: CGPoint(x: 9, y: ende))
            for i in 0..<4 {
                streifen.addLine(to: CGPoint(x: 9 + Double(i) * 2.5 + 1.25, y: ende - 3))
                streifen.addLine(to: CGPoint(x: 9 + Double(i + 1) * 2.5, y: ende))
            }
            streifen.addLine(to: CGPoint(x: 19, y: 0))
            streifen.closeSubpath()
            bild.fill(streifen, with: .color(band))
        }
        .accessibilityHidden(true)
    }
}

struct KartonDruck: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.06 : 0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

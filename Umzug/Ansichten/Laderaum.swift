import SwiftUI

/// Der Speicher als Laderaum: unten fest verbaut Apps und iOS, darauf die Kartons, oben die freie Luft.
/// Alle Höhen sind echt verhältnismäßig, nur sehr kleine Kartons bekommen eine Mindesthöhe zum Antippen.
struct Laderaum: View {
    @Environment(Lager.self) private var lager
    let hoehe: CGFloat
    let oeffnen: (Art) -> Void
    let info: () -> Void
    @ScaledMetric(relativeTo: .body) private var mindest = 50.0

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
        var rest = da
        if rest.count % 2 == 0, rest.count > 1 { gruppen = []; let gross = rest.removeLast(); let zweiter = rest.removeLast(); gruppen = [[zweiter], [gross]] }
        else if let gross = rest.popLast() { gruppen = [[gross]] }
        while rest.count > 1 { gruppen.insert([rest.removeLast(), rest.removeLast()], at: 0) }
        if let letzter = rest.popLast() { gruppen.insert([letzter], at: 0) }

        let gesamt = Double(max(1, lager.gesamt))
        let nutzbar = Double(hoehe) - Double(gruppen.count + 1) * 3
        var hoehen = gruppen.map { g in max(mindest, nutzbar * g.reduce(0.0) { $0 + Double(lager.summen[$1] ?? 0) } / gesamt) }
        var boden = max(44, nutzbar * Double(fest) / gesamt)
        var luft = max(6, nutzbar * Double(lager.frei) / gesamt)
        // Was die Mindesthöhen zu viel brauchen, geben die großen Flächen wieder her.
        var zuViel = hoehen.reduce(0, +) + boden + luft - nutzbar
        if zuViel > 0 { let ab = min(zuViel, max(0, boden - 44)); boden -= ab; zuViel -= ab }
        if zuViel > 0 { let ab = min(zuViel, max(0, luft - 6)); luft -= ab; zuViel -= ab }
        if zuViel > 0, let i = hoehen.indices.max(by: { hoehen[$0] < hoehen[$1] }) { hoehen[i] = max(mindest, hoehen[i] - zuViel) }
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

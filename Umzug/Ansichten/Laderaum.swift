import SwiftUI

/// Der Speicher als Laderaum: unten fest verbaut Apps und iOS, darauf die Kartons, oben die freie Luft.
/// Die Kartons sind untereinander verhältnismäßig groß. Apps und iOS bleiben klein, weil man dort nichts tun kann.
struct Laderaum: View {
    @Environment(Lager.self) private var lager
    let hoehe: CGFloat
    let oeffnen: (Art) -> Void
    let info: () -> Void
    @ScaledMetric(relativeTo: .body) private var mindest = 54.0
    @Environment(\.dynamicTypeSize) private var schrift

    private struct Reihe: Identifiable {
        let arten: [Art]
        var hoehe: CGFloat
        var id: String { arten.map(\.rawValue).joined() }
    }

    private var fest: Int64 { max(0, lager.gesamt - lager.frei - lager.beweglich) }

    var body: some View {
        let (reihen, boden, luft) = aufteilen()
        VStack(spacing: 5) {
            Color.clear.frame(height: luft)
            ForEach(reihen) { reihe in
                GeometryReader { g in HStack(spacing: 5) {
                    ForEach(reihe.arten) { art in
                        Button { oeffnen(art) } label: {
                            Karton(art: art, bytes: lager.summen[art] ?? 0, anzahl: lager.anzahlen[art] ?? 0, flach: reihe.hoehe < 96)
                        }
                        .buttonStyle(KartonDruck())
                        .frame(width: max(0, anteil(art, reihe) * (g.size.width - CGFloat(reihe.arten.count - 1) * 5)))
                    }
                } }
                .frame(height: reihe.hoehe)
            }
            Button(action: info) {
                HStack(spacing: 8) {
                    Text("Apps und iOS").font(.callout.weight(.semibold))
                    Image(systemName: "info.circle").font(.footnote)
                    Spacer()
                    Text(fest.alsGroesse).font(.aufdruck(.headline)).tracking(-0.3).monospacedDigit()
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Farbe.tinte)
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Farbe.fest, in: .rect(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .frame(height: boden)
            .accessibilityHint("Erklärt, was die App hier nicht löschen darf")
        }
        .padding(10)
        .background(Farbe.karte, in: .rect(cornerRadius: 24))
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
        let raum = max(Double(hoehe) - boden - luft - Double(gruppen.count + 1) * 5, mindest * Double(gruppen.count))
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

/// Ein Umzugskarton mit Klebeband, jede Art hat ihre Farbe.
struct Karton: View {
    let art: Art
    let bytes: Int64
    let anzahl: Int
    var flach = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            Kartonflaeche(farbe: Farbe.karton(art))
            Group {
                if flach {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) { titel; Spacer(minLength: 10); groesse }
                        VStack(alignment: .leading, spacing: 0) { titel; groesse }
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(bytes.alsGroesse).font(.aufdruck(.title)).tracking(-0.6).monospacedDigit()
                        titel
                        Spacer(minLength: 0)
                        Text(anzahl == 1 ? "1 Stück" : "\(anzahl) Stück").font(.footnote.weight(.medium))
                    }
                    .padding(.top, 16)
                    .padding(.bottom, 12)
                }
            }
            .padding(.leading, 38)
            .padding(.trailing, 14)
        }
        .foregroundStyle(Farbe.aufKarton(art))
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(art.name), \(bytes.alsGroesse), \(anzahl) Stück")
    }

    private var titel: some View { Text(art.kurz).font(.callout.weight(.semibold)) }
    private var groesse: some View { Text(bytes.alsGroesse).font(.aufdruck(.headline)).tracking(-0.3).monospacedDigit() }
}

/// Karton von vorne: hellere Deckelkante, weißes Klebeband mit gezackter Abrisskante.
struct Kartonflaeche: View {
    let farbe: Color
    var ecke = 14.0

    var body: some View {
        Canvas { bild, g in
            let r = CGRect(origin: .zero, size: g)
            bild.clip(to: Path(roundedRect: r, cornerRadius: min(ecke, g.height / 3), style: .continuous))
            bild.fill(Path(r), with: .color(farbe))
            let deckel = min(9, g.height * 0.16)
            bild.fill(Path(CGRect(x: 0, y: 0, width: g.width, height: deckel)), with: .color(.white.opacity(0.26)))
            let links = min(16, g.width * 0.2), breit = min(12, g.width * 0.18)
            let ende = min(g.height - 6, max(24, g.height * 0.62))
            var band = Path()
            band.move(to: CGPoint(x: links, y: 0))
            band.addLine(to: CGPoint(x: links, y: ende))
            for i in 0..<4 {
                band.addLine(to: CGPoint(x: links + breit * (Double(i) + 0.5) / 4, y: ende - 3.5))
                band.addLine(to: CGPoint(x: links + breit * Double(i + 1) / 4, y: ende))
            }
            band.addLine(to: CGPoint(x: links + breit, y: 0))
            band.closeSubpath()
            bild.fill(band, with: .color(.white.opacity(0.85)))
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

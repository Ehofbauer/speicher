import SwiftUI

/// Alle Umzüge als Karten mit Bildern, nach Tagen sortiert.
struct VerlaufView: View {
    @Environment(Lager.self) private var lager
    @State private var leeren = false

    private struct Tag: Identifiable {
        let id: Date
        let umzuege: [Umzugsgruppe]
    }

    private var tage: [Tag] {
        Dictionary(grouping: Umzugsgruppe.bilden(lager.verlauf)) { Calendar.current.startOfDay(for: $0.wann) }
            .map { Tag(id: $0.key, umzuege: $0.value) }
            .sorted { $0.id > $1.id }
    }

    var body: some View {
        ScrollView {
            if lager.verlauf.isEmpty { leer } else {
                LazyVStack(alignment: .leading, spacing: 14) {
                    summe
                    ForEach(tage) { tag in
                        Text(name(tag.id)).font(.aufdruck(.title2)).tracking(-0.4).accessibilityAddTraits(.isHeader).padding(.top, 12)
                        ForEach(tag.umzuege) { umzug in
                            NavigationLink(value: Seite.umzug(umzug.id)) { Umzugskarte(umzug: umzug) }.buttonStyle(Antippen())
                        }
                    }
                    Button("Verlauf leeren") { leeren = true }.buttonStyle(Nebenknopf()).padding(.top, 8)
                }
                .padding(16)
            }
        }
        .confirmationDialog("Verlauf leeren?", isPresented: $leeren, titleVisibility: .visible) {
            Button("Leeren", role: .destructive) { lager.verlaufLeeren() }
            Button("Abbrechen", role: .cancel) {}
        } message: { Text("Deine Dateien am Stick und am Computer bleiben. Nur die Liste hier verschwindet.") }
    }

    private var summe: some View {
        let weg = lager.verlauf.filter(\.geloescht)
        let menge = weg.reduce(0) { $0 + $1.bytes }
        return ZStack(alignment: .topTrailing) {
            Kartonflaeche(farbe: Farbe.paket, ecke: 16).frame(width: 104, height: 82).rotationEffect(.degrees(9)).offset(x: 10, y: 30)
            VStack(alignment: .leading, spacing: 2) {
                Text("Schon ausgezogen").font(.subheadline.weight(.semibold)).opacity(0.85)
                Text(menge.alsGroesse).font(.system(size: 46, weight: .bold)).tracking(-1.8).lineLimit(1).minimumScaleFactor(0.6).monospacedDigit()
                Text(weg.isEmpty ? "Noch nichts vom iPhone gelöscht" : "\(anzahl(weg.count)) machen am iPhone keinen Platz mehr aus")
                    .font(.subheadline).opacity(0.85).frame(maxWidth: 210, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .foregroundStyle(.white)
        .background(LinearGradient(colors: [Color(hex: 0x2E83FF), Color(hex: 0x0757D6)], startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(.rect(cornerRadius: 26))
        .shadow(color: Farbe.blau.opacity(0.28), radius: 16, y: 8)
        .accessibilityElement(children: .combine)
    }

    private var leer: some View {
        VStack(spacing: 16) {
            Kartonflaeche(farbe: Farbe.paket, ecke: 18).frame(width: 128, height: 100)
            Text("Noch nichts umgezogen").font(.aufdruck(.title2)).tracking(-0.4)
            Text("Hier siehst du später mit Bildern, was wann wohin gewandert ist.").foregroundStyle(Farbe.leise).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 40)
        .padding(.top, 110)
        .frame(maxWidth: .infinity)
    }

    private func name(_ tag: Date) -> String {
        if Calendar.current.isDateInToday(tag) { return "Heute" }
        if Calendar.current.isDateInYesterday(tag) { return "Gestern" }
        return tag.formatted(.dateTime.day().month(.wide).year())
    }
}

/// Ein Umzug auf einen Blick: wohin, wie viel, und die ersten Bilder.
private struct Umzugskarte: View {
    let umzug: Umzugsgruppe

    var body: some View {
        let bilder = Array(umzug.eintraege.prefix(5))
        let mehr = umzug.eintraege.count - bilder.count
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Zielsymbol(umzug: umzug)
                VStack(alignment: .leading, spacing: 1) {
                    Text(umzug.ziel).font(.headline).lineLimit(1)
                    Text("\(umzug.wann.formatted(date: .omitted, time: .shortened)) Uhr, \(anzahl(umzug.eintraege.count))").font(.footnote).foregroundStyle(Farbe.leise)
                }
                Spacer(minLength: 8)
                Text(umzug.bytes.alsGroesse).font(.title3.weight(.bold)).tracking(-0.4).monospacedDigit().lineLimit(1).layoutPriority(1)
            }
            HStack(spacing: 6) {
                ForEach(Array(bilder.enumerated()), id: \.element.id) { i, e in
                    Verlaufsbild(eintrag: e)
                        .overlay {
                            if i == 4, mehr > 0 {
                                ZStack { Color.black.opacity(0.55); Text("+\(mehr)").font(.headline).foregroundStyle(.white).monospacedDigit() }
                            }
                        }
                        .clipShape(.rect(cornerRadius: 12))
                }
                // Hält die Bilder auch bei weniger als fünf gleich groß.
                ForEach(bilder.count..<5, id: \.self) { _ in Color.clear.aspectRatio(1, contentMode: .fit) }
            }
            HStack(spacing: 6) {
                Image(systemName: umzug.nochDa == 0 ? "checkmark.circle.fill" : "iphone").foregroundStyle(umzug.nochDa == 0 ? Farbe.gut : Farbe.leise)
                Text(umzug.nochDa == 0 ? "Vom iPhone gelöscht" : umzug.nochDa == umzug.eintraege.count ? "Noch am iPhone" : "\(umzug.nochDa) davon noch am iPhone")
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Farbe.leise.opacity(0.7))
            }
            .font(.subheadline)
        }
        .padding(16)
        .background(Farbe.karte, in: .rect(cornerRadius: 22))
        .shadow(color: .black.opacity(0.07), radius: 12, y: 5)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct Zielsymbol: View {
    let umzug: Umzugsgruppe

    var body: some View {
        Image(systemName: umzug.istComputer ? "laptopcomputer" : "externaldrive.fill")
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 46, height: 46)
            .background(umzug.istComputer ? Farbe.art(.screenshot) : Farbe.blau, in: .rect(cornerRadius: 13))
            .accessibilityHidden(true)
    }
}

/// Quadratisches Bildchen, das auch nach dem Löschen noch da ist.
private struct Verlaufsbild: View {
    let eintrag: Eintrag
    @State private var bild: UIImage?

    var body: some View {
        Color.clear
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let bild { Image(uiImage: bild).resizable().scaledToFill() } else {
                    ZStack { Farbe.art(eintrag.art); Image(systemName: eintrag.art.symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(.white) }
                }
            }
            .clipped()
            .task(id: eintrag.id) {
                let ort = Verlaufsdatei.bild(eintrag.id).path
                bild = await Task.detached { UIImage(contentsOfFile: ort) }.value
            }
    }
}

/// Alles aus einem Umzug, mit Bild, Name und Größe.
struct UmzugDetail: View {
    let id: String
    @Environment(Lager.self) private var lager

    var body: some View {
        ScrollView {
            if let umzug = Umzugsgruppe.bilden(lager.verlauf).first(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 14) {
                        Zielsymbol(umzug: umzug)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(umzug.ziel).font(.aufdruck(.title2)).tracking(-0.4).accessibilityAddTraits(.isHeader)
                            Text(umzug.wann.formatted(date: .long, time: .shortened)).font(.subheadline).foregroundStyle(Farbe.leise)
                        }
                    }
                    Zettel {
                        zeile("Größe", umzug.bytes.alsGroesse)
                        Farbe.linie.frame(height: 1)
                        zeile("Umgezogen", anzahl(umzug.eintraege.count))
                        Farbe.linie.frame(height: 1)
                        zeile("Noch am iPhone", umzug.nochDa == 0 ? "Nichts" : anzahl(umzug.nochDa))
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 3), spacing: 14) {
                        ForEach(umzug.eintraege) { e in
                            VStack(alignment: .leading, spacing: 3) {
                                Verlaufsbild(eintrag: e).clipShape(.rect(cornerRadius: 14))
                                Text(e.bytes.alsGroesse).font(.subheadline.weight(.semibold)).monospacedDigit()
                                Text(e.name).font(.caption).foregroundStyle(Farbe.leise).lineLimit(1).truncationMode(.middle)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                .padding(16)
            }
        }
    }

    private func zeile(_ a: String, _ b: String) -> some View {
        HStack {
            Text(a).foregroundStyle(Farbe.leise)
            Spacer()
            Text(b).font(.body.weight(.semibold)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

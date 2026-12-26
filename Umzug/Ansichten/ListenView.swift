import AVKit
import Photos
import QuickLook
import SwiftUI

struct ListenView: View {
    let seite: Seite
    let rueber: () -> Void
    @Environment(Lager.self) private var lager
    @Environment(\.dismiss) private var zurueck
    @State private var abMB = 0
    @State private var vorschau: Stueck?
    /// Bleibt fest, damit Abgewähltes nicht unter dem Finger verschwindet.
    @State private var feste: [String] = []

    private var stuecke: [Stueck] {
        var liste: [Stueck] = switch seite {
        case .art(let art): lager.alle.filter { $0.art == art }
        case .auswahl: lager.alle.filter { Set(feste).contains($0.id) }
        default: lager.alle
        }
        if abMB > 0 { liste = liste.filter { $0.bytes >= Int64(abMB) * 1_000_000 } }
        return lager.reihung == .groesse ? liste : lager.reihung.sortieren(liste)
    }

    private var titel: String {
        switch seite {
        case .art(let art): art.name
        case .alle: "Alle Dateien"
        case .auswahl: "Ausgewählt"
        case .verlauf, .umzug: "Verlauf"
        }
    }

    var body: some View {
        Group {
            switch seite {
            case .verlauf: VerlaufView()
            case .umzug(let id): UmzugDetail(id: id)
            default: liste
            }
        }
        .foregroundStyle(Farbe.tinte)
        .background(Farbe.papier)
        .navigationTitle(titel)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Farbe.papier, for: .navigationBar)
        .sheet(item: $vorschau) { VorschauView(stueck: $0) }
    }

    private var liste: some View {
        let da = stuecke
        let ids = Set(da.map(\.id))
        let alleAn = !ids.isEmpty && ids.isSubset(of: lager.auswahl)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if seite == .art(.datei) { OrdnerVerwaltung() }
                if seite == .auswahl {
                    Text(lager.zuWenig ? "Mehr kommt hier nicht zusammen. Zeig Umzug auf der Startseite noch Ordner oder räum bei den Apps auf." : "Tipp auf alles, was doch am iPhone bleiben soll.").foregroundStyle(Farbe.leise)
                } else if abMB > 0 || da.count > 8 {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach([(0, "Alle Größen"), (100, "ab 100\u{00A0}MB"), (1000, "ab 1\u{00A0}GB")], id: \.0) { mb, text in
                                Aufkleber(text: text, istAn: abMB == mb) { abMB = mb }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                }
                HStack {
                    Text("\(da.count) Stück, \(da.reduce(0) { $0 + $1.bytes }.alsGroesse)").font(.subheadline).foregroundStyle(Farbe.leise).monospacedDigit()
                    Spacer()
                    Button(alleAn ? "Alle abwählen" : "Alle auswählen") {
                        if alleAn { lager.auswahl.subtract(ids) } else { lager.auswahl.formUnion(ids) }
                    }
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Farbe.knopf).frame(minHeight: 44)
                    .disabled(da.isEmpty)
                }
                if da.isEmpty {
                    Text(abMB > 0 ? "Hier ist nichts so groß." : "Hier ist nichts zum Rüberspielen.").foregroundStyle(Farbe.leise).padding(.vertical, 24)
                }
                LazyVStack(spacing: 0) {
                    ForEach(da) { s in
                        if s.id != da.first?.id { Farbe.linie.frame(height: 1) }
                        Stueckzeile(stueck: s, istAn: lager.auswahl.contains(s.id)) { lager.umschalten(s) } vorschau: { vorschau = s }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, da.isEmpty ? 0 : 4)
                .background(Farbe.karte, in: .rect(cornerRadius: 22))
            }
            .padding(16)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                @Bindable var lager = lager
                Menu { Picker("Reihenfolge", selection: $lager.reihung) { ForEach(Reihung.allCases, id: \.self) { Text($0.rawValue) } } }
                    label: { Label("Reihenfolge", systemImage: "arrow.up.arrow.down") }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { Auswahlleiste(rueber: rueber) }
        .onAppear { if feste.isEmpty { feste = Array(lager.auswahl) } }
        .sensoryFeedback(.selection, trigger: lager.auswahl.count)
    }
}

struct Stueckzeile: View {
    let stueck: Stueck
    let istAn: Bool
    let umschalten: () -> Void
    let vorschau: () -> Void

    @Environment(\.dynamicTypeSize) private var schrift
    private var tag: String { stueck.datum.formatted(.dateTime.day().month(.abbreviated).year()) }

    var body: some View {
        HStack(spacing: 12) {
            Button(action: vorschau) { Bildchen(stueck: stueck).frame(width: 60, height: 60).clipShape(.rect(cornerRadius: 12)) }
                .buttonStyle(.plain)
                .accessibilityLabel("\(stueck.name) anschauen")
            Button(action: umschalten) {
                HStack(spacing: 10) {
                    // Bei Fotos sagt das Datum mehr als „IMG_4127“, bei Dateien der Name.
                    let anordnung = schrift.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 6))
                    anordnung {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(stueck.art == .datei ? stueck.name : tag).font(.body.weight(.semibold)).lineLimit(stueck.art == .datei ? 2 : 1).truncationMode(.middle)
                        Text(stueck.art == .datei ? tag : stueck.name).font(.footnote).foregroundStyle(Farbe.leise).lineLimit(1).truncationMode(.middle)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Text(stueck.bytes.alsGroesse).font(.body.weight(.semibold)).monospacedDigit().lineLimit(1).layoutPriority(1)
                    }
                    Image(systemName: istAn ? "checkmark.circle.fill" : "circle")
                        .font(.title2)
                        .foregroundStyle(istAn ? Farbe.blau : Farbe.leise.opacity(0.6))
                        .contentTransition(.symbolEffect(.replace))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(istAn ? [.isButton, .isSelected] : .isButton)
        }
        .padding(.vertical, 10)
    }
}

struct Bildchen: View {
    let stueck: Stueck
    @State private var bild: UIImage?

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if let bild {
                Color.clear.overlay { Image(uiImage: bild).resizable().scaledToFill() }.clipped()
            } else {
                Farbe.art(stueck.art)
                Image(systemName: stueck.art.symbol).font(.title3).foregroundStyle(.white).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // Zeigt, dass man hier draufdrücken und das Video anschauen kann.
            if stueck.dauer > 0, bild != nil {
                Image(systemName: "play.fill").font(.system(size: 13)).foregroundStyle(.white).offset(x: 1)
                    .frame(width: 28, height: 28).background(.black.opacity(0.5), in: .circle)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 8)
            }
            if stueck.dauer > 0 {
                Text(stueck.dauer.alsLaenge).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(.white)
                    .padding(.horizontal, 4).padding(.vertical, 1).background(.black.opacity(0.65), in: .rect(cornerRadius: 5)).padding(4)
            }
        }
        .task(id: stueck.id) {
            guard stueck.ort == .mediathek, bild == nil, let asset = Mediathek.asset(stueck.id) else { return }
            let wahl = PHImageRequestOptions()
            wahl.deliveryMode = .opportunistic
            wahl.resizeMode = .fast
            PHCachingImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 180, height: 180), contentMode: .aspectFill, options: wahl) { neu, _ in
                if let neu { bild = neu }
            }
        }
    }
}

/// Groß anschauen, bevor man entscheidet.
struct VorschauView: View {
    let stueck: Stueck
    @Environment(\.dismiss) private var zu
    @Environment(Lager.self) private var lager
    @State private var spieler: AVPlayer?
    @State private var bild: UIImage?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black
                if let spieler { VideoPlayer(player: spieler) } else if let bild { Image(uiImage: bild).resizable().scaledToFit() } else {
                    Image(systemName: stueck.art.symbol).font(.system(size: 60)).foregroundStyle(.white.opacity(0.6))
                }
            }
            .ignoresSafeArea(edges: .horizontal)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(stueck.name), \(stueck.bytes.alsGroesse)").font(.subheadline).foregroundStyle(Farbe.leise)
                    Button(lager.auswahl.contains(stueck.id) ? "Doch am iPhone behalten" : "Zum Rüberspielen auswählen") { lager.umschalten(stueck); zu() }.buttonStyle(Hauptknopf())
                }
                .padding(16)
                .background(Farbe.karte)
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Fertig") { zu() } } }
            .navigationTitle(stueck.datum.formatted(date: .abbreviated, time: .shortened))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Farbe.karte, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .foregroundStyle(Farbe.tinte)
        .task { laden() }
        .onDisappear { spieler?.pause() }
    }

    private func laden() {
        switch stueck.ort {
        case .mediathek:
            guard let asset = Mediathek.asset(stueck.id) else { return }
            if asset.mediaType == .video {
                PHImageManager.default().requestPlayerItem(forVideo: asset, options: nil) { eintrag, _ in
                    guard let eintrag else { return }
                    DispatchQueue.main.async { spieler = AVPlayer(playerItem: eintrag); spieler?.play() }
                }
            } else {
                PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 1600, height: 1600), contentMode: .aspectFit, options: nil) { neu, _ in if let neu { bild = neu } }
            }
        case .datei(let url):
            if ["mov", "mp4", "m4v", "m4a", "mp3"].contains(url.pathExtension.lowercased()) { spieler = AVPlayer(url: url) } else {
                Task { bild = await Task.detached { UIImage(contentsOfFile: url.path) }.value }
            }
        case .beispiel: break
        }
    }
}

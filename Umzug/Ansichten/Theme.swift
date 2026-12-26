import SwiftUI

/// Alle Farben an einer Stelle: helles Grau, weiße Flächen, Blau für alles zum Antippen und eine Farbe pro Kategorie.
enum Farbe {
    static let papier = zwei(0xF2F3F7, 0x0B0C10)
    static let karte = zwei(0xFFFFFF, 0x191B22)
    static let tinte = zwei(0x0C0D11, 0xF4F5F8)
    static let leise = zwei(0x636874, 0xA3A8B5)
    static let linie = zwei(0xE4E6EC, 0x2C2F39)
    static let fest = zwei(0xE3E5EB, 0x2A2D37)
    static let gut = zwei(0x15803F, 0x4CD07D)
    static let warnung = zwei(0xC81E2B, 0xFF8585)
    static let blau = Color(hex: 0x0A6CFF)
    /// Blau als Schriftfarbe, im Dunkeln heller.
    static let knopf = zwei(0x0A5FE0, 0x6BA6FF)

    /// Farbe einer Kategorie. Geprüft: auch bei Rot-Grün-Schwäche unterscheidbar, hell und dunkel.
    static func art(_ art: Art) -> Color {
        switch art {
        case .video: zwei(0x0A6CFF, 0x3B82FF)
        case .foto: zwei(0xF08C00, 0xC97A00)
        case .aufnahme: zwei(0xE8204F, 0xF0416B)
        case .screenshot: zwei(0x7A4DFF, 0x8E68FF)
        case .datei: zwei(0x1FA855, 0x1FA855)
        }
    }

    static let paket = Color(hex: 0xFF9F0A)

    private static func zwei(_ hell: UInt32, _ dunkel: UInt32) -> Color {
        Color(UIColor { UIColor(Color(hex: $0.userInterfaceStyle == .dark ? dunkel : hell)) })
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

extension Font {
    /// Fette Schrift für Zahlen und Überschriften.
    static func aufdruck(_ stil: TextStyle, _ dicke: Weight = .bold) -> Font { .system(stil).weight(dicke) }
}

struct Hauptknopf: ButtonStyle {
    @Environment(\.isEnabled) private var an

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(Farbe.blau, in: .rect(cornerRadius: 18))
            .opacity(an ? 1 : 0.5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.08 : 0)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct Nebenknopf: ButtonStyle {
    var farbe = Farbe.knopf

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(farbe)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 50)
            .contentShape(.rect)
            .opacity(configuration.isPressed ? 0.5 : 1)
    }
}

/// Kleiner Umschalter für Filter.
struct Aufkleber: View {
    let text: String
    let istAn: Bool
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            Text(text)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(istAn ? .white : Farbe.tinte)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(istAn ? Farbe.blau : Farbe.karte, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(istAn ? .isSelected : [])
    }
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

struct Antippen: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.06 : 0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

/// Schlichte Fläche für einen Hinweis.
struct Zettel<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { inhalt }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Farbe.karte, in: .rect(cornerRadius: 22))
    }
}

/// Farbiges Symbol einer Kategorie, überall gleich.
struct Artsymbol: View {
    let art: Art
    var groesse = 40.0

    var body: some View {
        Image(systemName: art.symbol)
            .font(.system(size: groesse * 0.43, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: groesse, height: groesse)
            .background(Farbe.art(art), in: .rect(cornerRadius: groesse * 0.27))
            .accessibilityHidden(true)
    }
}

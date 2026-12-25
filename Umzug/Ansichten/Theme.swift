import SwiftUI

/// Alle Farben an einer Stelle. Vorbild sind Umzugskartons, farbiges Klebeband und blaugraues Packpapier.
enum Farbe {
    static let papier = zwei(0xDFE8EE, 0x0F1C2B)
    static let karte = zwei(0xF6F9FB, 0x1A2A3C)
    static let tinte = zwei(0x13263A, 0xEDF3F7)
    static let leise = zwei(0x4D6175, 0xA3B5C6)
    static let linie = zwei(0xC3D0DA, 0x2C4056)
    static let fest = zwei(0xB9C7D2, 0x26394E)
    static let gut = zwei(0x14735A, 0x6FD0AE)
    static let warnung = zwei(0xB3261E, 0xFF9C8F)
    static let karton = zwei(0xCF9A5B, 0xD5A264)
    static let kante = zwei(0xA4713A, 0xA8763F)
    static let deckel = zwei(0xDDB07A, 0xE2B884)
    static let stift = Color(hex: 0x24160A)

    static func band(_ art: Art) -> Color {
        switch art {
        case .video: Color(hex: 0xE0523B)
        case .aufnahme: Color(hex: 0x7A4FB5)
        case .foto: Color(hex: 0x1F78B4)
        case .screenshot: Color(hex: 0x118577)
        case .datei: Color(hex: 0x394B5E)
        }
    }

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
    /// Schmale, fette Schrift wie auf Kartonaufdrucken.
    static func aufdruck(_ stil: TextStyle, _ dicke: Weight = .heavy) -> Font { .system(stil).weight(dicke).width(.condensed) }
}

/// Hauptknopf in Kartonfarbe. Drückt sich beim Antippen flach.
struct Hauptknopf: ButtonStyle {
    @Environment(\.isEnabled) private var an

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(Farbe.stift)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background {
                RoundedRectangle(cornerRadius: 10).fill(Farbe.kante).offset(y: configuration.isPressed ? 0 : 4)
                RoundedRectangle(cornerRadius: 10).fill(Farbe.karton)
            }
            .offset(y: configuration.isPressed ? 4 : 0)
            .opacity(an ? 1 : 0.5)
            .padding(.bottom, 4)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

struct Nebenknopf: ButtonStyle {
    var farbe = Farbe.tinte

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

/// Auswahl als kleiner Papieraufkleber.
struct Aufkleber: View {
    let text: String
    let istAn: Bool
    let aktion: () -> Void

    var body: some View {
        Button(action: aktion) {
            Text(text)
                .font(.callout.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(istAn ? Farbe.papier : Farbe.tinte)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(istAn ? Farbe.tinte : Farbe.karte, in: .rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(istAn ? .isSelected : [])
    }
}

/// Schlichte Fläche für einen Hinweis.
struct Zettel<Inhalt: View>: View {
    @ViewBuilder let inhalt: Inhalt
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { inhalt }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Farbe.karte, in: .rect(cornerRadius: 12))
    }
}

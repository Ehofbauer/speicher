import SwiftUI

/// Alle Farben an einer Stelle: helles Grau, weiße Flächen, Blau für alles zum Antippen und eine kräftige Farbe pro Karton.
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

    static func karton(_ art: Art) -> Color {
        switch art {
        case .video: blau
        case .aufnahme: Color(hex: 0xE8204F)
        case .foto: Color(hex: 0xFF9F0A)
        case .screenshot: Color(hex: 0x7A4DFF)
        case .datei: Color(hex: 0x34C467)
        }
    }

    /// Schrift auf dem Karton. Orange und Grün brauchen dunkle.
    static func aufKarton(_ art: Art) -> Color {
        art == .foto || art == .datei ? Color(hex: 0x1C1200) : .white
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

import Foundation

/// Erfundene Inhalte für Fotos der App. In der fertigen App nie an.
enum Beispiel {
    #if DEBUG
    static let an = UserDefaults.standard.bool(forKey: "demo")
    #else
    static let an = false
    #endif
    static let frei: Int64 = 3_120_000_000

    static let stuecke: [Stueck] = {
        let gross: [(Art, String, Int64, Double, Int)] = [
            (.video, "IMG_4127.MOV", 4_830_000_000, 1264, 12), (.video, "IMG_3988.MOV", 3_410_000_000, 871, 47),
            (.aufnahme, "RPReplay_Final1764.MP4", 2_260_000_000, 3120, 9), (.video, "IMG_3310.MOV", 1_940_000_000, 512, 160),
            (.datei, "Kurzfilm Rohschnitt v3.mov", 1_720_000_000, 0, 21), (.video, "IMG_2871.MOV", 1_150_000_000, 298, 301),
            (.aufnahme, "RPReplay_Final1702.MP4", 884_000_000, 1410, 66), (.video, "IMG_4011.MOV", 731_000_000, 190, 33),
            (.datei, "Drehplan Motive.zip", 412_000_000, 0, 28), (.video, "IMG_1904.MOV", 389_000_000, 102, 540)
        ]
        var alle = gross.enumerated().map { i, g in
            Stueck(id: "b\(i)", art: g.0, name: g.1, bytes: g.2, datum: .now.addingTimeInterval(-Double(g.4) * 86_400), dauer: g.3, ort: .beispiel(i))
        }
        alle[2].bearbeitet = true
        for i in 0..<900 {
            let art: Art = i % 5 == 0 ? .screenshot : (i % 23 == 0 ? .video : .foto)
            let bytes = Int64(art == .screenshot ? 2_400_000 + i * 7_000 : art == .video ? 90_000_000 + i * 140_000 : 21_000_000 - i * 9_000)
            alle.append(Stueck(id: "f\(i)", art: art, name: String(format: "IMG_%04d.%@", 4100 - i, art == .screenshot ? "PNG" : art == .video ? "MOV" : "HEIC"),
                               bytes: bytes, datum: .now.addingTimeInterval(-Double(i) * 70_000), dauer: art == .video ? Double(20 + i % 90) : 0, ort: .beispiel(i + 10)))
        }
        return alle
    }()

    static func teil(_ s: Stueck) -> Teil {
        Teil(name: s.name, bytes: 3_000_000, datum: s.datum) { abgeben in
            for _ in 0..<30 {
                try await Task.sleep(for: .milliseconds(100))
                try abgeben(Data(repeating: 7, count: 100_000))
            }
        }
    }
}

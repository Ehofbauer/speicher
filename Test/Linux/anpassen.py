"""Ersetzt die wenigen Stellen, die es unter Linux nicht gibt. Alles andere ist der echte Code der App."""
import re, sys
k = sys.argv[1]
def ed(n, *r):
    p = f"{k}/{n}.swift"; s = open(p).read()
    for a, b in r:
        s, n_ = re.subn(a, lambda m: b, s, flags=re.S); assert n_, (p, a)
    open(p, "w").write(s)
ed("Ziel", (r"static func gleichesLaufwerk\(_ url: URL\) -> Bool \{.*?\n    \}", "static func gleichesLaufwerk(_ url: URL) -> Bool { false }"),
   (r"private static let felder: Set<URLResourceKey> = .*?\n", ""),
   (r"(?<=throws -> Ziel \{).*?\n    \}", ' Ziel(wurzel: url, name: "TESTSTICK") }'))
ed("Ordner", (r"\[\.isRegularFileKey.*?\]", "[.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]"), (r",\s*w\.ubiquitousItemDownloadingStatus != \.notDownloaded", ""),
   (r"try url\.bookmarkData\(\)", "Data(url.path.utf8)"), (r"var veraltet = false\s*guard let url = .*?return nil \}", "let url = URL(filePath: String(decoding: ordner.lesezeichen, as: UTF8.self))"),
   (r"let zugriff = url\.startAccessingSecurityScopedResource\(\)\s*defer \{.*?\}\s*\}", ""), (r"_ = url\.startAccessingSecurityScopedResource\(\)", ""), (r"offen\.removeValue\(forKey: id\)\?\.stopAccessingSecurityScopedResource\(\)", "_ = offen.removeValue(forKey: id)"))
ed("Lauf", (r"let zugriff = url\.startAccessingSecurityScopedResource\(\)", "let zugriff = false"), (r"url\.stopAccessingSecurityScopedResource\(\)", "()"))
ed("Lager", (r"let w = try\? URL.*?\n", ""), (r"gesamt = Int64\(max\(1, w.*?\}\n", "gesamt = 128_000_000_000; frei = 3_000_000_000\n", ))
open(f"{k}/Beispiel.swift", "w").write('import Foundation\nenum Beispiel { static let an = false; static let frei: Int64 = 0; static let stuecke: [Stueck] = []; static func teil(_ s: Stueck) -> Teil { fatalError() } }\n')
p = f"{k}/Dienst.swift"; s = open(p).read()
s = s.replace("gefunden[\"bridge100\"]", "gefunden[\"bridge100\"] ?? \"127.0.0.1\"").replace("UInt8(AF_INET)", "UInt16(AF_INET)").replace("socklen_t(ort.pointee.sa_len)", "16").replace("import UIKit", "import UIKit\nimport Glibc"); open(p, "w").write(s)

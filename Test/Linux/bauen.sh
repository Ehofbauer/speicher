#!/bin/bash
# Übersetzt den echten Kern der App unter Linux gegen nachgestellte Apple-Bausteine und prüft ihn. Verbraucht keine GitHub-Minuten.
# Aufruf: SWIFTC=/pfad/zu/swiftc Test/Linux/bauen.sh <Ordner für Ergebnisse>
set -euo pipefail
cd "$(dirname "$0")"; A=${1:-/tmp/linux}; mkdir -p "$A"; S=${SWIFTC:-swiftc}
for m in CryptoKit UIKit QuickLookThumbnailing Photos Network; do
  "$S" -O -swift-version 5 -parse-as-library -emit-library -emit-module -module-name $m -I "$A" -L "$A" Nachbau/$m.swift $( [ $m = Photos ] || [ $m = QuickLookThumbnailing ] && echo -lUIKit) -o "$A/lib$m.so" -emit-module-path "$A/$m.swiftmodule"
done
# Lesezeichen und Laufwerkskennungen gibt es unter Linux nicht, diese Stellen werden für den Test ersetzt.
mkdir -p "$A/kern"; cp ../../Umzug/Kern/*.swift "$A/kern/"
sed -i 's/import Foundation$/import Foundation\nimport UIKit/' "$A"/kern/{Lager,Ziel,Ordner,Beispiel,Verlauf}.swift
python3 anpassen.py "$A/kern"
"$S" -O -swift-version 5 -DDEBUG -module-name Umzug -I "$A" -L "$A" -lCryptoKit -lUIKit -lPhotos -lNetwork -lQuickLookThumbnailing -Xlinker -rpath -Xlinker "$A" "$A"/kern/*.swift main.swift -o "$A/pruefen"

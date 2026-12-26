# Umzug

Räumt den Speicher am iPhone auf: zeigt die größten Videos, Fotos und Dateien, spielt sie auf einen USB-Stick oder den Computer rüber, prüft jede Kopie und löscht erst dann das Original. Kostenlos, ohne Konto, ohne Internet.

Braucht iOS 17 oder neuer. Zum Bauen Xcode 16 oder neuer.

## Aufs iPhone bringen

`ipa-bauen.command` am Mac doppelklicken. Danach liegen `Umzug.ipa` und `Umzug-Mac.zip` daneben. Die IPA kann zum Beispiel mit AltStore oder Sideloadly aufgespielt werden. Fertige Versionen liegen unter „Releases“.

## Wie eine Datei umzieht

1. Die App kopiert sie unter einem vorläufigen Namen und rechnet dabei eine SHA-256-Prüfsumme aus.
2. Sie liest die Kopie noch einmal vom Stick (oder der Mac von seiner Platte) und vergleicht.
3. Nur wenn beides gleich ist, bekommt die Kopie ihren Namen und das Original darf gelöscht werden.

Beim Laden im Browser gibt es keine Prüfsumme. Dort muss man selbst bestätigen, dass alles angekommen ist.

## Ordner

- `Umzug/Kern`: Mediathek, Ordner, Kopieren, Webserver
- `Umzug/Ansichten`: alle Seiten
- `UmzugMac`: der Helfer am Mac, holt die Dateien übers Kabel
- `UmzugWindows`: dasselbe für Windows, braucht „Apple-Geräte“ oder iTunes
- `Test/pruefen.py`: Prüfstand mit virtuellen USB-Sticks und nachgestelltem Kabel, läuft bei GitHub auf dem Zweig `pruefung`

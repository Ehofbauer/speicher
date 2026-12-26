# Umzug

Räumt den Speicher am iPhone auf: zeigt die größten Videos, Fotos und Dateien, spielt sie auf einen USB-Stick oder den Computer rüber, prüft jede Kopie und löscht erst dann das Original. Kostenlos, ohne Konto, ohne Internet.

Braucht iOS 17 oder neuer. Zum Bauen Xcode 16 oder neuer.

## Aufs iPhone bringen

`ipa-bauen.command` am Mac doppelklicken. Danach liegen `Umzug.ipa` und `Umzug-Mac.dmg` daneben. Die IPA kann zum Beispiel mit AltStore oder Sideloadly aufgespielt werden. Fertige Versionen liegen unter „Releases“.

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
- `docs`: die Webseite für GitHub Pages
- `Test/Linux/bauen.sh`: prüft den Kern der App ohne Mac und ohne GitHub-Minuten
- `Test/pruefen.py`: großer Prüfstand mit iPhone-Simulator, braucht einen Mac mit Xcode (auf GitHub kostet er viele Minuten)

## Neue Version

Version in Xcode erhöhen, `Neu.md` anpassen und mit `[release]` in der Commit-Nachricht auf `main` hochladen. GitHub baut dann einmal und legt IPA, DMG und EXE in einen Release-Entwurf.

## Lizenz

MIT, siehe `LICENSE`. Schriften und Symbole der Webseite haben eigene freie Lizenzen, siehe `docs/s/LIZENZEN.txt`.

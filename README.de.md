<p align="center"><img src="docs/icon.png" width="128" alt=""></p>

<h1 align="center">Better Trackpad <sup>BETA</sup></h1>

<p align="center">Macht das Trackpad deines Macs zur erweiterten Zentrale für Kurzbefehle und Aktionen, die du bis ins Detail anpassen kannst.</p>

<p align="center"><a href="README.md">English</a> · Deutsch</p>

![Popups für ein Feld, die Presets, Lautstärke, Überspringen und den Timer](docs/popups.png)

Öffne Apps, starte Kurzbefehle, ordne Fenster an, steuere Medien oder führe eigene Befehle aus, alles mit einem Finger. Du bestimmst, was wo liegt: ein Raster mit bis zu 80 Zellen, bis zu drei Aktionen pro Feld, je nachdem, wie fest du drückst, und ein Preset für jede Aufgabe.

> [!NOTE]
> Better Trackpad ist eine **Beta**. Rechne mit Ecken und Kanten und [melde Probleme](https://github.com/elixss/BetterTrackpad/issues) gern. Die MCP-Schnittstelle für Agenten ist eine **Alpha** und kann sich noch stark ändern.

## So funktioniert es

Dein Trackpad bekommt ein Raster mit Feldern. Halte <kbd>⌘</kbd> und berühre ein Feld, um eine Aktion auszuführen, oder schieb darauf, um Lautstärke oder Helligkeit zu ändern oder durch Medien zu spulen. Leere Zellen bleiben normales Trackpad.

Wer erst alles sehen will, hält eine leere Stelle gedrückt. Die Einblendung zeigt die Aktionen, die zu deinem Druck passen: hinschieben und abheben. Felder mit gestricheltem Rand, etwa die Lautstärke, beginnen, wenn du eine halbe Sekunde auf ihnen bleibst. Die Dauer kannst du in den Einstellungen bis auf „Keine“ verkürzen und die Einblendung dort auch ausschalten.

Wer keine Taste halten möchte, wechselt zu **Finger auflegen**: Finger auf ein Feld legen, bis es klickt, dann abheben oder schieben.

Ein Feld kann bis zu drei Aktionen haben: eine fürs Auflegen, eine für den ersten und eine für den zweiten, festeren Klick deines Trackpads. Wähl das Feld aus, um sie hinzuzufügen. Drück fester oder leichter, bis die Einblendung die gewünschte zeigt, und heb dann ab. Dafür brauchst du ein Trackpad mit Force Touch.

Lautstärke, Helligkeit, Medien und Timer liegen auf genau einer Stufe. Zieh sie unter dem Raster auf eine Klickstufe, dann starten sie durch Drücken: drücken, locker lassen, streichen. Schluss ist, wenn du abhebst.

Für Aktionen, die nicht warten sollen, schalte am Feld **Sofort auslösen** ein. Sie laufen dann im Moment des Berührens oder Drückens. Unter **Einstellungen → Neue Felder** legst du fest, womit neue Felder beginnen, und unter **Einstellungen → Gesten** schaltest du Klickstufen aus, die du nicht brauchst.

Lösen abgelegte Hände aus Versehen etwas aus, stell in den Einstellungen **Auflegen** auf **Tut nichts**. Gesten beginnen dann erst mit dem ersten Klick. Alternativ legst du fest, wie schwer ein Finger aufliegen muss.

In Spielen oder Zeichenprogrammen stören Gesten oft. Trag solche Apps unter **Einstellungen → App → Apps ohne Gesten** ein, dann passiert nichts, solange sie vorn sind.

Statt abzuheben kannst du auch weiter halten: Dann startet die Aktion nach 3 Sekunden. Die Zeit lässt sich für jedes Feld ändern oder abschalten.

![Einstellungen mit den beiden Modi und den Klickstufen](docs/settings.png)

**Experimentell:** Die Einstellungen können den Druck auch in Gramm messen, mit eigenen Grenzen für jedes Feld. Das kann ungewollt Aktionen auslösen, die Benutzung ist auf eigenes Risiko.

### Presets

Ein Preset legt fest, welches Feld wo liegt. Unter **Mitgeliefert** findest du zwölf Vorlagen, gruppiert nach Spalten × Zeilen. **Klein** hat 4 × 3, **Mittel** 6 × 4 und **Groß** 10 × 6 Zellen. Unter **Andere** steht das Rastermaß an jeder Vorlage.

Sobald du eine Vorlage bearbeitest, legt die App eine Kopie unter **Eigene** an und wechselt zu ihr. Das Original bleibt erhalten. Der Entwurf bleibt auch nach einem Neustart verfügbar. Mit **Sichern** übernimmst du die Änderungen in die Kopie und ihre Datei. **Verwerfen** stellt den letzten gesicherten Stand wieder her.

| Preset | Wofür |
| --- | --- |
| Ränder | Rechts Lautstärke, links Helligkeit, unten Medien, oben Aktionen und in der Mitte ein Timer |
| Ecken | Eine Aktion in jeder Ecke |
| Medien | Wiedergabe, Lautstärke und Stummschalten |
| Fenster | Fenster anordnen und Spaces wechseln |
| Browser | Tabs, Neuladen und Suchen |
| Schreiben | Widerrufen, Kopieren, Einsetzen und Textformatierung |
| Besprechungen | Mikrofon oben links, Ton unten rechts, dazu Lautstärke, Schnellnotiz, Vollbild und Wachhalten |
| Fokuszeit | Timer unten links, Helligkeit und Lautstärke an den Seiten, Hell/Dunkel, Wachhalten und Wiedergabe |
| Recherche | Fenster nebeneinander anordnen, Tabs wechseln, suchen, kopieren und ohne Formatierung in eine Schnellnotiz einsetzen |
| Bildschirmfotos | Ausschnitt sichern oder kopieren, ganzen Bildschirm aufnehmen, Aufnahmeleiste öffnen und das Bild in eine Notiz einsetzen |
| Schnellzugriff | Spotlight, Downloads, Schnellnotiz und ab macOS 26 alle vier Spotlight-Bereiche |
| Aktionsleiste | Vier Felder mit je drei Aktionen am oberen Rand, darunter bleiben 80 % des Trackpads frei |

Bei der **Aktionsleiste** steuert das erste Feld die Musik, das zweite die Suche und den Bearbeitungsverlauf, das dritte die Zwischenablage und das vierte Bildschirmfotos. Auf dem dritten Feld kannst du zum Beispiel durch Auflegen kopieren, mit dem ersten Klick einsetzen und mit dem zweiten Klick ohne Formatierung einsetzen. Ohne Klickstufen gilt jeweils die erste Aktion.

Wechseln kannst du im Hauptfenster, über das Symbol in der Menüleiste oder per Geste: Jedes Preset hat ein Feld mit der Aktion **Preset wechseln**. Berühre es, schieb zu einem Preset und heb den Finger ab. Hebst du ab, ohne zu schieben, bleibt die Auswahl offen, und du kannst eins anklicken. Die Aktion kann auch direkt zum nächsten oder zu einem bestimmten Preset führen.

Ein Preset kann auch ein Tastenkürzel bekommen, das in jeder App gilt: Das Menü am Preset öffnen und **Tastenkürzel …** wählen.

![Das Preset „Ränder“ und die Liste der Presets](docs/editor.png)

### Selbst anpassen

Zieh über leere Zellen, um ein Feld anzulegen, zieh ein Feld, um es zu verschieben, oder an seiner Ecke, um die Größe zu ändern. Hältst du es über einem anderen Feld, tauschen die beiden den Platz. Genauso tauschst du Klickstufen: Halte eine Aktion im Feld und zieh sie auf eine andere Stufe. Das Raster kann bis zu 10 × 8 Zellen haben.

Zur Wahl stehen rund 60 Aktionen, zum Beispiel Apps und Websites öffnen, Fenster anordnen, Bildschirmfotos aufnehmen, Medien steuern und Text formatieren. Eine Aktion kann auch ein beliebiges Tastenkürzel, ein Siri-Kurzbefehl oder ein Terminal-Befehl sein.

![Ein Feld mit drei Aktionen, eine je Klickstufe](docs/grid.png)

### Presets teilen

Öffne das Menü am Preset und wähle **Exportieren …**, um es als `.trackpadpreset`-Datei zu sichern. Zum Übernehmen wählst du **Importieren …** oder doppelklickst die Datei. Enthält ein Preset Terminal-Befehle, zeigt die App sie und fragt vorher.

### Von einem Agenten einrichten lassen (Alpha)

Agenten wie Claude Code und Codex können die App für dich anpassen, zum Beispiel: „Bau mir ein Preset für den Videoschnitt.“ Dafür gibt es zwei Wege:

- **MCP:** Schalte es unter **Einstellungen → Agenten** ein, kopiere die Einrichtung für deinen Agenten und füg sie ins Terminal ein. Der Agent kann dann Presets und Gesteneinstellungen lesen und ändern. Ab Werk ist das aus.
- **Dateien:** Deine eigenen Presets liegen als JSON in `~/Library/Application Support/Better Trackpad/Presets`. Änderst du eine Datei, übernimmt die App das sofort. `README.txt` im Ordner erklärt das Format, und `Errors.txt` nennt den Grund, falls eine Datei nicht verwendbar ist.

Neue Terminal-Befehle eines Agenten gelten erst, wenn du sie erlaubst. Seine Änderungen kannst du in den Einstellungen zurücknehmen.

## Installieren

Nötig ist ein Mac mit Apple-Chip und macOS 14 oder neuer. Die Liquid-Glass-Optik gibt es ab macOS 26.

1. `BetterTrackpad.dmg` aus dem [neuesten Release](https://github.com/elixss/BetterTrackpad/releases/latest) laden.
2. Öffnen und Better Trackpad in den Ordner „Programme“ ziehen.
3. Die App öffnen. Eine kurze Einführung zeigt dir die Gesten. Aktionen, die Tasten drücken oder Fenster verschieben, brauchen eine Freigabe, die Bedienungshilfen. Alles andere geht ohne. Seit macOS 27.3 fügst du die App selbst hinzu: Datenschutz & Sicherheit → Umgehen von Schutzfunktionen für System und Apps → + → Better Trackpad → Schutzfunktionen des Systems umgehen. Das Tutorial ist freiwillig, aber empfohlen.

Im Hauptfenster gibt es außerdem ein interaktives Tutorial zum Bauen eigener Presets. Es nutzt ein Übungs-Preset, deine eigenen bleiben unverändert. Beide startest du jederzeit neu: über **Tutorial** im Hauptfenster oder per Rechtsklick auf das Symbol in der Menüleiste → **Tutorial**.

## Gut zu wissen

- **Private Frameworks:** Die App liest die Finger und regelt die Helligkeit über private Apple-Frameworks. Ein macOS-Update kann das ändern, und der Mac App Store ist damit ausgeschlossen.
- **Datenschutz:** Was du tippst, wird nicht aufgezeichnet. Mit **Taste halten** liest die App das Trackpad nur, solange du die Taste hältst, während einer Geste oder solange eines ihrer Fenster deine Finger zeigt. Fingerpositionen werden nie gespeichert, und die App sendet keine Daten über dich. Einmal am Tag fragt sie bei GitHub nach der neuesten Version, das lässt sich in den Einstellungen abschalten. Ein Agent, den du verbindest, kann deine Presets und Einstellungen lesen.
- **Sprachen:** Deutsch, Englisch, Französisch, Spanisch, Italienisch und Chinesisch (vereinfacht). Die App folgt dem System, solange in den Einstellungen keine andere Sprache gewählt ist.

## Selbst bauen

Nötig ist Xcode 27.

```sh
git clone https://github.com/elixss/BetterTrackpad.git
cd BetterTrackpad
scripts/build_app.sh
```

Das erzeugt `dist/Better Trackpad.app`. Alternativ `BetterTrackpad.xcodeproj` öffnen: ⌘R startet die App, ⌘U die Tests.

macOS bindet die Freigabe für Bedienungshilfen an die Signatur der App. Damit sie den nächsten Build übersteht, mit dem eigenen Zertifikat signieren. Dafür `Config/Local.xcconfig` anlegen (git ignoriert die Datei):

```
CODE_SIGN_STYLE = Manual
CODE_SIGN_IDENTITY = Apple Development
DEVELOPMENT_TEAM = DEINE_TEAM_ID
```

Was wo liegt:

- `Sources/GestureCore` erkennt die Gesten. Dieser Teil greift nicht auf das System zu und ist deshalb durch Tests abgedeckt.
- `Sources/BetterTrackpad` ist die App. Alle Texte stehen in `Localizable.xcstrings`; neue im Code auf Englisch schreiben, Xcode trägt sie beim Bauen dort ein.
- `Sources/BetterTrackpad/UI/Glass.swift` enthält die Bausteine für das Glas. Es ist nur für Popups, Karten und Bedienelemente da, liegt nie auf anderem Glas und ist höchstens zu 50 % durchsichtig.
- `Support/AppIcon.icon` ist das App-Symbol. Bearbeiten lässt es sich mit Icon Composer.

## Release veröffentlichen

Die Version in [CHANGELOG.md](CHANGELOG.md) unter `## 1.2.0` beschreiben und auf `main` pushen. Danach auf GitHub **Actions → Release → Run workflow** öffnen, die Version eingeben und wählen, wie weit es gehen soll:

- **build only** testet und baut die App. Dafür ist kein Zertifikat nötig.
- **build and notarize** signiert sie auch und lässt sie von Apple prüfen. Das Ergebnis lässt sich beim Durchlauf herunterladen.
- **publish** setzt zusätzlich den Tag und erstellt das Release.

Bevor GitHub das Zertifikat benutzt, fragt es nach einer Bestätigung.

### Signieren einmalig einrichten

Das Repo muss öffentlich sein, denn in privaten kann GitHub Secrets im Gratis-Tarif nicht hinter eine Bestätigung stellen. Nötig sind außerdem ein bezahlter Apple-Developer-Account und die [GitHub CLI](https://cli.github.com), angemeldet als Inhaber des Repos. Dann das hier ausführen und den Schritten folgen:

```sh
scripts/setup_signing.sh
```

Das Skript schränkt die Einstellungen des Repos ein, erzeugt den Schlüssel für ein Zertifikat **Developer ID Application** und hinterlegt ihn zusammen mit einem API-Schlüssel von App Store Connect als Secrets der Umgebung `release`. Nur der Signierschritt auf `main` kann sie lesen, Tests und Build sehen sie nie. Auf dem Mac wird der Schlüssel zum Zertifikat danach gelöscht.

### Updates

Installierte Apps finden neue Versionen über [Sparkle](https://sparkle-project.org). An jedem Release hängt eine `appcast.xml`, die es beschreibt, und nur Builds aus `scripts/release.sh` wissen, wo sie liegt. Jedes Update ist mit einem zweiten Schlüssel unterschrieben: Der öffentliche Teil steht als `SUPublicEDKey` in `Support/Info.plist`, der private liegt im Anmelde-Schlüsselbund (Account `better-trackpad`) und im Secret `SPARKLE_PRIVATE_KEY`. Davon eine Sicherung aufheben und nie Schlüssel und Zertifikat im selben Release wechseln, sonst lehnen installierte Apps das Update ab.

### Ohne GitHub Actions

`scripts/release.sh 1.2.0 --dry-run` testet, baut und packt auf dem eigenen Mac. Ohne `--dry-run` folgen auch die Prüfung durch Apple und das Veröffentlichen. Dafür müssen ein Zertifikat **Developer ID Application** im Schlüsselbund liegen (Xcode → Settings → Accounts → Manage Certificates) und der Zugang zur Prüfung eingerichtet sein (`xcrun notarytool store-credentials BetterTrackpad`). Das Skript nutzt `/Applications/Xcode.app`; ein anderes Xcode lässt sich mit `DEVELOPER_DIR` angeben.

## Lizenz

Copyright © 2026 elixss, N0WH3RE

Better Trackpad ist freie Software unter der [GNU General Public License v3.0](LICENSE), ohne jede Gewährleistung. Du darfst sie nutzen, ändern und weitergeben. Wer sie weitergibt, ob verändert oder nicht, muss den Quellcode unter derselben Lizenz mitliefern.

Enthalten sind [Sparkle](https://sparkle-project.org) unter der [MIT-Lizenz](Vendor/Sparkle-LICENSE.txt) und [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) unter der [BSD-3-Clause-Lizenz](Vendor/mediaremote-adapter/LICENSE).

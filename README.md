<p align="center">
  <img src="website/assets/app-icon.png" alt="" width="128" height="128">
</p>

<h1 align="center">FotoEditor</h1>

<p align="center">
  <b>Fotobearbeitung, gemacht für den Mac.</b><br>
  Nicht-destruktiv, schnell und mit allem, was ein guter Look braucht: von RAW bis Filmkorn.
</p>

<p align="center">
  <a href="https://github.com/CodingGuideDE/FotoEditor/releases/latest/download/FotoEditor.dmg"><b>⬇︎ FotoEditor.dmg laden</b></a>
  · Version 0.1 · macOS 26 oder neuer · Apple Silicon
</p>

| Original | Bearbeitet |
|---|---|
| ![Bergsee mit Schwan, unbearbeitet](website/assets/swan-before.jpg) | ![Bergsee mit Schwan, bearbeitet](website/assets/swan-after.jpg) |

> *English:* FotoEditor is a native, non-destructive photo editor for macOS on Apple Silicon: presets, one-click masks, curves, HSL, color grading, RAW and export. Download the DMG above and see [installation](#installation) below. The app itself speaks English and German.

## Warum es FotoEditor gibt

Für Videoschnitt gibt es mit DaVinci Resolve ein richtig gutes kostenloses Programm. Für Fotos habe ich nichts gefunden, das mir gereicht hat, und für Lightroom wollte ich kein Abo zahlen. Also habe ich mir meine eigene Foto-App gebaut: eigentlich für mich, aber vielleicht ist sie auch für dich nützlich.

## Funktionen

- **Nicht-destruktiv:** Dein Original bleibt immer unberührt. Jede Änderung lässt sich zurücknehmen, und du kannst mehrere Versionen einer Bearbeitung anlegen.
- **38 Presets:** von Natürlich über Film und Kinolook bis Schwarzweiß. Die Stärke regelst du stufenlos von 0 bis 150 %. Eigene Presets lassen sich speichern.
- **Masken per Klick:** Motiv, Person oder Hintergrund automatisch erkennen, ein Objekt anklicken oder selbst malen (Verlauf, Pinsel, Lasso). In einer Maske stehen alle Werkzeuge zur Verfügung.
- **Licht, Farbe, Kurven:** Belichtung, Lichter und Tiefen, Weißabgleich mit Pipette, HSL, Gradationskurven und Color Grading mit Farbrädern.
- **Details und Effekte:** Schärfen und Rauschreduzierung, dazu Vignette, Filmkorn und Fade.
- **Zuschneiden und Geometrie:** Seitenverhältnisse, Begradigen, Drehen, Spiegeln und Perspektive.
- **RAW und Export:** RAW-Dateien vieler Kameras über die Apple-Engine. Export als JPEG, PNG, HEIC und TIFF, je nach System auch AVIF, JPEG XL und WebP.
- **Bibliothek:** Fotos importieren, nach Tagen sortiert ansehen, Filmstreifen im Editor zum Durchblättern.

| | |
|---|---|
| ![Look „Vintage“](website/assets/look-vintage.jpg) | ![Look „Noir“](website/assets/look-noir.jpg) |
| ![Look „Pastell“](website/assets/look-pastel.jpg) | ![Look „Immergrün“](website/assets/look-evergreen.jpg) |

## Systemvoraussetzungen

- Mac mit Apple Silicon (M1 oder neuer)
- macOS 26 oder neuer
- Objekt-Masken (ein Objekt per Klick auswählen) ab macOS 27

## Installation

1. **[FotoEditor.dmg laden](https://github.com/CodingGuideDE/FotoEditor/releases/latest/download/FotoEditor.dmg)**, die DMG öffnen und **FotoEditor in den Ordner „Programme“ ziehen**.
2. **FotoEditor starten.** Beim ersten Mal meldet macOS, dass die App nicht überprüft werden kann. Klicke auf **„Fertig“**.
3. **Systemeinstellungen → Datenschutz & Sicherheit** öffnen, nach unten scrollen und bei FotoEditor auf **„Dennoch öffnen“** klicken. Danach startet die App ganz normal.

**Alternative per Terminal:** Statt der Schritte 2 und 3 kannst du die App nach dem Kopieren in „Programme“ im Terminal freigeben. Der Befehl entfernt nur den Download-Vermerk von FotoEditor, sonst ändert er nichts:

```bash
xattr -dr com.apple.quarantine /Applications/FotoEditor.app
```

**Warum dieser Schritt?** FotoEditor ist noch nicht bei Apple notarisiert, deshalb fragt macOS beim ersten Start nach. Deine Originalfotos verändert die App nie: Bearbeitungen werden separat gespeichert, neue Dateien entstehen nur beim Export.

Alle Versionen findest du unter [Releases](https://github.com/CodingGuideDE/FotoEditor/releases).

## Status und Feedback

FotoEditor ist eine frühe Version zum Ausprobieren. Fehler und Wünsche gern als [Issue](https://github.com/CodingGuideDE/FotoEditor/issues) melden.

## Selbst bauen

Voraussetzung: ein aktuelles Xcode mit dem macOS-26-SDK auf einem Mac mit Apple Silicon. Es gibt keine Abhängigkeiten von Drittanbietern.

```bash
Tools/build.sh        # Package und App bauen (Warnungen gelten als Fehler)
Tools/test.sh         # alle Tests
Tools/run.sh          # App bauen und starten
Tools/package.sh      # Release-App als build/FotoEditor.dmg
```

Alternativ `App/FotoEditor.xcodeproj` in Xcode öffnen und das Schema **FotoEditor** auf **My Mac** starten.

Aufbau des Projekts: Die App ist ein dünnes Xcode-Target (`App/`), fast der ganze Code liegt im lokalen Swift Package `Packages/FotoKit` (SwiftUI, Core Image und Metal, Vision, SwiftData). Spezifikation, Architektur und Richtlinien stehen in [`docs/`](docs/), der Einstieg für Mitwirkende in [`CLAUDE.md`](CLAUDE.md).

---

Fotos „Bergsee“ und „Skyline“: eigene Aufnahmen · weitere Beispiele: Kodak Lossless True Color Image Suite

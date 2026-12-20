# Website

Statische Download-Seite für FotoEditor: eine `index.html` ohne externe Abhängigkeiten, Bilder in `assets/`.

## Ansehen

`website/index.html` im Browser öffnen (Doppelklick genügt).

## App zum Download bereitstellen

Der Download-Knopf zeigt auf
`https://github.com/CodingGuideDE/FotoEditor/releases/latest/download/FotoEditor.dmg`.
Er funktioniert erst, wenn es ein GitHub-Release mit genau dieser Datei gibt.

1. DMG bauen:
   ```bash
   Tools/package.sh          # → build/FotoEditor.dmg
   ```
2. Release auf GitHub anlegen und die DMG anhängen, z. B. mit der GitHub-CLI:
   ```bash
   gh release create v0.1 build/FotoEditor.dmg --title "FotoEditor 0.1" --notes "Erste Testversion"
   ```
   Bei neuen Versionen `MARKETING_VERSION` im Xcode-Projekt erhöhen und die Versionsangaben in `index.html` anpassen (Hero und Download-Bereich).

**Signierung:** Die App ist nur ad hoc signiert und nicht notarisiert. macOS blockiert den ersten Start deshalb. Die Seite erklärt, wie man sie über „Datenschutz & Sicherheit → Dennoch öffnen“ startet, und alternativ per Terminal (`xattr -dr com.apple.quarantine /Applications/FotoEditor.app`, mit Kopieren-Knopf). Mit einem Apple-Developer-Konto (Developer ID + Notarisierung) entfällt dieser Schritt. Dann den Abschnitt „So installierst du FotoEditor“ und den Hinweis kürzen.

## Seite veröffentlichen

Die Seite ist reines HTML und läuft auf jedem statischen Hosting:

- **GitHub Pages:** Pages kann nur aus dem Repo-Root oder `/docs` veröffentlichen, und `/docs` enthält die Spezifikation. Für `website/` braucht es daher einen GitHub-Actions-Workflow („Deploy static content to Pages“, Pfad `website`).
- **Netlify, Cloudflare Pages oder Vercel:** den Ordner `website/` hochladen bzw. als Build-Verzeichnis angeben.

## Bilder

**Vorher/Nachher oben (Umschalter):**

| Dateien | Herkunft |
|---|---|
| `swan-before.jpg` / `swan-after.jpg` | Eigene Aufnahme (Bergsee mit Schwan), Original und Bearbeitung derselben Datei, deckungsgleich |
| `skyline-before.jpg` / `skyline-after.jpg` | Eigene Aufnahme (Skyline am Fluss). Zwei Aufnahmen kurz nacheinander: Das Original ist per Bildregistrierung auf die Skyline ausgerichtet (Skalierung 1,02, Drehung −0,9°) und beide sind gleich beschnitten. Der Vordergrund verschiebt sich durch Parallaxe leicht. |
| `hero-before.jpg` / `hero-after.jpg` | Kodak (siehe unten), Preset Teal & Orange |

Eigene Fotos sind auf 2000 px verkleinert und **ohne Metadaten** gespeichert (kein EXIF, kein GPS). Neue Paare am besten aus **einer** Datei exportieren (Original und Bearbeitung), dann passen sie pixelgenau.

**Looks-Galerie:** Alle Bilder sind echte Renderings der App-Engine (`RenderPipeline` + mitgelieferte Presets) auf Fotos der *Kodak Lossless True Color Image Suite*, die Kodak zur freien Verwendung freigegeben hat. Eigene Fotos nur, wenn sie veröffentlicht werden sollen, und immer ohne Metadaten.

| Datei | Foto | Preset |
|---|---|---|
| `look-vintage.jpg` | kodim22 (Scheune) | Vintage |
| `look-noir.jpg` | kodim04 (Porträt) | Noir |
| `look-cross.jpg` | kodim21 | Crossentwicklung |
| `look-negative.jpg` | kodim04 | Farbnegativ |
| `look-pastel.jpg` | kodim22 | Pastell |
| `look-evergreen.jpg` | kodim13 (Gebirgsbach) | Immergrün |

`app-icon.png` und `favicon.png` stammen aus dem `AppIcon.icns` eines Builds. Ändert sich das Icon, beide neu exportieren:
`sips -s format png -Z 512 <App>/Contents/Resources/AppIcon.icns --out website/assets/app-icon.png`

**Inhalt:** Auf der Seite stehen nur Funktionen, die in der App fertig sind (siehe `docs/ROADMAP.md`). Neue Funktionen erst eintragen, wenn sie ausgeliefert sind.

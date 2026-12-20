# Roadmap — FotoEditor

Meilensteine bauen aufeinander auf. Ein Meilenstein ist fertig, wenn alle Punkte abgehakt sind und die Definition of Done (CODING_GUIDELINES.md §9) erfüllt ist. Agenten haken Punkte hier ab, sobald sie erledigt sind.

**Aktueller Meilenstein: M1** (M0 abgeschlossen am 2026-11-15)

---

## M0 — Fundament & Render-Spike

Ziel: Projektgerüst steht, und es ist bewiesen, dass die Render-Architektur schnell genug ist.

- [x] Git-Repo, `.gitignore`, `.swift-format`
- [x] Xcode-Projekt `App/FotoEditor.xcodeproj` (macOS 26, Sandbox, Hardened Runtime, Swift 6, Warnings as Errors)
- [x] Lokales Package `Packages/FotoKit` mit allen Modulen und Test-Targets laut ARCHITECTURE.md §2 (zunächst leer bzw. mit Platzhaltern)
- [x] `Tools/build.sh`, `Tools/test.sh`, `Tools/format.sh`
- [x] Spike: JPEG und RAW öffnen → `MTKView` → Licht- und Farb-Slider (Signposts `preview.render`, `decode`, `kernels.compile` vorhanden)
- [ ] Offen: 60-fps-Messung mit Instruments und Test mit echter RAW-Datei → nach M1 übernommen
- [x] Spike: ein `[[stitchable]]`-Metal-CIKernel aus dem Package laden und testen → **ADR zur Kernel-Build-Strategie**
- [x] `CLAUDE.md`-Befehle an die tatsächliche Struktur angepasst

## M1 — Editor-Kern (MVP-Editor)

Bereits in M0 vorgezogen: `EditRecipe` v1 (Licht + Farbe), `ParameterDescriptor`/`ParameterMapping`, `RecipeCoder`, Tone-Kernel, `AdjustmentSlider`, `ToolTabBar`, `SectionHeader`, Editor-Layout, Undo/Redo, Vorher/Nachher (`\`), Datei öffnen (Panel, Drag & Drop, „Öffnen mit“). Die Punkte unten sind abgehakt, soweit sie vollständig sind.

- [ ] `EditRecipe` v1 mit Licht, Farbe, Weißabgleich, `ParameterDescriptor`, `ParameterMapping`, Codable- und Migrations-Infrastruktur
- [ ] `RenderService` (actor) mit Coalescing, Draft Mode und Source-Cache
- [ ] Pipeline-Stufen Source, WhiteBalance, Light, Color
- [x] `DesignSystem`: Tokens, `AdjustmentSlider`, `ToolTabBar`, `SectionHeader`
- [ ] Editor-Layout: Canvas, Inspector, Toolbar, Panels Licht und Farbe
- [x] Zoom & Pan (2026-11-19): `⌘+`/`⌘−`, Einpassen `⌘0`, 100 % `⌘1`, Pinch, Scrollrad mit `⌘`, Scrollen und Leertaste + Ziehen zum Verschieben, Doppelklick Einpassen ⇄ 100 %, Zoom-Kapsel auf dem Canvas. Offen: Beim Zoomen wird noch die Vorschau (max. 3072 px) vergrößert statt der sichtbare Ausschnitt in voller Auflösung gerendert (ARCHITECTURE.md §4.2).
- [ ] Vorher/Nachher (`\`)
- [x] Histogramm mit Clipping-Anzeige (2026-12-08: RGB/Luminanz unten im Inspector, einklappbar, Clipping-Dreiecke, Overlay `J` auf dem Canvas, Histogramm hinter den Tonkurven)
- [x] Undo/Redo mit Gruppierung von Slider-Drags
- [x] Datei öffnen (Open-Panel, Drag & Drop, „Öffnen mit“) – seit 2026-11-15 über die Bibliothek: Import, dann Klick auf das Thumbnail
- [x] Export JPEG, PNG, HEIC, TIFF (+ AVIF/JPEG XL/WebP, wenn das System sie kodieren kann) mit Qualität, Bittiefe, Größe, Farbraum und Metadaten-Optionen; mehrere Formate gleichzeitig mit identischen Einstellungen
- [ ] Export-Dialog end-to-end in der App klicken (blockiert durch Absturz im Bibliotheks-Import, siehe PhotoLibrary)
- [ ] Golden-Image-Tests für alle Stufen

## M2 — Bibliothek

Bereits vorgezogen (2026-11-15): Import-Grundlage in `MediaIO`, also Formaterkennung nach Inhalt, Primärbild bei HEIC/GIF, eingebettete Schnellvorschau, `ImageMetadata` und `ImportScanner` für Dateien und Ordner (ARCHITECTURE.md §5). Offen: Test mit echten RAW-, DNG-, WebP- und JPEG-XL-Fixtures.

Ebenfalls vorgezogen (2026-11-15): Startbildschirm = Bibliothek. `PhotoLibrary` (SwiftData-Katalog mit `PhotoAsset`, Security-Scoped Bookmarks, Import von Dateien/Ordnern ohne Duplikate), `ThumbnailCache` (nur im Speicher), `LibraryView` mit quadratischem Thumbnail-Grid und RAW-Badge. Drag & Drop und „Fotos importieren …“ (`⇧⌘I`) importieren nur, ein Klick auf ein Thumbnail öffnet. Sidebar (Alle Fotos, Letzter Import, Bearbeitet), Sortierung nach Datum mit Tagesgruppen oder Name, Größenregler mit `⌘+`/`⌘−`, Seitenverhältnis-Umschalter, Auswahl-Leiste und Öffnen-Zoom sind umgesetzt (2026-12-08). Noch offen: Thumbnail-Cache auf Platte, Favoriten/Alben (brauchen Katalogfelder). Entfernen aus der Bibliothek ist umgesetzt (2026-11-19: Kontextmenü und `⌘⌫`, Auswahl per `⌘`-Klick, nur der Katalogeintrag, Original bleibt). Rezept-Persistenz ist umgesetzt (2026-11-15), inkl. bearbeiteter Thumbnails und „Bearbeitet“-Badge.

- [ ] SwiftData-Katalog, Import von Dateien und Ordnern, Security-Scoped Bookmarks
- [ ] Thumbnail-Grid mit Cache, Sortierung, Größenregler (Sortierung 2026-12-12: Importdatum als Standard, gruppiert nach Importtag; Aufnahmedatum; Name)
- [ ] Sidebar: Mediathek, Zuletzt importiert, Favoriten, Bearbeitet
- [x] Rezept-Persistenz (debounced) pro Foto
- [x] Navigation Bibliothek ⇄ Editor, Filmstreifen, Nächstes/Vorheriges Foto
- [ ] Bewertung und Favoriten

## M3 — Zuschneiden & Geometrie

Erledigt (2026-11-15): Crop mit Seitenverhältnissen (Frei, Original, 1:1, 5:4, 4:3, 3:2, 16:9, jeweils Hoch/Quer), Rezept-Schema v2 und Geometry-Stufe in der Pipeline. Begradigen erledigt (2026-11-19). Drehen 90°, Spiegeln und Perspektive erledigt (2026-12-10, Schema v17).

- [x] Crop mit Seitenverhältnissen, Begradigen, Drehen 90°, Spiegeln
- [x] Crop-Overlay mit Drittel-Raster und Handles
- [x] Perspektivkorrektur (vertikal/horizontal) (2026-12-10; nur Kanten verbreitern, keine leeren Ecken)

## M4 — Presets, Kurven, HSL, Color Grading

- [x] Preset-Modell, Intensität, mitgelieferte Presets (≥ 20) (2026-11-21: 23 Presets in 5 Sammlungen, Intensität 0–150 %, Schema v9 `look`; 2026-11-28: 38 Presets in 7 Sammlungen, neu „Kinolook“ und „Kreativ“ sowie Noir/Sepia/Infrarot; danach alle Looks mit R/G/B-Kanalkurven, Körnung und Fade neu abgestimmt, Schema v15)
- [x] Presets-Panel mit Live-Thumbnails, Sammlungen (2026-11-21)
- [ ] Favoriten im Presets-Panel
- [x] Eigene Presets speichern (Gruppen-Auswahl), Sammlung „Eigene“, Löschen (2026-12-10)
- [ ] Import/Export `.fotopreset`, Umbenennen eigener Presets
- [ ] LUT-Import `.cube`
- [x] Kurven-Editor und Pipeline-Stufe (2026-11-16: RGB/R/G/B plus Farbkurven Farbton/Farbton, Farbton/Sättigung, Farbton/Luminanz, Luminanz/Sättigung, Schema v7. Offen: Kurven-Presets)
- [x] HSL-Kernel und Panel (2026-11-16); Varianz je Band und gepickter Farbe (2026-12-12, Schema v18)
- [x] HSL-Pipette: Farbbereiche aus dem Foto wählen (2026-11-16)
- [x] Weißabgleich-Werkzeuge: Pipette, Presets (Wie Aufnahme, Automatisch, Lichtquellen bei RAW), Kelvin-Anzeige bei RAW (2026-11-24. Offen: echter Kelvin-Bereich 2000–50000 K über `CIRAWFilter`)
- [x] Color-Grading-Kernel, `ColorWheel`, Panel (2026-11-16)
- [ ] Bearbeitung kopieren und einfügen (selektiv, auf Mehrfachauswahl)

## M5 — Details & Effekte

- [x] Schärfen (Betrag, Radius, Maskieren), Rauschreduzierung (Luminanz, Farbe) (2026-11-24, Schema v10). Offen: bei RAW über `CIRAWFilter` statt Core Image
- [x] Vignette (Betrag, Mittelpunkt, Weichheit, Rundheit), bezogen auf den Zuschnitt (2026-11-24)
- [ ] Klarheit, Struktur, Dunst entfernen
- [x] Körnung (deterministisch, auflösungsunabhängig), Fade (2026-11-28, Schema v15)

## M6 — Masken

Stand 2026-11-16: Grundgerüst gebaut (Schema v5). Komponenten werden im Modell und Renderer kombiniert, in der UI hat jede Maske vorerst genau eine Komponente. Lokale Anpassungen: Belichtung, Kontrast, Lichter, Tiefen, Weiß, Schwarz, Temperatur, Tönung, Sättigung. Klarheit, Schärfe und Rauschen folgen mit M5.

- [x] Masken-Modell mit Komponenten (add/subtract/intersect), lokale Anpassungen
- [ ] UI zum Kombinieren mehrerer Komponenten in einer Maske
- [x] Linearer und radialer Verlauf mit Canvas-Handles
- [x] Pinsel (Malen, Radieren, Größe, Weichheit, Fluss)
- [x] Lasso-Maske (freies Umranden, Hinzufügen/Abziehen, Weichheit) (2026-11-16)
- [x] Motiv, Person und Hintergrund per Vision, Objektauswahl per Klick (Schema v11, 2026-11-24)
- [ ] Erkennung über Sitzungen hinweg speichern (heute pro geöffnetem Foto neu, ca. 0,5–1 s); ADR, falls die berechnete Maske im Katalog liegen soll
- [x] Beliebiges Objekt antippen und mit weiteren Klicks nachbessern (`GenerateIterativeSegmentationRequest`, macOS 27, Schema v12, 2026-11-25)
- [ ] Objekt per Rechteck oder Kritzeln auswählen (die Vision-Anfrage kann `seedBox` und `seedScribbleBuffer`)
- [x] Farben in Masken: Dynamik und Einfärben (Farbton + Stärke), Schema v13 (2026-11-25)
- [ ] Luminanzbereich
- [x] Masken-Overlay (`O`), Maskenliste, Invertieren, Deckkraft

## M7 — Release 1.0 Polish

- [ ] Stapel-Export mit Fortschritt, Dateinamen-Schema
- [ ] Auto-Verbesserung
- [ ] EXIF-Info-Panel
- [ ] Vollständige Lokalisierung DE/EN, Accessibility-Audit, Performance-Audit gegen alle Budgets
- [ ] Onboarding / leere Zustände, App-Icon
- [ ] Signierung, Notarisierung, ggf. App-Store-Vorbereitung

## Danach (P2)

- Fotos-Mediathek-Integration (PhotoKit, `PHAdjustmentData`) und Photos-Editing-Extension
- HDR/EDR-Anzeige und -Export (Gain Maps)
- Himmel-Maske (Core ML), Farbbereich-Maske, Auto-Maske beim Pinsel
- Reparaturpinsel
- Snapshots und Versionen, Split-Vergleich mit Trenner
- Export-Presets, DNG-Export, OpenEXR

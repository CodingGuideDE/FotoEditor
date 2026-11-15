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
- [ ] Zoom & Pan, Vorher/Nachher (`\`)
- [ ] Histogramm mit Clipping-Anzeige
- [x] Undo/Redo mit Gruppierung von Slider-Drags
- [x] Datei öffnen (Open-Panel, Drag & Drop, „Öffnen mit“)
- [ ] Export JPEG, PNG, HEIC, TIFF mit Qualität, Größe, Farbraum und Metadaten-Optionen
- [ ] Golden-Image-Tests für alle Stufen

## M2 — Bibliothek

Bereits vorgezogen (2026-11-15): Import-Grundlage in `MediaIO`, also Formaterkennung nach Inhalt, Primärbild bei HEIC/GIF, eingebettete Schnellvorschau, `ImageMetadata` und `ImportScanner` für Dateien und Ordner (ARCHITECTURE.md §5). Offen: Test mit echten RAW-, DNG-, WebP- und JPEG-XL-Fixtures.

- [ ] SwiftData-Katalog, Import von Dateien und Ordnern, Security-Scoped Bookmarks
- [ ] Thumbnail-Grid mit Cache, Sortierung, Größenregler
- [ ] Sidebar: Mediathek, Zuletzt importiert, Favoriten, Bearbeitet
- [ ] Rezept-Persistenz (debounced) pro Foto
- [ ] Navigation Bibliothek ⇄ Editor, Filmstreifen, Nächstes/Vorheriges Foto
- [ ] Bewertung und Favoriten

## M3 — Zuschneiden & Geometrie

- [ ] Crop mit Seitenverhältnissen, Begradigen, Drehen 90°, Spiegeln
- [ ] Crop-Overlay mit Drittel-Raster und Handles
- [ ] Perspektivkorrektur (vertikal/horizontal)

## M4 — Presets, Kurven, HSL, Color Grading

- [ ] Preset-Modell, Intensität, mitgelieferte Presets (≥ 20)
- [ ] Presets-Panel mit Live-Thumbnails, Sammlungen, Favoriten
- [ ] Eigene Presets speichern (Gruppen-Auswahl), Import/Export `.fotopreset`
- [ ] LUT-Import `.cube`
- [ ] Kurven-Editor und Pipeline-Stufe
- [ ] HSL-Kernel und Panel
- [ ] Color-Grading-Kernel, `ColorWheel`, Panel
- [ ] Bearbeitung kopieren und einfügen (selektiv, auf Mehrfachauswahl)

## M5 — Details & Effekte

- [ ] Schärfen, Rauschreduzierung (RAW: über `CIRAWFilter`, sonst Core Image)
- [ ] Klarheit, Struktur, Dunst entfernen
- [ ] Vignette, Körnung (deterministisch, auflösungsunabhängig), Fade

## M6 — Masken

- [ ] Masken-Modell mit Komponenten (add/subtract/intersect), lokale Anpassungen
- [ ] Linearer und radialer Verlauf mit Canvas-Handles
- [ ] Pinsel (Malen, Radieren, Größe, Weichheit, Fluss)
- [ ] Motiv, Person und Hintergrund per Vision mit Cache
- [ ] Luminanzbereich
- [ ] Masken-Overlay (`O`), Maskenliste, Invertieren, Deckkraft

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

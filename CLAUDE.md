# CLAUDE.md — FotoEditor

Native macOS-Fotobearbeitung im Stil von Darkroom: cleanes, Apple-natives Design, nicht-destruktive Bearbeitung, eine Werkzeugleiste zum Wechseln zwischen Presets, Licht, Farbe, Kurven, Masken usw.

Diese Datei ist der Einstiegspunkt für **jeden** Agenten. Sie ist bewusst kurz. Details stehen in `docs/` – lies das jeweils relevante Dokument, **bevor** du in einem Bereich arbeitest.

| Dokument | Wann lesen |
|---|---|
| [docs/PRODUCT_SPEC.md](docs/PRODUCT_SPEC.md) | Was gebaut wird: Features, Werkzeuge, Dateiformate, Prioritäten |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Module, Datenmodell, Render-Pipeline, Farbmanagement, Performance-Budgets |
| [docs/DESIGN_GUIDELINES.md](docs/DESIGN_GUIDELINES.md) | Jede UI-Arbeit: Layout, Komponenten, Interaktion, Tastaturkürzel |
| [docs/CODING_GUIDELINES.md](docs/CODING_GUIDELINES.md) | Jede Code-Änderung: Swift-Stil, Concurrency, Tests, Definition of Done |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Welcher Meilenstein gerade dran ist, was als Nächstes kommt |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Getroffene Architekturentscheidungen (ADRs) – nicht ohne neuen ADR umwerfen |

## Tech-Stack (fix)

- **Swift 6** (Strict Concurrency), **SwiftUI** als UI-Basis, **AppKit** nur wo SwiftUI nicht reicht (Canvas, Events, Menüs).
- **Core Image + Metal** für das Rendering, **ImageIO** für Dateiformate, `CIRAWFilter` für RAW, **Vision** für KI-Masken.
- **SwiftData** für den Bibliothekskatalog.
- Deployment Target **macOS 26** (Liquid Glass), nur Apple Silicon.
- **Keine Drittanbieter-Abhängigkeiten** ohne ADR in `docs/DECISIONS.md`.

## Projektstruktur

```
FotoEditor/
├── CLAUDE.md
├── docs/                      Spezifikation & Richtlinien (Quelle der Wahrheit)
├── App/                       Dünnes Xcode-App-Target (Entry Point, Assets, Entitlements)
├── Packages/FotoKit/          Lokales Swift Package – hier lebt fast der gesamte Code
│   ├── Sources/
│   │   ├── EditModel/         Rezept, Parameter, Presets – reines Foundation, kein UI/CI
│   │   ├── MediaIO/           Import/Decode, Export/Encode, Metadaten
│   │   ├── Masking/           Masken-Geometrie, Rasterisierung, Vision-Segmentierung
│   │   ├── RenderEngine/      Core-Image-Pipeline, Metal-Kernel, Histogramm
│   │   ├── Library/           Katalog (SwiftData), Bookmarks, Thumbnails
│   │   ├── DesignSystem/      Tokens + wiederverwendbare Komponenten (AdjustmentSlider …)
│   │   ├── EditorUI/          Editor-Screen und alle Werkzeug-Panels
│   │   └── LibraryUI/         Bibliotheks-Grid, Sidebar, Import
│   └── Tests/                 Ein Test-Target pro Modul + Fixtures
└── Tools/                     Skripte (build, test, format)
```

Abhängigkeiten zeigen **nur nach unten** (siehe ARCHITECTURE.md §2). `EditModel` importiert nie SwiftUI, AppKit oder Core Image.

## Befehle

```bash
Tools/build.sh                    # Package (Warnungen = Fehler) + App bauen
Tools/test.sh                     # alle Package-Tests
Tools/test.sh RenderEngineTests   # nur ein Test-Target
Tools/run.sh [foto.jpg]           # App bauen und starten, optional mit Foto
Tools/format.sh [--lint]          # swift-format
Tools/package.sh                  # Release-App als build/FotoEditor.dmg (für die Website, siehe website/README.md)
```

- Build-Artefakte liegen in `~/Library/Developer/Xcode/DerivedData/FotoEditor-Tools`, **nicht** im Repo. Der Desktop wird über iCloud synchronisiert, und iCloud-Attribute lassen `codesign` scheitern.
- Metal-Kernel (`RenderEngine/Shaders/*.metal`) werden **zur Laufzeit** kompiliert (ADR-008). Es braucht keine Metal-Toolchain. Kompilierfehler fallen in `RenderEngineTests` auf (`kernelsCompile`).
- „Warnungen als Fehler“ erzwingen die Skripte (`SWIFT_TREAT_WARNINGS_AS_ERRORS=YES`), nicht `Package.swift`.
- Neue Dateien im App-Target einfach in `App/FotoEditor/` ablegen. Der Ordner ist ein synchronisierter Xcode-Ordner, `project.pbxproj` muss dafür nicht angefasst werden.
- UI-Strings in Package-Modulen immer mit `bundle: .module` und in die `Resources/Localizable.xcstrings` des Moduls eintragen (EN + DE).

## Unverhandelbare Regeln

1. **Originaldateien werden nie verändert.** Alle Bearbeitungen sind ein `EditRecipe`, das beim Rendern auf das Original angewendet wird. Geschrieben wird nur beim Export in eine *neue* Datei.
2. **Das Rezept ist die einzige Wahrheit.** UI-Zustand wird aus dem Rezept abgeleitet, nicht umgekehrt. Jede Änderung am Rezept ist undo-fähig.
3. **Parameter-Mapping zentral.** UI-Werte (z. B. −100…+100) werden ausschließlich in `EditModel/ParameterMapping` in Engine-Werte übersetzt. Keine Magic Numbers in Views oder Filtern.
4. **Feste Reihenfolge der Pipeline.** Die Reihenfolge der Render-Stufen (ARCHITECTURE.md §4) ändert sich nur per ADR.
5. **Main Thread bleibt frei.** Decoding, Rendering, Export und Vision laufen nie auf dem MainActor. Slider-Interaktion muss bei 60 fps bleiben.
6. **Formate zur Laufzeit ermitteln.** Unterstützte Import-/Exportformate kommen aus ImageIO bzw. `CIRAWFilter`, nicht aus hartkodierten Listen.
7. **Design-Tokens statt Ad-hoc-Styling.** Farben, Abstände, Schriften und Komponenten kommen aus `DesignSystem`. Keine Hex-Farben oder Pixelwerte in Feature-Code.
8. **Schema-Versionierung.** Jede Änderung an `EditRecipe` erhöht `schemaVersion` und bringt eine Migration plus Test mit. Alte Rezepte müssen immer ladbar bleiben.

## Arbeitsweise für Agenten

- **Vor dem Coden:** relevantes Dokument in `docs/` lesen, bestehenden Code des Moduls ansehen, bestehende Muster übernehmen.
- **Ein Auftrag = ein Modul**, wo möglich. Bei parallelen Agenten jeweils in eigenem Git-Worktree arbeiten und Modulgrenzen respektieren. Änderungen an öffentlichen APIs von `EditModel` oder `RenderEngine` vorher im Auftrag klären.
- **Definition of Done** (Details in CODING_GUIDELINES.md §9): baut ohne Warnungen, Tests grün, neue Logik getestet, UI gemäß Design-Guidelines, Doku aktualisiert, falls sich Spezifikation oder Architektur geändert hat.
- **Nichts als erledigt melden, was nicht gebaut und getestet wurde.** Wenn etwas nicht prüfbar war (z. B. visuelles Ergebnis), das explizit sagen.
- **Unklarheiten in der Spezifikation:** sinnvolle Annahme treffen, im Code mit `// SPEC:` markieren und in der Antwort nennen. Keine Features erfinden, die nicht in PRODUCT_SPEC.md stehen.
- **Docs sind lebendig:** Wenn eine Entscheidung getroffen wird, die andere Agenten kennen müssen, gehört sie in `docs/` (Architektur → ARCHITECTURE.md, Grundsatz → neuer ADR in DECISIONS.md).
- Code, Identifier und Code-Kommentare auf **Englisch**; Dokumentation und Commit-Beschreibungen dürfen Deutsch sein. UI-Texte über String Catalogs (Englisch + Deutsch).
- Commits im Format `type(scope): summary` (z. B. `feat(render): add highlight recovery kernel`).

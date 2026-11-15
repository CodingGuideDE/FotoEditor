# Coding-Guidelines — FotoEditor

## 1. Sprache und Tooling

- **Swift 6** Language Mode, **Strict Concurrency = complete**. Warnungen gelten als Fehler (`SWIFT_TREAT_WARNINGS_AS_ERRORS = YES`).
- **Xcode 26**, Deployment Target **macOS 26**, Architektur arm64.
- Formatierung mit `swift-format` (in der Toolchain enthalten). Die Konfiguration liegt in `.swift-format` im Root. Vor jedem Commit ausführen: `swift format --in-place --recursive Packages App`.
- Code, Identifier und Kommentare auf Englisch.

## 2. Struktur

- **Eine Hauptdeklaration pro Datei.** Der Dateiname entspricht dem Typ. Extensions für Protokollkonformitäten dürfen in `Type+Protocol.swift` stehen.
- **Ordner nach Feature**, nicht nach Typ-Art. Also `EditorUI/Panels/Light/` statt `Views/` und `ViewModels/`.
- **Zugriffskontrolle bewusst:** Alles ist `internal`, solange es nicht modulübergreifend gebraucht wird. Öffentliche API eines Moduls ist klein und dokumentiert (`///`).
- **Dateien ≤ ~300 Zeilen.** Wird eine Datei größer, aufteilen.

## 3. Swift-Stil

- Werttypen (`struct`, `enum`) als Standard. `class` nur für Identität bzw. Referenzsemantik (`@Observable`-Modelle, Caches), dann `final`.
- Kein Force-Unwrap (`!`) und kein `try!` außerhalb von Tests. Ausnahme: statisch garantierte Ressourcen mit `preconditionFailure("reason")`.
- Keine Singletons, außer für echte Systemressourcen (z. B. das Metal-Device). Abhängigkeiten werden per Initializer injiziert.
- `guard` für frühe Rückgaben. Keine verschachtelten `if let`-Pyramiden.
- Benennung nach den [Swift API Design Guidelines](https://www.swift.org/documentation/api-design-guidelines/).
- Einheiten im Namen, wo nicht eindeutig: `exposureEV`, `temperatureKelvin`, `radiusNormalized`.
- Kommentare erklären das **Warum**, nicht das Was. Bei Farbmathematik und Kerneln wird die Formel bzw. Quelle im Kommentar angegeben.

## 4. Concurrency

- UI-Code und `@Observable`-Modelle sind `@MainActor`.
- Rendering, Decoding, Export und Vision laufen in `actor`s oder `nonisolated` async-Funktionen, **nie** auf dem MainActor.
- Typen, die Actor-Grenzen überschreiten, sind `Sendable`. `CIImage` ist immutable und darf über Grenzen gereicht werden. `CIContext` nicht teilen, ohne die Thread-Sicherheit zu dokumentieren: `CIContext` ist thread-safe, `CIRAWFilter`-Instanzen sind es nicht.
- **Keine** `DispatchQueue` in neuem Code. Ausnahme ist eine Kapselung in einem Adapter für eine Legacy-API.
- `@unchecked Sendable` und `nonisolated(unsafe)` nur mit Kommentar, warum es sicher ist.
- Lang laufende Tasks prüfen `Task.checkCancellation()` und lassen sich abbrechen.

## 5. SwiftUI

- `@Observable` statt `ObservableObject`. `@State` für lokale View-States, `@Environment` für injizierte Services.
- Views bleiben klein. Ab ca. 100 Zeilen werden Subviews extrahiert. Keine Logik in `body`; Berechnungen gehören in das Modell.
- Jede wiederverwendbare View hat ein `#Preview` mit realistischen Daten aus `PreviewFixtures`.
- AppKit-Bridges (`NSViewRepresentable`) bleiben minimal und isoliert, z. B. in `EditorUI/Canvas/`.
- Keine `AnyView`, außer an klar begründeten Stellen.

## 6. Core Image und Metal

- **Ein** geteilter `CIContext` für die Vorschau (Metal-backed, Working Space laut ARCHITECTURE.md §4.3). Kontexte nicht pro Frame erzeugen.
- Filter über die typisierte API (`CIFilter.exposureAdjust()` usw. aus `CoreImage.CIFilterBuiltins`). Keine String-basierten Filternamen.
- Eigene Kernel als `[[stitchable]]`-Funktionen in `.metal`-Dateien unter `RenderEngine/Kernels/`. Pro Kernel eine Swift-Wrapper-Datei, die den Kernel einmal lädt (lazy, static) und eine typisierte Funktion anbietet.
- Kernel arbeiten mit `float4`/`half4` im linearen Working Space, sofern nicht anders dokumentiert. Konvertierungen in andere Räume sind explizite Hilfsfunktionen in `Kernels/ColorMath.metal`.
- `extent` und ROI-Callbacks immer korrekt setzen. Unendliche Extents (Generatoren) vor dem Rendern croppen.
- Kein CPU-Pixelzugriff im Render-Pfad. Ausnahmen (Histogramm, Tests) laufen über `CIContext.render(_:toBitmap:...)` auf verkleinerten Bildern.

## 7. Fehler und Logging

- Fehler als `enum: Error, LocalizedError` pro Modul. Keine `NSError`-Erzeugung, keine stummen `catch {}`.
- Logging nur über `Logger(subsystem: "com.fotoeditor.app", category: "<Module>")`. Personenbezogene Daten wie Dateipfade und Standortdaten mit `privacy: .private` loggen.
- Signposts für alle Budgets aus ARCHITECTURE.md §8.

## 8. Tests

- **Framework:** Swift Testing (`import Testing`, `@Test`, `#expect`). XCTest nur für UI- und Performance-Tests (`measure`).
- **Pro Modul ein Test-Target**: `EditModelTests`, `MediaIOTests`, `RenderEngineTests` usw.
- **Was getestet werden muss:**

| Bereich | Testart |
|---|---|
| `EditModel` | Unit-Tests für Mapping, Preset-Interpolation, `isNeutral`, Codable-Roundtrip, **Migration jeder Schema-Version** (JSON-Fixtures) |
| `MediaIO` | Laden jeder Fixture-Datei (JPEG, HEIC, PNG, TIFF 16 Bit, DNG …), korrekte Orientierung, Metadaten-Filterung beim Export, Roundtrip Export → Import |
| `RenderEngine` | **Golden-Image-Tests:** kleine Fixture (512 px) + Rezept → Vergleich mit Referenz-PNG, Toleranz ΔE2000 ≤ 1.0 im Mittel. Neutrales Rezept = Eingabe (Identitätstest). Performance-Tests für die Budgets. |
| `Masking` | Rasterisierung der Verläufe und Pinsel gegen Referenzmasken, Koordinaten-Transformation unter Geometrie |
| `Library` | In-Memory-`ModelContainer`, Import, Bookmark-Auflösung (gemockt) |
| UI | Wenige XCUITests für kritische Flows: Importieren → Bearbeiten → Exportieren |

- **Golden Images aktualisieren** ist eine bewusste Aktion: Umgebungsvariable `UPDATE_GOLDENS=1`. Der Diff wird im PR erwähnt und begründet.
- **Fixtures** unter `Packages/FotoKit/Tests/Fixtures/` sind klein (≤ 1 MB pro Datei, RAW ≤ 25 MB). Rechte an Testbildern müssen geklärt sein, deshalb nur selbst aufgenommene oder gemeinfreie Bilder.
- Tests sind deterministisch: keine Zufallswerte ohne festen Seed (betrifft auch Körnung), kein Netzwerk.

## 9. Definition of Done

Eine Aufgabe ist erst erledigt, wenn:

1. das betroffene Package bzw. die App **ohne Warnungen baut**,
2. **alle Tests grün** sind (mindestens die Test-Targets der betroffenen Module, vor dem Merge alle),
3. **neue Logik getestet** ist (Bugfix = Regressionstest),
4. UI-Änderungen die Checkliste in DESIGN_GUIDELINES.md §9 erfüllen,
5. Strings im String Catalog stehen (EN + DE),
6. **Dokumentation aktualisiert** ist, wenn Spezifikation, Architektur, Parameter oder Shortcuts betroffen sind,
7. keine `TODO`s ohne Verweis zurückbleiben (Format: `// TODO(M3): …` mit Meilenstein),
8. Agenten in ihrer Antwort angeben, **was gebaut und getestet wurde und was nicht geprüft werden konnte**, z. B. das visuelle Ergebnis ohne Screenshot.

## 10. Git

- Branches: `feat/<kurz>`, `fix/<kurz>`, `chore/<kurz>`. `main` ist immer baubar.
- Commits nach Conventional Commits: `feat(editor): …`, `fix(render): …`, `docs: …`, `test(mediaio): …`, `refactor(model): …`.
- Kleine, thematisch saubere Commits. Formatierungsänderungen nicht mit Logikänderungen mischen.
- Keine großen Binärdateien committen außer Fixtures. Build-Artefakte, `DerivedData` und `.DS_Store` stehen in `.gitignore`.

## 11. Abhängigkeiten

- Standard ist **nur Apple-Frameworks**.
- Eine Drittanbieter-Bibliothek braucht einen ADR mit Begründung, Lizenz (nur MIT, BSD, Apache 2.0), Wartungszustand und Alternativen. Eingebunden wird sie nur über SPM mit exakter Version.

## 12. Parallelarbeit mehrerer Agenten

- Jeder Agent arbeitet in einem eigenen **Git-Worktree bzw. Branch** und idealerweise in **einem Modul**.
- **Gemeinsame Hotspots** sind `EditRecipe`, `ParameterDescriptor`, die Pipeline-Reihenfolge und die `DesignSystem`-Tokens. Änderungen daran erfolgen einzeln und zuerst gemergt. Andere Agenten bauen danach auf dem neuen Stand auf.
- Öffentliche API-Änderungen eines Moduls werden im PR bzw. der Antwort explizit aufgelistet.
- Konflikte in `docs/` werden zusammengeführt, nicht überschrieben.

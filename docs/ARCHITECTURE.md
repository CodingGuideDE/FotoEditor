# Architektur — FotoEditor

Stand 2026-11-15. Änderungen an Grundsätzen hier erfordern einen ADR in [DECISIONS.md](DECISIONS.md).

## 1. Überblick

Schichten von oben nach unten. Ein Modul darf nur Module **unter** sich importieren.

```
 App            FotoEditorApp · Fenster · Menüs/Commands · Entitlements · Assets
 ─────────────────────────────────────────────────────────────────────────────
 Feature-UI     EditorUI                         LibraryUI
 ─────────────────────────────────────────────────────────────────────────────
 UI-Basis       DesignSystem   (Tokens + Komponenten, kennt keine Features)
 ─────────────────────────────────────────────────────────────────────────────
 Services       RenderEngine ──► Masking         Library
                     │                              │
                     └──────► MediaIO ◄─────────────┘
 ─────────────────────────────────────────────────────────────────────────────
 Modell         EditModel      (reines Foundation – Rezept, Parameter, Presets)
```

## 2. Module und Abhängigkeiten

Alle Module sind Targets im lokalen Swift Package `Packages/FotoKit`. Das App-Target enthält nur den Einstiegspunkt, Menü-Commands, Entitlements und Assets.

| Modul | Verantwortung | Darf importieren | Darf **nicht** importieren |
|---|---|---|---|
| `EditModel` | Datenmodell des Rezepts, Parameter-Definitionen, Mapping, Presets, Masken-Beschreibung, Migrationen | Foundation | SwiftUI, AppKit, CoreImage, Metal |
| `MediaIO` | Dateien lesen (ImageIO, CIRAWFilter), Formaterkennung, Metadaten, Export/Encoding, Thumbnails aus Dateien | EditModel, ImageIO, CoreImage, UniformTypeIdentifiers | SwiftUI, AppKit |
| `Masking` | Rasterisierung von Pinsel-/Verlaufsmasken, Vision-Segmentierung, Masken-Cache | EditModel, CoreImage, Vision | SwiftUI, AppKit |
| `RenderEngine` | Pipeline Rezept → `CIImage`, Metal-Kernel, Vorschau- und Export-Rendering, Histogramm | EditModel, MediaIO, Masking, CoreImage, Metal | SwiftUI, AppKit (Ausnahme: `MTKView`-Bridge liegt in EditorUI) |
| `Library` | SwiftData-Katalog, Security-Scoped Bookmarks, Import, Thumbnail-Cache, Persistenz der Rezepte | EditModel, MediaIO, SwiftData | SwiftUI, AppKit |
| `DesignSystem` | Tokens (Farbe, Typo, Abstände, Radien, Animationen), Komponenten (`AdjustmentSlider`, `ToolTabBar`, `SectionHeader`, `ColorWheel`, `CurveEditor` …) | SwiftUI, AppKit | alle Feature-Module |
| `EditorUI` | Editor-Screen, Canvas, Werkzeug-Panels, Undo, Shortcuts | alle obigen | LibraryUI |
| `LibraryUI` | Sidebar, Grid, Import-UI, Filmstreifen | Library, RenderEngine, MediaIO, DesignSystem, EditModel | EditorUI |

Querkommunikation zwischen `EditorUI` und `LibraryUI` läuft über die App (Navigation) und über `Library` (gemeinsame Daten).

## 3. Datenmodell

### 3.1 `EditRecipe`

Das Rezept ist ein reiner Werttyp: `struct`, `Codable`, `Sendable`, `Hashable`. Es beschreibt eine Bearbeitung vollständig und ist unabhängig von Auflösung und Gerät.

```swift
public struct EditRecipe: Codable, Sendable, Hashable {
    public static let currentSchemaVersion = 1
    public var schemaVersion: Int = currentSchemaVersion

    public var geometry: GeometryAdjustments      // crop, straighten, rotate90, flip, perspective
    public var whiteBalance: WhiteBalance          // asShot | preset | custom(temp, tint)
    public var light: LightAdjustments             // exposure, contrast, highlights, shadows, whites, blacks, brilliance
    public var color: ColorAdjustments             // vibrance, saturation
    public var hsl: HSLAdjustments                 // 8 bands × (hue, sat, lum)
    public var colorGrading: ColorGrading          // shadows/midtones/highlights/global wheels, balance, blending
    public var curves: ToneCurves                  // rgb, red, green, blue control points
    public var detail: DetailAdjustments           // sharpen, noise reduction, clarity, texture, dehaze
    public var effects: EffectsAdjustments         // vignette, grain, fade
    public var look: LookReference?                // applied preset / LUT + intensity
    public var masks: [LocalAdjustmentMask]        // ordered, applied top to bottom
}
```

Regeln:
- **Alle Werte sind UI-Werte** (z. B. −100…+100). Engine-Werte entstehen ausschließlich in `ParameterMapping`.
- **Neutral-Werte** sind die `init()`-Defaults. `recipe == EditRecipe()` bedeutet „unbearbeitet“.
- Jede Gruppe hat `isNeutral: Bool`. Das braucht die UI für Tab-Markierungen, und die Pipeline überspringt neutrale Stufen.
- **Parameter-Metadaten** (Bereich, Schrittweite, Neutralwert, lokalisierter Name, Formatierung) stehen zentral in `ParameterDescriptor`. UI-Panels werden daraus generiert und nicht pro Slider hartkodiert.
- **Migration:** `RecipeMigrator` hebt alte `schemaVersion`s schrittweise an. Jede Version hat eine JSON-Fixture im Test.

### 3.2 Masken

```swift
public struct LocalAdjustmentMask: Codable, Sendable, Hashable, Identifiable {
    public var id: UUID
    public var name: String
    public var isEnabled: Bool
    public var isInverted: Bool
    public var opacity: Double                      // 0...100
    public var components: [MaskComponent]          // combined in order
    public var adjustments: LocalAdjustments        // subset of global parameters
}

public struct MaskComponent: Codable, Sendable, Hashable {
    public enum Operation: String, Codable, Sendable { case add, subtract, intersect }
    public enum Kind: Codable, Sendable, Hashable {
        case brush(BrushStrokes)                    // normalized points, radius, feather, flow, erase flag
        case linearGradient(start: NormalizedPoint, end: NormalizedPoint)
        case radialGradient(center: NormalizedPoint, radii: NormalizedSize, rotation: Double, feather: Double)
        case subject, person, background            // generated via Vision, cached
        case luminanceRange(lower: Double, upper: Double, feather: Double)
        case colorRange(sample: RGB, tolerance: Double)
    }
    public var operation: Operation
    public var kind: Kind
}
```

Koordinaten sind **normiert (0…1) im orientierten Originalbild**, also nach Anwendung der EXIF-Orientierung und vor Geometrie-Anpassungen. Die Pipeline transformiert Masken mit derselben Geometrie-Transformation wie das Bild.

### 3.3 Presets

```swift
public struct Preset: Codable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var collection: String
    public var includedGroups: Set<AdjustmentGroup>  // which groups the preset overrides
    public var recipe: EditRecipe                     // values for included groups
    public var lut: LUTReference?
    public var isBuiltIn: Bool
}
```

**Intensität:** `apply(preset, intensity, to base) -> EditRecipe` interpoliert für jede enthaltene Gruppe linear zwischen `base` und `preset`. Bei LUTs wird über die Mischung mit dem LUT-Ergebnis interpoliert. Die Implementierung liegt in `EditModel` und ist vollständig unit-getestet.

### 3.4 Persistenz

- **Katalog** (`Library`): SwiftData-Modelle `PhotoAsset` (Bookmark, Dateiinfos, Bewertung, Datum, Kamera), `Album`, `UserPreset`. Das Rezept liegt als `Data` (JSON) im `PhotoAsset`.
- **Sidecar** (P1): optional zusätzlich `<Dateiname>.fotoedit` (JSON) neben dem Original, damit Bearbeitungen portabel bleiben.
- **Speichern:** debounced 500 ms nach der letzten Änderung und sofort beim Verlassen des Editors bzw. Beenden der App.
- **Sandbox:** App Sandbox aktiv. Dateizugriff über `user-selected.read-write` und Security-Scoped Bookmarks. Der Zugriff wird über `withSecurityScopedAccess(url) { … }` gekapselt, damit nie ein `stopAccessing` vergessen wird.

## 4. Render-Pipeline

### 4.1 Reihenfolge (fest)

```
 1. Source         Decode + EXIF-Orientierung
                   RAW: CIRAWFilter (WB, Belichtung, RAW-Rauschreduzierung, Schärfe werden hier gesetzt)
                   Andere: CIImage(contentsOf:) bzw. CGImageSource
 2. Geometry       Begradigen, Rotation 90°, Spiegeln, Perspektive, Crop
 3. WhiteBalance   nur Nicht-RAW (bei RAW in Stufe 1)
 4. Light          Belichtung → Weiß/Schwarz → Lichter/Tiefen → Kontrast → Brillanz
 5. Presence       Dunst entfernen, Klarheit, Struktur
 6. Color          Dynamik, Sättigung, HSL
 7. Curves         RGB-Kurve, dann R/G/B
 8. ColorGrading   Farbräder
 9. Look           Preset-LUT mit Intensität
10. Local          Masken in Reihenfolge: jede Maske rendert ihre lokalen Anpassungen und blendet per CIBlendWithMask
11. Detail         Rauschreduzierung (Nicht-RAW), Schärfen
12. Effects        Vignette (bezogen auf den Crop), Fade, Körnung (auflösungsunabhängig skaliert)
13. Output         Konvertierung in Ziel-Farbraum, Größe, Bittiefe
```

- Jede Stufe ist ein Typ, der `RenderStage` implementiert: `func apply(to image: CIImage, recipe: EditRecipe, context: StageContext) -> CIImage`. Ist eine Stufe neutral, gibt sie das Eingabebild unverändert zurück.
- Stufen sind **pure Funktionen** des Rezepts und des Eingabebilds. Seiteneffekte und Caches leben im `StageContext`.
- Wo Core-Image-Filter reichen, werden sie verwendet (`CIExposureAdjust`, `CIHighlightShadowAdjust`, `CITemperatureAndTint`, `CIVibrance`, `CIColorCurves`, `CIColorCubeWithColorSpace`, `CINoiseReduction`, `CISharpenLuminance`, `CIVignetteEffect`, `CIBlendWithMask` …). Eigene **Metal-CIKernel** (`[[stitchable]]`, Quelltext in `RenderEngine/Shaders/`, zur Laufzeit kompiliert, ADR-008) gibt es dort, wo Qualität oder Kontrolle nicht reicht, z. B. für HSL-Bänder, Color Grading, Weiß/Schwarz-Punkte, Brillanz, Körnung und Dunst.

### 4.2 Vorschau vs. Export

| | Vorschau | Export |
|---|---|---|
| Auflösung | Canvas-Größe × Backing Scale, bei Zoom nur der sichtbare Ausschnitt in voller Auflösung | volle Auflösung |
| RAW | `CIRAWFilter.scaleFactor` passend zur Vorschaugröße, Draft Mode während des Slider-Drags | volle Qualität |
| Ziel | `MTKView` (`rgba16Float`, EDR-fähig) über `CIRenderDestination` | `CIContext.writeJPEGRepresentation/...` bzw. `CGImageDestination` |
| Kontext | ein langlebiger `CIContext` pro Metal-Device, wird geteilt | eigener `CIContext` mit `cacheIntermediates = false` |

Geometrie-Spatialfilter wie Schärfen, Körnung und Klarheit werden **auflösungsunabhängig** parametriert. Radien werden relativ zur Bildgröße berechnet, damit Vorschau und Export gleich aussehen.

### 4.3 Farbmanagement

- **Working Space:** `extendedLinearSRGB`, Format `RGBAh` (Half Float), gesetzt über `CIContextOption.workingColorSpace` und `.workingFormat`.
- Eingangsprofile (ICC) werden von ImageIO und Core Image respektiert. RAWs liefern `CIRAWFilter` linear.
- **Display:** `MTKView` mit dem Farbraum des Fensters bzw. Bildschirms (Display P3) und `wantsExtendedDynamicRangeContent` für HDR (P2).
- **Export:** sRGB (Standard), Display P3, Adobe RGB, ProPhoto RGB. Das ICC-Profil wird immer eingebettet.
- Kurven, HSL und Color Grading arbeiten **perzeptuell**. Der Kernel konvertiert intern nach Bedarf in Gamma-Raum oder einen geeigneten Farbraum (z. B. OKLab/OKLCh für HSL). Die Entscheidung je Kernel wird im Code-Kommentar begründet.

### 4.4 Concurrency und Render-Scheduling

```
MainActor (EditorViewModel)          RenderService (actor)               MTKView draw
───────────────────────────          ──────────────────────              ────────────
slider change ─► recipe mutated ─►   requestPreview(recipe, viewport)
                                     ├─ coalesce: nur neuestes Rezept
                                     ├─ build CIImage graph (billig)
                                     └─ publish CIImage ───────────────► render on next vsync
```

- **`RenderService`** ist ein `actor`. Er hält Source-Cache (decodierte Bilder pro Asset und Skalierung), Masken-Cache und Pipeline.
- **Coalescing:** Während eines Drags wird nur das jeweils neueste Rezept gerendert. Veraltete Anfragen werden verworfen, nicht abgearbeitet.
- **Draft Mode:** Während der Interaktion ist die Vorschau reduziert (RAW-Draft, teure Stufen wie Rauschreduzierung vereinfacht). 150 ms nach Ende der Interaktion folgt ein Rendering in voller Qualität.
- Der Aufbau des `CIImage`-Graphen ist billig, gerechnet wird beim Zeichnen. Teure Vorberechnungen (Vision-Masken, Dunst-Schätzung, LUT-Laden) laufen asynchron und werden gecacht.
- Export und Stapel-Export laufen in eigenen `Task`s mit Fortschritt (`AsyncStream`) und sind abbrechbar.

### 4.5 Histogramm

`CIAreaHistogram` auf einer verkleinerten Version des gerenderten Bildes (≤ 512 px), berechnet im `RenderService`. Wird gedrosselt mit max. 15 Hz veröffentlicht.

## 5. Datei-Ein- und Ausgabe (`MediaIO`)

- **Formaterkennung** (`SupportedFormats.contentType(of:)`): Der Typ wird aus dem Dateiinhalt ermittelt (`CGImageSourceGetType`, Endung nur als Hinweis). Dateien mit falscher oder fehlender Endung funktionieren so trotzdem. Sagt die Endung „RAW“ und der Header nur „TIFF“ (CR2, NEF, ARW und DNG sind TIFF-Container), gewinnt der RAW-Typ.
- `ImageSourceLoader.decode(url:maxPixelSize:)`: RAW → `CIRAWFilter`, sonst `CGImageSource`. Liefert `DecodedImage` (oriented `CIImage`, Originalgröße, `contentType`, `isRAW`). Dekodiert wird immer das **Primärbild** (`CGImageSourceGetPrimaryImageIndex`), wichtig bei HEIC mit mehreren Bildern und bei GIF. Bei voller Auflösung bleibt die Bittiefe der Quelle erhalten (16-Bit-PNG/TIFF, 10-Bit-HEIC).
- **Schnelle erste Anzeige:** `ImageSourceLoader.embeddedPreview(url:maxPixelSize:)` liefert das eingebettete JPEG-Preview oder Thumbnail (`kCGImageSourceCreateThumbnailFromImageIfAbsent`). Es wird angezeigt, bis das volle Decoding fertig ist.
- **Fehler** (`ImageLoadingError`): `unsupportedFormat` (kein Bild), `unreadable` (Bildendung, aber beschädigt) und `unsupportedCamera` (RAW, das `CIRAWFilter` nicht kennt; die Meldung nennt die Kamera aus den EXIF-Daten).
- `ImageMetadata.read(from:)`: liest Header-Infos **ohne Pixel-Decoding**, nämlich orientierte Größe, Orientierung, Bittiefe, Alpha, ICC-Profilname, Kamera, Objektiv und Aufnahmedatum (`DateTimeOriginal` + `OffsetTimeOriginal`). Gedacht für den Bibliotheks-Import und das Info-Panel.
- `ImportScanner.scan(_:)`: expandiert eine Auswahl aus Dateien und Ordnern zur Liste importierbarer Bilder. Ordner werden rekursiv durchsucht, versteckte Dateien und Paketinhalte (z. B. `.photoslibrary`) übersprungen und Symlinks in Ordnern nicht verfolgt. Ergebnisse werden dedupliziert und nach Pfad sortiert (zahlenbewusst). In Ordnern wird nur nach Typ der Endung gefiltert, damit es schnell bleibt; explizit gewählte Dateien werden per Inhalt erkannt. Nicht importierbare, explizit gewählte Dateien landen in `skipped`. Der Scan ist abbrechbar und läuft nie auf dem MainActor. Security-Scoped-Zugriff hält der Aufrufer (`Library`).
- `SupportedFormats`: ermittelt Import- und Exportformate zur Laufzeit und stellt sie für Open-Panel und Export-Dialog bereit. Importtypen sind alle ImageIO-Lesetypen, die `public.image` entsprechen, plus `public.camera-raw-image`.
- `ImageExporter`: Rezept + Quelle + `ExportSettings` → Datei. Schreibt atomar (temporäre Datei, dann verschieben). Metadaten werden nach den Einstellungen gefiltert, Orientierung auf `up` gesetzt und das ICC-Profil eingebettet.

## 6. UI-Architektur

- **State:** `@Observable`-Modelle, `@MainActor`. Pro geöffnetem Foto ein `EditorSession`-Objekt, das Rezept, Undo-Stack, ausgewähltes Werkzeug, Zoom und Maskenauswahl hält.
- **Views sind dumm:** Sie lesen aus der Session und senden Intents wie `session.set(\.light.exposure, to: 0.3)` oder `session.beginInteraction()` / `session.endInteraction()`.
- **Undo:** `EditorSession` registriert Änderungen beim `UndoManager` des Fensters. Ein Slider-Drag (begin bis end) wird zu einem Undo-Schritt zusammengefasst, beschriftet mit dem Parameternamen („Belichtung ändern“).
- **Canvas:** `NSViewRepresentable` um eine `MTKView`-Unterklasse. Gesten (Zoom, Pan, Masken-Malen, Crop-Handles) liegen in einem SwiftUI-Overlay über dem Canvas und arbeiten in normierten Bildkoordinaten über `CanvasCoordinateSpace`.
- **Navigation:** `NavigationSplitView` mit Sidebar, Grid und Editor. Der Editor kann auch als eigenes Fenster geöffnet werden (P2).
- **Menüs und Shortcuts:** zentral in `App/Commands`, über `FocusedValue` mit der aktiven `EditorSession` verbunden.

## 7. Fehlerbehandlung

- Module definieren eigene `Error`-Enums mit lokalisierten Beschreibungen (`LocalizedError`).
- Nutzer:innen sehen nur verständliche Meldungen, z. B. „Dieses RAW-Format wird von macOS noch nicht unterstützt (Kamera: …)“. Technische Details gehen in `Logger`.
- **Logging:** `os.Logger` mit Subsystem `com.fotoeditor.app` und Kategorie = Modulname. Keine `print`-Aufrufe.
- **Signposts** (`OSSignposter`) für Decode, Render und Export, um mit Instruments zu messen.

## 8. Performance-Budgets

| Vorgang | Budget (M1, 24 MP) | Messung |
|---|---|---|
| Slider → Frame | ≤ 16 ms | Signpost `preview.render` |
| Erste Anzeige nach Öffnen | ≤ 300 ms | Signpost `open.firstPreview` |
| Volle RAW-Vorschau | ≤ 1.5 s | Signpost `open.fullPreview` |
| JPEG-Export | ≤ 2 s | Performance-Test |
| Preset-Thumbnails (30 Stück) | ≤ 500 ms | Performance-Test |
| RAM beim Bearbeiten 50 MP | ≤ 2 GB | Instruments |

Ein Budget, das gerissen wird, ist ein Bug.

## 9. Bekannte technische Risiken (in M0 klären)

1. ~~**Metal-Kernel im Swift Package**~~ – gelöst durch ADR-008 (Laufzeit-Kompilierung).
2. **Himmel-Segmentierung:** Vision liefert keine Himmelsmaske. Ein eigenes Core-ML-Modell ist nötig, die Lizenz muss geklärt werden.
3. **Perspektivkorrektur und Masken:** Die Transformation der Masken muss bei nicht-affinen Transformationen exakt mit dem Bild übereinstimmen. Das braucht einen Test mit Referenzbild.

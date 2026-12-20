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
    public var hsl: HSLAdjustments                 // 8 bands × (hue, sat, lum) + colorRanges (Pipette, max. 4)
    public var colorGrading: ColorGrading          // shadows/midtones/highlights/global wheels, balance, blending
    public var curves: ToneCurves                  // rgb, red, green, blue control points
    public var detail: DetailAdjustments           // sharpen, noise reduction, clarity, texture, dehaze
    public var effects: EffectsAdjustments         // vignette, grain, fade
    public var look: LookReference?                // applied preset / LUT + intensity
    public var masks: [LocalAdjustmentMask]        // ordered, applied top to bottom
}
```

**Implementierter Stand: `schemaVersion` 2.** v1 hatte `light` und `color`. v2 fügt `geometry` hinzu, mit `crop: NormalizedRect` (normiert, Ursprung oben links, im orientierten Original) und `cropAspect: CropAspect` (Preset + Hoch/Quer). Die Migration v1 → v2 setzt die neutrale Geometrie ein. `geometry.isNeutral` prüft nur das Crop-Rechteck: Ein gewähltes Format allein verändert keine Pixel. Die Interaktionsmathematik (Ecken/Kanten ziehen mit festem Seitenverhältnis, Verschieben, Einpassen) liegt rein und getestet in `EditModel/CropGeometry`.

Regeln:
- **Alle Werte sind UI-Werte** (z. B. −100…+100). Engine-Werte entstehen ausschließlich in `ParameterMapping`.
- **Neutral-Werte** sind die `init()`-Defaults. `recipe == EditRecipe()` bedeutet „unbearbeitet“.
- Jede Gruppe hat `isNeutral: Bool`. Das braucht die UI für Tab-Markierungen, und die Pipeline überspringt neutrale Stufen.
- **Parameter-Metadaten** (Bereich, Schrittweite, Neutralwert, lokalisierter Name, Formatierung) stehen zentral in `ParameterDescriptor`. UI-Panels werden daraus generiert und nicht pro Slider hartkodiert.
- **Migration:** `RecipeMigrator` hebt alte `schemaVersion`s schrittweise an. Jede Version hat eine JSON-Fixture im Test. Stand: v1 = Licht + Farbe, v2 = Geometrie (Crop, M3), v3 = `hsl` + `colorGrading`, v4 = `hsl.colorRanges` (HSL-Pipette), v5 = Masken (M6), v6 = Lasso-Maske (neue Komponentenart, Migration hebt nur die Version), v7 = Kurven (M4), v8 = `geometry.straighten` (Begradigen), v9 = `look` (angewendetes Preset), v10 = `detail` + `effects`, v11 = Maskenkomponente `subject` (Motiv/Person/Hintergrund; Migration hebt nur die Version), v12 = Maskenkomponente `object` (Objekt per Klick; Migration hebt nur die Version), v13 = `vibrance`, `colorHue`, `colorAmount` in den Masken-Anpassungen (Migration ergänzt 0 in jeder Maske). v14 = `ObjectMask.feather` (Weichheit der Objekt-Maske; Migration ergänzt 0 in jeder Objekt-Komponente, so bleiben alte Masken unverändert). v15 = Körnung, Fade, `look.baseCurves`. v16 = `LocalAdjustments` hält dieselben Gruppen wie das Rezept außer Geometrie (`light`, `color`, `hsl`, `colorGrading`, `curves`, `detail`, `effects`); die Migration verschiebt die flachen Werte in ihre Gruppen, `colorHue`/`colorAmount` werden `colorGrading.global`. Die Einfärbung läuft über `ColorGradingStage` (globales Rad), die deshalb in `LocalStage.adjustmentStages` steht. v18 = `variance` in jedem HSL-Band und jeder gepickten Farbe, global und in jeder Maske (Migration ergänzt 0 überall). v17 = `geometry.quarterTurns`, `flipHorizontal`, `flipVertical`, `perspectiveVertical`, `perspectiveHorizontal` (Drehen 90°, Spiegeln, Perspektive; Migration ergänzt die neutralen Werte). Der Schritt `< 3` (`RecipeCoder.migrateToV3`) ergänzt nur fehlende Gruppen und funktioniert deshalb auf v1 und v2; `< 4` ergänzt eine leere `colorRanges`-Liste; `< 7` ergänzt neutrale `curves`.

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
        case lasso(LassoMask)                       // closed outlines (add/subtract), feather
        case linearGradient(start: NormalizedPoint, end: NormalizedPoint)
        case radialGradient(center: NormalizedPoint, radii: NormalizedSize, rotation: Double, feather: Double)
        case subject(SubjectMask)                   // subject / person / background via Vision, see below
        case object(ObjectMask)                     // any object picked by clicks (macOS 27), see below
        case luminanceRange(lower: Double, upper: Double, feather: Double)
        case colorRange(sample: RGB, tolerance: Double)
    }
    public var operation: Operation
    public var kind: Kind
}
```

Koordinaten sind **normiert (0…1) im orientierten Originalbild**, also nach Anwendung der EXIF-Orientierung und vor Geometrie-Anpassungen. Die Pipeline transformiert Masken mit derselben Geometrie-Transformation wie das Bild.

**Umsetzung (Schema v5, 2026-11-16):**
- Modell in `EditModel/Masks/`: `LocalAdjustmentMask`, `MaskComponent` (JSON mit `"type"`-Diskriminator, damit neue Arten ohne Migration dazukommen), `LinearGradientMask` (volle Wirkung bei `start`, keine bei `end`), `RadialGradientMask` (Halbachsen relativ zu Bildbreite bzw. -höhe, Drehung im Uhrzeigersinn in Pixeln, `feather` 0…100), `BrushMask` (Striche mit Radius in Prozent der langen Kante, Weichheit, Fluss, Radierer), `LassoMask` (geschlossene Umrandungen in normierten Punkten, je hinzufügend oder abziehend, `feather` 0…100 für die ganze Maske), `LocalAdjustments`.
- `Masking.MaskRenderer` erzeugt die Maske als Graustufen-`CIImage` (1 = volle Wirkung). Verläufe: `CISmoothLinearGradient` bzw. `CIRadialGradient` + Smoothstep per `CIColorPolynomial`. Pinsel: Jeder Strich wird einmal hart mit CoreGraphics gerastert (max. 2048 px lange Kante) und gecacht; Weichheit (Gauß), Fluss und Kombination der Striche (Screen bzw. Multiplizieren mit dem Inversen) laufen in Core Image. Beim Malen wird nur der wachsende Strich neu gerastert. Lasso: Alle Umrandungen werden der Reihe nach gemeinsam gefüllt (weiß = hinzufügen, schwarz = abziehen, Non-Zero-Winding), max. 2048 px, gecacht nach Umrandungen + Größe; Weichheit = Gauß mit σ = feather/100 · 2 % der langen Fotokante auf `clampedToExtent()`, daher ändert der Regler nichts an der Rasterung. Die Umrandung wird erst beim Loslassen ins Rezept geschrieben (ein Undo-Schritt). Komponenten: add = Maximum, intersect = Minimum, subtract = mal (1 − b).
- Stufe 10 `LocalStage` erzeugt die Maske über der Fläche des **ungeschnittenen** Fotos (aus Crop-Rechteck zurückgerechnet) und schneidet sie dann zu. Die lokalen Anpassungen (`LocalAdjustments.asRecipe`) laufen durch dieselben Stufen wie global (WhiteBalance, Light, Color, HSL, Curves, ColorGrading), dann `DetailStage` und `EffectsStage` der Maske, und werden per `CIBlendWithMask` eingeblendet. Weil Details den `renderScale` brauchen, ist `LocalStage` kein `RenderStage` mehr, sondern wird in `RenderPipeline.apply` nach `globalStages` aufgerufen. Details und Effekte einer Maske laufen also in Stufe 10, vor den globalen Stufen 11/12 (Schema v16).
- **Masken mit allen Werkzeugen bearbeiten (2026-12-08):** `EditorSession+MaskTarget`. `targetMaskID` ist die ausgewählte Maske, solange der Masken-Tab oder ein Werkzeug mit `EditorTool.canEditMask` (Gruppe in `LocalAdjustments.groups`) aktiv ist. Alle Panels lesen und schreiben über `EditorSession.adjustments` (bzw. `value(of:)`/`setValue`), das je nach Ziel das Rezept oder `mask.adjustments.asRecipe` liefert; Undo sichert weiter das ganze Rezept. Pipetten folgen dem Ziel: Weißabgleich über `RenderPipeline.localInput`, HSL über `localHSLInput`. Neue Panels dürfen `session.recipe` nicht direkt lesen, sonst ignorieren sie die ausgewählte Maske.
- `RenderPipeline.maskRenderer` wird mit dem Masken-Overlay der Session geteilt (gemeinsamer Pinsel-Cache). Das rote Overlay rechnet `EditorSession.maskOverlay(on:)` in das Canvas-Bild ein.
- Canvas-Griffe sind eine SwiftUI-Ebene über dem Canvas (`EditorUI/Masks/MaskCanvasOverlay`). `CanvasMapping` rechnet zwischen View-Punkten und normierten Koordinaten des **ganzen** Fotos um und berücksichtigt den Zuschnitt: `visibleRect` ist der gezeichnete Ausschnitt, `imageRect` die (teils außerhalb liegende) Fläche des ganzen Fotos. Das Overlay holt die Maske über `RenderPipeline.maskImage(for:recipe:renderedExtent:)`, also genau so, wie `LocalStage` sie anwendet.

**Motiv, Person, Hintergrund (Schema v11, 2026-11-24):**
- Das Rezept speichert nur `SubjectMask(target:points:)`: Ziel (`subject`, `person`, `background`) und angeklickte Punkte (normiert, Originalbild). Keine Punkte = alle erkannten Objekte. Punkte statt Objektnummern, damit die Auswahl stabil bleibt, wenn eine spätere Erkennung die Objekte anders nummeriert.
- `Masking.SubjectSegmenter` führt Vision synchron aus (nie auf dem MainActor): Foto auf max. 2048 px lange Kante, `VNGenerateForegroundInstanceMaskRequest` bzw. `VNGeneratePersonInstanceMaskRequest`, pro Objekt eine weiche Maske über `generateScaledMaskForImage` (Vision skaliert kantenbewusst), gespeichert als 8-Bit-Ebene in `SubjectSegmentation`.
- `MaskRenderer` hält die Erkennung des Fotos (`setSegmentation`, threadsicher). Solange sie fehlt, ist eine Motiv-Komponente leer (keine Wirkung). Union der gewählten Objekte per `CIMaximumCompositing`, auf die Fotofläche skaliert; Hintergrund = invertiert.
- **Wer erkennt:** Editor asynchron in `EditorSession+Subjects.prepareSegmentationIfNeeded()` (beim Bauen des Canvas-Bildes; `MaskEditingState.segmentationRevision` löst danach neu aus; Fehlschläge werden nicht automatisch wiederholt). Export und Thumbnails über `RenderPipeline.prepareMasks(for:source:context:) async` vor dem Rendern; der Export nutzt dafür **eine Pipeline pro Job**, damit keine Erkennung eines anderen Fotos verwendet wird. **Thumbnails (2026-12-09):** `ThumbnailRenderer` hält pro Thumbnail-`CGImage` einen `MaskRenderer` (LRU, 48 Einträge, das Bild bleibt im Eintrag referenziert). Vision läuft so einmal pro Bild statt bei jedem Render. Gemessen mit einer Objekt-Maske: Preset-Thumbnails 3,4 s → 0,4 s. Vorher belegten Filmstreifen, Bibliothekskacheln und Preset-Thumbnails nach jeder Änderung das Vision-Modell (`ModelGate`, eine Anfrage zur Zeit), und Masken im Editor erschienen spät. Das Masken-Panel startet beim Öffnen die Motiv-Erkennung vorab (`prewarmMaskDetection()`).
- Die Erkennung wird nicht gespeichert, sie läuft pro geöffnetem Foto neu. Ändert Apple das Modell mit einem System-Update, kann eine Motiv-Maske danach leicht anders aussehen.

**Objekt per Klick (Schema v12, macOS 27, 2026-11-25):**
- Das Rezept speichert `ObjectMask.prompts`: Klicks (normiert, Originalbild) mit `isExcluded`. Der erste nicht ausgeschlossene Klick ist der Startpunkt (`seed`), alle anderen verfeinern in Reihenfolge.
- `Masking.ObjectSegmenter` (Actor, `@available(macOS 27)`, einer pro Foto) hält das auf 2048 px skalierte Foto und den `ImageRequestHandler`; pro Klickfolge eine neue `GenerateIterativeSegmentationRequest(seedPoint:)` plus `addIncludedPoint`/`addExcludedPoint`, `qualityLevel = .accurate`. Vision-Punkte haben den Ursprung unten links. Erste Anfrage ca. 4 s (Modell laden), danach ca. 0,25 s. **Höchstens 13 Klicks pro Objekt** (Ein- und Ausschließen zusammen, gemessen auf macOS 27.2; mehr scheitern mit „Exceeded number of points“): `ObjectMask.maximumPrompts`, der Editor nimmt keinen weiteren Klick an, und `ObjectMask.detection` nutzt nur die ersten 13 (ältere Rezepte mit mehr Klicks bleiben unverändert ladbar). Scheitert eine Objekt-Maske, gilt das nur für sie, nicht für die übrigen des Fotos. **Das Modell ist prozessweit geteilt und hält ein Foto** (gemessen auf macOS 27.2): Nur eine Anfrage mit bloßem Startpunkt übergibt ein neues Foto; eine Anfrage mit mehreren Punkten rechnet sonst still auf dem zuvor bearbeiteten Foto (oder scheitert im frischen Prozess mit „Must setImage before getMask“). Deshalb laufen alle Anfragen aller `ObjectSegmenter` (Editor, Export, Thumbnails) über ein `ModelGate` nacheinander, und ein Segmenter übergibt sein Foto per Startpunkt-Anfrage, wenn das Modell zuletzt ein anderes hielt.
- **Modell:** `ObjectSegmenter.ensureModel()` ruft `downloadAssets()` einmal pro Prozess (ms, wenn vorhanden; ca. 20 s beim ersten Mal). `assetStatus` wird bewusst nicht ausgewertet: Es meldet unter macOS 27.2 nach erfolgreichem Download weiter `notReady`.
- `MaskRenderer` speichert Ergebnisse pro exakter Klickfolge (max. 24) und zusätzlich das letzte Ergebnis pro Startpunkt. Solange eine Verfeinerung rechnet, wird das vorige Ergebnis gezeigt (kein Flackern). Ohne Ergebnis ist die Maske leer.
- Editor: `EditorSession+Objects.prepareObjectMasksIfNeeded()` (beim Bauen des Canvas-Bildes, wie die Motiv-Erkennung; Revision über `segmentationRevision`). Export/Thumbnails: `prepareMasks` erzeugt einen eigenen `ObjectSegmenter`. Unter macOS 26 rendern Objekt-Masken leer.
- **Weichheit (Schema v14, 2026-11-28):** `ObjectMask.feather` 0…100 (Standard 0 = Vision-Kante). `MaskRenderer` zeichnet die berechnete Maske per Gauß weich (Sigma relativ zur langen Kante, bei 100 wie das weichste Lasso: `objectFeatherSigma`), auf GPU und ohne Vision. Berechnete Masken, `missingObjectMasks` und `runningObjectMasks`/`failedObjectMasks` verwenden `ObjectMask.detection` (die Klicks ohne Weichheit) als Schlüssel, damit der Regler die Erkennung nie neu startet.
- Modellverhalten (gemessen): Ein Punkt auf einem zweiten Gegenstand erweitert die Auswahl um ihn; ein ausgeschlossener Punkt mitten im Objekt kann die Maske stark verkleinern oder leeren (Rückgängig bzw. Punkt löschen hilft).

### 3.3 Presets

**Eigene Presets (2026-12-10):** `UserPreset` (EditModel) ist das Dateiformat `.fotopreset` (JSON, `formatVersion` 1, ISO-8601-Datum): Titel, gewählte Gruppen, alle Parameterwerte dieser Gruppen (auch neutrale, damit das Preset auf jedem Foto gleich aussieht) und bei „Kurven“ die vier Tonkurven. `preset` macht daraus ein normales `Preset` (Sammlung `.user`, ID `user.<UUID>`), das wie die mitgelieferten über `applying(_:intensity:catalog:)` angewendet, abgestuft und wieder entfernt wird. Der Katalog dafür ist immer `EditorSession.presetCatalog` (mitgelieferte + eigene), sonst erkennt `intactLook` ein eigenes Preset nicht. Ablage: `UserPresetLibrary` (EditorUI, `@MainActor`, `shared`), eine Datei pro Preset in `Application Support/FotoEditor/Presets`. Nicht gespeichert: Geometrie, Masken, gepickte HSL-Farbbereiche, Farbkurven.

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

**Umgesetzt (Schema v9, 2026-11-21):** Statt `includedGroups` + ganzem Rezept setzt ein `Preset` nur die Parameter, die es braucht: `values` (Zielwerte), `offsets` (relativ, für den Weißabgleich: „wärmer“ statt „diese Temperatur“) und optional `toneCurve` (RGB). Nicht genannte Parameter bleiben, mitgelieferte Presets setzen nie die Belichtung. `EditRecipe.look: LookReference?` merkt sich Preset-ID, Intensität und die Werte **vor** dem Preset (`baseValues`, `baseToneCurve`), damit die Intensität auch nach dem Wiederöffnen änderbar ist. Die Pipeline braucht dafür keine eigene Stufe, Stufe 9 „Look“ bleibt für LUTs. Regeln (`EditModel/Presets/EditRecipe+Presets.swift`, getestet): Ein neues Preset startet vom Zustand vor dem vorherigen, Presets stapeln sich also nicht. Hat der Nutzer danach Werte des Presets geändert, ist der Look „übernommen“ (`intactLook()` ist dann `nil`), der Intensitätsregler verschwindet und das nächste Preset startet vom geänderten Stand. Farbrad-Farbtöne interpolieren über den kürzeren Weg; ohne Sättigung springt der Farbton direkt. Eine Preset-Kurve wird zur Diagonale hin skaliert und ersetzt eine eigene RGB-Kurve. Live-Thumbnails: `EditorUI/Presets/PresetThumbnails` rendert die Vorschau einmal auf 280 px herunter und jedes Preset darauf über `ThumbnailRenderer`; neu gerendert wird nur, wenn sich die Bearbeitung ohne Preset ändert.

**Mitgelieferte Looks (2026-11-28, Schema v15):** 38 Presets in 7 Sammlungen (Natürlich, Film, Kinolook, Kreativ, Schwarzweiß, Warm, Kühl), abgestimmt an Porträt, Landschaft und Himmel. Ein Look entsteht ohne eigene Stufe aus Ton (RGB-Kurve, `fade`), Farbtrennung (**R/G/B-Kanalkurven**: z. B. Blau bei Schwarz angehoben = kühle Schatten, bei Weiß abgesenkt = warme Lichter), Palette (HSL, Color Grading) und Textur (Körnung, Vignette, Schärfe). Alles skaliert mit der Intensität. `Preset.curves` darf nur Tonkurven (`CurveChannel.toneChannels`) setzen; `LookReference.baseCurves` (Schlüssel `CurveChannel.rawValue`) merkt sich die Kurven davor. v15 migriert das alte `baseToneCurve` nach `baseCurves["rgb"]`.

**Intensität:** `apply(preset, intensity, to base) -> EditRecipe` interpoliert für jede enthaltene Gruppe linear zwischen `base` und `preset`. Bei LUTs wird über die Mischung mit dem LUT-Ergebnis interpoliert. Die Implementierung liegt in `EditModel` und ist vollständig unit-getestet.

### 3.4 Persistenz

- **Katalog** (`Library`): SwiftData-Modelle `PhotoAsset` (Bookmark, Dateiinfos, Bewertung, Datum, Kamera), `Album`, `UserPreset`. Das Rezept liegt als `Data` (JSON) im `PhotoAsset`.
- **Stand (2026-11-15):** `PhotoAsset` hat `id`, `bookmarkData`, `originalPath` (standardisiert, für Duplikat-Erkennung), `fileName`, `importDate`, `captureDate`, `isRAW`. `PhotoLibrary` (`@MainActor`, `@Observable`) hält den `ModelContainer` **selbst** (ein `ModelContext` referenziert seinen Container nur schwach; ohne eigene Referenz stürzt SwiftData ab). Scannen und Bookmarks erstellen läuft in `ImportWorker` außerhalb des MainActors. Bookmarks werden über das Protokoll `BookmarkCoding` erzeugt und aufgelöst (Tests mocken es); veraltete Bookmarks werden beim Auflösen erneuert. `ThumbnailCache` (actor, LRU im Speicher) dekodiert über `ImageSourceLoader.thumbnail(url:maxPixelSize:)`. Das Rezept liegt als optionales `recipeData` (JSON via `RecipeCoder`, `nil` = unbearbeitet) im `PhotoAsset`; Zugriff nur über `PhotoLibrary.recipe(for:)` / `saveRecipe(_:for:)`. Ein nicht lesbares Rezept (neuere Schema-Version) wirft einen Fehler und wird nie überschrieben. `ThumbnailCache` hält immer das **unbearbeitete** Thumbnail; `PhotoTile` rendert das Rezept per `ThumbnailRenderer` darauf (Task-ID enthält `recipeData`, daher nie veraltet).
- **Verfügbarkeit (2026-11-24):** `PhotoLibrary.refreshAvailability()` löst alle Bookmarks außerhalb des MainActors auf (`BookmarkCoding.isReachable`, mit `.withoutMounting`, es wird also nie ein Netzlaufwerk eingebunden) und setzt `availableIDs`. Die Bibliothek zeigt nur `availableAssets`; `assets` enthält weiter alle Einträge (Duplikat-Erkennung beim Import, Rezepte bleiben erhalten). Geprüft wird beim Start und bei `NSWorkspace` didMount/didUnmount/didRenameVolume (`AppModel`). Prüfungen laufen nacheinander; frisch importierte Fotos gelten sofort als verfügbar. Bis zur ersten Prüfung ist `availableIDs == nil`, und die Bibliothek zeigt weder Grid noch Leerzustand.
- **Sidecar** (P1): optional zusätzlich `<Dateiname>.fotoedit` (JSON) neben dem Original, damit Bearbeitungen portabel bleiben.
- **Speichern:** debounced 500 ms nach der letzten Änderung und sofort beim Verlassen des Editors bzw. Beenden der App. Umgesetzt in `AppModel` (`EditorSession.onRecipeChange` → debounced Save; `closePhoto()`, Öffnen eines anderen Fotos und `willTerminate` speichern sofort). `EditorSession.close()` entfernt die Undo-Schritte der Sitzung.
- **Sandbox:** App Sandbox aktiv. Dateizugriff über `user-selected.read-write` und Security-Scoped Bookmarks. Der Zugriff wird über `withSecurityScopedAccess(url) { … }` gekapselt, damit nie ein `stopAccessing` vergessen wird.

## 4. Render-Pipeline

### 4.1 Reihenfolge (fest)

```
 1. Source         Decode + EXIF-Orientierung
                   RAW: CIRAWFilter (WB, Belichtung, RAW-Rauschreduzierung, Schärfe werden hier gesetzt)
                   Andere: CIImage(contentsOf:) bzw. CGImageSource
 2. Geometry       Begradigen, Rotation 90°, Spiegeln, Perspektive, Crop
                   (Stand M3: nur Crop. Ergebnis wird auf ganze Pixel gerundet und in den
                   Ursprung verschoben. Das Crop-Werkzeug rendert mit includeCrop: false und
                   zeigt den Rahmen als Overlay über dem ganzen Bild.)
 3. WhiteBalance   nur Nicht-RAW (bei RAW in Stufe 1)
 4. Light          Belichtung → Weiß/Schwarz → Lichter/Tiefen → Kontrast → Brillanz
 5. Presence       Dunst entfernen, Klarheit, Struktur
 6. Color          Dynamik, Sättigung, HSL
 7. Curves         RGB-Kurve, dann R/G/B, dann Farbkurven (Farbton/Farbton, Farbton/Sättigung,
                   Farbton/Luminanz, Luminanz/Sättigung)
 8. ColorGrading   Farbräder
 9. Look           Preset-LUT mit Intensität
10. Local          Masken in Reihenfolge: jede Maske rendert ihre lokalen Anpassungen und blendet per CIBlendWithMask
11. Detail         Rauschreduzierung (Nicht-RAW), Schärfen
12. Effects        Vignette (bezogen auf den Crop), Fade, Körnung (auflösungsunabhängig skaliert)
13. Output         Konvertierung in Ziel-Farbraum, Größe, Bittiefe
```

- Jede Stufe ist ein Typ, der `RenderStage` implementiert: `func apply(to image: CIImage, recipe: EditRecipe, context: StageContext) -> CIImage`. Ist eine Stufe neutral, gibt sie das Eingabebild unverändert zurück.
- Stufen sind **pure Funktionen** des Rezepts und des Eingabebilds. Seiteneffekte und Caches leben im `StageContext`.
- Wo Core-Image-Filter reichen, werden sie verwendet (`CIExposureAdjust`, `CIHighlightShadowAdjust`, `CITemperatureAndTint`, `CIColorCurves`, `CIColorCubeWithColorSpace`, `CINoiseReduction`, `CISharpenLuminance`, `CIVignetteEffect`, `CIBlendWithMask` …). Eigene **Metal-CIKernel** (`[[stitchable]]`, Quelltext in `RenderEngine/Shaders/`, zur Laufzeit kompiliert, ADR-008) gibt es dort, wo Qualität oder Kontrolle nicht reicht, z. B. für Ton (`fotoTone`), Dynamik/Sättigung (`fotoColor`), HSL-Bänder, Color Grading, Weiß/Schwarz-Punkte, Brillanz, Körnung und Dunst.

### 4.2 Vorschau vs. Export

| | Vorschau | Export |
|---|---|---|
| Auflösung | Canvas-Größe × Backing Scale, bei Zoom nur der sichtbare Ausschnitt in voller Auflösung | volle Auflösung |
| RAW | `CIRAWFilter.scaleFactor` passend zur Vorschaugröße, Draft Mode während des Slider-Drags | volle Qualität |
| Ziel | `MTKView` (`rgba16Float`, EDR-fähig) über `CIRenderDestination` | `CIContext.writeJPEGRepresentation/...` bzw. `CGImageDestination` |
| Kontext | ein langlebiger `CIContext` pro Metal-Device, wird geteilt | eigener `CIContext` mit `cacheIntermediates = false` |

Geometrie-Spatialfilter wie Schärfen, Körnung und Klarheit werden **auflösungsunabhängig** parametriert. Radien werden relativ zur Bildgröße berechnet, damit Vorschau und Export gleich aussehen.

**Umsetzung Stufe 11/12 (Schema v10, 2026-11-24):** `RenderPipeline.apply(_:to:includeCrop:renderScale:)` führt nach der Stufenliste `DetailStage` und `EffectsStage` aus (`RenderEngine/DetailEffectsStages.swift`). `renderScale` = Quellpixel pro Originalpixel: der Editor übergibt Vorschaubreite ÷ `originalPixelSize.width`, der Export 1 (er rendert in voller Auflösung und skaliert erst danach), Preset-Thumbnails ihre Größe. Radien in `ParameterMapping+DetailEffects` sind in Originalpixeln angegeben und werden damit skaliert. Reihenfolge: Luminanzrauschen (`CINoiseReduction`), Farbrauschen (Farbe aus einer weichgezeichneten Kopie, Luminanz aus dem Original, Kernel `fotoChromaMerge`), Schärfen (`CISharpenLuminance` plus Kernel `fotoSharpenMask`, der die Schärfung nur dort behält, wo sie die Luminanz relativ deutlich ändert = Kanten). Vignette: Kernel `fotoVignette` über dem fertigen, zugeschnittenen Bild (Superellipse von rechteckig bis kreisrund, negativ dunkelt multiplikativ ab, positiv hellt Richtung Weiß auf, HDR-Werte > 1 bleiben). Alle drei Kernel halten die Alpha-Regel ein. **Fade und Körnung (Schema v15, 2026-11-28):** Reihenfolge in Stufe 12: Fade → Vignette → Körnung (Korn liegt „im Abzug“ obenauf). Beide Kernel (`Shaders/Effects.metal`) arbeiten perzeptuell (Gamma 2,2). `fotoFade` hebt Schwarz an (Stärke ∝ (1−p)³) und senkt Weiß leicht (∝ p⁴). `fotoGrain`: monochromes, mittelwertfreies Rauschen aus zwei Lagen `CIRandomGenerator` (fein + grob, Anteil über Rauheit), auf Kornzellen vergrößert und weichgezeichnet. Das ist deterministisch, flackert also nicht, ist am Bildursprung verankert und in den Mitteltönen am stärksten. Abweichung von §4.2: Die Korngröße ist **relativ zur langen Bildkante** (0,03–0,25 %) statt in Originalpixeln, damit Vorschau, Thumbnails und Export gleich aussehen. Körner unter 1 px werden entsprechend schwächer (Mittelung). Abweichung: Bei RAW laufen Schärfen und Rauschreduzierung vorerst ebenfalls über Core Image statt über `CIRAWFilter`, weil das bei jedem Reglerzug neu dekodieren würde.

### 4.3 Farbmanagement

- **Working Space:** `extendedLinearSRGB`, Format `RGBAh` (Half Float), gesetzt über `CIContextOption.workingColorSpace` und `.workingFormat`.
- Eingangsprofile (ICC) werden von ImageIO und Core Image respektiert. RAWs liefern `CIRAWFilter` linear.
- **Display:** `MTKView` mit dem Farbraum des Fensters bzw. Bildschirms (Display P3) und `wantsExtendedDynamicRangeContent` für HDR (P2).
- **Export:** sRGB (Standard), Display P3, Adobe RGB, ProPhoto RGB. Das ICC-Profil wird immer eingebettet.
- **Alpha in eigenen Kerneln:** Core Image übergibt vormultiplizierte Farben. Jeder Farb-Kernel rechnet sie mit `coreimage::unpremultiply` heraus, bearbeitet die eigentliche Farbe und gibt `coreimage::premultiply(...)` zurück; vollständig transparente Pixel bleiben (0, 0, 0, 0). Sonst färben Regler wie Schwarzwerte leere Bereiche (Ecken eines begradigten Fotos, transparente PNGs) ein. Abgesichert durch `TransparencyTests`.
- Kurven, HSL und Color Grading arbeiten **perzeptuell**. Der Kernel konvertiert intern nach Bedarf in Gamma-Raum oder einen geeigneten Farbraum (z. B. OKLab/OKLCh für HSL). Die Entscheidung je Kernel wird im Code-Kommentar begründet.

### 4.3a Verhalten der Licht- und Farbregler (verbindlich, durch `RenderEngineTests` abgesichert)

Jeder Regler ändert nur das, was sein Name sagt, wie in gängigen Editoren (Lightroom, Darkroom, Fotos):

| Regler | Umsetzung | Garantie |
|---|---|---|
| Belichtung | `CIExposureAdjust`, linear ×2^EV | einziger Regler für die Gesamthelligkeit |
| Kontrast | `fotoTone`, S-Kurve (Gamma 2.2) mit Pivot auf Mittelgrau (18 %), farbtonerhaltend auf Max/Min-Kanal angewendet (DNG-RGB-Tone) | Schwarz, Weiß und Mittelgrau bleiben fix; Helligkeit satter Farben bleibt |
| Tiefen / Lichter | `fotoTone`, Bumps nur unterhalb bzw. oberhalb von Mittelgrau; Auswahl nach wahrgenommener Helligkeit (OKLab L) | Mittelgrau ±7 %, jeweils andere Tonhälfte unverändert; Schwarz/Weiß fix |
| Schwarz / Weiß | `fotoTone`, endgewichtete Verschiebung von Schwarz- bzw. Weißpunkt | Mittelgrau ±7 % |
| Temperatur / Tönung | `CITemperatureAndTint` | Luminanz eines Graus ±5 % |
| Weißabgleich-Pipette / Auto | `WhiteBalanceSolver` (RenderEngine, außerhalb des MainActors). Misst die Farbe, die in die Weißabgleich-Stufe hineingeht (`RenderPipeline.whiteBalanceInput`): Pipette = Mittel über 9×9 Vorschau-Pixel; Auto = Grauwelt-Mittel über das auf 96 px verkleinerte Foto ohne leere, abgeschnittene (≥ 0,98) und sehr dunkle Pixel, stark farbige Pixel zählen weniger (Gewicht 1/(1+(C/0,06)²)). Temperatur und Tönung findet ein Newton-Verfahren, das Farbfelder durch die **echte** `WhiteBalanceStage` rendert, bis ln(R/G) und ln(B/G) ≈ 0 sind. Presets „Wie Aufnahme“ (0/0) und „Automatisch“ für alle Formate; Lichtquellen (Tageslicht 5500 K, Bewölkt 6500, Schatten 7500, Kunstlicht 2850, Leuchtstoff 3800, Blitz 5500) nur für RAW. Kelvin bei RAW ist nur Anzeige: K = Aufnahme-K (`DecodedImage.asShotTemperature`, aus `CIRAWFilter.neutralTemperature`) × 2^(Temperatur/100), `ParameterMapping.Kelvin`. Das Rezept bleibt relativ, kein Schema-Wechsel | Gepickter Punkt bzw. Grau-Mittel wird neutral (Abweichung R/G, B/G < 1 % im Test); Ergebnis unabhängig vom aktuellen Weißabgleich und späteren Reglern |
| Sättigung / Dynamik | `fotoColor`, Chroma-Skalierung in OKLab, Erhöhung auf den Gamut der Eingabe begrenzt; Dynamik gewichtet nach Sättigung und schützt Hauttöne | wahrgenommene Helligkeit und Farbton bleiben, keine negativen Kanäle |
| HSL (8 Bänder) | `fotoHSL` in Stufe 6 nach Dynamik/Sättigung. OKLCh; Bandmitten = OKLab-Farbtöne der sRGB-Referenzfarben (Rot 29°, Orange 53°, Gelb 110°, Grün 142°, Aqua 195°, Blau 264°, Lila 294°, Magenta 328°), Kosinus-Gewichte zwischen den zwei Nachbarbändern (Summe 1). Farbton ±30°, Sättigung = Chroma ×(1+s), Luminanz als Bogen L + 0,6·l·L(1−L) | Graustufen unverändert, keine Kanten zwischen Bändern, Hauttöne liegen im Orange-Band, im Gamut |
| HSL-Farbbereiche (Pipette) | Ebenfalls in `fotoHSL`, bis zu 4 Slots, additiv zu den Bändern. Die Pipette misst die Farbe, die in die HSL-Stufe hineingeht (`RenderPipeline.hslInput`, `ColorSampler`, Mittel über 5×5 Vorschau-Pixel, außerhalb des MainActors). Bereich = weiches Ellipsoid in OKLCh um die Farbe: Halbbreiten Farbton 0,45 rad, Chroma 0,6·C (min. 0,04), Helligkeit 0,3; der Regler „Bereich“ skaliert sie exponentiell ×¼…×4. Gewicht 1 − smoothstep(0, 1, d). Bei grauer Pipettenfarbe (C < 0,02) zählt der Farbton nicht. Mapping in `ParameterMapping.colorRange` | Gewählte Farbe bekommt die volle Wirkung, entfernte Farben keine, weicher Übergang, Farbton-Wraparound bei 0°, im Gamut |
| Color Grading | `fotoColorGrading` in Stufe 8. OKLab; Bereichsgewichte nach L (Trennung um Mittelgrau, Balance verschiebt sie, Überblendung verbreitert die Übergänge; Summe der drei Gewichte = 1). Farbversatz ∝ √L (max. 0,25 OKLab-Chroma bei L = 1 → Mittelgrau ≈ 0,19, tiefe Schatten ≈ 0,14), Rad-Farbton (HSV-Winkel wie auf dem Rad) → OKLab-Richtung in `ParameterMapping.grading` | Schwarz/Weiß bleiben, Helligkeit eines Graus bleibt, monoton, im Gamut |
| HSL-Varianz (Schema v18, 2026-12-12) | `fotoHSLVariance` in Stufe 6 direkt nach `fotoHSL` (eigener allgemeiner Kernel, nur wenn eine Varianz ≠ 0 ist). Vergleicht jeden Pixel in OKLab mit seiner Umgebung (Gauß-Unschärfe, σ = 0,8 % der langen Bildkante, also in Vorschau, Thumbnails und Export gleich) und skaliert die Abweichung: a/b mit 1 + v, Helligkeit mit 1 + v/2 (v = −1…+1). Die Teilnahme richtet sich nach dem Farbton des Pixels (gleiche Bänder und Gewichte wie `fotoHSL`) plus gepickte Farben. Kantenschutz: Ist die Umgebung deutlich eine andere Farbe (OKLab-Abstand 0,03 → 0,07), blendet der Effekt aus, so entstehen keine Farbsäume. −100 nimmt die Farbe auf ihr lokales Mittel (gleichmäßig, z. B. fleckige Haut), +100 verdoppelt die lokalen Unterschiede | Andere Farben und Kanten unverändert, 0 = Identität, im Gamut (`HSLVarianceTests`) |
| Kurven | `fotoCurves` in Stufe 7 (allgemeiner Kernel mit Lookup-Bild 1024×2 aus `ParameterMapping.curves`, Zeile 0 Ton, Zeile 1 Farbe). Interpolation monoton kubisch (Fritsch–Carlson, `CurveSpline`), Hue-Kurven periodisch. Tonkurven auf sRGB-kodierten Werten, außerhalb 0…1 linear fortgesetzt; RGB-Kurve vor R/G/B. Farbkurven in OKLCh: Farbton ±60°, Chroma ×0…×2, Luminanz wie HSL; hue-basierte Änderungen blenden zu Grau hin aus | Neutrale Punkte = Identität, Grau bleibt bei Farbkurven grau, HDR-Werte werden nicht abgeschnitten, im Gamut |

Alle Tonregler sind bei ±100 streng monoton (keine Tonwertumkehr). Wer Stärken oder Kurvenformen ändert, muss diese Tests grün halten.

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
- **Umsetzung Vorschau-Quelle (2026-12-10):** `RenderService.previewSource` **entwickelt** die Vorschau einmal abseits des MainActors: RAW (und jede andere lazy dekodierte Quelle, `image.cgImage == nil`) wird zu einer Half-Float-Bitmap im Arbeitsfarbraum gerendert (Signpost `decode.develop`). Grund: `MTKView.draw` läuft auf dem Main-Thread, und `CIRAWFilter` bereitet beim ersten `startTask` die RAW-Entwicklung auf der CPU vor. Gemessen mit einer 24-MP-NEF: 320 ms blockierter Main-Thread mitten in der Öffnen-Animation; mit entwickelter Quelle 6 ms. Der Cache hält drei Vorschauen (LRU). Gleichzeitige Anfragen für dasselbe Foto teilen sich eine Dekodierung. `AppModel` hält **einen** `RenderService` für alle Sitzungen und lädt nach dem Öffnen das vorherige und das nächste Foto der Filmstreifen-Reihenfolge vor (`prefetch`, Priorität `.utility`, erst nachdem das offene Foto dekodiert ist). Blättern zeigt sie dann sofort.
- **Coalescing:** Während eines Drags wird nur das jeweils neueste Rezept gerendert. Veraltete Anfragen werden verworfen, nicht abgearbeitet.
- **Draft Mode:** Während der Interaktion ist die Vorschau reduziert (RAW-Draft, teure Stufen wie Rauschreduzierung vereinfacht). 150 ms nach Ende der Interaktion folgt ein Rendering in voller Qualität.
- Der Aufbau des `CIImage`-Graphen ist billig, gerechnet wird beim Zeichnen. Teure Vorberechnungen (Vision-Masken, Dunst-Schätzung, LUT-Laden) laufen asynchron und werden gecacht.
- Export und Stapel-Export laufen in eigenen `Task`s mit Fortschritt (`AsyncStream`) und sind abbrechbar.

### 4.5 Histogramm

**Umsetzung (2026-12-08):** `Histogram.compute(of:context:)` (RenderEngine) rendert das Bild auf ≤ 512 px verkleinert (nur lineare Abtastung, weil Lanczos an Kanten überschwingt und Clipping vortäuschen würde) als RGBA8 in **sRGB** und zählt auf der CPU 256 Bins je Kanal plus Rec.-709-Luma. Transparente Pixel (Ecken beim Begradigen) zählen nicht. Abweichung vom ursprünglichen Plan: kein `CIAreaHistogram`, weil die exakte Clipping-Zählung so einfacher und genauer ist. Das kostet bei 512 px etwa 1 ms CPU.

- **Clipping-Regel** (Histogramm-Dreiecke und Canvas-Overlay `J` identisch): Lichter = mindestens ein Kanal bei 255, Tiefen = alle Kanäle bei 0. Ein einzelner Kanal bei 0 zählt bewusst nicht, sonst wäre jede satte Farbe „Tiefen-Clipping“. Die Dreiecke leuchten ab 0,05 % der Pixel (`Histogram.clippingIndicatorThreshold`).
- **Eingabe:** `EditorSession.updateHistogram()` (EditorUI) wendet das Rezept auf eine einmal pro Quelle verkleinerte Kopie der Quelle an (`renderScale` entsprechend), also nicht auf das Canvas-Bild. Das ist billig und enthält weder Masken-Overlay noch Hover-Hervorhebung. Beim Halten von `\` zeigt es das Original.
- **Drosselung:** Läuft eine Berechnung, markieren weitere Aufrufe sie nur als veraltet. Danach wird der neueste Stand berechnet, höchstens 15-mal pro Sekunde. Ausgelöst wird es vom Inspector über `onChange(of: histogramInput)` (Quelle, Rezept, Original-Ansicht, Vision-Revision).
- **Canvas-Overlay:** `ClippingOverlay` (Kernel `fotoClipping`, `Shaders/Clipping.metal`) färbt in `displayImage` vor dem Masken-Overlay. `showsClipping` ist Teil des `DisplayImageKey`. Es dient nur der Anzeige und ist nie Teil von Pipeline oder Export.
- Die Kurven-Seite zeigt dasselbe Histogramm hinter den Tonkurven (RGB → Luminanz, R/G/B → Kanal).

## 5. Datei-Ein- und Ausgabe (`MediaIO`)

- **Formaterkennung** (`SupportedFormats.contentType(of:)`): Der Typ wird aus dem Dateiinhalt ermittelt (`CGImageSourceGetType`, Endung nur als Hinweis). Dateien mit falscher oder fehlender Endung funktionieren so trotzdem. Sagt die Endung „RAW“ und der Header nur „TIFF“ (CR2, NEF, ARW und DNG sind TIFF-Container), gewinnt der RAW-Typ.
- `ImageSourceLoader.decode(url:maxPixelSize:)`: RAW → `CIRAWFilter`, sonst `CGImageSource`. Liefert `DecodedImage` (oriented `CIImage`, Originalgröße, `contentType`, `isRAW`). Dekodiert wird immer das **Primärbild** (`CGImageSourceGetPrimaryImageIndex`), wichtig bei HEIC mit mehreren Bildern und bei GIF. Bei voller Auflösung bleibt die Bittiefe der Quelle erhalten (16-Bit-PNG/TIFF, 10-Bit-HEIC).
- **Schnelle erste Anzeige:** `ImageSourceLoader.embeddedPreview(url:maxPixelSize:)` liefert das eingebettete JPEG-Preview oder Thumbnail (`kCGImageSourceCreateThumbnailFromImageIfAbsent`). Es wird angezeigt, bis das volle Decoding fertig ist. **Stand 2026-12-10:** nicht im Editor verwendet. Gemessen mit einer NEF der D3200 ist sie mit 0,24–2,9 s **langsamer** als die entwickelte RAW-Vorschau (0,4 s), weil ihr eingebettetes JPEG volle Größe hat. Während des Ladens zeigt stattdessen die Öffnen-Animation das Bibliotheks-Thumbnail.
- **Fehler** (`ImageLoadingError`): `unsupportedFormat` (kein Bild), `unreadable` (Bildendung, aber beschädigt) und `unsupportedCamera` (RAW, das `CIRAWFilter` nicht kennt; die Meldung nennt die Kamera aus den EXIF-Daten).
- `ImageMetadata.read(from:)`: liest Header-Infos **ohne Pixel-Decoding**, nämlich orientierte Größe, Orientierung, Bittiefe, Alpha, ICC-Profilname, Kamera, Objektiv und Aufnahmedatum (`DateTimeOriginal` + `OffsetTimeOriginal`). Gedacht für den Bibliotheks-Import und das Info-Panel.
- `ImportScanner.scan(_:)`: expandiert eine Auswahl aus Dateien und Ordnern zur Liste importierbarer Bilder. Ordner werden rekursiv durchsucht, versteckte Dateien und Paketinhalte (z. B. `.photoslibrary`) übersprungen und Symlinks in Ordnern nicht verfolgt. Ergebnisse werden dedupliziert und nach Pfad sortiert (zahlenbewusst). In Ordnern wird nur nach Typ der Endung gefiltert, damit es schnell bleibt; explizit gewählte Dateien werden per Inhalt erkannt. Nicht importierbare, explizit gewählte Dateien landen in `skipped`. Der Scan ist abbrechbar und läuft nie auf dem MainActor. Security-Scoped-Zugriff hält der Aufrufer (`Library`).
- `SupportedFormats`: ermittelt Import- und Exportformate zur Laufzeit und stellt sie für Open-Panel und Export-Dialog bereit. Importtypen sind alle ImageIO-Lesetypen, die `public.image` entsprechen, plus `public.camera-raw-image`.
- **Export** (`MediaIO/Export/` + `RenderEngine/ExportService`):
  - `ExportFormat.available`: bekannte Formate (JPEG, HEIC, AVIF, JPEG XL, WebP, PNG, TIFF), gefiltert nach `CGImageDestinationCopyTypeIdentifiers()` **und** einer echten Probe-Kodierung. Die Probe ermittelt auch `maximumQuality`: AVIF akzeptiert auf macOS 26 genau 1,0 nicht, 0,9999 aber schon.
  - `ExportSettings` (formatunabhängig: Qualität, Bittiefe, Farbraum, Größe, Metadaten) werden pro Format zu `ResolvedExportOptions` aufgelöst. „Wie Original“ heißt: 16 Bit für RAW und 16-Bit-Quellen (HEIC/AVIF speichern daraus 10 Bit, JPEG/WebP nur 8 Bit), das eingebettete ICC-Profil der Quelle (RAW → Display P3; Grau, linear oder HDR → sRGB).
  - `ExportService` dekodiert das Original **einmal** in voller Auflösung, wendet die Pipeline an und kodiert dasselbe Bild für jedes gewählte Format. Alle Formate haben dadurch dieselbe Auflösung, dieselben Farben und dieselben Bearbeitungen.
  - `ImageEncoder` rendert in ein 8- oder 16-Bit-Bitmap im Zielfarbraum (ohne Alpha bei deckenden Bildern), schreibt in eine temporäre Datei und verschiebt sie per `moveItem`. Das überschreibt nie, also auch nie das Original. `ExportNaming` vergibt Finder-artige Namen („IMG 2.jpeg“).
  - `ExportMetadata` übernimmt nur TIFF, EXIF, EXIF-Aux, GPS und IPTC, setzt die Orientierung auf 1 und entfernt bei „Standort entfernen“ GPS sowie die IPTC-Ortsfelder.

## 6. UI-Architektur

- **State:** `@Observable`-Modelle, `@MainActor`. Pro geöffnetem Foto ein `EditorSession`-Objekt, das Rezept, Undo-Stack, ausgewähltes Werkzeug, Zoom und Maskenauswahl hält.
- **Views sind dumm:** Sie lesen aus der Session und senden Intents wie `session.set(\.light.exposure, to: 0.3)` oder `session.beginInteraction()` / `session.endInteraction()`.
- **Undo:** `EditorSession` registriert Änderungen beim `UndoManager` des Fensters. Ein Slider-Drag (begin bis end) wird zu einem Undo-Schritt zusammengefasst, beschriftet mit dem Parameternamen („Belichtung ändern“).
- **Canvas:** `NSViewRepresentable` um eine `MTKView`-Unterklasse. Gesten (Zoom, Pan, Masken-Malen, Crop-Handles) liegen in einem SwiftUI-Overlay über dem Canvas und arbeiten in normierten Bildkoordinaten über `CanvasCoordinateSpace`.
- **Begradigen:** `geometry.straighten` (Grad, positiv = im Uhrzeigersinn). Das Foto dreht sich in einem Rahmen von der Größe des Originals um dessen Mitte; `geometry.crop` ist ein Rechteck **in diesem Rahmen** (bei 0° = Original, daher bleiben alte Zuschnitte gültig). `GeometryStage` dreht (`RenderPipeline.straightenTransform`) und schneidet dann zu. Beim Zuschneiden wird die Quelle vorher `clampedToExtent()`, damit gerundete Randpixel nie transparent sind. `StraightenGeometry` sorgt dafür, dass der Rahmen immer ganz auf dem gedrehten Foto liegt: `fitted` verkleinert um die eigene Mitte (Seitenverhältnis bleibt), `limited` stoppt Ziehen/Skalieren am Rand. Die Session merkt sich den Rahmen von vor dem Drehen (`cropBeforeStraighten`), damit er beim Zurückdrehen wieder wächst. Masken bleiben in Koordinaten des **ungedrehten** Fotos und werden in `LocalStage`/`maskImage` mit derselben Transformation gedreht.
- **Drehen 90°, Spiegeln, Perspektive (Schema v17, 2026-12-10):** Reihenfolge in Stufe 2: (1) Vierteldrehungen im Uhrzeigersinn, dann Spiegeln, (2) Perspektive, (3) Begradigen, (4) Crop. Nach (1) heißt das Bild **Rahmen**; bei ungerader Drehzahl sind Breite und Höhe vertauscht (`GeometryAdjustments.frameSize`). Begradigen und `crop` beziehen sich auf diesen Rahmen, die Crop-Mathematik der Session rechnet in `cropImageSize` = Rahmengröße. Die Perspektive **verbreitert nur Kanten** (vertikal > 0: obere Kante, < 0: untere; horizontal > 0: rechte Kante höher, < 0: linke), bis 50 % bei ±100 (`ParameterMapping.perspectiveCorners`). Das korrigierte Bild deckt deshalb immer den ganzen Rahmen ab: keine leeren Ecken, kein automatischer Zuschnitt nötig. **Eine Quelle der Wahrheit für die Geometrie:** `EditModel/GeometryMapping` (Punkte Foto ↔ Rahmen, Homografie aus den vier Ecken) und `RenderPipeline.framed` (dieselben Schritte als Core-Image-Transformationen, Perspektive über `CIPerspectiveTransform` mit denselben Ecken). `OrientationRenderTests` prüft pixelgenau, dass beide übereinstimmen, auch für Masken. `CanvasMapping` (Masken-Handles, Pinsel, Lasso, Objekt-Klicks) nutzt `GeometryMapping`; Richtungen (Radialverlauf, Verschieben) über `frameVector`/`photoVector` ohne Perspektive. „Drehen/Spiegeln“ aus Sicht des Nutzers (`GeometryAdjustments.rotated(clockwise:)`, `flippedHorizontally()`, `flippedVertically()`) dreht die ganze Ansicht mit Crop, Begradigen und Perspektive; hinter einem Spiegel zählt eine Drehung rückwärts, beide Spiegel werden zu einer halben Drehung. Getestet über `GeometryOrientationTests.rotatingTurnsTheWholeView`.
- **Zoom & Pan:** `EditorSession.viewport` (`CanvasViewport`: Vergrößerung relativ zu „Einpassen“ + Bildpunkt in der Canvas-Mitte) ist Ansichtszustand, kein Teil des Rezepts und nicht undo-fähig. **Alle** Ebenen über dem Foto rechnen über `CanvasViewport.displayedRect(contentSize:viewSize:)`: das Zeichnen in `CanvasMTKView`, `CanvasMapping` (Masken, Lasso) und die HSL-Pipette. Wer eine neue Canvas-Ebene baut, muss diese Funktion verwenden, sonst liegt sie beim Zoomen daneben. Pinch, `⌘`-Scrollen, Scrollen und Leertaste + Ziehen fängt `CanvasEventMonitor` (lokaler `NSEvent`-Monitor) ab, damit es vor den SwiftUI-Ebenen greift; bei gedrückter Maustaste werden Scrollen und Pinch ignoriert (laufender Pinselstrich/Lasso). Im Zuschneiden-Werkzeug ist Zoom aus, der Viewport wird beim Betreten auf „Einpassen“ gesetzt. Prozentangaben beziehen sich auf die Pixel des Originals (100 % = ein Fotopixel pro Bildschirmpixel), Maximum 800 %. Zoom und Pan bauen den Render-Graphen nicht neu: `EditorSession.displayImage` liefert dasselbe `CIImage`, solange Rezept, Werkzeug (Crop ja/nein), Original-Ansicht und Masken-Overlay gleich sind (`DisplayImageKey`). Der Cache von `insertingIntermediate(cache: true)` greift nur, wenn derselbe Ausschnitt erneut gezeichnet wird. Jeder Zoom- oder Pan-Schritt fragt aber einen anderen Ausschnitt an und rechnete deshalb die ganze Bearbeitung neu (gemessen 12–45 ms pro Frame). Darum rendert `CanvasMTKView` das Bild beim ersten Zoom/Pan-Frame einmal komplett in eine Textur (`CanvasSnapshot`, Arbeitsfarbraum, Half Float), und die folgenden Frames skalieren nur diese (~1 ms). Ein neues Bild, etwa durch eine Slider-Bewegung, verwirft den Schnappschuss. Bearbeiten bei festem Zoom rendert also weiter nur den sichtbaren Ausschnitt. Wer `displayImage` um eine Eingabe außerhalb des Rezepts erweitert, muss sie in den Schlüssel aufnehmen.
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

# Design-Guidelines — FotoEditor

Ziel: Die App soll sich anfühlen wie eine Apple-App aus der Fotos-Familie, mit der Reduktion und Direktheit von Darkroom. Im Zweifel gelten die [Apple Human Interface Guidelines](https://developer.apple.com/design/human-interface-guidelines) für macOS.

## 1. Grundsätze

1. **Foto zuerst.** Die Bedienoberfläche ist dunkel, neutralgrau und farblos. Farbe in der UI gibt es nur, wo sie Bedeutung trägt: Akzent für aktiven Zustand, HSL-Bänder, Farbräder, Clipping-Warnungen.
2. **Ruhe.** Wenige Linien, keine Rahmen um alles, großzügige Abstände. Gruppierung entsteht durch Abstand und Überschriften, nicht durch Boxen.
3. **Direktheit.** Jede Anpassung ist höchstens zwei Klicks entfernt: Tab wählen, Slider ziehen.
4. **Vorhersehbarkeit.** Gleiche Komponenten verhalten sich überall gleich. Alle Slider haben dieselben Gesten und Shortcuts.
5. **Nativ statt nachgebaut.** Systemkomponenten (Menüs, Popover, Sheets, Toolbar, Kontextmenüs, Open/Save-Panel, Share-Sheet) haben Vorrang vor Eigenbauten. Eigene Komponenten nur, wo das System nichts bietet (Slider-Stil, Farbräder, Kurven-Editor).

## 2. Fensterlayout

### 2.1 Editor

```
┌────────────────────────────────────────────────────────────────────────────┐
│ ● ● ●  ‹ Bibliothek  IMG_2041.CR3                   ↶ ↷  ◐  ▤  ( Exportieren ) │ ← Toolbar (Glass)
│                      Canon EOS R5 · 35 mm · ƒ/2.8 · 1/250 s · ISO 200             │   Untertitel
├──────────────────────────────────────────────────────┬─────────────────────┤
│ (Vorher)              ┃              (Nachher)       │ ▁▃▅▇▅▃▁  Histogramm │ ← oben
│                       ┃                              ├─────────────────────┤
│                       ┃                              │ ◎  ⌗  ☀  💧 … ◌    │ ← ToolTabBar (Icon + Name)
│                      (⇆)  Vorher/Nachher-Linie       ├─────────────────────┤
│                       ┃                              │ Licht [3]  Zurücks. │ ← Werkzeug-Kopf
│        C A N V A S    ┃                              │ Helligkeit, Kontr…  │
│                       ┃                              │ • Belichtung  +0.35 │
│                       ┃                              │ ─────────●───────   │
│                       ┃                              │ …                   │
│                 [ − Einpassen + ]                    │ 💡 Doppelklick …    │
├──────────────────────────────────────────────────────┤                     │
│ ‹  ▢ ▢ ▣ ▢ ▢ ▢ ▢      3 von 18  ›    Filmstreifen    │                     │
└──────────────────────────────────────────────────────┴─────────────────────┘
```

- **Inspector** rechts mit fester Breite von 340 pt (`Size.inspectorWidth`), einklappbar (`⌥⌘I`). Bei eingeklapptem Inspector bekommt das Canvas die volle Breite.
- **Histogramm** ganz oben im Inspector, einklappbar, dort, wo der Blick beim Regeln ohnehin ist. Es bleibt sichtbar, während das Panel scrollt.
- **ToolTabBar** darunter: Icon **mit Namen darunter**, fünf pro Zeile (zehn Werkzeuge = zwei Zeilen), kein Scrollen. Tooltip zeigt Name und Shortcut („Licht – 3“).
- **Werkzeug-Kopf** (`ToolHeader`) oben im scrollenden Panel: Name groß (`Font.toolHeaderTitle`, 20 pt), daneben das Kürzel als Badge, rechts „Zurücksetzen“ (bei Presets „Preset entfernen“, bei Masken „Alle Masken entfernen“). Keine Beschreibung darunter (Entscheidung 2026-12-12); `EditorTool.summary` dient nur noch als VoiceOver-Hinweis der Tabs. Er ersetzt den Versalien-Titel, mit dem die Panels früher begannen; Panels beginnen direkt mit ihrem Inhalt, Unterabschnitte behalten ihren `SectionHeader`.
- **Vorher/Nachher-Split** (Toolbar-Schalter, `Y`): links der Linie das Foto nur mit Zuschnitt, Drehung und Perspektive, rechts mit allen Bearbeitungen. Die weiße Linie mit rundem Griff (⇆) lässt sich ziehen (Zeigerstil `columnResize`, VoiceOver und Pfeiltasten in 5-%-Schritten); Labels „Vorher“/„Nachher“ als Glas-Kapseln in den oberen Ecken. Nur der Griffbereich nimmt Klicks an, sonst wird weiter verschoben/gezoomt. Beim Zuschneiden aus. `\` halten zeigt weiterhin das ganze Original.
- **Canvas-Controls** (Zoom, Vorher/Nachher-Split, Masken-Overlay) schweben unten mittig über dem Canvas als **Liquid-Glass**-Kapsel (`.glassEffect()`). Sie blenden sich bei Mausinaktivität nach 2 s aus.
- **Toolbar** des Fensters: System-Toolbar (`.toolbar`) mit „‹ Bibliothek“ (Text + Chevron, `Esc`), Dateiname als Titel und die Aufnahmedaten als Untertitel (`navigationSubtitle`, z. B. „Canon EOS R5 · 35 mm · ƒ/2.8 · 1/250 s · ISO 200“; fehlende Werte entfallen), rechts Undo/Redo, Vorher/Nachher, Filmstreifen-Schalter, **Versionen** (`square.stack`, gefüllt bei mehreren Versionen; Popover mit Liste, Häkchen und Hervorhebung der aktiven Version, Klick wechselt, `…`-Menü bzw. Kontextmenü zum Umbenennen und Löschen, darunter „Neue Version aus aktueller Bearbeitung“ und „Neue Version vom Original“) und abgesetzt **„Exportieren“ als einziger prominenter Button** (`.glassProminent`).
- **Filmstreifen** unter dem Canvas, nicht unter dem Inspector: Der Inspector behält die volle Fensterhöhe, die Werkzeuge bleiben rechts. Er zeigt die Fotos in der Reihenfolge der Bibliothek (gewählte Sammlung und Sortierung; liegt das offene Foto nicht in der Sammlung, alle Fotos). Das offene Foto trägt einen Akzentrahmen, die anderen sind abgedunkelt und hellen sich beim Hover auf. Pfeil-Buttons und „3 von 18“ an den Rändern; er scrollt animiert zum offenen Foto. Ein-/ausblenden mit `F` (Toolbar-Schalter, Menü Darstellung), die Einstellung bleibt erhalten. Beim Wechsel bleibt das gewählte Werkzeug aktiv (außer Zuschneiden).

### 2.2 Bibliothek

- `NavigationSplitView`: **Sidebar** und **Grid**. Die Sidebar zeigt heute „Alle Fotos“, „Letzter Import“ (die Fotos des jüngsten Imports) und „Bearbeitet“, jeweils mit Anzahl. Favoriten und Alben kommen dazu, sobald der Katalog sie kennt (P1).
- Grid mit quadratischen Thumbnails (Zuschnitt) oder Seitenverhältnis-treu (Segment-Umschalter in der Toolbar, der Wechsel ist animiert). Größe per Slider in der Toolbar und `⌘+`/`⌘−` (Menü Darstellung, nur in der Bibliothek aktiv; im Editor zoomen dieselben Tasten das Foto). Abstand zwischen Thumbnails 8 pt, **keine Dateinamen unter den Bildern**.
- Sortierung (Menü in der Toolbar): **Datum** gruppiert nach Aufnahmetag (ohne EXIF-Datum: Importdatum), neueste zuerst, mit angehefteten Tagesüberschriften („Heute“, „Gestern“, „3. Dezember 2026“) auf Material-Hintergrund; **Name** in Finder-Reihenfolge ohne Gruppen. Sortierung, Sammlung und Darstellung bleiben über Neustarts erhalten.
- Badges auf Thumbnails sind dezent unten rechts: RAW, bearbeitet (`slider.horizontal.3`), später Favorit. Beim Hover blenden sie aus, dafür gleitet der Dateiname auf einem dunklen Verlauf von unten ein.
- Ein einfacher Klick auf ein Thumbnail öffnet das Foto (Hover: Skalierung 1,025 und 2-pt-`accent`-Rahmen). Das Thumbnail wächst dabei an die Stelle der Editor-Fläche (§3.4). Zurück in der Bibliothek steht das zuletzt geöffnete Foto im Blick.
- Auswahl per `⌘`-Klick oder über den runden Knopf oben links, der beim Hover erscheint. Ausgewählt: Kachel schrumpft auf 0,93, 3-pt-`accent`-Rahmen, gefülltes Häkchen. Solange eine Auswahl besteht, schwebt unten mittig eine **Glas-Leiste** mit Anzahl, „Auswahl aufheben“ (`Esc`) und „Aus Bibliothek entfernen …“. Entfernen außerdem über das Kontextmenü (wirkt auf die ganze Auswahl, wenn das Foto dazugehört) oder `⌘⌫`, immer mit Bestätigungsdialog. Entfernt wird nur der Katalogeintrag samt Bearbeitung; die Originaldatei bleibt unverändert.
- Drag & Drop auf das Fenster importiert nur und zeigt dabei eine `accent`-getönte Fläche mit gestricheltem Rahmen und der Kapsel „Zur Bibliothek hinzufügen“.
- Leerer Zustand: großes SF Symbol, ein Satz Text und ein primärer Button „Fotos importieren“ sowie der Hinweis „oder hierher ziehen“. Eine leere Sammlung (z. B. noch nichts bearbeitet) zeigt `ContentUnavailableView`.

## 3. Design-Tokens

Alle Werte liegen in `DesignSystem` als statische Tokens. In Feature-Code werden ausschließlich Tokens verwendet.

### 3.1 Farbe

Der Editor erzwingt `.preferredColorScheme(.dark)`. Die Bibliothek folgt dem System, sieht aber im Dark Mode identisch zum Editor aus.

| Token | Verwendung | Wert (Dark) |
|---|---|---|
| `Color.canvasBackground` | Hintergrund hinter dem Foto | `#0B0B0C`, umschaltbar Schwarz/Dunkelgrau/Mittelgrau (`⌘B` wechselt) |
| `Color.panelBackground` | Inspector, Sidebar | Systemmaterial `.underWindowBackground` bzw. `#161618` |
| `Color.textPrimary` | Labels, Werte | `.primary` |
| `Color.textSecondary` | Sektionen, Hilfstexte | `.secondary` |
| `Color.sliderTrack` | inaktive Slider-Spur | `white @ 15 %` |
| `Color.sliderFill` | Spur vom Neutralpunkt bis zum Wert | `white @ 85 %` |
| `Color.accent` | aktiver Tab, ausgewählte Maske, Fokus | System-Akzentfarbe |
| `Color.modifiedIndicator` | Punkt für „Wert geändert“ | `accent` |
| `Color.maskOverlay` | Masken-Overlay | `#FF3B30 @ 45 %` |
| `Color.clipHighlights` / `clipShadows` | Clipping-Warnung | `#FF3B30` / `#0A84FF` |
| `Color.hslBand(_:)` | HSL-Band-Farben | definierte Farbtöne für die 8 Bänder |

Farben werden nie hartkodiert. Neue Farben kommen als Token hinzu, mit Begründung im PR.

### 3.2 Typografie

Es wird nur die Systemschrift (SF Pro) verwendet. Zahlenwerte erscheinen immer mit `.monospacedDigit()`, damit sie beim Ziehen nicht springen.

| Token | Verwendung | Stil |
|---|---|---|
| `Font.sectionHeader` | „LICHT“, „FARBE“ | 11 pt, semibold, Versalien, `textSecondary`, Tracking +0.5 |
| `Font.controlLabel` | Slider-Label | 13 pt, regular |
| `Font.controlValue` | Slider-Wert | 13 pt, regular, monospacedDigit |
| `Font.caption` | Hinweise, Badges | 11 pt |
| `Font.title` | leere Zustände, Dialoge | 20 pt, semibold |

### 3.3 Abstände und Größen

Es gilt ein 4-pt-Raster.

| Token | Wert |
|---|---|
| `Spacing.xxs` / `xs` / `s` / `m` / `l` / `xl` | 2 / 4 / 8 / 12 / 16 / 24 |
| Inspector-Innenabstand horizontal (`Spacing.inspectorInset`) | 24, links und rechts |
| Abstand zwischen Slidern | 12 |
| Abstand zwischen Sektionen | 24 |
| `Radius.small` / `medium` / `large` | 4 / 8 / 12 |
| Thumbnail-Radius | 4 |
| Minimale Trefferfläche | 24 × 24 pt |

### 3.4 Animation

- Standard: `.easeOut(duration: 0.2)`. Panel-Wechsel als Crossfade, kein Slide.
- Kein Bounce, kein Federn bei Werkzeugen. Federn nur bei direkter Manipulation (Loslassen von Crop-Handles).
- Bei **Reduce Motion** werden alle Übergänge zu sofortigen Wechseln oder reinen Fades.
- Bibliothek (Tokens in `DesignSystem/LibraryTokens.swift`): Thumbnails erscheinen mit `.blurReplace` (0,3 s). Hover, Auswahl und Dateiname mit `Motion.standard`. Sortieren, Filtern, Entfernen und Größenänderung ordnen das Grid mit `Motion.gridReflow` (easeInOut 0,25 s) neu, entfernte Kacheln schrumpfen auf 0,8 und blenden aus. Die Auswahl-Leiste fährt mit `Motion.selectionBar` (0,28 s) von unten ein. Beim Öffnen wächst das Thumbnail mit `Motion.openZoom` (0,34 s, Kurve 0.2/0.8/0.2/1) genau an die Stelle, an der der Canvas das Foto zeigt (Einpassen, ohne Rand; die Session meldet `canvasFrame`). Es bleibt dort, bis der Canvas das Foto fertig gezeichnet hat (`hasPresentedPhoto`, höchstens `openZoomMaximumHold` = 4 s), und blendet dann mit `openZoomFadeOut` (0,2 s) aus. So erscheint nie eine schwarze Fläche oder ein Nachploppen. Beim Schließen (Zurück-Button, `Esc`) schrumpft das bearbeitete Foto mit `Motion.closeZoom` (0,32 s) von der Canvas-Stelle in seine Kachel; die Kachel ist währenddessen ausgeblendet. Das Bild dafür rendert die Session (`snapshot`, 1600 px); dauert das länger als 250 ms, wird nur überblendet, ebenso beim Zuschneiden, bei Zoom über „Einpassen“ und bei Reduce Motion. Bibliothek und Editor überblenden darunter.

## 4. Komponenten

### 4.1 `AdjustmentSlider` (Kernkomponente)

```
Belichtung                         +0.35
───────────────●━━━━━━━●────────────────
               ↑ Neutral  ↑ Wert
```

- **Aufbau:** Label links, Wert rechts in einer Zeile, darunter die Spur (2 pt hoch) mit Knopf (12 pt Kreis, weiß, dezenter Schatten). Ist der Wert nicht neutral, steht ein 4-pt-Punkt (`modifiedIndicator`) vor dem Label. Beim Ziehen wächst der Knopf auf 125 %.
- **Greifbereich:** Unsichtbar 28 pt hoch um Spur und Knopf (`DS.Size.sliderHitHeight`), damit der Knopf leicht zu treffen ist. Er ragt in den Abstand zwischen den Slidern, ohne das Layout zu verändern. Der Mauszeiger zeigt dort eine Hand (geöffnet, beim Ziehen geschlossen).
- **Füllung** vom **Neutralpunkt** zum Wert. Bei bipolaren Slidern liegt der Neutralpunkt in der Mitte, bei unipolaren links.
- **Spezial-Spuren:** Temperatur (Blau → Gelb), Tönung (Grün → Magenta), HSL-Farbton (Verlauf der Nachbarfarben), Sättigung (Grau → Bandfarbe).
- **Interaktion:**

| Geste | Wirkung |
|---|---|
| Ziehen auf der Spur (überall in der Zeile, nicht nur am Knopf) | relativ ändern |
| `⌥` beim Ziehen | Feinmodus (1/10 Geschwindigkeit) |
| Doppelklick auf Label oder Knopf | auf Neutral zurücksetzen |
| Klick auf den Wert | Wert per Tastatur eingeben, `↩` bestätigt, `Esc` bricht ab |
| Scrollen über dem Slider | in kleinen Schritten ändern |
| `←` / `→` (fokussiert) | ±1 Schritt, mit `⇧` ±10 |
| Überqueren des Neutralpunkts | kurzes Einrasten plus Haptik (`NSHapticFeedbackManager`, `.alignment`) |

- **Zustand:** Ein geänderter Wert bekommt das Label in `textPrimary`, ein neutraler Wert in `textSecondary`. Das macht auf einen Blick sichtbar, was verändert wurde.
- **Interaktions-Events:** Der Slider meldet `onEditingChanged(true/false)`. Daraus entstehen Undo-Gruppierung und Draft-Rendering.
- **Accessibility:** `accessibilityLabel` = Name, `accessibilityValue` = formatierter Wert, `accessibilityAdjustableAction` für Inkrement und Dekrement.

### 4.2 `ToolTabBar`

- Icon (15 pt) mit Namen darunter (`Font.toolTabLabel`, 10 pt, schrumpft bis 80 % statt abzuschneiden), 44 pt hoch, fünf pro Zeile. Abstände: 4 pt zwischen Tabs, 8 pt zwischen den Zeilen, 4 pt zwischen Icon und Name, 16 pt zum Inspector-Rand; die Beschreibungszeile darunter fluchtet mit dem Panel (24 pt). Reine Icons waren nicht verständlich: HSL, Farbe und Detail sahen gleich aus.
- Der aktive Tab ist in `accent` mit getöntem Hintergrund-Pill (`toolTabSelectedFill`, `Radius.medium`); Hover hellt dezent auf.
- Ein Tab mit Änderungen trägt einen 4-pt-Punkt (`modifiedIndicator`) oben rechts.
- Optional (`showsDescription`) steht unter den Tabs in einem Satz, was das Werkzeug tut; beim Hover über einen anderen Tab „**Name:** Beschreibung“. Im Editor aus; dort steht keine Werkzeugbeschreibung (2026-12-12).
- In Slider-Werkzeugen steht unter dem Panel der Hinweis „Doppelklick auf einen Regler setzt ihn zurück. Halte beim Ziehen ⌥ für feine Schritte.“
- Tastatur: `1`–`9`, `M` für Masken. `⌃Tab` wechselt zum nächsten Tab.

### 4.3 `SectionHeader`

Versalien-Titel links, rechts ein **beschrifteter** Reset-Button („↺ Licht zurücksetzen“, `accent`), der nur erscheint, wenn die Sektion geändert ist. Ein bloßer Pfeil wurde nicht als „Zurücksetzen“ erkannt. Sektionen sind optional einklappbar (Chevron).

### 4.4 Weitere eigene Komponenten

| Komponente | Hinweise |
|---|---|
| `ColorWheel` | Kreis mit Farbton-Ring. Der Punkt wird per Ziehen bewegt (Winkel = Farbton, Radius = Sättigung). Darunter ein Luminanz-Slider. Doppelklick setzt zurück. |
| `CurveEditor` | quadratisch, Raster 4 × 4, Histogramm im Hintergrund. Klick fügt Punkt hinzu, Ziehen nach außen oder Doppelklick entfernt ihn. Kanalwahl als Segmented Control (RGB/R/G/B). |
| `HSLBandPicker` | 8 farbige Kreise als Auswahl, darunter vier Slider für das gewählte Band (Farbton, Sättigung, Luminanz mit Farbverlauf-Spur, Varianz mit normaler Spur). Alternativ eine Ansicht „Alle Farben“ mit Slidern je Band. Darunter eine Zeile mit Pipetten-Button (`eyedropper`, Toggle) und den gewählten Farben als Kreise in ihrer eigenen Farbe; für eine gewählte Farbe zusätzlich der Regler „Bereich“ und ein Entfernen-Button. Im Pipetten-Modus: Fadenkreuz-Cursor, Hinweis-Kapsel oben auf der Arbeitsfläche, Esc bricht ab. |
| `PresetTile` | Thumbnail (4:3 oder 1:1) mit Name darunter. Die Auswahl ist ein 2-pt-`accent`-Rahmen. Gedrückt halten auf dem Thumbnail zeigt das Original. |

**Regel (2026-12-10):** Im scrollenden Inspektor darf keine Höhe aus der verfügbaren Breite folgen (kein `aspectRatio(1)`, keine Breite → Höhe per `GeometryReader`). Bei angeschlossener Maus belegt der klassische Scrollbalken Breite. Liegt der Inhalt knapp an der Grenze, erscheint und verschwindet der Balken endlos, und AppKit stürzt mit „more Update Constraints in Window passes than there are views“ ab. Feste Höhen kommen aus Tokens (`DS.Size.presetThumbnailHeight`, `curveEditorHeight`).
| `MaskList` | Liste der Masken mit Mini-Thumbnail, Name, Ein/Aus-Auge. Darunter „+ Maske hinzufügen“ als Menü mit SF Symbols je Typ. |
| `HistogramView` | RGB-Kurven additiv überlagert (`plusLighter`, Überlappung wird weiß), 60 pt hoch. Klick schaltet zwischen RGB und Luminanz um (gemerkt). Clipping-Dreiecke oben links (Tiefen, `clipShadows`) und oben rechts (Lichter, `clipHighlights`), grau, solange nichts beschnitten ist. Ein Klick auf ein Dreieck schaltet das Clipping-Overlay auf dem Foto um (wie `J`); bei aktivem Overlay haben die Dreiecke einen Rand. Skaliert auf den höchsten Bin ohne die beiden Randbins. |

## 5. Werkzeug-Panels

- **Reihenfolge der Slider** innerhalb eines Panels: von grob nach fein, wie in PRODUCT_SPEC.md §6.
- **Panels werden aus `ParameterDescriptor` generiert.** Es gibt keine handverdrahteten Slider-Listen. Ausnahmen sind nur Spezialkomponenten (Kurven, Farbräder, Masken, Crop).
- **Presets-Panel:** Sammlungen als horizontale Chips oben, darunter ein Grid mit 2 Spalten. Unter den Chips „Bearbeitung als Preset sichern …“: Sheet mit Name und Checkboxen für die Gruppen (Return sichert, Esc bricht ab; währenddessen sind Kürzel ohne Modifier aus). Eigene Presets stehen in der Sammlung „Eigene“, Kontextmenü „Preset löschen …“ mit Bestätigung. Ist ein Preset ausgewählt, erscheint unten fixiert ein Intensitäts-Slider.
- **Crop-Panel:** Seitenverhältnis-Chips (Original, Frei, 1:1, 4:5, 3:2, 16:9, …, Hoch/Quer-Umschalter), Begradigen-Slider, Buttons für Drehen (`⌘[` / `⌘]`, auch im Menü „Werkzeuge“ und in jedem Werkzeug verfügbar) und Spiegeln, darunter „Perspektive“ mit den Slidern Vertikal und Horizontal. Auf dem Canvas liegen Drittel-Raster und Handles. Während des Croppens wird der Rest des Fensters abgedunkelt. `↩` übernimmt, `Esc` bricht ab.
- **Masken-Panel:** oben die Maskenliste, darunter die Werkzeuge der aktiven Maskenkomponente (Pinselgröße usw.), darunter die lokalen Slider. Die aktive Maske ist auf dem Canvas mit Handles sichtbar. Umbenennen per Doppelklick auf eine Zeile oder Kontextmenü „Maske umbenennen …“: Inline-Textfeld, Return oder Wegklicken übernimmt, Esc verwirft, ein leerer Name behält den alten. Eine neue Objekt-Maske öffnet ihr Namensfeld sofort mit markiertem Namen: einfach tippen und Return drücken. Der erste Klick wählt die Maske sofort aus, ein erneuter Klick auf die ausgewählte Maske wählt sie wieder ab. Die lokalen Slider sind gruppiert wie die globalen Seiten: „Licht“, „Farbe“ (mit Weißabgleich-Zeile: „Auto“ und Pipette, wirken nur auf die Maske; ohne Lichtquellen-Presets und Kelvin, weil die Masken-Temperatur das schon abgeglichene Foto verschiebt) und „Tönungsfarbe“. Ein Hinweis unter der Überschrift „Anpassungen“ sagt, dass auch die anderen Werkzeuge die ausgewählte Maske bearbeiten.
- **Maske in anderen Tabs:** Solange eine Maske ausgewählt ist, wirken Licht bis Effekte nur auf sie. Unten rechts im Canvas steht dann eine Liquid-Glass-Kapsel mit Masken-Symbol in Akzentfarbe, „Bearbeite <Name>“ (Klick öffnet den Masken-Tab) und einem ✕ (Maske abwählen, auch `Esc`). Zusätzlich steht im Inspector direkt unter der Werkzeugleiste ein Hinweisstreifen (`MaskTargetBanner`, auch im Masken-Tab): Masken-Symbol, „Nur diese Maske“ und der Name, Hintergrund und Rand in Akzentfarbe (`maskTargetBackground`/`maskTargetBorder`) und ein Knopf „Ganzes Bild“, der die Maske abwählt. Ohne ausgewählte Maske verschwindet er, und alle Werkzeuge wirken wieder auf das ganze Foto. Im Farb-Panel ersetzt die Masken-Weißabgleich-Zeile (Auto + Pipette) das Preset-Menü; Kelvin entfällt.

## 6. Tastaturkürzel (verbindlich)

| Aktion | Kürzel |
|---|---|
| Werkzeug 1–9 / Masken | `1`–`9` / `M` |
| Neue Version (Kopie der aktuellen Bearbeitung) | `⌘D` |
| Vorher/Nachher-Split ein/aus | `Y` |
| Original (halten) | `\` |
| Filmstreifen ein/aus | `F` |
| Split-Vergleich ein/aus | `⇧\` |
| Einpassen / 100 % | `⌘0` / `⌘1` |
| Zoom rein/raus | `⌘+` / `⌘−` |
| Schwenken | Leertaste + Ziehen |
| Masken-Overlay | `O` |
| Clipping-Anzeige | `J` |
| Canvas-Hintergrund wechseln | `⌘B` |
| Inspector ein/aus | `⌥⌘I` |
| Bearbeitung kopieren / einfügen | `⇧⌘C` / `⇧⌘V` |
| Alles zurücksetzen | `⇧⌘R` |
| Exportieren | `⇧⌘E` |
| Fotos importieren | `⇧⌘I` |
| Zurück zur Bibliothek (wählt zuerst eine bearbeitete Maske ab, beim Zuschneiden bricht es ab) | `Esc` |
| Aus Bibliothek entfernen (Auswahl) | `⌘⌫` |
| Nächstes/vorheriges Foto (Menü Foto) | `→` / `←` (wenn kein Slider oder Farbrad fokussiert ist, `FocusedValues.usesArrowKeys`; die Befehle lesen das per `@FocusedValue(\.arrowKeyControlFocused)` direkt, nie über Zustand der Sitzung: sonst Layout-Endlosschleife und Absturz, 2026-12-10) |
| Pinselgröße | `[` / `]` |

Alle Kürzel erscheinen in den Menüs der Menüleiste. Es gibt keine versteckten Kürzel.

Kürzel **ohne** Modifier (Werkzeuge `1`–`9`, `M`, `O`, `F`, `Y`, `[`, `]`, `\`, `←`/`→`, Return, Esc) sind aus, solange Text eingegeben wird (`EditorSession.isEditingText`), sonst würde Tippen das Werkzeug wechseln oder das Foto schließen. Wer ein neues Textfeld im Editor baut, muss diesen Zustand setzen.

## 7. Texte und Ton

- Kurz, sachlich, freundlich. Verben in Buttons („Exportieren“, nicht „OK“).
- Fachbegriffe nach Lightroom-/Fotos-Konvention auf Deutsch: Belichtung, Lichter, Tiefen, Weiß, Schwarz, Dynamik, Klarheit, Struktur, Dunst entfernen.
- Alle Texte über String Catalogs (`Localizable.xcstrings`). Es gibt keine hartkodierten Strings in Views.

## 8. Barrierefreiheit

- Jedes interaktive Element hat ein Accessibility-Label. Icon-only-Buttons brauchen es zwingend.
- Volle Tastaturbedienung, sichtbarer Fokusring auf allen Controls.
- Kontrast: Text ≥ 4.5:1 gegen den Panel-Hintergrund.
- Reduce Motion und Increase Contrast werden respektiert. Bei Increase Contrast wird die Slider-Spur deutlicher.
- Farbinformationen haben nie nur Farbe als Träger. HSL-Bänder haben zusätzlich Namen als Tooltip und Label.

## 9. Checkliste für jede UI-Änderung

- [ ] Nur Tokens und Komponenten aus `DesignSystem` verwendet
- [ ] Im Dark Mode geprüft, Light Mode in der Bibliothek geprüft
- [ ] Tastaturbedienung und Shortcuts funktionieren und stehen im Menü
- [ ] VoiceOver-Labels gesetzt
- [ ] Reduce Motion berücksichtigt
- [ ] Englischer und deutscher Text im String Catalog
- [ ] SwiftUI-`#Preview` für neue Komponenten vorhanden
- [ ] Fenster minimal (1024 × 700) und groß geprüft

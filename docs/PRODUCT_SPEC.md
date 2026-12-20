# Produktspezifikation — FotoEditor

Version 0.1 · Stand 2026-11-15

## 1. Vision

Ein Fotoeditor für macOS, der sich anfühlt wie eine Apple-App: ruhig, schnell, ohne Ballast. Vorbild für Bedienung und Ästhetik ist **Darkroom**. Professionelle Werkzeuge (RAW, Kurven, HSL, Masken) sollen so einfach erreichbar sein wie ein Instagram-Filter.

**Leitprinzipien**

1. **Das Foto steht im Mittelpunkt.** Die UI tritt zurück und ist dunkel und neutral, damit sie die Farbwahrnehmung nicht verfälscht.
2. **Eine Leiste, alle Werkzeuge.** Jedes Werkzeug ist mit einem Klick oder einer Taste über die Werkzeugleiste erreichbar. Es gibt keine verschachtelten Dialoge.
3. **Sofortiges Feedback.** Jeder Slider rendert in Echtzeit.
4. **Nicht-destruktiv.** Jede Bearbeitung lässt sich zurücknehmen, kopieren und als Preset speichern.
5. **Nativ.** SwiftUI, SF Symbols, Systemverhalten (Menüs, Shortcuts, Drag & Drop, Teilen, Dark Mode, Accessibility).

## 2. Zielgruppe

- Ambitionierte Hobby- und Semi-Profi-Fotograf:innen mit iPhone, Systemkamera oder beidem.
- Nutzer:innen, denen Lightroom zu schwer und Fotos.app zu begrenzt ist.

## 3. Prioritäten

| Kürzel | Bedeutung |
|---|---|
| **P0** | MVP. Ohne das ist die App nicht nutzbar. |
| **P1** | Gehört zur Version 1.0. |
| **P2** | Später oder nice to have. |

## 4. App-Struktur

Die App hat zwei Hauptbereiche:

1. **Bibliothek:** Sidebar (Alben, Zuletzt, Importe, Favoriten), Thumbnail-Grid und Filter.
2. **Editor:** Canvas mit dem Foto, Werkzeugleiste mit Inspector rechts und optional ein Filmstreifen unten.

Die Bibliothek ist der Startbildschirm. Ein **einfacher Klick** auf ein Thumbnail öffnet das Foto im Editor (Entscheidung 2026-11-15, statt Doppelklick), mit `Esc` geht es zurück zur Bibliothek. Importieren (Drag & Drop, „Fotos importieren …“) fügt Fotos nur zur Bibliothek hinzu und öffnet sie **nicht**. Nur „Öffnen mit“ aus dem Finder importiert und öffnet direkt. Layout-Details stehen in DESIGN_GUIDELINES.md.

## 5. Werkzeugleiste (Tool Tabs)

Die Werkzeugleiste ist das zentrale Bedienelement. Jeder Tab öffnet sein Panel im Inspector. Die Tasten 1–9 wechseln direkt zum jeweiligen Tab.

| # | Tab | SF Symbol (Vorschlag) | Inhalt | Prio |
|---|---|---|---|---|
| 1 | **Presets** | `camera.filters` | Preset-Galerie mit Live-Vorschau am aktuellen Foto, Sammlungen, Favoriten, Intensitäts-Slider, LUT-Import | P0 (Galerie), P1 (LUT) |
| 2 | **Zuschneiden** | `crop.rotate` | Freistellen, Seitenverhältnisse, Begradigen, Drehen 90°, Spiegeln, Perspektive | P0 (Crop/Rotate), P1 (Perspektive) |
| 3 | **Licht** | `sun.max` | Belichtung, Kontrast, Lichter, Tiefen, Weiß, Schwarz, Brillanz | P0 |
| 4 | **Farbe** | `drop` | Weißabgleich (Temperatur/Tönung, Pipette, Presets), Dynamik, Sättigung | P0 |
| 5 | **HSL** | `paintpalette` | Farbton, Sättigung, Luminanz und Varianz (Farbkontrast innerhalb der Farbe) für 8 Farbbereiche (Rot, Orange, Gelb, Grün, Aqua, Blau, Lila, Magenta); zusätzlich bis zu 4 per Pipette aus dem Foto gewählte Farben mit einstellbarem Bereich um die Farbe | P1 |
| 6 | **Color Grading** | `circle.lefthalf.filled` | Farbräder für Tiefen, Mitteltöne und Lichter plus Global, Balance, Überblendung | P1 |
| 7 | **Kurven** | `chart.xyaxis.line` | Gradationskurven RGB, R, G, B und Farbkurven Farbton/Farbton, Farbton/Sättigung, Farbton/Luminanz, Luminanz/Sättigung mit Punkt-Editor und Kurven-Presets | P1 |
| 8 | **Details** | `circle.dotted` | Schärfen (Betrag, Radius, Maskieren), Rauschreduzierung (Luminanz, Farbe), Klarheit, Struktur, Dunst entfernen | P1 |
| 9 | **Effekte** | `sparkles` | Vignette (Betrag, Mittelpunkt, Weichheit, Rundheit), Körnung (Menge, Größe, Rauheit), Fade | P1 |
| 10 | **Masken** | `circle.dashed.inset.filled` | Lokale Anpassungen (siehe §7) | P1 |

Tabs 1–9 haben die Tasten `1`–`9`. Für Masken gilt `M`.

Jedes Panel hat:
- einen **Reset-Button** für das ganze Panel. Ein Doppelklick auf das Label eines einzelnen Sliders setzt nur diesen zurück.
- eine **Markierung im Tab-Icon**, wenn das Panel vom Standard abweichende Werte enthält, zum Beispiel einen kleinen Punkt.

## 6. Globale Anpassungen: Parameter

Alle UI-Werte sind für Nutzer:innen normiert. Das Mapping auf Engine-Werte liegt zentral in `EditModel/ParameterMapping`.

| Gruppe | Parameter | UI-Bereich | Neutral |
|---|---|---|---|
| Licht | Belichtung | −5.0 … +5.0 EV (0.01) | 0 |
| Licht | Kontrast, Lichter, Tiefen, Weiß, Schwarz, Brillanz | −100 … +100 | 0 |
| Farbe | Temperatur | 2000 … 50000 K (RAW) oder −100 … +100 (andere Formate) | „Wie Aufnahme“ |
| Farbe | Tönung | −150 … +150 | „Wie Aufnahme“ |
| Farbe | Dynamik, Sättigung | −100 … +100 | 0 |
| HSL | Farbton / Sättigung / Luminanz / Varianz je Band (und je gepickter Farbe) | −100 … +100 | 0 |
| Color Grading | Farbton 0…360°, Sättigung 0…100, Luminanz −100…+100 je Rad; Balance −100…+100; Überblendung 0…100 | | 0 / 50 |
| Kurven | bis zu 16 Punkte pro Kurve, Werte 0…1. Tonkurven: Ausgabe- über Eingabehelligkeit. Farbkurven: y = 0,5 heißt „keine Änderung“; Farbton/Farbton ±60°, Sättigung ×0…×2, Luminanz wie HSL ±100 | | Diagonale bzw. flache Linie |
| Details | Schärfen 0…150, Radius 0.5…3.0, Maskieren 0…100; Rauschred. Luminanz und Farbe 0…100; Klarheit, Struktur, Dunst −100…+100 | | 0 |
| Effekte | Vignette −100…+100, Mittelpunkt 0…100, Weichheit 0…100, Rundheit −100…+100; Körnung 0…100, Größe 0…100, Rauheit 0…100; Fade 0…100 | | 0 |
| Geometrie | Begradigen −45…+45°, Drehung in 90°-Schritten, Spiegeln H/V, Perspektive vertikal/horizontal −100…+100, Crop-Rechteck normiert | | Identität |

## 7. Masken (lokale Anpassungen)

**Masken-Typen**

| Typ | Beschreibung | Prio |
|---|---|---|
| Pinsel | Malen und Radieren mit Größe, Weichheit, Fluss und Auto-Maske (kantenbewusst, P2) | P1 |
| Lasso | Bereich mit der Maus frei umranden; die umrandete Fläche wird zur Maske. Mehrere Umrandungen pro Maske, Hinzufügen/Abziehen (⌥ wechselt), Weichheit nachträglich einstellbar | P1 |
| Linearer Verlauf | Zwei Linien für Start und Ende, drehbar | P1 |
| Radialer Verlauf | Ellipse mit Weichheit, invertierbar | P1 |
| Objekt | Beliebiges Objekt per Klick (Vision `GenerateIterativeSegmentationRequest`, **ab macOS 27**). Weitere Klicks fügen Bereiche hinzu, ⌥-Klick bzw. Modus „Entfernen“ nimmt Bereiche weg. Klick auf einen Punkt-Marker löscht ihn, „Neu beginnen“ löscht alle. Höchstens 13 Klicks pro Objekt (Grenze von Vision). Weichheit der Kante nachträglich einstellbar (2026-11-28). Das System lädt das Modell beim ersten Gebrauch (ca. 20 s). Unter macOS 26 nicht im Menü; vorhandene Objekt-Masken wirken dort nicht. | P1 |
| Motiv | Alle Vordergrundobjekte per Vision (`VNGenerateForegroundInstanceMaskRequest`, klassenunabhängig). Ein Klick auf ein Objekt wählt nur dieses, ⇧-Klick fügt Objekte hinzu oder entfernt sie, „Alle auswählen“ setzt zurück. Das Objekt unter dem Mauszeiger wird hervorgehoben. | P1 |
| Person | Personen per Vision (`VNGeneratePersonInstanceMaskRequest`, bis zu 4 einzeln), Auswahl per Klick wie bei Motiv | P1 |
| Hintergrund | Invertiertes Motiv. Angeklickte Motive werden vom Hintergrund ausgenommen, die übrigen zählen dann zum Hintergrund. | P1 |
| Himmel | Erfordert ein eigenes Core-ML-Modell, ADR nötig | P2 |
| Luminanzbereich | Auswahl über einen Helligkeitsbereich mit weichen Rändern | P1 |
| Farbbereich | Auswahl per Pipette und Toleranz | P2 |

**Verhalten**

- Eine Maske besteht aus **Komponenten**, die per Hinzufügen, Subtrahieren oder Schnittmenge kombiniert werden, z. B. Motiv minus Pinsel.
- Jede Maske hat eigene Anpassungen: Belichtung, Kontrast, Lichter, Tiefen, Weiß, Schwarz, Temperatur, Tönung, Dynamik, Sättigung, **Einfärben** (Farbton 0–360° und Stärke 0–100, färbt den Bereich wie das globale Farbrad des Color Gradings), Klarheit, Schärfe und Rauschen.
- **Alle Werkzeuge wirken auch auf eine Maske (2026-12-08):** Ist eine Maske ausgewählt, bearbeiten Licht, Farbe, HSL (mit Pipette), Color Grading, Kurven, Details und Effekte nur diese Maske. Voreinstellungen und Zuschneiden wirken immer auf das ganze Foto. Unten rechts im Canvas zeigt eine Kapsel „Bearbeite <Maskenname>“; ein Klick darauf öffnet die Maske im Masken-Tab, das ✕ oder `Esc` wählt sie ab, danach wirken die Werkzeuge wieder auf das ganze Foto.
- Der Weißabgleich einer Maske lässt sich wie auf der Farb-Seite per **Pipette** und **Auto** setzen. Gemessen wird das Bild, wie es bei der Maske ankommt; Auto wertet nur den maskierten Bereich aus. Lichtquellen-Presets und Kelvin gibt es lokal nicht.
- Weitere Optionen pro Maske: Invertieren, Deckkraft 0–100, Name, Ein/Aus.
- Ein **Overlay** zeigt die Maske als rote Fläche; Taste `O` blendet es ein und aus.
- Masken werden in **normierten Koordinaten des Originalbilds** gespeichert. Sie bleiben deshalb korrekt, wenn sich Crop oder Rotation ändern.
- KI-Masken werden einmal pro Foto berechnet und gecacht. Das Rezept speichert nur Typ und Parameter, nie die Pixel.

## 8. Presets

- **Mitgelieferte Presets** in Sammlungen, z. B. „Natürlich“, „Film“, „Kinolook“, „Kreativ“, „Schwarzweiß“, „Warm“, „Kühl“. Neben dezenten Grundlagen gibt es markante Looks (Teal & Orange, Bleach Bypass, Crossentwicklung, Noir …).
- **Eigene Presets** entstehen aus der aktuellen Bearbeitung. Beim Speichern wählt man aus, welche Gruppen enthalten sind: Licht, Farbe, HSL, Color Grading, Kurven, Details, Effekte (vorausgewählt alle außer Details). Geometrie und Masken sind nie enthalten, ebenso gepickte HSL-Farbbereiche und Farbkurven. Eigene Presets erscheinen in der Sammlung „Eigene“ und lassen sich wie mitgelieferte abstufen und entfernen (umgesetzt 2026-12-10).
- **Intensität 0–150 %** interpoliert zwischen dem Zustand vor dem Preset und dem Preset (über 100 % wird extrapoliert und begrenzt).
- **Live-Thumbnails** der Presets werden mit dem aktuellen Foto gerendert, in niedriger Auflösung und gecacht.
- **LUTs** im Format `.cube` (1D und 3D, bis 64³) lassen sich als Preset-Baustein importieren (P1).
- Presets lassen sich als Datei (`.fotopreset`, JSON) importieren und exportieren (P1).
- Favoriten und Reihenfolge per Drag & Drop (P1).

## 9. Editor-Funktionen

| Funktion | Details | Prio |
|---|---|---|
| Undo/Redo | `⌘Z` / `⇧⌘Z`, unbegrenzt pro Sitzung. Slider-Drags zählen als ein Schritt. | P0 |
| Vorher/Nachher | `\` gedrückt halten oder Klick und Halten auf dem Canvas. Split-Ansicht mit Trenner (P1). | P0 |
| Zoom & Pan | Einpassen (`⌘0`), 100 % (`⌘1`), Pinch, Scrollrad mit `⌘`, Leertaste + Ziehen, Doppelklick wechselt zwischen Einpassen und 100 % | P0 |
| Histogramm | RGB und Luminanz live, Clipping-Warnung für Lichter und Tiefen (Taste `J`) | P0 |
| Bearbeitung kopieren/einfügen | `⇧⌘C` / `⇧⌘V`, selektiv nach Gruppen. Auch auf Mehrfachauswahl anwendbar. | P1 |
| Versionen | Mehrere benannte Bearbeitungen pro Foto, eine aktiv (ADR-009). Toolbar-Symbol „Versionen“ (Popover: wechseln, „Neue Version aus aktueller Bearbeitung“ `⌘D`, „Neue Version vom Original“, Umbenennen, Löschen mit Rückfrage, die letzte bleibt). Die Bibliothek zeigt die aktive Version und ein Zeichen mit der Anzahl. Umgesetzt 2026-12-09; Export aller Versionen und Vergleich folgen. | P1 |
| Auto-Verbesserung | Automatische Belichtung und Weißabgleich, als Startpunkt änderbar | P1 |
| Metadaten-Info | EXIF-Panel: Kamera, Objektiv, Blende, Zeit, ISO, Datum, Ort | P1 |
| Bewertung/Flag | Sterne 0–5 und Favorit in Bibliothek und Editor | P1 |
| HDR/EDR | Anzeige von HDR-Fotos (iPhone, Gain Maps) auf EDR-Displays, HDR-Export | P2 |

## 10. Bibliothek

| Funktion | Prio |
|---|---|
| Import von Dateien und Ordnern per Open-Panel, Drag & Drop oder „Öffnen mit“. Dateien bleiben an ihrem Ort, die App speichert Bookmarks. | P0 |
| Thumbnail-Grid mit Größenregler, Sortierung (Importdatum = Standard, gruppiert nach Importtag; Aufnahmedatum; Name; Bewertung) | P0 |
| Fotos aus der Bibliothek entfernen (einzeln oder Auswahl per `⌘`-Klick, mit Bestätigung). Entfernt nur Katalogeintrag und Bearbeitung, die Originaldatei bleibt (2026-11-19) | P0 |
| Fotos, deren Original gerade nicht erreichbar ist (z. B. Laufwerk getrennt), werden in der Übersicht ausgeblendet, nicht markiert. Katalogeintrag und Bearbeitung bleiben; sobald das Laufwerk wieder verbunden ist, erscheinen sie wieder (2026-11-24) | P0 |
| Alben (manuell), Smart-Filter (bearbeitet, Favoriten, Format, Kamera) | P1 |
| Filmstreifen im Editor | P1 |
| Integration mit der Fotos-Mediathek über PhotoKit: Fotos öffnen und Bearbeitung nicht-destruktiv zurückschreiben (`PHAdjustmentData`) | P2 |
| Photos-Editing-Extension („In FotoEditor bearbeiten“ aus Fotos.app heraus) | P2 |

## 11. Dateiformate

**Grundsatz:** Was ImageIO bzw. `CIRAWFilter` auf dem jeweiligen System können, unterstützt die App. Die Listen werden zur Laufzeit über `CGImageSourceCopyTypeIdentifiers()`, `CGImageDestinationCopyTypeIdentifiers()` und `CIRAWFilter.supportedCameraModels` ermittelt. Die Tabelle beschreibt die erwartete Abdeckung und Mindestanforderungen.

| Format | Import | Export | Hinweise |
|---|---|---|---|
| JPEG | ✅ P0 | ✅ P0 | Qualität 0–100, 8 Bit |
| HEIC / HEIF | ✅ P0 | ✅ P0 | 8 und 10 Bit, inkl. iPhone-HDR (Gain Map, P2) |
| PNG | ✅ P0 | ✅ P0 | 8 und 16 Bit, Alpha bleibt erhalten |
| TIFF | ✅ P0 | ✅ P0 | 8 und 16 Bit, unkomprimiert/LZW |
| RAW (CR2, CR3, NEF, ARW, RAF, ORF, RW2, PEF, SRW …) | ✅ P0 | — | über `CIRAWFilter`, Kamerasupport wie in macOS |
| DNG / Apple ProRAW | ✅ P0 | P2 | |
| WebP | ✅ P1 | nur wenn ImageIO es anbietet | |
| AVIF | ✅ P1 | nur wenn ImageIO es anbietet | |
| JPEG XL | ✅ P1 | nur wenn ImageIO es anbietet | |
| GIF, BMP | ✅ P1 | — | GIF: nur erstes Frame |
| PSD | ✅ P2 | — | nur das reduzierte Composite, keine Ebenen |
| OpenEXR | ✅ P2 | ✅ P2 | Float-Pipeline |

Ein Format, das nicht exportiert werden kann, erscheint nicht im Export-Dialog. Es wird nicht ausgegraut.

## 12. Export

- Formate gemäß §11. **Mehrere Formate lassen sich gleichzeitig wählen** und werden mit identischen Einstellungen aus derselben Berechnung geschrieben. Die Ausgabe-Vorschau zeigt pro Format, was tatsächlich gespeichert wird (z. B. „JPEG · 8 Bit · Display P3 · 6000 × 4000 px · 100 %“). Optionen: Qualität, Bittiefe, Größe (Original, lange Kante, Megapixel, Prozent), Farbraum (sRGB, Display P3, Adobe RGB, ProPhoto RGB), Schärfen für Ausgabe (Bildschirm, Druck; P1).
- **Metadaten:** alle behalten, Standort entfernen oder alle entfernen. Copyright und Urheber lassen sich ergänzen (P1).
- Dateinamen-Schema mit Platzhaltern wie `{name}`, `{date}`, `{counter}` (P1).
- **Stapel-Export** mehrerer Fotos mit Fortschrittsanzeige im Hintergrund (P1).
- Teilen über `ShareLink` bzw. das System-Share-Sheet (P0).
- Export-Presets speichern (P2).

## 13. Nicht-Ziele (vorerst)

- Ebenen-basiertes Compositing wie in Photoshop
- Video-Bearbeitung
- Generative KI wie Objekt-Entfernung mit Diffusionsmodellen. Ein klassischer Reparaturpinsel ist P2.
- Cloud-Sync und Accounts
- Windows-, Linux- oder iPad-Versionen. Die Architektur soll eine iPad-Version aber nicht verbauen.

## 14. Qualitätsziele

| Ziel | Messgröße |
|---|---|
| Flüssige Slider | ≥ 60 fps Vorschau bei 24-MP-RAW auf M1 in Fenstergröße |
| Schnelles Öffnen | erste Vorschau < 300 ms (eingebettetes Preview), volle RAW-Qualität < 1.5 s |
| Export | 24 MP JPEG < 2 s auf M1 |
| Speicher | < 2 GB RAM beim Bearbeiten eines 50-MP-RAWs |
| Stabilität | keine Datenverluste; Rezepte werden nach jeder Änderung gespeichert (debounced) |
| Barrierefreiheit | VoiceOver-Bedienung aller Slider, volle Tastatursteuerung |
| Sprachen | Englisch und Deutsch ab 1.0 |

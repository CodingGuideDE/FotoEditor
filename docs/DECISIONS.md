# Architekturentscheidungen (ADRs)

Jede grundsätzliche Entscheidung wird hier festgehalten. Wer eine bestehende Entscheidung ändern will, schreibt einen **neuen** ADR, der den alten ersetzt („Ersetzt ADR-00X“), und setzt den Status des alten auf „Ersetzt“.

Vorlage:

```
## ADR-XXX: Titel
- Status: Vorgeschlagen | Akzeptiert | Ersetzt durch ADR-YYY
- Datum: JJJJ-MM-TT
- Kontext: Welches Problem, welche Randbedingungen?
- Entscheidung: Was wird gemacht?
- Alternativen: Was wurde verworfen und warum?
- Konsequenzen: Was folgt daraus (positiv/negativ)?
```

---

## ADR-001: SwiftUI als UI-Basis, AppKit nur punktuell
- Status: Akzeptiert · Datum: 2026-11-15
- Kontext: Gewünscht ist ein natives Apple-Design, ähnlich wie bei iOS. Die App soll später eventuell auch aufs iPad.
- Entscheidung: SwiftUI für die gesamte UI. AppKit nur über `NSViewRepresentable`, wo nötig (Metal-Canvas, feine Maus- und Tastatur-Events, Haptik).
- Alternativen: Reines AppKit wäre maximal kontrollierbar, aber langsamer zu entwickeln und schwer auf iPad portierbar.
- Konsequenzen: Eigene Komponenten wie Slider und Farbräder werden in SwiftUI gebaut. Für die Canvas-Performance ist eine AppKit-Bridge Pflicht.

## ADR-002: Core Image + Metal als Render-Engine
- Status: Akzeptiert · Datum: 2026-11-15
- Kontext: Gebraucht werden Echtzeit-Vorschau, RAW-Unterstützung und hohe Bildqualität.
- Entscheidung: Core Image als Filter-Graph (lazy, GPU, Tiling, Farbmanagement) und `CIRAWFilter` für RAW. Eigene Effekte als `[[stitchable]]`-Metal-CIKernel.
- Alternativen: Eine reine Metal-Pipeline brächte volle Kontrolle, verlangt aber, Tiling, Farbmanagement und RAW selbst zu lösen. Drittanbieter-Bibliotheken wie LibRaw kämen mit Lizenz- und Wartungsaufwand.
- Konsequenzen: Der RAW-Support ist an macOS-Updates gekoppelt. Sehr neue Kameras funktionieren erst mit Systemupdate.

## ADR-003: Nicht-destruktive Bearbeitung über ein versioniertes Rezept
- Status: Akzeptiert · Datum: 2026-11-15
- Kontext: Bearbeitungen sollen jederzeit änderbar, kopierbar und als Preset speicherbar sein.
- Entscheidung: `EditRecipe` (Codable-Werttyp, `schemaVersion`) beschreibt die Bearbeitung vollständig. Originale werden nie geschrieben.
- Konsequenzen: Jede Anzeige rendert aus dem Original. Das braucht Caching. Schema-Änderungen brauchen Migrationen.

## ADR-004: Modularisierung über ein lokales Swift Package
- Status: Akzeptiert · Datum: 2026-11-15
- Kontext: Mehrere Agenten sollen parallel arbeiten. Klare Grenzen und schnelle Tests sind wichtig.
- Entscheidung: Code in `Packages/FotoKit` mit einem Target pro Modul. Das Xcode-App-Target bleibt dünn.
- Alternativen: Ein einzelnes App-Target ist einfacher, hat aber keine erzwungenen Grenzen und langsamere Tests. Tuist oder XcodeGen wären zusätzliche Werkzeuge.
- Konsequenzen: Modulgrenzen werden vom Compiler erzwungen. `.metal`-Dateien im Package müssen in M0 verifiziert werden (siehe ARCHITECTURE.md §9).

## ADR-005: Deployment Target macOS 26, nur Apple Silicon
- Status: Akzeptiert · Datum: 2026-11-15
- Kontext: Die App wird neu entwickelt. Liquid Glass, aktuelle SwiftUI- und Vision-APIs und HEIC-Hardware-Encoding sollen genutzt werden.
- Entscheidung: Minimum macOS 26, nur arm64.
- Alternativen: macOS 15 hätte eine größere Reichweite, aber kein Liquid Glass und mehr `#available`-Verzweigungen.
- Konsequenzen: Ältere Macs und Intel-Macs werden nicht unterstützt. Diese Entscheidung kann vor dem Release neu bewertet werden.

## ADR-006: Keine Drittanbieter-Abhängigkeiten als Standard
- Status: Akzeptiert · Datum: 2026-11-15
- Entscheidung: Nur Apple-Frameworks. Ausnahmen brauchen einen eigenen ADR (siehe CODING_GUIDELINES.md §11).
- Konsequenzen: Weniger Supply-Chain-Risiko und einfache Lizenzlage, dafür wird einiges selbst gebaut (z. B. der `.cube`-Parser).

## ADR-007: Linearer, erweiterter sRGB-Working-Space in Half Float
- Status: Akzeptiert · Datum: 2026-11-15
- Kontext: Die Pipeline muss weite Farbräume (P3, ProPhoto aus RAW) und Werte > 1 (HDR, Lichter-Rettung) verlustfrei verarbeiten.
- Entscheidung: `extendedLinearSRGB`, `RGBAh`. Perzeptuelle Operationen konvertieren im Kernel explizit.
- Konsequenzen: Alle Kernel müssen mit Werten außerhalb von 0…1 umgehen können. Clamping erfolgt erst bei der Ausgabe.

## ADR-008: Metal-Kernel werden zur Laufzeit kompiliert
- Status: Akzeptiert · Datum: 2026-11-15
- Kontext: Der M0-Spike hat gezeigt: `.metal`-Dateien im Swift Package brauchen beim Build die Metal-Toolchain (eigener Download über `xcodebuild -downloadComponent MetalToolchain`), und `swift build` kompiliert sie gar nicht.
- Entscheidung: Kernel-Quelltexte liegen als Ressource (`.copy("Shaders")`) in `RenderEngine` und werden beim Start mit `CIKernel.kernels(withMetalString:)` kompiliert. `KernelLibrary.warmUp()` läuft beim App-Start im Hintergrund.
- Alternativen: Kompilierung beim Build (benötigt die Toolchain auf jedem Rechner), Kernel im App-Target (bricht Modulgrenzen).
- Konsequenzen: Kein Toolchain-Zwang, Tests laufen überall. Die erste Kompilierung dauert ca. 0,7 s (Messung M0, danach vom System gecacht). Syntaxfehler zeigen sich erst zur Laufzeit, deshalb ist der Test `kernelsCompile` Pflicht.

## ADR-009: Bearbeitungs-Versionen pro Foto im Katalog
- Status: Akzeptiert · Datum: 2026-12-09
- Kontext: Der Nutzer möchte einfach mehrere Bearbeitungen desselben Fotos anlegen und zwischen ihnen wechseln (PRODUCT_SPEC §8 „Versionen“, vorgezogen aus P2).
- Entscheidung: Versionen leben im Katalog, nicht im Rezept. `EditModel/Versions/EditVersionSet` (nie leer, eine aktive Version) und `EditVersionCoder` (JSON; jede Bearbeitung mit `RecipeCoder`, also mit allen Migrationen). `PhotoAsset.recipeData` bleibt die Bearbeitung der **aktiven** Version, damit Thumbnails, Filmstreifen, „Bearbeitet“ und Export unverändert funktionieren; `versionsData` und `versionCount` (optional, automatische SwiftData-Migration) gibt es nur bei mehr als einer Version. Lesen und Schreiben nur über `PhotoLibrary.versions(for:)` / `saveVersions(_:for:)`. Im Editor hält `EditorSession.versionSet` die Liste; `recipe` ist die aktive Bearbeitung, `currentVersions` beides zusammen.
- Alternativen: Virtuelle Kopien als eigene Katalogeinträge (wie Lightroom), was die Bibliothek mit Kacheln füllt und das Vergleichen erschwert; Versionen im `EditRecipe`, was das Rezept aufbläht, Presets und Kopieren/Einfügen verkompliziert und einen Schema-Sprung bräuchte.
- Konsequenzen: Kein Schema-Sprung des Rezepts. Wechseln, Anlegen, Umbenennen und Löschen sind nicht rückgängig zu machen; Wechseln leert den Undo-Verlauf, damit ein Undo nie eine nicht sichtbare Version ändert. Export „alle Versionen“ und Vergleich zweier Versionen folgen später.


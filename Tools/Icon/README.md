# App-Icon

Das Icon liegt als Liquid-Glass-Icon in `App/FotoEditor/AppIcon.icon` (Icon-Composer-Format).

**Motiv:** eine Foto-Scheibe (Sonnenuntergang), links farbig, rechts entsättigt, getrennt durch einen
Vorher/Nachher-Regler. Das steht für den Kern der App: nicht-destruktiv bearbeiten und vergleichen.

| Ebene | Datei | Glas | Bedeutung |
|---|---|---|---|
| Vordergrund | `divider.png` | ja | Vergleichsregler mit Griff ‹ › |
| Motiv | `after.png` | nein | bearbeitete (farbige) Hälfte |
| Motiv | `before.png` | nein | Original (graue) Hälfte |
| Hintergrund | `icon.json` → `fill` | – | dunkler automatischer Verlauf wie die Editor-UI |

## Neu erzeugen

```bash
swiftc Tools/Icon/make-icon-layers.swift -o /tmp/make-icon-layers
/tmp/make-icon-layers App/FotoEditor/AppIcon.icon/Assets
```

Danach in **Icon Composer** (Xcode ▸ Open Developer Tool) öffnen, um Glas, Schatten und die Varianten
für Dunkel, Getönt und Klar zu prüfen oder anzupassen.

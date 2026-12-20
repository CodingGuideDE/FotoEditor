<p align="center">
  <img src="website/assets/app-icon.png" alt="" width="128" height="128">
</p>

<h1 align="center">FotoEditor</h1>

<p align="center">
  <b>Photo editing, made for the Mac.</b><br>
  Non-destructive, fast, and with everything a great look needs: from RAW to film grain.
</p>

<p align="center">
  <a href="https://github.com/CodingGuideDE/FotoEditor/releases/latest/download/FotoEditor.dmg"><b>⬇︎ Download FotoEditor.dmg</b></a>
  · Version 0.1 · macOS 26 or later · Apple Silicon
</p>

| Original | Edited |
|---|---|
| ![Mountain lake with a swan, unedited](website/assets/swan-before.jpg) | ![Mountain lake with a swan, edited](website/assets/swan-after.jpg) |

## Why FotoEditor exists

For video editing, there's DaVinci Resolve: really good, and free. For photos, I couldn't find anything that worked for me, and I didn't want to pay for a Lightroom subscription. So I built my own photo app. I made it for myself, but maybe it's useful for you too.

## Features

- **Non-destructive:** Your original always stays untouched. Every change can be undone, and you can keep several versions of an edit.
- **38 presets:** from natural to film, cinematic and black & white. Adjust their strength anywhere from 0 to 150 %, and save your own presets.
- **One-click masks:** Detect the subject, a person or the background automatically, click any object, or paint your own (gradient, brush, lasso). Every tool works inside a mask.
- **Light, color, curves:** exposure, highlights and shadows, white balance with an eyedropper, HSL, tone curves and color grading with color wheels.
- **Detail and effects:** sharpening and noise reduction, plus vignette, film grain and fade.
- **Crop and geometry:** aspect ratios, straighten, rotate, flip and perspective.
- **RAW and export:** RAW files from many cameras via Apple's RAW engine. Export as JPEG, PNG, HEIC and TIFF, and depending on your system also AVIF, JPEG XL and WebP.
- **Library:** import photos, browse them grouped by day, and flip through them with the filmstrip in the editor.
- **English and German:** the app follows your system language.

## Requirements

- A Mac with Apple Silicon (M1 or later)
- macOS 26 or later
- Object masks (selecting an object with a click) require macOS 27

## Installation

1. **[Download FotoEditor.dmg](https://github.com/CodingGuideDE/FotoEditor/releases/latest/download/FotoEditor.dmg)**, open it and **drag FotoEditor into your Applications folder**.
2. **Open FotoEditor.** The first time, macOS says the app can't be verified. Click **“Done”**.
3. Open **System Settings → Privacy & Security**, scroll down and click **“Open Anyway”** next to FotoEditor. From then on, the app opens normally.

**Alternative in Terminal:** Instead of steps 2 and 3, you can unblock the app in Terminal after copying it to Applications. The command only removes the download flag from FotoEditor and changes nothing else:

```bash
xattr -dr com.apple.quarantine /Applications/FotoEditor.app
```

**Why is this needed?** FotoEditor isn't notarized by Apple yet, so macOS asks before the first launch. The app never changes your original photos: edits are stored separately, and new files are only created when you export.

All versions are available under [Releases](https://github.com/CodingGuideDE/FotoEditor/releases).

## Status and feedback

FotoEditor is an early version to try out. Bug reports and ideas are welcome as [issues](https://github.com/CodingGuideDE/FotoEditor/issues).

## Building from source

You need a recent Xcode with the macOS 26 SDK on a Mac with Apple Silicon. There are no third-party dependencies.

```bash
Tools/build.sh        # build the package and the app (warnings are errors)
Tools/test.sh         # run all tests
Tools/run.sh          # build and launch the app
Tools/package.sh      # build the release app as build/FotoEditor.dmg
```

Or open `App/FotoEditor.xcodeproj` in Xcode and run the **FotoEditor** scheme on **My Mac**.

Project layout: the app is a thin Xcode target (`App/`); almost all code lives in the local Swift package `Packages/FotoKit` (SwiftUI, Core Image and Metal, Vision, SwiftData). Specification, architecture and guidelines are in [`docs/`](docs/) (in German).

---

Example photo: my own.

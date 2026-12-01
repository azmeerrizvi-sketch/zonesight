# ZoneSight AI — Windows installer

Builds the `.exe` installer for the Saturday 2026-11-28 delivery
(SPEC-v4 §9). Run on **Windows** — this Linux VM cannot build it.

## Prerequisites (Windows build machine)

- Flutter SDK (stable) with Windows desktop enabled
  (`flutter config --enable-windows-desktop`)
- Inno Setup 6 (`ISCC` on PATH) — https://jrsoftware.org/isdl.php

## Build steps

```bat
cd app
flutter pub get
flutter analyze
flutter test
flutter build windows --release
ISCC windows\installer\zonesight-ai-setup.iss
```

The installer lands in `app\windows\installer\Output\ZoneSight-AI-Setup-1.0.0.exe`.

## What the wizard shows

1. **Welcome** — ZoneSight AI by Omnix Global, with the official logo art.
2. **License Agreement** — `LICENSE.txt` (must accept to continue).
3. **Install** — progress while files copy to `Program Files\ZoneSight AI`.
4. **Finish** — option to launch the app.

## Files in this folder

- `zonesight-ai-setup.iss` — the Inno Setup script.
- `LICENSE.txt` — the licence shown on the Terms screen.
- `wizard-image.bmp` (164×314) and `wizard-small.bmp` (55×58) — wizard art,
  resized only from the user's official ZoneSight AI logo
  (`designs/zonesight-logo-official.png`); never redrawn.
- `zonesight-icon.ico` — multi-size app icon (16/32/48/256), same source.

## Notes

- The app installs per-user (`PrivilegesRequired=lowest`); no admin rights.
- The app ships NO API key of any kind: since 2026-11-29 the AI is
  fully on-device (bundled local engines in `ai-engine\` beside the
  exe — see `lib/services/local_ai_service.dart`). The `ai-engine`
  folder must sit next to `zonesight_ai.exe` after install; the
  Inno script copies only the Flutter release output, so stage
  `ai-engine\` into the Release folder before running ISCC if the
  installer (rather than the portable folder) is the deliverable.
- The `..\build\windows\...` path in the script means: build the Flutter
  Windows release first, then run ISCC from this folder.

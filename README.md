# SoundForge

SoundForge is a SwiftUI macOS app shell for bundling output devices into multi-room groups.

## Build

```bash
swift build
```

## Create a Mac app bundle

```bash
bash scripts/build-app.sh
open .build/SoundForge.app
```

## What is implemented

- Sidebar group list with sample presets
- Per-device enable, volume, and mute controls
- Inline group rename
- Custom group icon picker
- Active-output selection state
- Menu bar extra for quick switching

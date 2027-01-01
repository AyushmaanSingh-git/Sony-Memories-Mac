# Sony Memories Mac

[![Platform](https://img.shields.io/badge/platform-macOS%20(Apple%20Silicon)-black?logo=apple)](https://github.com/AyushmaanSingh-git/Sony-Memories-Mac)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white)](https://github.com/AyushmaanSingh-git/Sony-Memories-Mac)
[![Release](https://img.shields.io/github/v/release/AyushmaanSingh-git/Sony-Memories-Mac)](https://github.com/AyushmaanSingh-git/Sony-Memories-Mac/releases)
[![License](https://img.shields.io/badge/license-MIT-blue)](LICENSE)

A lightweight, native macOS utility built in **SwiftUI** that replaces Sony's discontinued *PlayMemories Home* for fast, lossless media offloading from **Sony Cyber-shot** cameras (built and tested with the **DSC-WX150**) on Apple Silicon.

<!-- Optional: Add a 10-second screen recording GIF or screenshot here showing SD card auto-detection, live dependency badges, Dry Run preview, and progress log. -->

---

## Why I Built This

Sony's AVCHD (`.MTS`/`.m2ts`) 50p video format does not play natively in QuickTime or Finder on macOS, and Sony discontinued PlayMemories Home for modern Apple Silicon Macs. Existing workarounds either force slow, lossy re-encoding (HandBrake) or require running manual CLI scripts every time an SD card is inserted.

**Sony Memories Mac** solves this with a focused, zero-bloat native workflow: plug in the SD card, verify in Dry Run if needed, and offload everything into clean date folders with **zero video quality loss** and **guaranteed crash safety**.

---

## Key Engineering Features

* **Automatic Volume Detection:** Monitors `/Volumes` via `NSWorkspace` mount/unmount notifications for SD cards containing `DCIM` and/or `PRIVATE/AVCHD/BDMV/STREAM`, with a manual **Choose Folder…** fallback.
* **Fast Incremental Deduplication (`O(1)` Read Footprint):** Maintains a local JSON manifest (`~/Library/Application Support/SonyMemoriesMac/manifest.json`) keyed on `filename + file size + partial SHA-256 (first 64 KB + last 64 KB + 8-byte size)`. Avoids hashing multi-gigabyte video files in full while preventing duplicate imports across repeat offloads.
* **Lossless 50p AVCHD Remuxing:** Copies stills (`.jpg`, `.jpeg`, `.arw`, `.heic`) and native videos (`.mp4`, `.mov`, `.mpg`) directly, while remuxing `.MTS`/`.m2ts` clips via FFmpeg without re-encoding the H.264 video stream:
  ```bash
  ffmpeg -fflags +genpts -i input.MTS -c:v copy -c:a aac -b:a 192k -movflags +faststart output.part.mp4
  ```
  Produces QuickTime-ready 50 fps `.mp4` files with fast-start streaming metadata at disk-I/O speed rather than CPU-bound encode speed.
* **Deterministic Date Sorting (`YYYY/DD-MM-YYYY`):** Extracts capture timestamps via ExifTool using a strict metadata fallback chain (`DateTimeOriginal` → `MediaCreateDate` → `CreateDate` → filesystem `mtime`), routing files into zero-padded Day-Month-Year folders inside their year folder (e.g., `2026/17-01-2026/`, `2026/08-09-2026/`, `2027/01-01-2027/`).
* **Preflight Health Checks & Dry Run:** Live status indicators (green/orange/red) verify `/opt/homebrew/bin/ffmpeg` and `/opt/homebrew/bin/exiftool` (`13.50+`) before execution, paired with a **Dry Run** toggle, real-time progress bar, and copyable activity log.

### Verified 50p Output (DSC-WX150)

Tested directly on a real Sony Cyber-shot DSC-WX150 50p `.MTS` clip and inspected with `ffprobe`:

| Stream | Codec | Rate / Bitrate | Start Time | Duration |
| :--- | :--- | :--- | :--- | :--- |
| Video | `h264` (copied) | `50/1` fps, `~21.0 Mbps` | `0.000000s` | `55.120s` |
| Audio | `aac` | `~192 kbps` (`191972 bps`) | `0.000000s` | `55.136s` |

* Video/audio duration delta: **`0.016s`** (less than a single 50p frame).

---

## Architecture & Data Safety Guarantees

Because this tool handles irreplaceable personal media, the import pipeline is designed around three strict invariants:

1. **Strictly Read-Only Source:** The app never mutates, moves, or deletes files on the camera SD card.
2. **Atomic Writes & Crash Recovery:** FFmpeg writes output to a temporary `.part.mp4` file and atomically renames it to `.mp4` only after exit code `0` (cleaning up on failure). `manifest.json` is similarly written atomically so interrupted transfers or pulled SD cards never corrupt state.
3. **Collision-Safe Naming:** If a distinct file resolves to an existing destination path, the importer automatically appends `_1`, `_2`, etc., instead of overwriting.

```text
SD Card (/Volumes/<CARD>)
   │
   ├── Scan DCIM & PRIVATE/AVCHD/BDMV/STREAM
   ├── Compute Fingerprint (name + size + head/tail 64 KB SHA-256)
   │      └── Match in manifest.json? ──▶ Skip
   ├── Resolve Capture Date (ExifTool fallback chain) ──▶ YYYY/DD-MM-YYYY/
   ├── Copy (Stills/MP4) OR Remux via FFmpeg (.MTS ──▶ .part.mp4 ──▶ .mp4)
   └── Atomic Update to manifest.json
```

### Project Structure

```text
Sony Memories Mac/
├── MyApp.swift               # App entry point and main window configuration
├── ContentView.swift         # Single-window SwiftUI UI, tool badges, pickers, progress & log
├── Models.swift              # CLI paths, health states, media classification & manifest types
├── VolumeWatcher.swift       # /Volumes mount watcher and DCIM/AVCHD media discovery
├── ManifestStore.swift       # Actor-backed JSON manifest + partial SHA-256 hashing
├── ExifService.swift         # ExifTool 13.50+ version check and capture-date extraction
├── FfmpegRewrapper.swift     # FFmpeg health check and atomic .part.mp4 lossless remuxing
├── ImportCoordinator.swift   # Orchestrates scanning, deduping, date routing, dry runs & logging
└── Assets.xcassets/          # Minimal Dark Pro app icon and asset catalog
```

---

## Prerequisites & Setup

### Requirements
* macOS on Apple Silicon (Homebrew prefix `/opt/homebrew/bin`)
* Xcode (for building from source; or download a prebuilt zip from [Releases](https://github.com/AyushmaanSingh-git/Sony-Memories-Mac/releases))
* `ffmpeg` and `exiftool` (`13.50+`)

### Install Dependencies
```bash
brew install ffmpeg exiftool
```

### Build & Run
```bash
git clone https://github.com/AyushmaanSingh-git/Sony-Memories-Mac.git
cd Sony-Memories-Mac
open "Sony Memories Mac.xcodeproj"
```
1. Select the **`Sony Memories Mac`** target → **Signing & Capabilities**.
2. Choose your Apple Developer **Team** (Personal Team works for local use). **App Sandbox** is already disabled so the app can read `/Volumes` and invoke `/opt/homebrew/bin/ffmpeg` and `/opt/homebrew/bin/exiftool` directly.
3. Select **My Mac** and press `⌘R` to build and run.

---

## Design Scope (Intentional Non-Goals)

To keep the binary fast, predictable, and easy to audit, **Sony Memories Mac** intentionally excludes:
* Photo galleries, editing, or library databases
* Cloud sync daemons
* Automatic SD card formatting/wiping

---

## Roadmap (v1.1+)
- [ ] Unit tests for partial SHA-256 hashing, collision suffixes, and ExifTool fallback parsing
- [ ] Benchmarks comparing full-file re-encoding vs. stream-copy remuxing on Apple Silicon
- [ ] Support for customizable date folder formats (e.g., `YYYY/YYYY-MM-DD`, `M-D-YYYY`) and Intel Mac Homebrew paths (`/usr/local/bin`)

---

## License

Licensed under the [MIT License](LICENSE).

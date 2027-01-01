# Sony Memories Mac

A lightweight, native macOS utility built with SwiftUI that replaces the core offload workflow of Sony's discontinued **PlayMemories Home** for the **Sony Cyber-shot DSC-WX150** on Apple Silicon Macs.

No bloated media library. No cloud lock-in. No re-encoding. Just fast, duplicate-free importing, automatic date folders, and lossless 50p AVCHD-to-MP4 rewrapping.

---

## Why I Built This

I shoot stills and 50 fps videos on a **Sony Cyber-shot DSC-WX150**. On Windows, Sony's legacy PlayMemories Home handled the entire offload workflow effortlessly:

1. Detecting the camera or SD card automatically
2. Importing only new files without duplicates
3. Sorting shots into date-based folders
4. Converting Sony's 50p AVCHD (`.MTS`/`.m2ts`) clips into standard playable MP4s

After moving to an Apple Silicon Mac, I hit a wall: PlayMemories Home was discontinued and never ported to Apple Silicon. I couldn't find a small, single-purpose native Mac app that combined incremental duplicate-free importing, EXIF date sorting, and lossless 50p AVCHD rewrapping—so I built **Sony Memories Mac**.

---

## Features (v1)

- **Native macOS UI (SwiftUI):** Single-window utility with live CLI health indicators, progress tracking, and a selectable monospace activity log.
- **Auto-Detection + Manual Fallback:** Watches `/Volumes` via `NSWorkspace` mount/unmount notifications and automatically detects camera cards containing `DCIM` and/or `PRIVATE/AVCHD/BDMV/STREAM`, with a manual folder picker fallback.
- **Duplicate-Free Incremental Imports:** Tracks already-imported files in a local JSON manifest (`~/Library/Application Support/SonyMemoriesMac/manifest.json`) keyed by `filename + byte size + fast partial SHA-256` (first 64 KB + last 64 KB + file size). Re-plugging the camera only imports new media.
- **Automatic Date-Based Organization:** Routes imported files into `Destination/YYYY/DD-MM-YYYY/` (standard Day-Month-Year format, e.g. `2026/17-01-2026`, `2026/08-09-2026`) using ExifTool capture metadata (`DateTimeOriginal` → `MediaCreateDate` → `CreateDate`), falling back to file modification date when unavailable.
- **Lossless 50p AVCHD → MP4 Rewrapping:** Remuxes `.MTS`/`.m2ts` clips to `.mp4` with FFmpeg (`-fflags +genpts -c:v copy -c:a aac -b:a 192k -movflags +faststart`) so 50 fps Sony clips play natively in QuickTime and standard macOS players with **zero video re-encoding**.
- **Dry Run Mode:** Preview every planned copy, rewrap, and date-folder destination before writing a single byte to disk.
- **Tool Health Checks:** Verifies `/opt/homebrew/bin/ffmpeg` and `/opt/homebrew/bin/exiftool` (`13.50+` required) at launch with clear green/orange/red status indicators.

### Supported File Types

| Category | Extensions | Handling |
| :--- | :--- | :--- |
| Photos | `.jpg`, `.jpeg`, `.arw`, `.heic` | Copied as-is |
| AVCHD Video | `.mts`, `.m2ts` | Losslessly rewrapped to `.mp4` |
| Other Video | `.mp4`, `.mov`, `.mpg` | Copied as-is |

---

## Verified 50p Output (DSC-WX150)

Tested directly against real **Sony Cyber-shot DSC-WX150** 50p `.MTS` clips and verified with `ffprobe`:

| Stream | Codec | Rate / Bitrate | Start Time | Duration |
| :--- | :--- | :--- | :--- | :--- |
| Video | `h264` (copied) | `50/1` fps, `~21.0 Mbps` | `0.000000s` | `55.120s` |
| Audio | `aac` | `~192 kbps` (`191972 bps`) | `0.000000s` | `55.136s` |

- Video/audio duration delta: **`0.016s`** (less than a single 50p frame).
- Smooth 50 fps playback verified in QuickTime Player.

---

## Prerequisites

- **Apple Silicon Mac** running macOS (project configured for current macOS / Xcode 27; compatible with modern macOS SwiftUI targets)
- **Xcode** (with SwiftUI & Command Line Tools)
- **Homebrew** with `ffmpeg` and `exiftool` (`13.50+`):

```bash
brew install ffmpeg exiftool
/opt/homebrew/bin/ffmpeg -version | head -n 1
/opt/homebrew/bin/exiftool -ver
```

---

## Project Structure

```text
Sony Memories Mac/
├── MyApp.swift               # App entry point and main window configuration
├── ContentView.swift         # Single-window SwiftUI UI, tool badges, pickers, progress & log
├── Models.swift              # CLI paths, health states, media classification & manifest types
├── VolumeWatcher.swift       # /Volumes mount watcher and DCIM/AVCHD media discovery
├── ManifestStore.swift       # Actor-backed JSON manifest + fast partial SHA-256 hashing
├── ExifService.swift         # ExifTool 13.50+ version check and capture-date extraction
├── FfmpegRewrapper.swift     # FFmpeg health check and atomic .part.mp4 lossless remuxing
├── ImportCoordinator.swift   # Orchestrates scanning, deduping, date routing, dry runs & logging
└── Assets.xcassets/          # App icon and asset catalog
```

---

## Installation & Build

1. Clone this repository:
   ```bash
   git clone <your-repo-url>
   cd "Sony Memories Mac"
   ```
2. Open **`Sony Memories Mac.xcodeproj`** in Xcode.
3. Select the **`Sony Memories Mac`** target → **Signing & Capabilities**:
   - Choose your **Team** (Personal Team / Apple ID works for local use).
   - Ensure **App Sandbox** is **removed**—this personal local utility needs direct access to `/Volumes` and to execute `/opt/homebrew/bin/ffmpeg` and `/opt/homebrew/bin/exiftool` via `Process`.
4. Select **`My Mac`** as the run destination and press **`⌘R`** to build and launch.
5. *(Optional)* To install as a standalone app: in Xcode click **Product → Show Build Folder in Finder**, open `Products/Debug/`, and drag **`Sony Memories Mac.app`** into `/Applications`.

---

## Usage Workflow

1. Connect your **Sony Cyber-shot DSC-WX150** (USB Mass Storage mode) or insert its SD card.
2. Confirm both **`ffmpeg`** and **`exiftool`** status dots are **green**.
3. Click **Refresh** so the card appears in **Detected** (or click **Choose Folder…** manually).
4. Pick a **Destination Root** folder (where `YYYY/DD-MM-YYYY/` folders such as `2026/17-01-2026` or `2026/08-09-2026` will be created).
5. *(Recommended first run)* Keep **Dry Run (no files written)** toggled **ON** and click **Run Dry Test** to inspect the planned paths in the Activity Log.
6. Toggle **Dry Run** **OFF** and click **Import New Media**.
7. Re-running **Import New Media** skips already-imported files automatically (`SKIP (duplicate)`).
8. Eject the camera/SD card safely from Finder before unplugging.

---

## Safety Guarantees

- **Strictly read-only source access:** Never modifies, moves, or deletes files on your camera or SD card.
- **Atomic rewrapping:** FFmpeg writes to a hidden `.part.mp4` file and only renames it to `.mp4` on exit code `0`. Failed runs clean up the temp file and never pollute the manifest.
- **Atomic manifest writes:** `manifest.json` is written atomically so interrupted runs don't corrupt import history.
- **Filename collision protection:** If a different source file maps to an existing destination filename, `_1`, `_2`, etc. is appended rather than overwriting.

---

## License

Personal project built for macOS Apple Silicon workflows. Use and adapt freely.

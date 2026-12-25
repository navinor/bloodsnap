# Bloodshot

Bloodshot is a fast, lightweight screenshot and screen recording tool for Windows 11, written solely in [Blood](https://github.com/anomalyco/blood).

## Features

- **Direct quick-copy screenshots (`PrtSc`):** Drag a region with no toolbar, copy the image to the clipboard, and close immediately.
- **Full capture & editor (`Ctrl+PrtSc`):** Select a region, click a window, or capture a full screen. Crop, annotate, copy, or save.
- **Screen recording with MP4 and GIF output:** Capture system audio and microphone, trim timelines, crop, draw annotations, and copy or save as MP4 or animated GIF.
- **Temporary staging by default:** Neither screenshots nor recordings/GIFs are saved to your Pictures or Videos folders unless you explicitly choose Save.
- **Low-memory daemon (~1.5 MB idle):** Background tray process stays tiny and only loads graphics and media libraries inside short-lived capture sessions.

## Quick Start

1. Run `bloodshot.exe`. Bloodshot stays in the Windows notification area (check the hidden-icons flyout if Windows hides it).
2. Press **PrtSc** for a direct quick-copy screenshot with no toolbar.
3. Press **Ctrl+PrtSc** to open the full capture and editor overlay.
4. Right-click the tray icon for **Take a screenshot**, **Start recording**, **Settings**, or **Quit** (double-clicking the tray icon opens the capture overlay).

### Capture & Recording Workflow

- **Screenshot:** Drag a rectangle, click a window, or pick the full screen. By default the shot copies to the clipboard immediately and stays out of your folders unless you press Save (`Ctrl+S`), which writes a PNG to `Pictures\Screenshots`.
- **Record:** Choose Record, then pick a region, window, or screen. A minimal 3-second countdown appears at the center of the recording area before capture begins. Press Stop or **Ctrl+PrtSc** to finish (press **Esc** during the countdown to cancel).
- **Trim, Annotate & Output:** Drag the trim handles, crop the frame, or draw annotations on the recording.
  - **Copy MP4** and **Copy GIF** render your trims, crop, and annotations into a temporary file under `%LOCALAPPDATA%\Bloodshot\temp` and place it on the clipboard for pasting into apps without cluttering your Videos folder.
  - **Save MP4** (`Ctrl+S`) and **Save GIF** write the final file to `Videos\Screen Recordings`.
  - Temporary staged files are cleaned up automatically when starting new sessions and when Bloodshot starts or quits.

### Keyboard Shortcuts

| Key | Action |
|---|---|
| `PrtSc` | Direct quick-copy screenshot (no toolbar) |
| `Ctrl+PrtSc` | Open full capture and editor, or stop an active recording |
| `Esc` | Cancel countdown or close |
| `Tab`, `Enter` | Move between buttons, activate focused button |
| `Ctrl+C` | Copy current screenshot or video |
| `Ctrl+S` | Save screenshot (PNG) or save video (MP4) |
| `Ctrl+Z` | Undo last annotation |
| `Space` | Play or pause while trimming |

## Settings

Open Settings from the gear button or the tray menu. Preferences persist in `%LOCALAPPDATA%\Bloodshot\settings.ini`.

### Video

- **Quality:** `Compact`, `Balanced` (default), or `High`
- **Frame rate:** `30 fps` or `60 fps` (default)
- **Codec:** `H.264` (default) or `HEVC`

### GIF

- **Frame rate:** `10 fps`, `15 fps` (default), `24 fps`, or `30 fps`
- **Max size:** `720p` (default, 1280 px max dimension), `1080p` (1920 px), or `Original`. The 1280 px default keeps LZW-compressed GIF file sizes reasonable for sharing.

### Capture, Audio & Clipboard Toggles

- **Capture HDR screens in HDR:** Preserves HDR content on HDR displays when enabled (off by default, tonemapping to SDR).
- **Record system audio:** Records desktop audio by default (on by default).
- **Start with microphone on:** Includes microphone input at recording start (off by default).
- **Copy MP4 when recording stops:** Copies the finished MP4 to the clipboard automatically after stopping (off by default).
- **Copy screenshots automatically:** Copies captured screenshots to the clipboard right away (on by default).

## Architecture

Bloodshot splits into a resident tray daemon and ephemeral capture sessions using the same `bloodshot.exe` binary. Direct3D, Direct2D, DirectWrite, DirectComposition, DWM, Media Foundation, WinRT, COM/OLE, and WinMM DLLs are delay-loaded via linker flags in `tools\build.ps1`. While idle in the tray, the daemon only holds a hidden message window, global hotkeys, and the tray icon, using roughly 1.5 MB of memory. Pressing a hotkey spawns a child session process that exits and returns all GPU and media memory to Windows once the capture closes.

## Limits

- Recordings support regions down to `48 x 48` pixels (the selection bounding box enforces this minimum live). Regions above `146 x 66` use hardware-accelerated encoding; smaller regions fall back to the built-in software H.264 encoder.
- A capture selection stays on a single monitor.
- HEVC encoding requires Windows HEVC encoder support; if unavailable on the system, Bloodshot falls back to H.264.

## Build & Release

Requires Blood `0.0.22`, Clang 16 or newer (with `llvm-rc`), and the Windows SDK. If Blood cannot locate Clang automatically, set the `BLOOD_CC` environment variable to the full path of `clang.exe`.

### Build Locally

```powershell
blood check
blood test
powershell -ExecutionPolicy Bypass -File tools\build.ps1
```

### Package a Release

```powershell
powershell -ExecutionPolicy Bypass -File tools\release.ps1 -Version "1.0.0"
```

The release script runs `blood check` and `blood test`, builds `bloodshot.exe` with embedded icon and version metadata (`assets\bloodshot.rc`), verifies idle startup stability, packages `dist\Bloodshot-v<Version>-win64.zip` (`bloodshot.exe`, `README.md`, `LICENSE`), writes `dist\SHA256SUMS.txt`, and cleans up `.build`.

## License

Released under the [MIT License](LICENSE).

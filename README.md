<p align="center">
  <a href="https://github.com/navinor/bloodsnap/releases/latest"><img src="docs/assets/banner.png" alt="Bloodsnap: screen capture for Windows, macOS, and Linux, written in Blood" width="100%"></a>
</p>

<p align="center">
  <a href="https://github.com/navinor/bloodsnap/releases/latest"><img src="https://img.shields.io/github/v/release/navinor/bloodsnap?color=e8233f&labelColor=0b090c" alt="Latest release"></a>
  <a href="https://github.com/anomalyco/blood"><img src="https://img.shields.io/badge/blood-0.0.30-e8233f?labelColor=0b090c" alt="Blood 0.0.30"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-e8233f?labelColor=0b090c" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#use">Use</a> · <a href="#command-line">Command line</a> · <a href="#settings">Settings</a> · <a href="#build">Build</a>
</p>

Bloodsnap is a native screenshot and screen-recording app under 1 MB, written in [Blood](https://github.com/anomalyco/blood). On Windows, it trims idle memory below 1 MB, freezes the screen in 1 to 6 ms on a tested laptop so open menus stay put, and saves nothing to Pictures or Videos until you click Save.

Press **Print Screen** (`PrtSc`) to copy a region straight to your clipboard, or **Ctrl+PrtSc** to annotate or record.

<p align="center">
  <img src="docs/assets/editor.png" alt="Bloodsnap editor showing a captured region with a red rectangle, an arrow, a text note, drawing tools on the left, and Copy text, Pin, Save, and Copy below" width="860">
</p>

- Record your screen as an MP4 or GIF with system audio and a microphone, then trim, crop, or annotate the clip.
- Pin screenshots above other windows, reopen your last 16 copies, or copy text and QR codes directly inside the editor.
- Automate screenshots and recordings from a terminal or coding agent with [`bsnap`](#command-line).

## Install

Download from [Releases](https://github.com/navinor/bloodsnap/releases/latest) and verify files with `SHA512SUMS.txt`.

| System | Status | File |
|---|---|---|
| Windows 11, x64 | Supported | `Bloodsnap-Setup-….exe` or `.zip` |
| macOS 15+, Apple silicon | **Experimental**, [setup](#macos) | `Bloodsnap-…-macos-arm64.zip` |
| Linux, x86-64 (X11 or GNOME Wayland) | **Experimental**, [setup](#linux) | `.deb` or `.tar.gz` |

> [!IMPORTANT]
> **Experimental** means macOS and Linux builds have only run on virtual machines so far, never on a real Mac or Linux PC. If something breaks, [open an issue](https://github.com/navinor/bloodsnap/issues/new/choose).

### Windows

Run `Bloodsnap-Setup` (no admin rights needed) or unzip the portable `.zip`. Releases are not code-signed yet, so SmartScreen may warn you on first launch.

### macOS

Not notarized yet, so macOS asks you to allow the app once.

<details>
<summary>First-time setup, shortcuts, and file paths</summary>

1. Unzip, move `Bloodsnap.app` to Applications, and open it. Click **Done**, not **Move to Trash**.
2. Open **System Settings > Privacy & Security**, scroll to Security, and click **Open Anyway**.
3. Confirm with your password.
4. Enable Bloodsnap under **Privacy & Security > Screen & System Audio Recording**, then press a shortcut again.
5. If asked to bypass the private window picker, choose **Allow**.

Self-updates keep permissions. Manual downloads repeat steps 1 to 3.

| Key | Action |
|---|---|
| `Cmd+Shift+1` | Copy a region to your clipboard |
| `Cmd+Shift+0` | Copy the whole screen |
| `Cmd+Shift+2` | Open the capture bar, or stop recording |
| `Cmd+Shift+6` | Copy text directly from a region |

Saves go to `Pictures/Screenshots` and `Movies/Screen Recordings`, and settings live in `~/Library/Application Support/Bloodsnap/settings.ini`.

</details>

### Linux

Works on X11, and on GNOME Wayland for screen and region capture.

<details>
<summary>Packages, Wayland limits, and file paths</summary>

- On Ubuntu 22.04+ or Debian 12+, install or update with `sudo apt install ./bloodsnap_*_amd64.deb`.
- On other distros, unpack the `.tar.gz` and run `bloodsnap`. Recording needs `ffmpeg`, updates need `curl`, text selection needs `tesseract-ocr`, and Wayland recording needs PipeWire.
- GNOME Wayland prompts once for screenshots, once per screen for recordings, and on GNOME 48+ once for shortcuts. Older GNOME uses three custom shortcuts printed on launch.
- Window click-picking and fractional scaling are not supported on Wayland yet, and full-screen recordings hide the recording bar.
- Saves go to `Pictures/Screenshots` and `Videos/Screen Recordings`. Settings live in `~/.local/share/Bloodsnap/settings.ini`.

</details>

### Updates

Bloodsnap checks GitHub daily for signed releases and updates automatically when idle. You can also click **Update to v…** in the tray menu or turn off **Auto-update** in Settings.

Bloodsnap only goes online for updates and the optional 6 MB PaddleOCR download. It sends no telemetry, and `bsnap` never goes online.

## Use

Double-click the tray icon to capture, or right-click it for the menu.

| Key | Action |
|---|---|
| `PrtSc` | Copy a region straight to your clipboard |
| `Alt+PrtSc` | Copy the whole screen under the pointer |
| `Ctrl+PrtSc` | Open the full capture bar, or stop a recording |
| `Shift+PrtSc` | Copy text directly from a region |
| `V` `P` `H` `E` `R` `O` `L` `A` `T` `B` `C` | Select, pen, highlighter, eraser, rectangle, oval, line, arrow, text, blur, crop |
| `Space` | Play or pause while trimming a clip |
| `Esc` | Finish typing, deselect, cancel, or close |

- With Select (`V`), rest your pointer on a screenshot to select text or click QR codes locally, or click **Copy text** in the editor (click to copy all text, or drag a box to copy a region). On Windows without an OCR pack, Bloodsnap offers [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR).
- Press `B` again or right-click Blur to switch to **Black out** for hiding passwords.
- Windows saves to `Pictures\Screenshots` and `Videos\Screen Recordings`. Over elevated windows, use `Ctrl+PrtSc` or choose **Restart as administrator** in the tray menu.

## Command line

`bsnap` is Bloodsnap's headless CLI for scripts and coding agents. Enable **Allow agent capture** in **Settings > General** (or set `agent_capture=on` in `settings.ini`) to allow captures.

```console
$ bsnap shot -o screen.png
/home/you/demo/screen.png

$ bsnap record --seconds 5 --sound --microphone 0 -o talk.mp4 --json
{"path":"/home/you/demo/talk.mp4","width":1920,"height":1080,"seconds":5.0}
```

Run `bsnap --help` for all options and exit codes.

<details>
<summary>Visibility and PATH setup</summary>

- `bsnap` shows no on-screen indicator while capturing, except GNOME Wayland's orange top-bar button during recording.
- On Windows, tick **Add bsnap command-line tool to PATH** in the installer and open a new terminal.
- On Linux, `.deb` adds `bsnap` to PATH. From `.tar.gz`, link it with `ln -s "$PWD/bsnap" ~/.local/bin/`.
- On macOS, link it with `ln -s /Applications/Bloodsnap.app/Contents/MacOS/bsnap ~/.local/bin/`.

</details>

## Settings

<img src="docs/assets/settings.png" alt="Bloodsnap settings panel on the Recording tab showing quality, frame rate, codec, audio, microphone, and auto-copy options" width="380" align="right">

Open Settings from the gear button or the tray menu. Windows saves settings in `%LOCALAPPDATA%\Bloodsnap\settings.ini`.

- **General:** Rebind shortcuts, toggle automatic copying, previews, updates, and **Allow agent capture**, plus HDR and text recognition on Windows.
- **Recording:** Pick quality, frame rate, codec, **Skip audio effects**, and **Auto-copy MP4**, or open **Microphone** to choose an input and monitor through headphones.
- **GIF:** Choose frame rate (10 to 30 fps) and max size (`720p`, `1080p`, or `Original`).

<br clear="right">

## Build

Requires [Blood](https://github.com/anomalyco/blood) `0.0.30`.

**Windows** (Clang 16+ with `llvm-rc`, MSVC build tools, Windows SDK):

```powershell
blood check
blood test --skip-tag gpu --skip-tag linux --skip-tag macos --skip-tag perf
powershell -ExecutionPolicy Bypass -File tools\build.ps1
```

**macOS** (Xcode command line tools):

```sh
blood test --skip-tag gpu --skip-tag windows --skip-tag linux --skip-tag perf
bash tools/macos/package.sh
```

**Linux** (Clang 16+ and dev headers on Debian/Ubuntu):

```sh
sudo apt install clang lld libx11-dev libx11-xcb-dev libxext-dev libxrandr-dev libxfixes-dev libxcomposite-dev libxi-dev libcairo2-dev libpango1.0-dev libdbus-1-dev libpulse-dev ffmpeg
blood test --skip-tag gpu --skip-tag windows --skip-tag macos --skip-tag perf
bash tools/linux/package.sh
```

Plain `blood test` also runs `gpu` and `perf` tests, which capture your screen and overwrite your clipboard.

## Contribute

Found a bug or have an idea? [Open an issue](https://github.com/navinor/bloodsnap/issues/new/choose). See [CONTRIBUTING.md](CONTRIBUTING.md) for codebase layout, tests, releases, and porting guides.

## License

[MIT](LICENSE). Bloodsnap is an independent project and is not affiliated with Blood.

<p align="center">
  <a href="https://github.com/navinor/bloodsnap/releases/latest"><img src="docs/assets/banner.png" alt="Bloodsnap: screen capture for Windows, macOS and Linux, written entirely in Blood" width="100%"></a>
</p>

<p align="center">
  <a href="https://github.com/navinor/bloodsnap/releases/latest"><img src="https://img.shields.io/github/v/release/navinor/bloodsnap?color=e8233f&labelColor=0b090c" alt="Latest release"></a>
  <a href="https://github.com/anomalyco/blood"><img src="https://img.shields.io/badge/blood-0.0.28-e8233f?labelColor=0b090c" alt="Blood 0.0.28"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-e8233f?labelColor=0b090c" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#use">Use</a> · <a href="#command-line">Command line</a> · <a href="#settings">Settings</a> · <a href="#how-it-works">How it works</a> · <a href="#build">Build</a>
</p>

A native screenshot and screen-recording app in under 1 MB, with zero Electron or runtime bloat, written in [Blood](https://github.com/anomalyco/blood).

On Windows, Bloodsnap freezes your screen within 1 to 6 ms of the hotkey, so menus and tooltips stay where they were when you pressed the key. Press **Print Screen** (`PrtSc`) to drag straight to your clipboard, or **Ctrl+PrtSc** to annotate or record.

<p align="center">
  <img src="docs/assets/editor.png" alt="The Bloodsnap editor: a selected region of code with a red rectangle, an arrow and a text note, the drawing tools, color, size and undo on the left, and the Save and Copy buttons below" width="860">
</p>

### Why Bloodsnap

- **Instant capture, tiny footprint.** Single native executable under 1 MB that trims its idle RAM below 1 MB on Windows after five idle seconds, releases GPU memory, and runs recording and trimming in a separate worker process that exits when the clip closes. Idle RAM is about 10 MB on Linux and 14 MB on macOS.
- **Two-speed workflow.** `PrtSc` copies a region, and `Alt+PrtSc` the whole screen, to your clipboard with no toolbar and no files written to disk, then shows a small preview to edit, save, or pin it. `Ctrl+PrtSc` opens the full capture bar for markup or recording.
- **4K 120 fps recording and built-in clip editor.** Hardware-accelerated H.264/HEVC MP4 and GIF recording on Windows. Toggle system audio and microphone right under Record, then trim, crop, or draw on your clip before saving or copying.
- **Pin, reuse, and read screenshots.** Keep one above your other windows, open any of the last 16 again, or copy the text or QR code in it.
- **Live microphone mixer.** Pick any input, set gain from 0 to 200%, watch a real-time dB meter with peak hold, and monitor through headphones inside Settings.
- **Clean folders by default.** Nothing lands in Pictures or Videos until you click Save.
- **First-class CLI for people and agents.** [`bsnap`](#command-line) captures screens, occluded windows, and timed recordings with audio and `--json` output, gated by an opt-in switch in Settings.

## Install

Download from the [releases page](https://github.com/navinor/bloodsnap/releases/latest). Verify any file with `SHA512SUMS.txt` in the same release. From then on, Bloodsnap [updates itself](#updates).

| System | Status | File |
|---|---|---|
| Windows 11, x64 | Supported | `Bloodsnap-Setup-….exe` or `.zip` |
| macOS 15+, Apple silicon | **Experimental**, [setup](#macos) | `Bloodsnap-…-macos-arm64.zip` |
| Linux, x86-64 (X11 or GNOME Wayland) | **Experimental**, [setup](#linux) | `.deb` or `.tar.gz` |

> [!IMPORTANT]
> **Experimental** means macOS and Linux builds have only run on virtual machines so far, never on a real Mac or Linux PC. If something breaks, please [open an issue](https://github.com/navinor/bloodsnap/issues/new/choose).

### Windows

Run `Bloodsnap-Setup` (installs per-user, no administrator rights needed). For a portable copy, unzip the `.zip` and run `bloodsnap.exe` (`bsnap.exe` sits beside it).

> [!NOTE]
> Releases are not code-signed yet, so Windows SmartScreen may warn you on first launch.

### macOS

Support for macOS is **experimental**. Because the build is not notarized, macOS requires allowing the app once after download.

<details>
<summary>First-time setup, shortcuts, and file paths</summary>

1. Unzip, move `Bloodsnap.app` to Applications, and open it. Choose **Done** (not **Move to Trash**).
2. Open **System Settings > Privacy & Security**, scroll to Security, and click **Open Anyway** (available for [about an hour](https://support.apple.com/guide/mac-help/mh40616/mac) after step 1).
3. Confirm with your password.
4. Enable Bloodsnap under **Privacy & Security > Screen & System Audio Recording**, then press the shortcut again.
5. If macOS asks whether Bloodsnap may bypass the system private window picker, choose **Allow**.

When Bloodsnap updates itself, you don't repeat these steps. If you download a new version by hand, repeat steps 1 to 3. Screen recording permission carries over because every build shares [the same certificate](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements). If Bloodsnap is already listed but cannot see the screen, remove it with `-` and add it again.

Bloodsnap sits in the menu bar.

| Key | Action |
|---|---|
| `Cmd+Shift+1` | Copy a region, with no toolbar |
| `Cmd+Shift+0` | Copy the whole screen |
| `Cmd+Shift+2` | Open the full capture bar, or stop a recording |
| `Cmd+C`, `Cmd+S`, `Cmd+Z` | Copy, save, undo |

- **Shortcuts:** Support Command, Option, Control, and Shift.
- **Files:** Screenshots save to `Pictures/Screenshots`, recordings to `Movies/Screen Recordings`, and settings to `~/Library/Application Support/Bloodsnap`.
- **Microphone:** On first use, macOS prompts for access. Recording continues and the microphone joins once allowed.
- **HDR:** Screens are captured in SDR.

</details>

### Linux

Support for Linux is **experimental**. Everything works on X11; on Wayland, GNOME is supported for screen and region capture.

<details>
<summary>Packages, Wayland notes, shortcuts, and file paths</summary>

- **Ubuntu 22.04+ / Debian 12+:** `sudo apt install ./bloodsnap_*_amd64.deb` (installs `ffmpeg`, `curl`, and a desktop entry). Run the same command with a newer file to update.
- **Other distros (glibc 2.34+, e.g. Fedora):** Unpack the `.tar.gz` and run `bloodsnap`. Requires `libX11`, `libX11-xcb`, `libxcb`, `libXext`, `libXrandr`, `libXfixes`, `libXcomposite`, `libXi`, `cairo`, `pango`/`pangocairo`, `GLib`, `D-Bus`, `libpulse` (for sound), `ffmpeg` (for recording), `curl` (for updates), and PipeWire on Wayland.
- **Encoding:** Uses NVIDIA NVENC, VAAPI on AMD/Intel (untested on real hardware), or CPU fallback. HEVC requires a supported GPU or `ffmpeg` with `libx265`.
- **GNOME on Wayland:**
  - GNOME prompts once for screenshots, once per screen for recordings (leave "Remember this selection" on), and on GNOME 48+ once for global shortcuts. Older GNOME versions need three custom keyboard shortcuts (Bloodsnap prints the commands). If your full capture shortcut uses `--screenshot`, change it to `--capture` to skip the 300 ms launcher menu delay.
  - Whole-screen recordings (or tight regions) hide the recording bar so it stays out of the video; Bloodsnap tells you how to stop before recording starts.
  - Window click-picking is unavailable; drag a region instead. Fractional scaling (e.g. 125%) is not supported yet; use uniform 100% or 200%.
- **Shortcuts on X11:** If your desktop already binds `PrtSc`, Bloodsnap picks a free shortcut (such as `Ctrl+Shift+PrtSc`) and tells you. To reclaim `PrtSc`, unbind it in your desktop settings first.
- **Tray icon on plain GNOME:** Without AppIndicator, right-click Bloodsnap in the dash or app list for Capture, Record, Settings, and Quit.
- **Files:** Screenshots and recordings go to Pictures and Videos; settings live in `~/.local/share/Bloodsnap/settings.ini`.

</details>

### Updates

Bloodsnap looks for a new version on GitHub a minute after it starts and once a day after that. It downloads the update in the background, then installs it and restarts when nobody has touched the keyboard or mouse for 5 minutes, or for 4 hours if there are [recent screenshots](#use), because a restart clears them. It never interrupts a capture, a recording, or an edit, and the tray menu has **Update to v…** if you don't want to wait.

- **Update automatically:** Turn it off in Settings under General. Bloodsnap then still looks once a day, but downloads nothing until you click **Update to v…**.
- **Signed releases:** Bloodsnap only installs files that the release key signed.
- **Installed from the `.deb`, or in a folder you can't change:** Bloodsnap can't replace itself there, so **Update to v…** opens the download page. That includes a Mac app that you open from Downloads, so move it to Applications first.
- **Privacy:** Bloodsnap only goes online for updates, and once for PaddleOCR if you turn it on. It downloads files from GitHub and sends nothing about you or your PC. `bsnap` never goes online.

## Use

Bloodsnap runs in the notification area (tray). Double-click the icon to capture, or right-click for the menu.

| Key | Action |
|---|---|
| `PrtSc` | Copy a region directly to clipboard (no toolbar) |
| `Alt+PrtSc` | Copy the whole screen that the pointer is on |
| `Ctrl+PrtSc` | Open the full capture bar, or stop a recording |
| `Esc` | Finish a text, stop drawing, deselect a shape, close, cancel countdown, or cancel GIF export |
| `Ctrl+C` | Copy screenshot or video |
| `Ctrl+S` | Save screenshot (PNG) or video (MP4) |
| `Ctrl+Z`, `Ctrl+Y` | Undo or redo the last change |
| `Delete`, `Backspace` | Delete the selected shape |
| Arrow keys | Move the selected shape by 1 px, or by 10 px with `Shift` |
| `Ctrl+D` | Duplicate the selected shape |
| `Shift` while dragging | Make a square or a circle, keep a line at 45°, turn in steps of 15°, or move along one axis |
| `V` `P` `H` `E` `R` `O` `L` `A` `T` `B` `C` | Select, pen, highlighter, eraser, rectangle, oval, line, arrow, text, blur, crop |
| `Space` | Play or pause while trimming |
| `Tab`, `Enter` | Move between buttons, press one |

- **Screenshots:** Drag a region, click a window, or choose full screen. Mark up with pen, highlighter, shapes (rectangle, oval, line, arrow), text, blur, black-out, and crop. With the pointer at the top of the tools, select a shape or a text to move, resize, or rotate it, or drag the border of the capture to move that. Saves to `Pictures\Screenshots`.
- **Preview:** After `PrtSc` or `Alt+PrtSc`, a small thumbnail stays in the corner for 3 seconds, or for as long as the pointer is on it. Click it to open the editor, hover for Save, Pin, and Close, or right-click to dismiss it. It never takes the focus from your app.
- **Recent screenshots:** The clock button in the capture bar (or **Recent screenshots** in the tray menu) shows the last 16 pictures you copied. Click one to reopen it in the editor, hover a tile to Copy or Pin directly, or click **Clear** to wipe the list. They are kept in memory only and are gone when Bloodsnap quits. Recordings aren't in the list.
- **Pin:** **Pin** keeps the picture above other windows. Drag it to move it, hover for the top-right close button, or double-click it to close it. While one is open, Bloodsnap waits with updates.
- **Select text and QR codes:** With the Select tool (`V`), rest the pointer on the screenshot for a moment, then drag over its text (or press `Ctrl+A` to select all text) and press `Ctrl+C` to copy it without leaving the editor. Double-click selects a word and triple-click selects a line. Detected QR codes show subtle corner brackets; hover to preview and click to copy. The picture never leaves your computer. Windows uses the text recognition of your languages (Settings > Time & language > Language & region). If it has none, Bloodsnap offers [PaddleOCR](https://github.com/PaddlePaddle/PaddleOCR), a 6 MB download that runs on your PC and only while it reads. You can switch under **Settings > General > Text recognition**. Linux needs `tesseract-ocr`.
- **Blur or black out:** Press `B` again, click the active blur button, or right-click it to switch between blur and black-out. Use black-out for passwords and anything else that must stay hidden, because large text can still be readable through a blur.
- **Text:** `Enter` starts a new line, and `Esc` or a click elsewhere finishes. Select by dragging, with a double-click, or with `Shift` and the arrow keys, then type, copy, cut, or paste. Double-click a finished text to change it. The bar below it switches between plain, on a label, and outlined.
- **Eraser:** It removes whole strokes and shapes, or only the pixels under it. **Size** sets how wide it is. What you erase from a shape moves along with it. The screenshot itself stays as it is.
- **Recordings:** Click **Record**, toggle speakers and microphone right below it, then pick a region, window, or screen. After a 3-second countdown, record and stop; then trim, crop, or draw on the clip and copy or save as MP4 or GIF. Saves to `Videos\Screen Recordings`.
- **Admin windows on Windows:** Windows blocks unmodified `PrtSc` while an elevated window (like Task Manager) is focused. Use `Ctrl+PrtSc`, or pick **Restart as administrator** from the tray menu.

## Command line

`bsnap` is the headless CLI companion to Bloodsnap, built for both humans and coding agents. It runs with or without the tray app open, creates no overlay window, and prints plain tab-separated text or `--json`.

**Opt-in permission lock:** Open Settings and, under General, enable **Let agents capture screen and sound**. While off, `bsnap` refuses `windows`, `shot`, and `record` (only `screens`, `microphones`, and `--help` run).

```console
$ bsnap windows
6291468	20,60,888,542	Terminal
4194327	980,120,262,385	Calculator

$ bsnap shot --window 4194327 -o calculator.png
/home/you/demo/calculator.png

$ bsnap microphones
0	default
1	USB Microphone
2	Headset

$ bsnap record --seconds 5 --sound --microphone 0 -o talk.mp4 --json
{"path":"/home/you/demo/talk.mp4","width":1920,"height":1080,"seconds":5.0}
```

Run `bsnap --help` for the complete reference (targets, sound flags, GIFs, output schema, and exit codes).

<details>
<summary>Sound options, platform notes, and headless server setup</summary>

- **Sound:** Recordings are silent by default. Add `--sound` for system audio, `--microphone ID` for a microphone by ID or name from `bsnap microphones` (`0` or `default` uses the settings choice), and `--volume 0..200` for microphone gain. `--sound` follows the setting **Bypass processing**.
- **Visibility:** `bsnap` shows no on-screen indicator while capturing (except GNOME Wayland's orange top-bar indicator during recording). Only enable it for agents you trust.
- **Headless servers:** Set `agent_capture=on` in `settings.ini`.
- **Windows:** The installer adds `bsnap` to your PATH when ticked (open a new terminal afterward).
- **Linux:** Works fully on X11. On GNOME Wayland, `windows` and `--window` are unavailable; GNOME prompts once for screenshots and once per screen for recordings (separate from Bloodsnap). The `.deb` installs `bsnap` to PATH; from `.tar.gz`, run `ln -s "$PWD/bsnap" ~/.local/bin/`. `bsnap` is itself a link to `bloodsnap`, so keep both in the same folder.
- **macOS:** Symlink from inside the bundle: `ln -s /Applications/Bloodsnap.app/Contents/MacOS/bsnap ~/.local/bin/`. Screen and microphone permissions belong to the host app running `bsnap` (such as Terminal).

</details>

## Settings

<img src="docs/assets/settings.png" alt="The settings panel on its Recording tab, with video quality, frame rate and codec, switches for system audio and automatic copying, and the way to the microphone page, beside the tabs General and GIF" width="400" align="right">

Open Settings from the gear button or the tray menu. Highlights follow your OS accent color.

- **General:** Shortcuts, automatic copying of screenshots, HDR, access for agents, automatic [updates](#updates), and the preview after a quick copy.
  - **Shortcuts:** Click any binding and press your new key combo (choosing another action's binding swaps them).
  - **HDR (Windows):** Off by default; HDR monitors are tone-mapped to SDR unless enabled.
  - **Let agents capture screen and sound:** Off by default; unlocks [`bsnap`](#command-line).
- **Recording:** Quality (Compact, Balanced, High), frame rate (30, 60, 120 fps), codec (H.264 or HEVC), system audio, and automatic copying of the finished MP4.
  - **Bypass processing:** On by default. System audio is recorded before equalizers and effects, so they apply only once, when you play the clip. Turn it off to record what the speakers play. It doesn't change the microphone.
    - On Windows, it uses WASAPI process loopback to skip endpoint effects such as Equalizer APO or Dolby. The recording then also includes apps playing to other outputs.
    - On Linux, it taps application playback streams natively via PipeWire (`libpipewire-0.3`), skipping EasyEffects, JamesDSP, PipeWire filter chains (including smart filters), and LADSPA sinks (JACK-native clients are not captured). On PulseAudio-only systems, it falls back to recording a virtual sink that feeds the speakers.
    - On macOS, when the default output is a virtual device (such as eqMac, Background Music, Boom 3D, or BlackHole), it uses a device-scoped Core Audio Process Tap to record only the clean app audio without the equalizer's doubled copy; apps sent directly to another output device aren't included. Tap-based equalizers using private taps (such as SoundSource ARK) cannot be distinguished from call apps.
- **Recording > Microphone:** Dedicated channel view with device picker, 0 to 200% vertical fader, live blue-to-red dB meter with 2-second peak hold, and headphone monitoring button. Falls back to **System default** if your chosen mic is unplugged.
- **GIF:** Frame rate (10 to 30 fps) and max size (`720p` / 1280 px default, `1080p`, or `Original`).

Settings are stored in `settings.ini` (`%LOCALAPPDATA%\Bloodsnap` on Windows, `~/Library/Application Support/Bloodsnap` on macOS, `~/.local/share/Bloodsnap` on Linux).

<br clear="right">

<details>
<summary>Windows recording limits</summary>

- Recordings match the pixel size of the selected area (4K recording requires a 4K screen); minimum size is 48 x 48 pixels on a single monitor.
- 120 fps works up to 3840 x 2160 on Windows 11 24H2+ with a capable hardware encoder, capped by your display's refresh rate. Larger areas record at 60 fps.
- If your GPU cannot encode the chosen size in the selected codec, Bloodsnap falls back to the other codec (for example, 4K 120 fps encodes as HEVC on a tested RTX 5060 laptop).

</details>

## How it works

On Windows, Bloodsnap initializes Direct3D once at startup (avoiding a ~160 ms cold start on every shot) and reads the next presented frame via Desktop Duplication (1 to 6 ms at 2560 x 1600 on a tested RTX 5060 laptop). HDR capture, rotated monitors, secondary GPUs, and video recordings use Windows Graphics Capture.

The editor repaints only the parts of a frame that changed, on every system. A 1080p frame with six marks takes about 0.3 ms on the same laptop.

Recording and trimming run in a separate worker process that exits as soon as the clip closes, returning all media memory to the OS.

On macOS, Bloodsnap uses ScreenCaptureKit and AVFoundation. On Linux, capture runs through X11 or GNOME's desktop portal and PipeWire on Wayland, with `ffmpeg` for encoding. On both, `bsnap` is the same program as Bloodsnap under another name. See [CONTRIBUTING.md](CONTRIBUTING.md) for the platform architecture.

## Build

Requires [Blood](https://github.com/anomalyco/blood) `0.0.28`.

**Windows** (Clang 16+ with `llvm-rc`, MSVC build tools, Windows SDK; set `BLOOD_CC` to `clang.exe` if needed):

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

> [!NOTE]
> Tests tagged `gpu` record real videos and overwrite your clipboard, and tests tagged `perf` measure speed and capture your screen. Plain `blood test` runs them too.

## Contribute

Found a bug or have an idea? [Open an issue](https://github.com/navinor/bloodsnap/issues/new/choose). See [CONTRIBUTING.md](CONTRIBUTING.md) for codebase layout, tests, releases, and porting guides.

## License

[MIT](LICENSE). Bloodsnap is an independent project and is not affiliated with Blood.

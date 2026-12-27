<p align="center">
  <a href="https://github.com/navinor/bloodsnap/releases/latest"><img src="docs/assets/banner.png" alt="Bloodsnap: screen capture for Windows, macOS and Linux, written entirely in Blood" width="100%"></a>
</p>

<p align="center">
  <a href="https://github.com/navinor/bloodsnap/releases/latest"><img src="https://img.shields.io/github/v/release/navinor/bloodsnap?color=e8233f&labelColor=0b090c" alt="Latest release"></a>
  <a href="https://github.com/anomalyco/blood"><img src="https://img.shields.io/badge/blood-0.0.24-e8233f?labelColor=0b090c" alt="Blood 0.0.24"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-e8233f?labelColor=0b090c" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#install">Install</a> · <a href="#use">Use</a> · <a href="#command-line">Command line</a> · <a href="#settings">Settings</a> · <a href="#how-it-works">How it works</a> · <a href="#build">Build</a>
</p>

**Bloodsnap is quick.** On Windows, it grabs your screen within a few milliseconds of the key press, so you get the moment you meant to catch. The app is about 650 KB.

Press **Print Screen** (`PrtSc`), drag, and the picture is on your clipboard. Press **Ctrl+PrtSc** to mark it up, or to record that part of the screen as an MP4 or GIF.

<p align="center">
  <img src="docs/assets/editor.png" alt="The Bloodsnap editor: a selected region of code with a red box, an arrow and a text note, the drawing tools, color and undo on the left, and the Save and Copy buttons below" width="860">
</p>

- **Records up to 120 fps** on Windows, including at 4K, with system audio and your microphone.
- **Edits before you share.** Draw, highlight, blur and crop, on screenshots and on recordings. Trim a clip and export it as MP4 or GIF.
- **Keeps your folders clean.** Nothing lands in Pictures or Videos until you press Save.
- **Has a command line, for people and agents.** `bsnap` takes screenshots and records from a terminal or a script, once you allow it in the settings.
- **Stays out of the way.** It is a small icon in the notification area, and on Windows it hands its memory back after five idle seconds.

## Install

Everything is on the [releases page](https://github.com/navinor/bloodsnap/releases/latest).

| System | Status | File |
|---|---|---|
| Windows 11, x64 | Supported | `Bloodsnap-Setup-….exe` or `.zip` |
| macOS 15 or newer, Apple silicon | **Experimental**, [see below](#macos) | `Bloodsnap-…-macos-arm64.zip` |
| Linux, x86-64, with X11 or GNOME on Wayland | **Experimental**, [see below](#linux) | `.deb` or `.tar.gz` |

> [!IMPORTANT]
> Experimental means that Bloodsnap has only run on virtual machines with that system so far, never on a real Mac or Linux PC. If something doesn't work, please [open an issue](https://github.com/navinor/bloodsnap/issues/new/choose).

You can check any download against `SHA256SUMS.txt` in the same release.

### Windows

Download `Bloodsnap-Setup` from the [latest release](https://github.com/navinor/bloodsnap/releases/latest) and run it. It installs for your user only, so it needs no administrator rights. To update, quit Bloodsnap from its tray icon and run the newer setup.

If you prefer no installer, take the `.zip` and run `bloodsnap.exe` from anywhere. `bsnap.exe` next to it is the [command line](#command-line). Its captures have to be turned on in Bloodsnap once.

> [!NOTE]
> Releases are not code-signed yet, so Windows SmartScreen may warn you the first time.

### macOS

Support for macOS is experimental. The app has no paid Apple signature, so macOS blocks a downloaded copy until you allow it:

1. Unzip it, move `Bloodsnap.app` to Applications and open it. macOS says it can't check the app. Choose **Done**, not **Move to Trash**.
2. Open **System Settings > Privacy & Security**, scroll down to Security and choose **Open Anyway**. The button is there for [about an hour](https://support.apple.com/guide/mac-help/mh40616/mac) after step 1.
3. Confirm with your password.
4. Bloodsnap asks to record the screen and audio. Turn it on under **Privacy & Security > Screen & System Audio Recording**, then press the shortcut again.
5. If macOS says Bloodsnap wants to "bypass the system private window picker", choose **Allow**. Bloodsnap uses its own window picker.

After an update, repeat steps 1 to 3. The permission from step 4 stays, because every build has [the same certificate](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements). If Bloodsnap is already in the list but can't see the screen, remove it with the minus button and add it again.

Bloodsnap sits in the menu bar. Click its icon for the menu.

| Key | Action |
|---|---|
| `Cmd+Shift+1` | Copy a region, with no toolbar |
| `Cmd+Shift+2` | Open the full capture bar, or stop a recording |
| `Cmd+C`, `Cmd+S`, `Cmd+Z` | Copy, save, undo |

Shortcuts can use Command, Option, Control and Shift.

- **Files.** Screenshots go to `Pictures/Screenshots`, recordings to `Movies/Screen Recordings`, and settings to `~/Library/Application Support/Bloodsnap`.
- **Microphone.** The first time you turn it on, macOS asks. The recording goes on, and the microphone joins in once you choose **Allow**.
- **HDR.** Screens are always captured in normal colors.

### Linux

Support for Linux is experimental. Everything works in an X11 session. On Wayland, which is the default session on current Ubuntu and Fedora, Bloodsnap works with GNOME:

- GNOME asks once whether Bloodsnap may take pictures of the screen.
- GNOME 48 or newer asks once for the two shortcuts. Older versions can't, so Bloodsnap tells you which two commands to add as custom shortcuts in the keyboard settings.
- For recordings, GNOME asks once for each screen whether Bloodsnap may share it. Choose the screen you want to record. It keeps the answer if you leave "Remember this selection" on.
- GNOME records every window, so a recording of the whole screen, or of a region without room next to it, has no recording bar. Bloodsnap tells you first how to stop it. If you drag the bar into the region, it is in the video.
- You can't pick a window with a click. Drag over it instead.
- Fractional scaling, such as 125%, doesn't work. Use 100% or 200%, and the same on every screen.

Bloodsnap says what to do when a picture or a recording can't work, and also on other Wayland desktops. For everything else, choose an X11 or Xorg session on the login screen if your desktop still has one.

- The `.deb` is for Ubuntu 22.04 or newer and Debian 12 or newer: `sudo apt install ./bloodsnap_*_amd64.deb`. To update, do the same with the newer file.
- The `.tar.gz` is for other systems with glibc 2.34 or newer, such as Fedora. It needs libX11, libX11-xcb, libxcb, libXext, libXrandr, libXfixes, libXcomposite, libXi, cairo, pango with pangocairo, GLib, D-Bus and libpulse, which most desktops have. Unpack it anywhere and run `bloodsnap`.
- Recording needs the `ffmpeg` program, and PipeWire on Wayland. The `.deb` installs `ffmpeg` for you, and GNOME has PipeWire. It encodes on an NVIDIA card, or on an AMD or Intel one through VAAPI (not tested on a real card yet), and on the processor if that doesn't work. HEVC needs one of those cards or an `ffmpeg` with libx265; without them, recordings are H.264.

Most Linux desktops use Print Screen themselves. In an X11 session, Bloodsnap then takes the next free key, such as `Ctrl+Shift+PrtSc`, and tells you which. To use Print Screen, turn it off in your desktop first (in GNOME: Settings > Keyboard > View and Customize Shortcuts > Screenshots), then pick it in Bloodsnap's settings.

Plain GNOME shows no tray icons without the AppIndicator extension. Right-click Bloodsnap in the dash or the app list instead: its menu takes a screenshot, starts a recording, opens the settings or quits. The `.deb` adds that entry for you.

Saved files go to your Pictures and Videos folders. Settings are in `~/.local/share/Bloodsnap/settings.ini`.

## Use

Bloodsnap lives in the notification area. If you can't see it, look in the hidden-icons flyout. Double-click the icon to capture, or right-click it for the menu.

| Key | Action |
|---|---|
| `PrtSc` | Copy a region, with no toolbar |
| `Ctrl+PrtSc` | Open the full capture bar, or stop a recording |
| `Esc` | Close, or cancel the countdown |
| `Ctrl+C` | Copy the screenshot or video |
| `Ctrl+S` | Save the screenshot as PNG, or the video as MP4 |
| `Ctrl+Z` | Undo the last mark |
| `Left`, `Right` | Move the caret in the text tool |
| `Space` | Play or pause while trimming |
| `Tab`, `Enter` | Move between buttons, press one |

You can change the first two in [Settings](#settings).

Windows blocks shortcuts without `Ctrl` or `Alt`, such as plain `PrtSc`, while an administrator window like Task Manager is in front. Use `Ctrl+PrtSc` there, or choose **Restart as administrator** from the tray menu.

**Screenshots.** Drag a region, click a window, or pick the full screen. Saved files go to `Pictures\Screenshots`.

**Recordings.** Choose Record, turn the speakers and the microphone on or off below it, then pick a region, window or screen. Recording starts after a three-second countdown. When you stop, trim the clip, crop it or draw on it, then copy or save it as MP4 or GIF. Saved files go to `Videos\Screen Recordings`.

Drag the capture bar or the recording bar to move it out of the way.

### Command line

`bsnap` is Bloodsnap for the terminal, for people and agents. It lists screens and windows, takes a picture of one, and records for a fixed number of seconds. It opens no window and works whether Bloodsnap runs or not.

**Allow it first.** Open Bloodsnap's settings and turn on **Let agents capture screen and sound**. It is off by default, and it counts for you too: until you turn it on, your own `bsnap` commands are refused as well, except `bsnap screens`, `bsnap microphones` and `bsnap --help`. This is a courtesy lock: it stops an agent that plays by the rules. A program that runs under your account can read your screen or change the setting without asking.

Take a picture in five seconds, with time to open a menu first:

```console
$ sleep 5; bsnap shot
/home/runner/Pictures/Screenshots/Screenshot 2026-12-26 205449.png
```

Or find a window, take its picture and record it, as an agent does:

```console
$ bsnap windows
6291468	20,60,888,542	Terminal
4194327	980,120,262,385	Calculator
$ bsnap shot --window 4194327 -o calculator.png
/home/runner/demo/calculator.png
$ bsnap record --seconds 4 --window 4194327 -o calculator.gif --json
{"path":"/home/runner/demo/calculator.gif","width":262,"height":384,"seconds":4.0}
```

`bsnap --help` is the full reference, for you and for your agent: how to pick a screen, GIFs, the output format and the exit codes. Tell your agent to run it first.

- **Nothing on the screen shows that `bsnap` captures it**, except on GNOME with Wayland, where the top bar has an orange button during a recording. Whoever can run it can see what is on your screen, so only let agents use it that you trust with that.
- **Recordings are silent unless you ask for sound.** `--sound` adds what the speakers play, from every app. `--microphone ID` adds a microphone by its id or name from `bsnap microphones` (`0` or `default` for the one in the settings), and `--volume` makes it louder or quieter, in percent.
- **Servers.** If you set up a machine where nobody can click, put the line `agent_capture=on` into the file `settings.ini`. It is in `%LOCALAPPDATA%\Bloodsnap` on Windows, `~/.local/share/Bloodsnap` on Linux and `~/Library/Application Support/Bloodsnap` on macOS.
- **Windows.** The installer adds `bsnap` to your PATH if you leave that box ticked. Open a new terminal afterwards.
- **Linux.** On an X11 session everything works. On GNOME with Wayland, everything works except `bsnap windows` and `--window`, because GNOME shows no app the windows of others. GNOME asks you once before the first picture, and once for each screen before its first recording: choose the screen that `bsnap` records and leave "Remember this selection" on. Bloodsnap and `bsnap` ask separately. On GNOME 46, `bsnap` also takes the keyboard for a moment with each picture. The `.deb` installs it. From the `.tar.gz`, link it into a folder on your PATH: `ln -s "$PWD/bsnap" ~/.local/bin/`.
- **macOS.** It is inside the app: `ln -s /Applications/Bloodsnap.app/Contents/MacOS/bsnap ~/.local/bin/`, if that folder is on your PATH. The permissions for the screen and the microphone belong to the app that runs `bsnap`, such as Terminal, not to Bloodsnap. macOS asks you the first time. Until you allow it, `bsnap` ends with an error.

## Settings

<img src="docs/assets/settings.png" alt="The settings panel with video quality, frame rate and codec, GIF frame rate and size, switches for HDR, audio and automatic copying, a switch that lets agents capture screen and sound, and the two shortcuts" width="420" align="right">

Open them from the gear button or the tray menu. Highlights use the accent color of Windows or macOS, which is red in these pictures.

- **Frame rate:** 60 fps by default, with 30 and 120 as options.
- **Codec:** H.264 by default, because it plays everywhere. HEVC makes smaller files.
- **GIF size:** 1280 pixels on the longest side by default, which keeps files small enough to share.
- **Shortcuts:** click one, then press the new keys. Letters, numbers and most other keys need `Ctrl` or `Alt`. Function keys and `PrtSc` work alone. Picking the other action's shortcut swaps the two.
- **HDR:** only on Windows, and off by default. HDR screens are converted to normal colors unless you turn it on.
- **Microphone:** choose an input and whether recordings start with the microphone on. Drag the fader to set the volume from 0 to 200 %, or use the Left and Right keys when the fader has focus. The meter runs from blue through green and yellow to red near 0 dB, where sound clips. **Peak** shows the loudest level in the last two seconds. The microphone is live while this page is open. Click the headphones below the meter to listen. Wear headphones to avoid feedback. Bloodsnap uses **System default** while your microphone is disconnected.
- **Let agents capture screen and sound:** off by default. It lets [`bsnap`](#command-line) take pictures and record, for you and for agents, with sound and the microphone if the command asks for them.

Bloodsnap keeps your choices in `settings.ini`: in `%LOCALAPPDATA%\Bloodsnap` on Windows, `~/Library/Application Support/Bloodsnap` on macOS and `~/.local/share/Bloodsnap` on Linux.

<br clear="right">

### Recording limits on Windows

- A recording has the same resolution as the area you pick. A 4K recording needs a 4K screen.
- 120 fps works up to 3840 x 2160 pixels. Larger areas record at 60 fps.
- 120 fps needs Windows 11 24H2 or newer and a hardware encoder that can keep up. Your screen's refresh rate limits how many new frames there are to record.
- If your graphics card can't encode a size in the codec you chose, Bloodsnap uses the other one. On the RTX 5060 laptop we tested, 4K at 120 fps records as HEVC.
- The smallest recording is 48 x 48 pixels, and a selection stays on one screen.

## How it works

On Windows, Bloodsnap opens Direct3D once at startup and keeps it open, because creating the device takes about 160 ms and would delay every shot. A hotkey then reads the next frame Windows presents through desktop duplication, which took 1 to 6 ms at 2560 x 1600 on an RTX 5060 laptop. HDR capture, rotated screens, screens on a second graphics card and recordings use Windows Graphics Capture.

Recording and trimming run in a second process that exits when the clip closes, so the system takes back all the media memory.

On macOS, Bloodsnap uses ScreenCaptureKit and AVFoundation. On Linux, it reads the screen through X11, or through GNOME's portal and PipeWire on Wayland, and `ffmpeg` makes the videos. [CONTRIBUTING.md](CONTRIBUTING.md) explains how the code is split.

## Build

You need [Blood](https://github.com/anomalyco/blood) `0.0.24`, Clang 16 or newer with `llvm-rc`, the MSVC build tools and the Windows SDK. If Blood can't find Clang, set `BLOOD_CC` to the full path of `clang.exe`.

```powershell
blood check
blood test --skip-tag gpu --skip-tag linux --skip-tag macos
powershell -ExecutionPolicy Bypass -File tools\build.ps1
```

Tests tagged `gpu` make real videos, so they need a graphics card. Plain `blood test` runs them too, and it replaces what is on your clipboard.

On a Mac you need Blood and the Xcode command line tools. This builds `dist/Bloodsnap.app` and its zip:

```sh
blood test --skip-tag gpu --skip-tag windows --skip-tag linux --skip-tag displays
bash tools/macos/package.sh
```

On Linux you need Blood, Clang 16 or newer, and these packages on Debian and Ubuntu:

```sh
sudo apt install clang lld libx11-dev libx11-xcb-dev libxext-dev libxrandr-dev libxfixes-dev libxcomposite-dev libxi-dev libcairo2-dev libpango1.0-dev libdbus-1-dev libpulse-dev ffmpeg
blood test --skip-tag gpu --skip-tag windows --skip-tag macos
bash tools/linux/package.sh
```

## Contribute

Found a bug or have an idea? [Open an issue](https://github.com/navinor/bloodsnap/issues/new/choose). [CONTRIBUTING.md](CONTRIBUTING.md) explains the code, the tests, releases, and how to bring Bloodsnap to another system.

## License

[MIT](LICENSE). Bloodsnap is an independent project and is not affiliated with Blood.

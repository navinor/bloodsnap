# Bloodshot

A screenshot and screen recording tool for Windows 11, written only in [Blood](https://github.com/anomalyco/blood).

## Use

Run `bloodshot.exe`, then press **PrtSc** for a quick copied screenshot or **Ctrl+PrtSc** for the regular capture flow.

Bloodshot stays in the Windows notification area while it runs. Right-click its icon for **Take a screenshot**, **Start recording**, **Settings**, or **Quit**. Windows may place the icon in the hidden-icons flyout.

- **Screenshot:** drag a rectangle, click a window, or use the screen button. The shot is copied at once and is not saved to disk unless you choose Save (`Ctrl+S`). Saved shots go to `Pictures\Screenshots`.
- **Record:** choose Record, then pick an area the same way. A 3-second countdown appears in the center of the recording area before recording begins. Press Stop or Ctrl+PrtSc to finish. Recordings stay temporary until you save them with Export (`Ctrl+S`) or GIF.
- **Trim:** drag the ends of the strip, crop or draw, then Export (`Ctrl+S`) or GIF to save to `Videos\Screen Recordings`. Generated MP4 and GIF files are placed on the clipboard automatically. Use **Copy original video** to copy the recording to the clipboard without saving it to `Videos\Screen Recordings`.
- **Settings:** choose the gear button to set Compact, Balanced or High video quality, audio defaults, and automatic clipboard copies.

| Key | Action |
|---|---|
| PrtSc | Capture, copy, and close |
| Ctrl+PrtSc | Open the regular capture flow |
| Esc | Close |
| Tab, Enter | Move between buttons, press one |
| Ctrl+C, Ctrl+S, Ctrl+Z | Copy, save or export, undo |
| Space | Play or pause while trimming |

## Build

Needs Blood 0.0.22, Clang 16 or newer, and the Windows SDK.

```powershell
blood test
powershell -ExecutionPolicy Bypass -File tools\build.ps1
```

If Blood cannot find Clang, set `BLOOD_CC` to the full path of `clang.exe`.

## Limits

- Recordings are 60 fps H.264 and at least 146 x 66 pixels.
- A selection stays on one monitor.
- HDR screens are captured in standard color.
- Copying a video copies the original source file. Trims and annotations require Export.
- GIF export runs in-process with a fast indexed palette encoder at 15 fps and a maximum dimension of 1280 pixels.

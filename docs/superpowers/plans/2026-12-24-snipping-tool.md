# Bloodshot implementation plan

**Goal:** a Ctrl+F12 screenshot and recording tool for Windows 11, written in Blood and shipped as `bshot.exe`.

**Architecture:** one background process with a message loop. Ctrl+F12 captures the monitor under the pointer into a GPU texture and shows a full-screen overlay window that draws that texture, the dimming, the selection and the glass bar with Direct2D. Capture, editing, recording and trimming are states of that overlay.

**Tech stack:** Blood 0.0.22, Direct3D 11, Direct2D 1.1, DirectWrite, Windows.Graphics.Capture, WASAPI, Media Foundation.

**Spec:** `docs/superpowers/specs/2026-12-24-snipping-tool-design.md`

**Look:** `.spike/look.html`

## Proven by the spike

Window callbacks, monitor capture at 2560x1600, Direct2D blur and displacement effects, and 180 GPU frames encoded to H.264 at 60 fps in 3000 ms all work from Blood. The spike's encoder output was Constrained Baseline with no color tags, so Task 6 sets High profile and BT.709.

## Global constraints

- `.blood` sources for the application. GIF export uses the in-process indexed encoder.
- No code comments unless a platform quirk forces one.
- Physical pixels everywhere (per-monitor DPI awareness v2).
- The overlay, bar and recording marks use `WDA_EXCLUDEFROMCAPTURE`.

## Files

| File | Responsibility |
|---|---|
| `package.blood` | manifest, entry `bloodshot.main`, Windows libraries |
| `win/api.blood` | Win32 functions, structs and constants |
| `win/com.blood` | COM calls, reference release, GUIDs, HRESULT failure |
| `geometry.blood` | rectangles, drag, clamp, hit tests, bar placement |
| `capture.blood` | monitor and window capture sessions, texture readback |
| `windows_list.blood` | visible top-level windows and their true bounds |
| `glass.blood` | glass surface, displacement map, icons, text |
| `overlay.blood` | overlay window, input, state transitions |
| `marks.blood` | annotation model, undo, drawing |
| `output.blood` | PNG file and clipboard |
| `gif.blood` | Fast in-process indexed GIF encoder |
| `audio.blood` | system sound and microphone capture |
| `record.blood` | frame clock, pause, encoder |
| `trim.blood` | playback, trim range, crop, export |
| `main.blood` | hotkey, message loop, single instance |

## Review focus

1. Dragging up or left gives the same rectangle as dragging down and right.
2. A selection that touches the screen edge keeps every edge pixel.
3. Odd-sized recordings: H.264 needs even dimensions, so the region shrinks by at most one pixel per axis, never scales.
4. A still screen produces no new capture frames, and the video still has correct length.
5. A recorded window that closes, resizes or minimizes ends or continues cleanly with a playable file.

## Tasks

### Task 1: Hotkey, overlay and exact capture

- [ ] `geometry.blood`: `Rect.from_drag(ax, ay, bx, by) -> Rect`, `Rect.clamp(r, bounds) -> Rect`. Tests: all four drag directions agree; edge pixels are included; a clamped drag stays inside.
- [ ] `win/`, `capture.blood`: `capture_monitor(gpu, monitor) -> Texture`.
- [ ] `main.blood`, `overlay.blood`: Ctrl+F12 shows the frozen screen, dimmed. Esc closes. A second launch exits.
- [ ] Verify: a test window with known pixel values is captured and every pixel compared. Report time from key press to visible overlay.

### Task 2: Glass bar

- [ ] `glass.blood`: blurred, displaced backdrop, rim light, moving lens, icons as Direct2D paths.
- [ ] `geometry.blood`: `place_bar(bar, selection, screen) -> Rect`. Tests: below, above when there is no room, inside when the selection fills the screen.
- [ ] Verify: screenshot compared side by side with `look.html`. Tab, Enter and Esc work.

### Task 3: Selection, windows, output

- [ ] `windows_list.blood`: topmost window under a point, using extended frame bounds, skipping cloaked windows. Tests on the pure ordering and hit test.
- [ ] Drag, window click, full screen, size label, pixel lens.
- [ ] `output.blood`: PNG through WIC, clipboard as PNG and DIB.
- [ ] Verify: saved PNG and clipboard equal the known test window exactly.

### Task 4: Screenshot editing

- [ ] `marks.blood`: pen, highlighter, arrow, box, text, blur, crop, undo. Tests: undo order including crop; mark coordinates after a crop.
- [ ] Verify: pixels outside marks are unchanged in the saved PNG.

### Task 5: Recording

- [ ] `record.blood`: frame clock and pause. Tests: timestamps exclude paused time; a still screen repeats frames; odd sizes round down.
- [ ] Monitor region and window recording, pill, red corners.
- [ ] Verify: 60 second recording has correct length and frame count, plays in Windows Media Player, and never shows the pill.

### Task 6: Sound and quality

- [ ] `audio.blood`: system sound and microphone mixed to AAC. Tests on mixing and clipping.
- [ ] H.264 High profile, BT.709 tags, quality-based rate.
- [ ] Verify: a flash and beep recorded for 60 seconds stay within one frame of each other at both ends.

### Task 7: Video editing

- [ ] `trim.blood`: playback, trim handles, crop, drawing, export. Tests: trim range limits and crop rounding.
- [ ] Copy the original source MP4 without re-encoding, and export a palette-optimized GIF in-process.
- [ ] Verify: exported frame count, first frame and last frame match the chosen range.

### Task 8: Finish

- [ ] README with build and use.
- [ ] Bloodshot branding, executable icon, tray icon, and settings persistence.
- [ ] `blood check`, `blood lint`, `blood test`, release build, full click-through of every control.

# Bloodshot design

## Intent

A daily-use screenshot and recording tool for Windows 11, written in Blood. Accuracy and speed come before feature count. The look is its own, with familiar Windows spacing and controls.

## Behavior

- **Trigger:** Ctrl+F12, registered globally while the app runs in the background. No launch window. Pressing it during a recording stops the recording.
- **Capture:** the monitor under the pointer freezes and dims under a dark panel near the top. Hover highlights a window and a click takes it. A drag takes a rectangle. The panel also has a full screen button. A size label and pixel magnifier follow the pointer. Esc cancels.
- **Screenshot:** copied to the clipboard at once. Editing panels appear around the shot in place: pen, highlighter, arrow, box, text, blur, crop, undo, save, copy.
- **Recording:** rectangle, window or full screen, 60 fps, system sound, optional microphone. A panel shows time, sound, microphone, pause and stop, and is excluded from the video. The recording is saved as soon as it stops.
- **Video editing:** trim, crop, draw over the clip, export to a new MP4.
- **Video sharing:** copy the original MP4 without re-encoding, or create and copy a GIF from the selected range.
- **Settings:** choose video quality, audio defaults, and automatic clipboard copies.

## Look

`docs/look.html`. Always dark. Plain rounded Windows 11 style panels, 8px from the shot, using the Windows accent color. Red only for recording. Drawing tools on the left, finishing actions along the bottom, ending at the right edge. Panels move to the opposite side when there is no room, and inside the shot when it fills the screen.

## Accuracy

- Saved PNG and clipboard pixels equal the captured desktop pixels at native resolution.
- Recordings are high-quality H.264 MP4 at native resolution and a constant 60 fps. Slight color softening from 4:2:0 is accepted.

## Constraints

- Blood sources for the application. GIF export uses the in-process indexed encoder.
- Windows 11 x86-64, Blood 0.0.22.
- `pkg/ui` is excluded because its Windows host is C.

## Left out

Text recognition, freeform selection, color picker, other shortcuts, a selection that spans two monitors.

## Approaches

1. **Direct Windows APIs from Blood (chosen).** Direct3D 11, Direct2D, DirectWrite, Windows capture and Media Foundation. More bindings to write; fast and pure.
2. **GDI drawing and capture.** Fewer bindings, but slow recording. The earlier attempt took this route and its look was rejected.
3. **`pkg/ui`.** Least UI work, but C on Windows.

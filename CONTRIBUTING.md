# Contributing to Bloodsnap

Bug reports, ideas and pull requests are welcome. For a bug or an idea, [open an issue](https://github.com/navinor/bloodsnap/issues/new/choose). Before a larger change, open an issue first, so we can agree on it before you spend time on it.

- [Set up](#set-up)
- [Where things are](#where-things-are)
- [Tests](#tests)
- [Pull requests](#pull-requests)
- [Publish a release](#publish-a-release)
- [Port to another system](#port-to-another-system)
- [Sign the macOS app](#sign-the-macos-app)
- [Sign the updates](#sign-the-updates)

## Set up

The README has the [tools and commands](README.md#build) for each system. Two things about Blood can surprise you:

- It keeps compiled code in a store, and refuses one inside the checkout. `BLOOD_DB` sets another place.
- A store belongs to one checkout. Blood refuses to build a second checkout with the same `BLOOD_DB`, so give each its own.

## Where things are

| Path | What is in it |
|---|---|
| `src/*.blood` | Shared code: the editor, recording, trimming, settings, and all layout and drawing |
| `src/os.blood` | The services that shared code asks for. It never calls an operating system itself |
| `src/win`, `src/linux`, `src/macos` | One layer per service for each system |
| `src/ocr*.blood`, `src/onnx.blood` | The reader program in the PaddleOCR download, which `src/paddle.blood` gets and starts |
| `tools` | Packaging, and scripts that drive the real app |
| `.github/workflows` | CI and releases |

A recording runs in a second process, so a crash there can't take the app down, and the system gets all the memory back afterwards.

## Tests

> [!WARNING]
> Tests with the tag of your own system can open windows and take the focus. Tests tagged `gpu` make real videos and replace what is on your clipboard. Tests tagged `perf` measure speed, and some capture the screen.

These commands leave your screen and your clipboard alone, on every system:

```sh
blood check
blood test --skip-tag gpu --skip-tag windows --skip-tag linux --skip-tag macos --skip-tag perf
```

To run the tests of your system too, leave out its `--skip-tag`. `displays` needs a Mac with a second, virtual display, which only CI sets up.

The scripts that drive the real app stay away from your desktop:

- **Linux:** `tools/linux/smoke.sh` uses virtual X11 desktops, and `tools/linux/wayland.sh` runs GNOME on Wayland in a container.
- **macOS:** `tools/macos/try-*.sh` only run on GitHub's machines, because they empty folders and the clipboard.

Pull requests skip workflows for platforms they cannot affect, run a single macOS 26 smoke shard unless macOS files changed (or the `full-macos` label is set), and post a performance report comment comparing capture latency, idle, capture and recording CPU and RAM, and editing spikes against `master`, with binary sizes and work counters folded below. A timing that takes twice as long as on `master` is measured again on a second machine, and that result decides whether it counts as a regression. Pushes to `master` run Windows, Linux, and both macOS 26 shards; macOS 15 runs nightly and on manual dispatch.

## Pull requests

- Keep a pull request to one change, and keep the change small. Put other ideas in an issue.
- Follow the style of the code around it. Write a comment only for what the code can't say, such as a workaround, with a link.
- CI runs `blood check` and `blood lint`. Lint warnings fail it, and advice doesn't.
- For a bug, add a test that fails without your fix, if the bug can be tested. Tests that only repeat the code aren't needed.
- Say what you ran and on which system, and what you couldn't test.
- Show what changed with a screenshot or a GIF. Check that nothing private is in it.
- If you change something in `src/os.blood`, all three systems must still pass `blood check`, and the tables below must stay true.

## Publish a release

Set the version in `src/version.blood` and push the matching tag, such as `v1.2.0`. CI refuses a tag that doesn't match. Otherwise it builds and tests the Windows and Linux files, builds and signs the Mac app, and publishes everything with a signed `SHA512SUMS.txt`. Installed copies [update themselves](#sign-the-updates) within about a day, so test the files first. The long Mac tests in `macos.yml` don't run on a tag, so check that they passed on `master` first.

If the address in `src/paddle.blood` names the new version, CI also adds the [PaddleOCR download](#make-the-paddleocr-download) from the draft release `paddleocr`, and stops before publishing if the file is missing or has another hash. Later versions keep using that file until the reader changes.

## Port to another system

Shared code never calls an operating system. It calls the services in [`src/os.blood`](src/os.blood), and each system has one layer per service. `src/win/backend.blood` is the Windows set. The signatures in `src/os.blood` are exact: the compiler refuses a layer that misses an operation or gets a type wrong.

### Adding a system

Windows, Linux and macOS are done, so `src/linux` and `src/macos` are good examples. The steps use Linux.

1. Put your files in `src/linux/`, in namespaces that start with `linux`.
2. Add your own handle types to the structs at the top of `src/os.blood`, next to `win`. Give every field a default, so other systems can leave it out:

   ```blood
   pub struct Device { win: gpu.Device = gpu.Device {}, linux: linux.Device = linux.Device {}, accent: u32 }
   ```

3. Write one layer per service, and a bundle with your layers and the `extern service`s they need:

   ```blood
   pub layer os.Clock.Linux: os.Clock needs { linux.C } { .. }
   pub bundle Backend = { linux.C, os.Clock.Linux, os.Gpu.Linux, .. }
   ```

4. Add your arm to `main` in `src/main.blood`: `.Linux => provide { linux.Backend } { launch() }`. Do the same in `src/bsnap.blood`. A program called `bsnap` runs that one, so your package only needs a link with that name.
5. Add your libraries to `ffi.linux` in `package.blood`.
6. Put `@target(os = "linux")` above every `@c_fn` that calls system functions. Test programs can keep a callback that nothing uses, and then fail to link on the other systems.

`blood check` covers the code of all systems at once, so it must pass on each of them. Apart from callbacks, a build leaves out what the current system doesn't reach.

Tests that need Windows carry `@tag("windows")`, and so do the tests of shared code that need a real backend, such as those in `src/app_tests.blood`. On another system, skip that tag (see [Tests](#tests)). To run a shared one on your system, move its body to a function with `needs { Running }` and call that from a test with your backend and your own tag. Add the matching skip to the other systems' CI.

### Differences in shared code

Small differences are a `match std.os.target()` in shared code, not an operation:

- **Default shortcuts.** `PrtSc`, `Ctrl+PrtSc`, `Alt+PrtSc` and `Shift+PrtSc`, or `Cmd+Shift+1`, `Cmd+Shift+2`, `Cmd+Shift+0` and `Cmd+Shift+6` on macOS.
- **Key names.** `settings.shortcut_name`.
- **HDR switch.** Only on Windows.
- **Path separator.** `os.join`.

### Rules for every service

- **Threads.** Everything is called from the main thread. Callbacks from the system may run on other threads, but they must not call shared code.
- **Time.** `i64`, in units of 100 ns. `os.Clock.now()` is monotonic. Audio timestamps must use the same clock.
- **Screen coordinates.** `i32` physical pixels, y down. The origin is the main monitor's top left corner, so other monitors can be negative.
- **Colors.** `0xRRGGBB` with a separate straight alpha from 0.0 to 1.0.
- **Textures and pictures.** Both are `u64` handles, and 0 means none. Pixels are BGRA, 8 bits each, premultiplied, rows from the top.
- **Paths.** UTF-8, with the system's own separator. Build them with `os.join`.
- **Errors.** `fail os.Failed { what, code }`. The user reads `what` in a message box, so name the thing that failed. Don't return a made-up success. If something can't work on your system, fail.

### Clock

| Operation | Contract |
|---|---|
| `now() -> i64` | Monotonic time in 100 ns units. |
| `sleep(ms: u32)` | Blocks. |

### Gpu

A `Device` owns everything needed to draw. A CPU renderer is fine. `accent` is the system's accent color.

| Operation | Contract |
|---|---|
| `open() -> Device` | May be called again after `is_lost`. |
| `close(g)` | Frees the device. |
| `is_lost(g) -> bool` | True if the device must be opened again. Return `false` if that can't happen. |
| `texture(g, w, h) -> u64` | A new texture. The contents are undefined until drawn. The caller releases it. |
| `picture(g, texture) -> u64` | A drawable view of a texture. It shows later changes to the texture, ignores the texture's alpha, and keeps the texture alive. The caller releases it. |
| `release(handle)` | Releases a texture or a picture. 0 does nothing. |
| `load(g, png) -> Still` | A PNG from `encode_png` as a texture with exactly the same pixels. The caller releases it. |
| `copy(g, to, x, y, from, r)` | Copies the pixels of `r` in `from` to `x, y` in `to`. No scaling or blending. `to` and `from` can be the same texture if the areas don't overlap. |
| `read(g, texture, w, h) -> Vec<u8>` | The top left `w` x `h` pixels as BGRA, exactly `w * 4` bytes per row. |
| `begin(g, texture)` | Points all `Draw` calls at `texture`. Never nested. |
| `end(g)` | Finishes the drawing. Reports errors from the `Draw` calls since `begin`, which have no other way to fail. |

HDR capture is Windows only for now. Settings hides its switch on other systems, but an old settings file can still ask for it, so ignore `hdr` and `prefs.hdr` and never return an HDR `Still` or `Session`. Then nothing calls `texture_hdr`, `picture_hdr`, `begin_hdr`, `read_hdr` and `to_sdr`, and you can leave them out: their default bodies fail. HDR textures are RGBA half floats in linear scRGB, where 1.0 is 80 nits.

### Draw

Works on the target of `Gpu.begin` or `Overlay.begin`. Sizes are in pixels before the `place` transform. Everything is antialiased except `clip`, and blended over what is there except `clear`. `draw.RectF` holds edges (`l, t, r, b`), and `draw.PointF` a point.

| Operation | Contract |
|---|---|
| `clear(g, c, a)` | Replaces every pixel, alpha included. |
| `fill(g, r, c, a)` | |
| `fill_round(g, r, radius, c, a)` | |
| `outline(g, r, radius, w, c, a)` | A line of width `w` just outside `r`. `radius` is that of `r` itself, and 0 means square corners. |
| `oval(g, r, w, c, a)` | An ellipse of width `w` just outside `r`, expanded by `w / 2` like `outline`. |
| `dot(g, p, radius, c, a)` | A filled circle. |
| `ring(g, p, radius, w, c, a)` | A circle's outline, centered on the radius. |
| `line(g, a, b, w, c, alpha)` | Round ends. |
| `curve(g, points, w, c, a)` | One stroke with round ends and joins. Start at `points[0]`. For each next point, draw a quadratic curve to the midpoint, with the previous point as control. Finish with a line to the last point. Use `draw.center` for the pixel centers. Alpha must stay even where the stroke crosses itself. There can be a single point. |
| `begin_layer(g, r)`, `end_layer(g)` | What is drawn between them goes on an empty layer inside `r`, which then lands on what was there before. |
| `cut(g, points, w)` | The same stroke as `curve`, as a hole in the layer. What was there before the layer shows through it, with exact pixels. |
| `image(g, picture, to, from, smooth)` | Draws `from` in the picture over `to`. `smooth` is linear filtering, otherwise nearest pixel. At the same size, every pixel must stay exact. `from` can reach past the picture, as with the magnifier at a screen edge. Draw nothing there, and don't stretch the rest. |
| `blur(g, picture, r, sigma)` | A Gaussian blur of `r` in the picture, drawn on `r`. Repeat the edge pixels, so nothing from outside `r` leaks in and the edge stays hard. `r` is in picture pixels and can reach past the picture. Like all drawing, the result follows `place` and `clip`. |
| `place(g, scale, x, y)` | Replaces the transform: scale first, then move by `x, y`. Shared code sets it back to `1, 0, 0` before `end`. |
| `push_rotate(g, cx, cy, angle) -> draw.Transform` | Adds a clockwise rotation of `angle` radians around `cx, cy` to the current transform, and returns the transform before it. |
| `pop_rotate(g, saved)` | Restores the transform returned by `push_rotate`. |
| `clip(g, r)`, `unclip(g)` | One level. `r` follows the current transform. |
| `label(g, s, r, size, weight, c)` | One line, centered both ways in `r`. `size` is the font size in pixels, `weight` is 100 to 900. |
| `caption(g, s, r, size, weight, c)` | One line, at the left of `r`, centered vertically. |
| `icon(g, code, r, size, c)` | A Segoe Fluent Icons code point from `ui.icon`, centered in `r`. That font can't be shipped, so map each code to a shape or a free font. |
| `note(g, s, at, size, c)` | Text with its top left at `at`, weight 650. |
| `measure(g, s, size, weight) -> draw.PointF` | Width, with trailing spaces, and height of one line. It must match what `note` and `label` draw. |

### Overlay

A borderless window that stays above everything, isn't in the taskbar, and has per-pixel transparency. Its pixels are premultiplied. It starts hidden.

| Operation | Contract |
|---|---|
| `open(g, area, click_through) -> Surface` | `area` is in screen coordinates and must be covered exactly, panels and docks included. With `click_through`, input goes to whatever is below. |
| `pin(g, area) -> Surface` | A surface that the person can drag to another place, below the overlay but above other apps. A double-click or top-right close click sends `Event.Unpin` (or `Event.PinDown`), and pointer hover sends `Event.PinMove` / `Event.PinLeave`. |
| `close(s)` | |
| `begin(s, g)`, `end(s, g, wait, parts)` | Draws a frame. `begin` must leave the pixels of an earlier frame in place, because shared code draws only what changed since then. `parts` are the areas that differ from that frame. With `wait`, `end` waits for the screen's refresh, which paces the fade-in. |
| `age() -> u64` | How many frames ago `begin` finds the surface as it was drawn: 1 with one buffer, 2 with two that take turns. The default body returns 2. |
| `scale(s) -> f32` | Physical pixels per logical pixel, such as 1.5. |
| `show(s)` | Shows it at `s.area` on top, with keyboard focus. |
| `show_quietly(s)` | Shows it without taking focus, and keeps it out of screen captures. The recording bar and border use this. If the system can't exclude a window, say so in your README. |
| `float(s)` | Shows it without taking focus, for the preview after a quick copy and for pinned screenshots. |
| `move_to(s, to)` | Moves it on screen without taking focus, and shows it if hidden. The size stays the same. |
| `hide(s)` | |

### Screen

| Operation | Contract |
|---|---|
| `pointer() -> geo.Point` | The mouse, in screen coordinates. |
| `monitor_at(p) -> Monitor` | The nearest monitor, with its full area. |
| `monitors() -> Vec<Monitor>` | Every monitor in use, the main one first. Handles and areas as in `monitor_at`. |
| `still(g, monitor, hdr) -> Still` | One frame without the mouse pointer. `texture` is always SDR. `area` starts at `0, 0`. Set `hdr` only if the caller asked and the monitor is in HDR mode. The caller releases both. |
| `still_region(g, monitor, area) -> Option<u64>` | An SDR texture of exactly `area`, relative to the monitor's top left, without the mouse pointer. The caller owns and releases the texture. The default returns `.None` so the caller can crop a full still. |
| `windows(screen) -> Vec<windows.Window>` | Visible windows from front to back, without minimized, hidden and click-through ones. `rect` is relative to `screen`, cut to it, and leaves out shadows and see-through borders. |
| `window_frame(handle) -> geo.Rect` | The window's current area in screen coordinates, without shadows and see-through borders, so it matches `windows`. |
| `title(handle) -> str` | The window's title as people see it, or an empty text if it has none. macOS gives the app's name if there is no title or no permission. |
| `is_minimized(handle)`, `is_open(handle)` | |
| `start(g, source, hdr) -> Session` | Starts a live capture with the mouse pointer. `w, h` is the source's size. |
| `pace(s, fps)` | A hint for the fastest rate needed. |
| `newest(s, g, area, last) -> Option<u64>` | Never waits. The newest frame since the last call as a texture of `area`'s size, or `.None`, also after the capture has ended. `area` is relative to the source. Fill parts outside the source with opaque black. `last` is the texture from the call before, or 0. You can draw into it again and return it with one more reference. The caller releases both. |
| `has_ended(s) -> bool` | True once the system has ended the capture, for example because the monitor is gone. The recording then ends as if the person had pressed Stop. The default body returns false. |
| `films_overlays() -> bool` | True if `show_quietly` can't keep our windows out of a recording. The recording then has no border inside its region, and no bar unless there is room outside. The default body returns false. |
| `stop_hint() -> str` | One line under the countdown of a recording without a bar: how to stop it. The default body returns an empty text. |
| `stop(s)` | |

Handles from `Monitor` and `Window` must work in another process too, because the recorder is a second process.

### Video

MP4 files with one H.264 or HEVC stream and one AAC stream. Sound is 48 kHz, 16-bit, stereo, interleaved. Sound positions count sample pairs.

| Operation | Contract |
|---|---|
| `create(g, path, w, h, prefs) -> Writer` | `w` and `h` are even and at least 48. Use `prefs.fps`, `prefs.codec` and `prefs.quality` (see `video.rate_for`). Fall back to H.264 if HEVC isn't available. `fps` is the real rate. |
| `write_frame(w, g, texture, n)` | Frame number `n`, shown at `video.frame_time_at(n, fps)`. Don't keep the texture. BT.709 color. |
| `leaves_out(w, texture, n) -> bool` | Asked before each frame of a recording. True if the recording goes on without encoding it, because the encoder is behind or the picture is the last one again. The video must keep its length. The default body returns false. |
| `write_sound(w, samples, at)` | |
| `finish(w)` | Completes the file and frees the writer. If it fails, the writer is still open and the caller calls `abandon`. |
| `abandon(w)` | Frees the writer. The caller deletes the file. |
| `open(g, path) -> Reader` | `length` is in 100 ns units, `fps` is rounded. |
| `narrow(r, area, w, h, every) -> Reader` | Before the first seek, return a reader that gives just `area` in the size `w` x `h`, and one of `every` frames, where that saves work. It reports its size. The default keeps all of it. |
| `cut(r, to, area, first, count, prefs) -> Option<u64>` | Starts to write a part of the video to a new file by itself, for a clip without marks. The default returns `.None`, and shared code then reads and writes each frame. |
| `cut_step(c) -> Option<i64>` | The number of frames written so far, or `.None` once the file is complete. If it fails, the caller calls `abandon_cut`. |
| `abandon_cut(c)` | Stops it, deletes the file and frees everything. |
| `seek(r, time)` | The next frame and the next sound are at or before `time`. |
| `next_frame(r) -> Option<video.Frame>` | Every frame in order, also those that `leaves_out` skipped, with `time` from the start of the video. `.None` at the end. The caller calls `release_frame`. |
| `next_sound(r) -> Option<video.Sound>` | The next piece of sound. `time` is in 100 ns units. `.None` at the end or without sound. Reading sound must not lose frames, and the other way round. |
| `show(r, f, g, texture)` | Writes the frame's pixels to a texture of the video's size. |
| `release_frame(f)`, `close(r)` | |

### Playback

Plays a clip with sound in the trim window.

| Operation | Contract |
|---|---|
| `open(g, path, w, h, fps) -> Player` | Starts paused on frame 0. `texture` is a normal `Gpu` texture, created here, and belongs to the player. |
| `play(p)`, `pause(p)` | |
| `seek(p, frame)` | Exact, not the nearest keyframe. Also shows the frame while paused. |
| `frame(p) -> i64` | The current frame number. |
| `is_ended(p) -> bool` | |
| `update(p) -> bool` | Called about every 4 ms. Puts the current frame in `texture` and returns true if it changed. Never waits. |
| `close(p)` | |

### Audio

| Operation | Contract |
|---|---|
| `open(from) -> Input` | `.Speakers` is what the speakers play. With `skip_effects`, it comes before equalizers and effects: Windows uses WASAPI process loopback, Linux uses native PipeWire direct app-stream tapping (falling back to PulseAudio virtual-sink routing when PipeWire does not handle audio), and macOS uses a Core Audio device-scoped process tap when the default output is a virtual device. `.Microphone` has an id from `microphones`, or an empty text for the system's own choice. |
| `microphones() -> Vec<Microphone>` | Every connected microphone. `id` stays the same after a restart, and `name` is what the system shows people. |
| `is_asking(i) -> bool` | True while the system asks the person whether we may use the microphone. The default body returns false. |
| `open_output() -> Output` | The speakers, for sound that plays at once. |
| `play(mut o, samples) -> bool` | Never waits. Keeps only the newest samples if more than about 150 ms would wait, so what people hear stays close to the microphone. Returns false if the speakers are gone, and the caller opens them again. |
| `close_output(o)` | |
| `drain(mut i, mut m, origin, keep) -> bool` | Never waits. Takes all sound captured so far. With `keep`, adds it to `m` at `mixer.position(time - origin, next)`, where `next` follows the previous piece. Without `keep`, drops it. Returns false if the device is gone, and the caller opens it again. |
| `close(i)` | |

If `open` fails, the recording goes on without that sound.

### Desktop

| Operation | Contract |
|---|---|
| `start(session) -> Option<u64>` | Called once, before anything else. `session` is true in the recorder process. Otherwise return `.None` if Bloodsnap already runs, and it quits. The number goes to `open_tray`. |
| `next_event(idle) -> Option<Event>` | The next waiting event, or `.None`. Never waits. See below. `idle` is true while nothing is open or recording. Windows uses it to offer the admin restart, and to let its menu fade before a shortcut takes a screenshot. |
| `wait(ms)` | Sleeps until there is an event or the time is up. `os.FOREVER` has no limit. |
| `rest(g, child, ms)` | The app is idle. Sleeps until there is an event, `child` ends or the time is up. `os.FOREVER` has no limit. A good place to give back memory. |
| `away() -> i64` | How many milliseconds ago someone last used the keyboard or mouse. An update waits for this. |
| `settle()` | Waits until closed overlays are gone from the screen, so a capture can't contain them. |
| `set_cursor(c)` | The pointer shape over the overlay. |
| `open_tray(instance) -> Tray` | The icon, its tooltip, and its menu: Take a screenshot, Start recording, Settings, Quit. The menu sends `Event.Tray`, and Quit sends `Event.Quit`. |
| `close_tray(t)` | Also gives up the shortcuts and whatever keeps a second Bloodsnap from starting, because after an update the new version starts next. |
| `offer(t, name)` | Puts an entry called `name` in the menu that sends `Command.Update`. A second call gives it a new name. |
| `use_shortcuts(t, v) -> Vec<settings.Shortcut>` | Replaces the global shortcuts with `v.key_of(c)` for each of `settings.CAPTURES`. Returns the ones that couldn't be registered. |
| `shortcut_help() -> str` | For a desktop that keeps the global shortcuts itself: how the person changes them there. The settings then show this instead of asking for a key. The default body returns an empty text, which means Bloodsnap sets its own shortcuts. |
| `restart_as_admin(mut t, v) -> bool` | Windows only. The default body returns false. True means the app must quit. |
| `text_at(s, cursor)` | Called on every repaint of the editor: where the text cursor is while someone types in the text tool, or `.None`. For input methods, which show their choices next to it. The default body does nothing. |
| `alert(owner, text)` | A message box. Waits until it's closed. |
| `reveal(path)` | Shows a file in the file manager. |
| `folder(kind) -> str` | An existing folder, without a separator at the end. `AppData` is for settings and temporary files. |
| `local_time() -> LocalTime` | |

#### Events

- `Move`, `Down`, `Up`, `RightDown`: pointer and mouse button events, relative to the overlay under it, in physical pixels. Keep sending `Move`/`Up` while the left button is held outside the overlay.
- `Key { code, mods, down }`: `code` is a Windows virtual-key number, on every system. The app uses Shift 16, Esc 27, Tab 9, Enter 13, Space 32, Delete 46, End 35, Home 36, the arrows 37 to 40, and letters, and `settings.key_name` has all keys a shortcut can use. Pressing and letting go of Shift must each send an event, so that a drag can follow it. `mods` combines `settings.CTRL`, `ALT` and `SHIFT`. On macOS, Command is `CTRL`, Option is `ALT`, and the Control key is `CONTROL`. Shared code shows them as `Cmd+`, `Option+` and `Control+`. Send repeats while a key is held.
- `Typed { unit }`: text from the keyboard layout, as a Unicode scalar value. Backspace is 8. It comes after its `Key`.
- `Shortcut { capture, keys }`: a global shortcut, and which of `settings.CAPTURES` it is for. Holding the keys sends it once.
- `Tray { command }`: a click in the menu (`Capture`, `Record`, `Recent`, `Settings`, `RestartAsAdmin`, `Update`). Double-clicking the icon sends `Capture`, except on macOS, where one click opens the menu and no double-click is expected.
- `Unpin { window }`, `PinMove { window, at }`, `PinLeave { window }`, `PinDown { window, at }`: hover and close events for a pinned surface. `window` is the handle that `os.Surface.is` compares.
- `Quit`: the app must end.

### Clipboard

`owner` is the overlay on screen, if there is one. What was copied must still be there after the overlay closes. In the recorder process it must also survive the end of that process.

| Operation | Contract |
|---|---|
| `encode_png(pixels, w, h, deep) -> Vec<u8>` | No padding between rows. Normally BGR with 8 bits each. With `deep`, RGB with 16 bits each, little-endian. Only HDR uses `deep`, so fail if you leave HDR out. |
| `copy_image(owner, image, png)` | An `output.Image`, with BGRA pixels, and the same picture from `encode_png`. Ignore the alpha. Offer at least PNG. |
| `copy_file(owner, path) -> bool` | Copies the file itself, so it can be pasted in a chat or a file manager. |
| `copy_text(owner, text) -> bool` | Copies plain text. Lines end with `\n`. |
| `pasted_text(owner) -> str` | The text on the clipboard, or an empty text. |
| `copied_file() -> str` | The path of the file on the clipboard, or an empty text. Bloodsnap asks when it starts, so that it doesn't delete a recording someone still wants to paste. The default body returns an empty text. |
| `revision() -> u32` | Monotonic clipboard revision, or 0 if unavailable. The default body returns 0. |

### Reading

| Operation | Contract |
|---|---|
| `text_in(image) -> str` | The text in an `output.Image`, one line of the picture per line, or an empty text. It never leaves the computer. If something has to be installed first, fail and say what. |
| `words_in(image) -> Vec<Word>` | Word bounding boxes in `image`, relative to its top-left corner. |
| `start(image) -> Option<Scan>` | Starts reading words without waiting. Returns `.None` if unavailable or synchronous only. |
| `poll(mut s) -> Option<Vec<Word>>` | Returns `.Some(words)` once `s` finishes, or `.None` while still running. |
| `cancel(s)` | Releases a scan early if the editor closes. |
| `status() -> str` | Empty if text recognition is ready, or a short status note for Settings. |

### Worker

Recording runs in a second process, so a crash can't take the app down.

| Operation | Contract |
|---|---|
| `spawn(spec_path, stop) -> Child` | Starts this program with the arguments `--record-session` and `spec_path`. `stop` is a unique name for the stop signal. |
| `launch(args) -> Child` | Starts another program without a window. It goes on after `close`, and after Bloodsnap quits. |
| `run(args) -> bool` | Runs another program without a window and waits. True if it exited with 0. |
| `is_done(c) -> bool` | |
| `stop(c)` | Asks the recorder to finish. Sets the signal once. |
| `quit(c)` | Sends the recorder `Event.Quit`. |
| `wait_exit(c, ms) -> bool` | True if it ended in time. |
| `kill(c)` | |
| `close(c)` | Frees the handles. The process can go on. |
| `open_stop(name) -> u64` | In the recorder: opens the signal. 0 if it isn't there. |
| `wait_stop(stop, ms) -> bool` | Sleeps until the signal, an event or the time limit. True only for the signal, and that clears it. With `stop` 0, waits for the other two. With `ms` 0, only looks. |
| `close_stop(stop)` | |

## Sign the macOS app

Only the maintainer needs this. The certificate and its password are secrets of this repository and never belong in a commit, an issue or a log.

macOS remembers the Screen Recording permission for the signature of an app. Without a certificate, every build has a signature of its own, so people have to give the permission again after each update. If every release is signed with the same certificate, the permission stays. The certificate can be one you make yourself. It costs nothing.

It doesn't replace Apple's paid signature. macOS still blocks a copy from the browser until someone chooses **Open Anyway**.

### Make the certificate once

On a Mac, or in Git Bash on Windows with OpenSSL 3, in an empty folder outside the repository. Choose a long password when `openssl` asks for one. In Git Bash, put `MSYS_NO_PATHCONV=1` in front of the first command.

```sh
openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -subj "/CN=Bloodsnap" -keyout key.pem -out cert.pem \
  -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning"
openssl pkcs12 -export -inkey key.pem -in cert.pem -out bloodsnap.p12 \
  -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1
openssl base64 -A -in bloodsnap.p12 -out bloodsnap.txt
```

The older encryption in the second command is the one that macOS can import.

### Give it to CI

```sh
gh secret set MACOS_CERTIFICATE < bloodsnap.txt
gh secret set MACOS_CERTIFICATE_PASSWORD
```

The second command asks for the password. From then on, `tools/macos/package.sh` signs with the certificate on `master` and on pull requests from this repository. Pull requests from forks get no secrets, so they are signed ad hoc, as before.

### Keep it safe

- Store `bloodsnap.p12` and its password in a password manager, then delete the folder. If you lose them, everyone has to give the permission once more.
- Whoever has both can sign an app that macOS takes for Bloodsnap, with its permission to see the screen. If they leak, make a new certificate.
- The first release with the certificate asks for the permission one last time.

### Check a build

```sh
codesign -d -r- dist/Bloodsnap.app
```

It should name `certificate leaf` or `certificate root` with the same number for every build. If it shows `cdhash`, the build is signed ad hoc.

## Sign the updates

Only the maintainer needs this. Installed copies refuse every update that this key didn't sign, so the key never belongs in a commit, an issue or a log. It is the secret `UPDATE_KEY` of this repository, and its public half is `KEY` in [`src/update.blood`](src/update.blood). `tools/sign.sh` signs `SHA512SUMS.txt` with it, and fails if the two don't match.

```sh
openssl genpkey -algorithm ed25519 -out update-key.pem
gh secret set UPDATE_KEY < update-key.pem
openssl pkey -in update-key.pem -pubout -outform DER | tail -c 32 | od -An -tx1 | tr -d ' \n'
```

The last command prints the public half.

- Keep `update-key.pem` in a password manager. If you lose it, nobody gets updates anymore until they install a version with a new key by hand.
- Whoever has it, and can publish a release here, can put any program on every PC with Bloodsnap. If it leaks, publish a version with a new key that the old key signed.

## Make the PaddleOCR download

Only the maintainer needs this, and only if the reader program, the models or the engine change. The download holds all three, and the engine is ONNX Runtime with only the parts that the models use. You need Visual Studio 2022 Build Tools, CMake, Ninja, and Python 3.12 with `onnx`, `onnxruntime==1.32.0`, `numpy`, `pillow`, `opencv-python-headless` and `flatbuffers`.

```powershell
python tools\ocr\build_minimal_ort.py --work-dir C:\ort --name full-rel --config Release --minimal none --ops-config tools\ocr\ocr_ops_serializer.config
python tools\ocr\build_minimal_ort.py --work-dir C:\ort
python tools\ocr\build_kit_models.py --out C:\ort\models --serializer-dll C:\ort\build-full-rel\Release\onnxruntime.dll
tools\ocr\pack.ps1 -Models C:\ort\models -Engine C:\ort\build-min-basic-msr\MinSizeRel\onnxruntime.dll -EngineSource C:\ort\src
```

Build in a folder like `C:\ort`, because the engine keeps the path in its error messages. The last command prints a hash. Give the download a new name in `pack.ps1` and [`src/paddle.blood`](src/paddle.blood), and put the hash and the address in the next release there. Then put the file into the draft release that CI takes it from, and never publish that draft: `gh release upload paddleocr dist/paddleocr-1-win64.zip`, or the first time `gh release create paddleocr dist/paddleocr-1-win64.zip --draft --title "PaddleOCR download, don't publish"`. [The next release](#publish-a-release) carries it. Never replace or delete a published one, because older versions still download it and refuse any other hash.

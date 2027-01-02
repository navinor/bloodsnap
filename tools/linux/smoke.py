"""Drives the real app on the desktop smoke.sh sets up. Usage: smoke.py EXE OUTDIR PART"""
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

EXE, OUT = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
PART = sys.argv[3]
HOME = Path(tempfile.mkdtemp(prefix="bloodsnap-home-"))
RUN = Path(tempfile.mkdtemp(prefix="bloodsnap-run-"))
W, H = 1280, 800
GENERAL_TAB, RECORDING_TAB = (459, 89), (546, 89)
OUT.mkdir(parents=True, exist_ok=True)
os.environ.update(HOME=str(HOME), XDG_RUNTIME_DIR=str(RUN))
os.environ.pop("WAYLAND_DISPLAY", None)
for name in ("XDG_DATA_HOME", "XDG_CONFIG_HOME"):
    os.environ.pop(name, None)
APP_DIR = HOME / ".local/share/Bloodsnap"
results, running = [], []


def sh(*args, **kw):
    return subprocess.run([str(a) for a in args], capture_output=True, timeout=60, **kw)


def text(*args):
    return sh(*args).stdout.decode(errors="replace").strip()


def start(*args):
    p = subprocess.Popen([str(a) for a in args], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    running.append(p)
    return p


def check(name, ok, detail=""):
    results.append(bool(ok))
    print(f"{'ok  ' if ok else 'FAIL'} {name} {detail}", flush=True)


def wait_until(test, seconds=10):
    until = time.time() + seconds
    while time.time() < until:
        if test():
            return True
        time.sleep(0.05)
    return False


def shot(name):
    path = (RUN if name.startswith("00") else OUT) / f"{name}.png"
    sh("import", "-window", "root", path)
    return path


def keys(*names):
    sh("xdotool", "key", *names)
    time.sleep(0.4)


def move(x, y):
    sh("xdotool", "mousemove", x, y)
    time.sleep(0.05)


def click(x, y):
    move(x, y)
    sh("xdotool", "click", 1)
    time.sleep(0.25)


def drag(x, y, x2, y2):
    move(x, y)
    sh("xdotool", "mousedown", 1)
    for i in range(1, 9):
        sh("xdotool", "mousemove", x + (x2 - x) * i // 8, y + (y2 - y) * i // 8)
        time.sleep(0.02)
    sh("xdotool", "mouseup", 1)
    time.sleep(0.4)


def hold(key, seconds):
    sh("xdotool", "keydown", key)
    time.sleep(seconds)
    sh("xdotool", "keyup", key)
    time.sleep(0.4)


def rude(what, *names):
    """Another app that keeps the keyboard, the pointer or a paste to itself."""
    p = subprocess.Popen([sys.executable, Path(__file__).with_name("rude.py"), what, *names], stdout=subprocess.PIPE)
    running.append(p)
    check(f"another app holds the {what}", p.stdout.readline() == b"ready\n")
    return p


def crop(path, x, y, w, h, name="crop"):
    out = RUN / f"{name}.png"
    sh("convert", path, "-crop", f"{w}x{h}+{x}+{y}", "+repage", out)
    return out


def difference(a, b):
    found = re.match(r"[\d.e+]+", sh("compare", "-metric", "AE", a, b, "null:").stderr.decode())
    return int(float(found[0])) if found else -1


def unlike(a, b):
    """0 for the same picture, 1 for black and white."""
    return float(re.search(r"\(([\d.e-]+)\)", sh("compare", "-metric", "RMSE", a, b, "null:").stderr.decode())[1])


def size(path):
    return text("identify", "-format", "%wx%h", path)


def targets():
    return text("timeout", "3", "xclip", "-selection", "clipboard", "-t", "TARGETS", "-o").split()


def clipboard(kind):
    return sh("timeout", "5", "xclip", "-selection", "clipboard", "-t", kind, "-o").stdout


def clipboard_png(name):
    path = OUT / f"{name}.png"
    path.write_bytes(clipboard("image/png"))
    return path


def put_clipboard(content, kind="UTF8_STRING"):
    subprocess.run(["xclip", "-selection", "clipboard", "-t", kind, "-i"], input=content, timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def clear_clipboard():
    put_clipboard(b"nothing")


def viewable():
    """A window that covers the whole screen is on it."""
    for line in text("xwininfo", "-root", "-children").splitlines():
        found = re.match(rf"\s+(0x[0-9a-f]+) .* {W}x{H}\+0\+0 ", line)
        if found and "IsViewable" in text("xwininfo", "-id", found[1]):
            return True
    return False


def copies():
    """Live copies of the app that belong to this test."""
    found = []
    for proc in Path("/proc").glob("[0-9]*"):
        try:
            if (proc / "exe").resolve() == EXE and str(HOME).encode() in (proc / "environ").read_bytes():
                found.append(int(proc.name))
        except OSError:
            pass
    return found


def processes():
    return len(copies())


def again(*args):
    """Starts Bloodsnap once more, as the launcher's menu does."""
    subprocess.run([EXE, *args], timeout=10, stdout=subprocess.PIPE)
    time.sleep(0.8)


def launch():
    p = start(EXE)
    time.sleep(1.2)
    return p


def probe(path):
    data = json.loads(text("ffprobe", "-v", "error", "-count_frames", "-show_streams", "-show_format", "-of", "json", path))
    return {s["codec_type"]: s for s in data["streams"]}, float(data["format"]["duration"])


def volume(path):
    found = re.search(r"mean_volume: ([-\d.]+|-inf)", sh("ffmpeg", "-i", path, "-map", "0:a", "-af", "volumedetect", "-f", "null", "-").stderr.decode())
    return float(found[1]) if found else float("-inf")


def quick():
    before = shot("00-desktop")
    keys("Print")
    check("Print Screen opens the overlay", viewable())
    drag(60, 100, 1159, 699)
    check("the overlay closes after a quick copy", wait_until(lambda: not viewable(), 3))
    wait_until(lambda: "image/png" in targets())
    got = clipboard_png("01-quick-copy")
    check("the clipboard holds the exact pixels", difference(crop(before, 60, 100, 1100, 600), got) == 0, size(got))
    check("the screen is back to normal", difference(before, shot("02-after-quick")) == 0)
    rude("paste")
    check("a paste that nobody finishes doesn't block the next one", difference(got, clipboard_png("01-second-paste")) == 0)
    hold("Print", 3)
    check("holding the shortcut opens the overlay", viewable())
    keys("Escape")
    time.sleep(0.5)
    check("one Esc closes it", not viewable())
    again("--quit")
    check("the copy is still there after quitting", difference(got, clipboard_png("02-after-quitting")) == 0 and processes() == 1, f"{processes()} running")
    launch()
    keys("Print")
    check("Bloodsnap starts again next to it", viewable() and processes() == 2, f"{processes()} running")
    keys("Escape")
    clear_clipboard()
    check("the leftover ends when another app copies", wait_until(lambda: processes() == 1, 3), f"{processes()} running")


def ours(w, h):
    """Where the app's window of this size is."""
    for line in text("xwininfo", "-root", "-children").splitlines():
        found = re.match(rf"\s+(0x[0-9a-f]+) \(has no name\): \(\)\s+{w}x{h}\+(-?\d+)\+(-?\d+) ", line)
        if found and "IsViewable" in text("xwininfo", "-id", found[1]):
            return int(found[2]), int(found[3])
    return None


def preview():
    """The preview after a quick copy, a pinned screenshot, the list of recent ones, and text from a picture."""
    before = shot("00-desktop")
    card = lambda: ours(226, 210)
    whole = lambda: ours(266, 210)
    keys("alt+Print")
    check("Alt+Print Screen copies the whole screen at once", wait_until(whole, 3) and not viewable(), whole())
    shot("20-whole-screen")
    copy = clipboard_png("20-whole-copy")
    check("with nothing of Bloodsnap in it", difference(before, copy) == 0, size(copy))

    def copy_quickly():
        keys("Print")
        drag(60, 100, 459, 399)
        return wait_until(card, 3)

    check("a preview shows after a quick copy", copy_quickly() and not viewable(), card())
    shot("20-preview")
    first = clipboard_png("20-quick-copy")
    check("and the clipboard has the picture", difference(crop(before, 60, 100, 400, 300), first) == 0, size(first))
    keys("Print")
    check("the next capture doesn't show it", viewable() and difference(before, shot("00-second")) >= 0 and card() is None)
    keys("Escape")
    check("the preview opens the editor", copy_quickly())
    click(1159, 622)
    check("on the whole screen", wait_until(viewable, 3) and card() is None)
    keys("Escape")
    copy_quickly()
    move(10, H - 10)
    check("it goes away by itself", wait_until(lambda: card() is None, 9))
    copy_quickly()
    click(1213, 719)
    pinned = lambda: ours(400, 300)
    check("a pin stays where the picture was", wait_until(lambda: pinned() == (68, 108), 3) and card() is None, pinned())
    drag(160, 150, 360, 250)
    check("dragging moves it", pinned() == (268, 208), pinned())
    shot("21-pinned")
    keys("ctrl+Print")
    check("a capture starts above it", viewable())
    click(781, 34)
    time.sleep(1)
    shot("22-recent")
    click(334, 176)
    time.sleep(0.5)
    shot("23-reopened")
    clear_clipboard()
    keys("ctrl+c")
    wait_until(lambda: "image/png" in targets())
    check("a recent screenshot opens again with the same pixels", difference(first, clipboard_png("23-again")) == 0)
    move(460, 350)
    time.sleep(0.6)
    sh("xdotool", "click", "--repeat", 2, "--delay", 80, 1)
    check("a double-click closes the pin", wait_until(lambda: pinned() is None, 3))
    keys("Print")
    drag(60, 100, 359, 103)
    wait_until(lambda: ours(266, 134), 3)
    click(1213, 719)
    thin = lambda: ours(300, 36)
    check("a thin picture gets a pin with space for the close button", wait_until(lambda: thin() == (68, 92), 3), thin())
    move(350, 110)
    time.sleep(0.5)
    shot("24-thin-pin")
    click(350, 110)
    check("which closes it", wait_until(lambda: thin() is None, 3))
    if shutil.which("tesseract"):
        clear_clipboard()
        keys("ctrl+Print")
        drag(80, 150, 520, 230)
        keys("ctrl+shift+c")
        keys("ctrl+shift+c")
        wait_until(lambda: "UTF8_STRING" in targets() and b"Known wallpaper" in clipboard("UTF8_STRING"), 8)
        said = clipboard("UTF8_STRING").decode(errors="replace")
        check("the text in a picture is copied", "Known wallpaper" in said and viewable(), said)
        keys("Escape")
        keys("Escape")


def editor():
    sh("xdotool", "search", "--name", "^xmessage$", "set_desktop_for_window", "%@", "-1")
    time.sleep(0.3)
    before = shot("00-desktop")
    keys("ctrl+Print")
    move(850, 500)
    time.sleep(0.3)
    shot("03-window-pick")
    click(850, 500)
    got = clipboard_png("04-window")
    x, y, w, h = window_frame()
    check("a click copies the window under the pointer, which is on every workspace", difference(crop(before, x, y, w, h), got) == 0, size(got))
    keys("Escape")
    keys("ctrl+Print")
    drag(300, 200, 899, 599)
    tools = {"pen": 253, "highlighter": 286, "eraser": 319, "shapes": 352, "text": 385, "blur": 418, "crop": 451}
    left = 270
    clean = clipboard_png("05-clean")
    check("the editor copies on its own", difference(crop(before, 300, 200, 600, 400), clean) == 0)
    areas = {"pen": (340, 230, 440, 280), "highlighter": (480, 230, 600, 280), "box": (340, 330, 440, 400), "blur": (640, 340, 800, 420), "arrow": (640, 230, 740, 300)}
    for name, (x, y, x2, y2) in areas.items():
        click(left, tools.get(name, tools["shapes"]))
        if name == "arrow":
            click(left, tools["shapes"])
            keys("shift+Tab")
            keys("Return")
        drag(x, y, x2, y2)
        clear_clipboard()
    click(left, tools["text"])
    click(480, 340)
    sh("xdotool", "type", "--delay", "30", "Hello, Linux!")
    time.sleep(0.3)
    keys("Escape")
    marked = shot("06-editor-marks")
    for name, (x, y, x2, y2) in areas.items():
        changed = difference(crop(before, x - 12, y - 12, x2 - x + 24, y2 - y + 24), crop(marked, x - 12, y - 12, x2 - x + 24, y2 - y + 24, "crop2"))
        check(f"the {name} tool draws", changed > 100, f"{changed} px")
    changed = difference(crop(before, 478, 338, 140, 30), crop(marked, 478, 338, 140, 30, "crop2"))
    check("the text tool writes", changed > 100, f"{changed} px")
    keys("ctrl+z")
    click(480, 340)
    sh("xdotool", "type", "--delay", "30", "Helo, Linux!?")
    for key in ("BackSpace", *["Left"] * 10, "Right", "l", "Escape"):
        keys(key)
    again_marked = shot("06-editor-caret")
    check("the arrow keys move the caret, and letters go where it is", difference(crop(marked, 478, 338, 140, 30), crop(again_marked, 478, 338, 140, 30, "crop2")) == 0)
    keys("ctrl+z")
    undone = shot("07-undo")
    check("Ctrl+Z takes the text back", difference(crop(before, 478, 338, 140, 30), crop(undone, 478, 338, 140, 30, "crop2")) == 0)
    click(480, 340)
    sh("xdotool", "type", "--delay", "30", "one two")
    keys("ctrl+shift+Left")
    keys("ctrl+c")
    check("a selected word is copied as text", clipboard("UTF8_STRING") == b"two" and viewable(), clipboard("UTF8_STRING"))
    put_clipboard("dé\nf".encode())
    keys("ctrl+v")
    keys("ctrl+a")
    keys("ctrl+c")
    check("pasted text replaces the selection", clipboard("UTF8_STRING") == "one dé\nf".encode(), clipboard("UTF8_STRING"))
    keys("Delete")
    keys("Escape")
    move(1100, 700)
    clean = shot("07-before-shift")
    keys("r")
    sh("xdotool", "keydown", "shift")
    drag(640, 460, 740, 480)
    sh("xdotool", "keyup", "shift")
    keys("Escape")
    move(1100, 700)
    square = shot("07-square")
    changed = difference(crop(clean, 640, 530, 100, 32), crop(square, 640, 530, 100, 32, "crop2"))
    check("Shift makes a square", changed > 200, f"{changed} px")
    click(left, tools["eraser"])
    drag(620, 520, 660, 520)
    move(1100, 700)
    erased = shot("07-erased")
    erased_diff = re.match(r"[\d.e+]+", sh("compare", "-metric", "AE", "-fuzz", "1%", crop(clean, 300, 200, 600, 400), crop(erased, 300, 200, 600, 400, "crop2"), "null:").stderr.decode())
    check("the eraser takes the whole square and nothing else", difference(crop(clean, 620, 440, 140, 140), crop(erased, 620, 440, 140, 140, "crop2")) == 0 and erased_diff and int(float(erased_diff[0])) == 0)
    click(left, tools["crop"])
    drag(320, 215, 819, 514)
    shot("08-crop")
    keys("ctrl+s")
    check("Ctrl+S closes the editor", wait_until(lambda: not viewable(), 3))
    saved = sorted((HOME / "Pictures/Screenshots").glob("Screenshot *.png"))
    check("the picture is in Pictures/Screenshots", len(saved) == 1 and size(saved[0]) == "500x300", str([f"{s.name} {size(s)}" for s in saved]))
    if saved:
        shutil.copyfile(saved[0], OUT / "09-saved.png")
    keys("ctrl+Print")
    drag(300, 200, 899, 599)
    clear_clipboard()
    keys("ctrl+c")
    check("Ctrl+C copies and closes", wait_until(lambda: not viewable(), 3) and "image/png" in targets())


def preferences():
    keys("ctrl+Print")
    click(821, 34)
    shot("10-settings")
    file = APP_DIR / "settings.ini"
    click(*RECORDING_TAB)
    click(608, 174)
    check("a click changes the frame rate", wait_until(lambda: file.exists() and "fps=30" in file.read_text(), 5))
    shot("11-settings-30fps")
    quick_key = (710, 134)
    click(*GENERAL_TAB)
    click(*quick_key)
    keys("ctrl+shift+s")
    check("a new shortcut is saved", wait_until(lambda: "quick_key=Ctrl+Shift+S" in file.read_text(), 5), file.read_text().split("quick_key=")[-1].split("\n")[0])
    shot("12-settings-shortcut")
    keys("Escape")
    keys("Escape")
    check("Esc leaves the settings", not viewable())
    keys("Print")
    check("the old shortcut is free again", not viewable())
    keys("ctrl+shift+s")
    check("the new shortcut works", viewable())
    keys("Escape")
    keys("ctrl+Print")
    click(821, 34)
    click(*quick_key)
    keys("Print")
    check("Print Screen can be chosen again", "quick_key=PrtSc" in file.read_text())
    keys("Escape")
    keys("Escape")
    again("--quit")
    rude("shortcut")
    launch()
    shot("12-shortcut-moved")
    keys("Return")
    check("a shortcut that the desktop uses moves to a free key", "quick_key=Ctrl+Shift+PrtSc" in file.read_text())
    keys("ctrl+shift+Print")
    check("and the free key works", viewable())
    keys("Escape")
    again("--quit")
    file.write_text("quick_key=F9\nfull_key=F10\n")
    rude("shortcut", "F9", "F10")
    launch()
    keys("Return")
    again("--settings")
    click(quick_key[0], quick_key[1] + 40)
    keys("F10")
    keys("Return")
    check("a key that another app uses is refused", "full_key=F10" in file.read_text())
    click(quick_key[0], quick_key[1] + 40)
    keys("ctrl+shift+f")
    shot("13-other-still-taken")
    check("one shortcut can be changed while the other one is taken", "full_key=Ctrl+Shift+F" in file.read_text() and "quick_key=F9" in file.read_text())


def small_window():
    """The recording bar: ours, on screen, and smaller than the screen."""
    for line in text("xwininfo", "-root", "-children").splitlines():
        found = re.match(r"\s+(0x[0-9a-f]+) \(has no name\): \(\)\s+(\d+)x(\d+)\+(-?\d+)\+(-?\d+) ", line)
        if found and int(found[3]) == 60 and "IsViewable" in text("xwininfo", "-id", found[1]):
            return int(found[4]), int(found[5])
    return None


def tone(hz, sink):
    return start("ffmpeg", "-loglevel", "quiet", "-re", "-f", "lavfi", "-i", f"sine=frequency={hz}:duration=300", "-ac", "2", "-f", "pulse", "-device", sink, "tone")


def loudness(path, hz):
    """Mean volume in a narrow band, in dB."""
    found = re.search(r"mean_volume: ([-\d.]+|-inf)", sh("ffmpeg", "-i", path, "-map", "0:a", "-af", f"bandpass=f={hz}:width_type=h:w=20,volumedetect", "-f", "null", "-").stderr.decode())
    return float(found[1]) if found else -999.0


def frame(path, second, name):
    out = OUT / f"{name}.png"
    sh("ffmpeg", "-loglevel", "error", "-y", "-ss", second, "-i", path, "-frames:v", "1", out)
    return out


def distinct_frames(path):
    return len({line.split(",")[-1] for line in text("ffmpeg", "-loglevel", "error", "-i", path, "-map", "0:v", "-f", "framemd5", "-").splitlines() if not line.startswith("#")})


def likeness(path, picture):
    """How much each frame looks like the picture, in dB. Higher is closer."""
    lines = text("ffmpeg", "-loglevel", "error", "-i", path, "-i", picture, "-lavfi", "[0:v]format=rgb24[a];[1:v]format=rgb24[b];[a][b]psnr=stats_file=-", "-f", "null", "-")
    return [float(n) for n in re.findall(r"psnr_avg:([\d.]+|inf)", lines)]


def copied_file():
    found = re.match(r"file://(\S+)", clipboard("text/uri-list").decode())
    return Path(found[1].replace("%20", " ")) if found else None


def shake(seconds, x=700, y=450):
    """Moves the test window, so every frame has something new."""
    window = text("xdotool", "search", "--name", "^xmessage$").split()[-1]
    until, i = time.time() + seconds, 0
    while time.time() < until:
        i += 1
        sh("xdotool", "windowmove", window, x - 300 + i * 7 % 300, y - 150 + i * 3 % 100)
    sh("xdotool", "windowmove", window, x, y)


def window_frame():
    """The test window with its title bar, whose height depends on the system's fonts."""
    window = text("xdotool", "search", "--name", "^xmessage$").split()[-1]
    x, y, w, h = (int(re.search(rf"{key}:\s+(-?\d+)", text("xwininfo", "-id", window))[1]) for key in ("Absolute upper-left X", "Absolute upper-left Y", "Width", "Height"))
    left, right, top, bottom = map(int, text("xprop", "-id", window, "_NET_FRAME_EXTENTS").split("=")[1].split(","))
    return x - left, y - top, w + left + right, h + top + bottom


def sound_on():
    return bool(text("pactl", "info"))


def recording():
    """The countdown is over: the red Stop button is on the bar."""
    bar = small_window()
    if not bar:
        return False
    rgb = text("import", "-window", "root", "-crop", f"1x1+{bar[0] + 215}+{bar[1] + 18}", "-depth", "8", "-format", "%[fx:int(255*r)] %[fx:int(255*g)]", "info:").split()
    return len(rgb) == 2 and int(rgb[0]) > 220 and int(rgb[1]) < 150


def begin(area=None):
    keys("ctrl+Print")
    click(557, 34)
    if area:
        drag(*area)
    return wait_until(small_window, 3)


def tray():
    call = ["gdbus", "call", "--session", "--dest"]
    name = text("cat", RUN / "tray-item")
    check("the tray icon registers", name.startswith(":"), name)
    item = text(*call, name, "--object-path", "/StatusNotifierItem", "--method", "org.freedesktop.DBus.Properties.GetAll", "org.kde.StatusNotifierItem")
    check("the tray icon has a title, a picture and a menu", "Bloodsnap" in item and "IconPixmap" in item and "/Menu" in item)
    menu = text(*call, name, "--object-path", "/Menu", "--method", "com.canonical.dbusmenu.GetLayout", "--", "0", "-1", "[]")
    check("the menu has its four entries", all(t in menu for t in ("Take a screenshot", "Start recording", "Settings", "Quit")))

    def pick(entry):
        text(*call, name, "--object-path", "/Menu", "--method", "com.canonical.dbusmenu.Event", entry, "clicked", "<''>", "0")
        time.sleep(1.0)

    pick(3)
    check("Settings opens from the menu", viewable())
    shot("13-tray-settings")
    keys("Escape")
    keys("Escape")
    pick(1)
    check("a screenshot starts from the menu", viewable())
    keys("Escape")
    other = rude("pointer")
    pick(1)
    keys("Escape")
    check("Esc works while another app holds the pointer", not viewable())
    other.kill()
    other = rude("keyboard")
    pick(1)
    click(861, 34)
    check("the close button works while another app holds the keyboard", not viewable())
    pick(1)
    other.kill()
    time.sleep(0.5)
    keys("Escape")
    check("Esc works again once the keyboard is free", not viewable())
    pick(4)
    check("Quit ends the app", wait_until(lambda: processes() == 0, 5))


def record():
    begin((300, 200, 899, 599))
    bar = small_window()
    check("the recording bar opens", bar is not None, str(bar))
    time.sleep(0.4)
    shot("14-countdown")
    check("it records after the countdown", wait_until(recording, 15))
    shot("15-recording")
    shake(4)
    click(bar[0] + 186, bar[1] + 30)
    time.sleep(1.5)
    shot("16-paused")
    click(bar[0] + 186, bar[1] + 30)
    shake(1)
    hold("Print", 3)
    check("the shortcut stops the recording and opens the trim window", viewable())
    check("holding it does that only once", processes() == 2, f"{processes()} running")
    shot("17-trim")
    keys("ctrl+c")
    check("Ctrl+C copies the video and closes", wait_until(lambda: not viewable(), 5))
    wait_until(lambda: processes() == 1, 5)
    path = copied_file()
    check("the video file is on the clipboard after the recorder ended", path is not None and path.exists() and processes() == 1, str(path))
    streams, length = probe(path)
    v = streams["video"]
    check("the video is H.264 at the picked size and 60 fps", (v["codec_name"], v["width"], v["height"], v["r_frame_rate"]) == ("h264", 600, 400, "60/1"), f"{v['codec_name']} {v['width']}x{v['height']} {v['r_frame_rate']}")
    frames = int(v["nb_read_frames"])
    check("no frame is missing", abs(frames - length * 60) <= 3 and 4 < length < 9, f"{frames} frames, {length:.2f} s")
    check("the motion is in the video", distinct_frames(path) > 40, f"{distinct_frames(path)} different frames")
    frame(path, 2, "18-video-frame")


def full_screen():
    before = shot("00-desktop")
    keys("ctrl+Print")
    click(557, 34)
    click(741, 34)
    bar = wait_until(small_window, 3) and small_window()
    check("a full-screen recording starts", bool(bar))
    move(640, 700)
    wait_until(recording, 15)
    time.sleep(1)
    encoder = text("pgrep", "-f", f"ffmpeg.*matroska.*{HOME}")
    sh("kill", "-STOP", encoder)
    time.sleep(1)
    clock = crop(shot("00-stuck"), bar[0], bar[1], 90, 60).rename(RUN / "clock.png")
    time.sleep(1.2)
    check("the recording bar goes on while the encoder is stuck", difference(clock, crop(shot("00-stuck"), bar[0], bar[1], 90, 60)) > 0)
    sh("kill", "-CONT", encoder)
    time.sleep(1.5)
    shot("19-full-screen-recording")
    click(bar[0] + 235, bar[1] + 30)
    check("the Stop button opens the trim window", wait_until(viewable, 10))
    keys("ctrl+c")
    wait_until(lambda: processes() == 1, 6)
    path = copied_file()
    streams, length = probe(path)
    check("a slow encoder doesn't make the video shorter", length > 4.9, f"{length:.2f} s")
    check("it has the size of the screen", (streams["video"]["width"], streams["video"]["height"]) == (W, H))
    seen = frame(path, length - 1, "20-full-screen-frame")
    box = (bar[0], bar[1], 260, 60)
    score = unlike(crop(before, *box), crop(seen, *box, "crop2"))
    check("the recording bar is not in the video", score < 0.06, f"difference {score:.3f}")


def window():
    before = shot("00-desktop")
    x, y, w, h = window_frame()
    keys("ctrl+Print")
    click(557, 34)
    click(850, 520)
    check("a window recording starts", wait_until(small_window, 3))
    wait_until(recording, 15)
    shake(2)
    window = text("xdotool", "search", "--name", "^xmessage$").split()[-1]
    sh("xdotool", "windowminimize", window)
    time.sleep(1.0)
    sh("xdotool", "windowmap", window, "set_window", "--name", "#" * 30, window)
    time.sleep(0.6)
    after = shot("00-restored")
    keys("Print")
    wait_until(viewable, 10)
    keys("ctrl+c")
    wait_until(lambda: processes() == 1, 6)
    path = copied_file()
    streams, length = probe(path)
    title = crop(frame(path, length - 0.1, "21-restored-window"), 50, 0, w - 100, 20, "crop2")
    score = unlike(crop(after, x + 50, y, w - 100, 20), title)
    check("it goes on after the window was minimized", score < 0.06, f"difference {score:.3f}")
    check("it has the size of the window", (streams["video"]["width"], streams["video"]["height"]) == (w - w % 2, h - h % 2), f"{streams['video']['width']}x{streams['video']['height']}")
    frame(path, 1.5, "21-window-frame")
    alike = likeness(path, crop(before, x, y, w - w % 2, h - h % 2))
    check("every frame shows the whole window while it moves", min(alike[:120]) > 18, f"worst {min(alike[:120]):.1f} dB")
    # A restored window is on the screen a moment before its app has drawn it again.
    check("no frame is black while it is minimized", min(alike) > 10, f"worst {min(alike):.1f} dB")


def trim():
    before = shot("00-desktop")
    begin((300, 200, 899, 599))
    wait_until(recording, 15)
    shake(4)
    keys("Print")
    wait_until(viewable, 10)
    time.sleep(0.8)
    raw = sorted((APP_DIR / "temp").glob("*.mp4"))
    score = unlike(crop(before, 560, 360, 80, 80), crop(frame(raw[-1], 0, "22-first-frame"), 260, 160, 80, 80, "crop2")) if raw else 1.0
    check("the countdown is not in the first frame", score < 0.06, f"difference {score:.3f}")
    y = 604
    click(269, y)
    time.sleep(1.0)
    playing = shot("22-playing")
    time.sleep(0.5)
    check("the preview plays", difference(crop(playing, 340, 174, 600, 400), crop(shot("23-playing-later"), 340, 174, 600, 400, "crop2")) > 500)
    click(269, y)
    drag(294, y, 349, y)
    drag(506, y, 451, y)
    keys("r")
    drag(400, 230, 500, 300)
    click(309, 411)
    drag(360, 200, 759, 499)
    time.sleep(0.6)
    shot("24-trimmed")
    began = time.time()
    keys("ctrl+s")
    check("Ctrl+S exports and closes", wait_until(lambda: processes() == 1, 25), f"{time.time() - began:.1f} s")
    saved = sorted((HOME / "Videos/Screen Recordings").glob("*.mp4"))
    check("the clip is in Videos/Screen Recordings", len(saved) == 1)
    if not saved:
        return
    streams, length = probe(saved[0])
    v = streams["video"]
    check("it has the cropped size", (v["width"], v["height"]) == (400, 300), f"{v['width']}x{v['height']}")
    check("about half of it is left", 1.5 < length < 3.6, f"{length:.2f} s, {v['nb_read_frames']} frames")
    marked = frame(saved[0], 0.5, "25-trimmed-frame")
    red = text("convert", marked, "-format", "%[pixel:p{41,60}]", "info:")
    values = [float(n) for n in re.findall(r"[\d.]+", red)][:3]
    check("the drawn box is in it", len(values) == 3 and values[0] > 200 and values[1] < 120 and values[2] < 110, red)
    if sound_on():
        check("the sound was cut with it", abs(float(streams["audio"]["duration"]) - float(v["duration"])) < 0.15 and loudness(saved[0], 440) > -40)


def gif():
    begin((300, 200, 899, 599))
    wait_until(recording, 15)
    shake(2)
    keys("Print")
    wait_until(viewable, 10)
    time.sleep(0.8)
    click(933, 604)
    check("Save GIF writes a file", wait_until(lambda: list((HOME / "Videos/Screen Recordings").glob("*.gif")), 25))
    wait_until(lambda: processes() == 1, 25)
    path = sorted((HOME / "Videos/Screen Recordings").glob("*.gif"))[0]
    streams, length = probe(path)
    v = streams["video"]
    # Frames that look the same are merged, so a GIF can have fewer than 15 per second.
    check("the GIF moves at up to 15 fps", (v["width"], v["height"]) == (600, 400) and 20 < int(v["nb_read_frames"]) <= length * 15 + 2, f"{v['width']}x{v['height']} {v['nb_read_frames']} frames {length:.2f} s")
    frame(path, 1, "26-gif-frame")
    begin((300, 200, 899, 599))
    wait_until(recording, 15)
    shake(2)
    keys("Print")
    wait_until(viewable, 10)
    time.sleep(0.8)
    click(841, 604)
    check("Copy GIF closes the window", wait_until(lambda: processes() == 1, 25))
    copied = copied_file()
    check("the GIF is on the clipboard", copied is not None and copied.suffix == ".gif" and copied.exists(), str(copied))


def bsnap(*args):
    p = sh(EXE.with_name("bsnap"), *args)
    return p.returncode, p.stdout.decode(), p.stderr.decode()


def permission():
    """The switch in the settings, next to the running app."""
    file, made, switch = APP_DIR / "settings.ini", RUN / "refused", (640, 334)
    for args in (["windows"], ["shot", "-o", f"{made}.png"], ["record", "--seconds", "1", "-o", f"{made}.mp4"]):
        code, said, errors = bsnap(*args)
        check(f"bsnap {args[0]} is refused until the user allows it", code == 1 and said == "" and errors.startswith("bsnap: Command-line capture is disabled. To enable it, right-click"), errors)
    check("and nothing was written", not list(RUN.glob("refused*")))
    keys("ctrl+Print")
    click(821, 34)
    click(*switch)
    shot("27-agents-allowed")
    keys("Escape")
    keys("Escape")
    check("a click on the switch allows it at once", bsnap("windows")[0] == 0, file.read_text())
    file.write_text("agent_capture=off\n")
    keys("ctrl+Print")
    click(821, 34)
    click(*RECORDING_TAB)
    click(608, 174)
    check("the app doesn't undo a no that someone wrote into the file", "fps=30" in file.read_text() and "agent_capture=off" in file.read_text(), file.read_text())
    click(*GENERAL_TAB)
    click(*switch)
    keys("Escape")
    keys("Escape")
    move(10, H - 10)


def heard(path):
    return [loudness(path, hz) for hz in (440, 1000, 2500)]


def only(levels, *wanted):
    """The filter lets 3 % of a neighbour through, so a tone that isn't there is 25 dB below the others."""
    there = [levels[i] for i in wanted]
    return min(there) > -40 and all(level < max(there) - 25 for i, level in enumerate(levels) if i not in wanted)


def silence(path, hz):
    """The seconds without that tone."""
    said = sh("ffmpeg", "-i", path, "-map", "0:a", "-af", f"bandpass=f={hz}:width_type=h:w=200,bandpass=f={hz}:width_type=h:w=200,silencedetect=noise=-50dB:d=0.02", "-f", "null", "-").stderr.decode()
    return [(float(a), float(b)) for a, b in re.findall(r"silence_start: ([-\d.]+)\n.*silence_end: ([\d.]+)", said)]


def microphone():
    """bsnap microphone listing, selection, volume, and PulseAudio refusal checks."""
    if not sound_on():
        check("there is a sound server", False)
        return
    APP_DIR.mkdir(parents=True, exist_ok=True)
    file, film = APP_DIR / "settings.ini", RUN / "film.mp4"
    file.write_text("microphone=on\nmicrophone_id=headset\nmicrophone_volume=150\nagent_capture=on\n")

    check("bsnap lists the microphones, without the monitors of the speakers", bsnap("microphones") == (0, "0\tdefault\n1\tDesk\n2\tHeadset\n", ""), bsnap("microphones"))
    check("also as JSON", json.loads(bsnap("microphones", "--json")[1]) == [{"id": 0, "microphone": "default"}, {"id": 1, "microphone": "Desk"}, {"id": 2, "microphone": "Headset"}])
    def record(*args):
        return bsnap("record", "--seconds", "2", "--region", "0,0,100,100", "-o", film, *args)
    check("--sound records the speakers only", record("--sound")[0] == 0 and only(heard(film), 0), f"{heard(film)} dB, silent {silence(film, 440)}")
    check("--microphone records that one only", record("--microphone", "Desk", "--volume", "100")[0] == 0 and only(heard(film), 1), f"{heard(film)} dB, silent {silence(film, 1000)}")
    plain = heard(film)[1]
    record("--microphone", "1", "--volume", "10")
    check("--microphone id and --volume 10 make it 20 dB quieter", abs(plain - heard(film)[1] - 20) < 3, f"{plain} {heard(film)[1]} dB, silent {silence(film, 1000)}")
    record("--microphone", "default", "--sound")
    check("\"default\" is the one from the settings, with its volume", only(heard(film), 0, 2), f"{heard(film)} dB, silent {silence(film, 2500)}")
    check("a recording with sound has the asked length", abs(probe(film)[1] - 2) < 0.05, probe(film)[1])
    film.unlink()
    for bad in ("Attic", "9"):
        code, said, errors = record("--microphone", bad)
        check(f"an unknown microphone ({bad}) is refused", code == 1 and said == "" and "microphones" in errors and not film.exists(), errors)
    for option in (["--sound"], ["--microphone", "default"]):
        p = sh(EXE.with_name("bsnap"), "record", "--seconds", "1", "-o", film, *option, env={**os.environ, "PULSE_SERVER": "unix:/nowhere"})
        check(f"{option[0]} without a sound server is refused and leaves no file", p.returncode == 1 and p.stderr.startswith(b"bsnap: ") and not list(RUN.glob("film.mp4*")), p.stderr.decode())
    file.write_text("microphone_id=gone\nagent_capture=on\n")
    check("0 works like default, and a chosen microphone that is gone makes room for the system's", record("--microphone", "0")[0] == 0 and heard(film)[1] > -40, f"{heard(film)} dB")


def effects():
    """An output of an effects app: it passes the sound of its apps on to the speakers, here much quieter."""
    APP_DIR.mkdir(parents=True, exist_ok=True)
    file, film = APP_DIR / "settings.ini", RUN / "film.mp4"
    command = [EXE.with_name("bsnap"), "record", "--seconds", "4", "--region", "0,0,100,100", "--sound", "-o", film]
    output = text("pactl", "load-module", "module-remap-sink", "sink_name=any_name", "master=speakers")
    sh("pactl", "set-sink-input-volume", text("pactl", "list", "short", "sink-inputs").split()[0], "20%")
    tone(440, "any_name")
    time.sleep(1)
    file.write_text("agent_capture=on\nskip_effects=off\n")
    sh(*command)
    processed = heard(film)[0]
    file.write_text("agent_capture=on\n")
    sh(*command)
    check("the bypass records what apps play, not what the effects make of it", processed < -45 and only(heard(film), 0), f"{processed} dB, then {heard(film)} dB")
    p = subprocess.Popen(command)
    time.sleep(3)
    tone(1000, "speakers")
    p.wait(30)
    check("an app that goes around the effects is recorded too", heard(film)[1] > -40, f"{heard(film)} dB, silent {silence(film, 1000)}")
    running.pop().kill()
    time.sleep(0.5)
    sh("pactl", "set-default-source", "attic.monitor")
    p = subprocess.Popen(command)
    time.sleep(3)
    tone(2500, "attic")
    sh("pactl", "unload-module", output)
    p.wait(30)
    check("the end of the effects app doesn't bring in the microphone", probe(film)[1] > 3.9 and heard(film)[2] < -60, f"{heard(film)} dB")


def command_line():
    """bsnap, next to the running app."""
    permission()
    folder = RUN / "made"
    folder.mkdir()
    before = shot("00-desktop")
    x, y, w, h = window_frame()
    check("screens lists the one screen", bsnap("screens") == (0, f"1\t0,0,{W},{H}\n", ""))
    rows = json.loads(bsnap("windows", "--json")[1])
    mine = [r for r in rows if r["title"] == "xmessage"]
    check("windows lists the test window with its frame", len(mine) == 1 and [mine[0][k] for k in ("x", "y", "width", "height")] == [x, y, w, h], str(rows))
    window = mine[0]["window"]
    check("the plain list says the same", bsnap("windows")[1] == f"{window}\t{x},{y},{w},{h}\txmessage\n")

    out = folder / "screen.png"
    check("shot prints only the path", bsnap("shot", "-o", out) == (0, f"{out}\n", ""))
    check("the picture has the exact pixels of the screen", difference(before, out) == 0)
    code, said, _ = bsnap("shot", "--region", "60,100,501,301", "-o", out, "--json")
    check("a region replaces the file and has the exact pixels", difference(crop(before, 60, 100, 501, 301), out) == 0, said)
    check("--json gives its path and size", json.loads(said) == {"path": str(out), "width": 501, "height": 301})
    start("xmessage", "-geometry", "400x300+650+400", "-title", "cover", "A window on top")
    wait_until(lambda: "\tcover\n" in bsnap("windows")[1])
    time.sleep(0.5)
    bsnap("shot", "--window", window, "-o", OUT / "27-covered-window.png")
    score = unlike(crop(before, x + 5, y + 30, w - 10, h - 35), crop(OUT / "27-covered-window.png", 5, 30, w - 10, h - 35, "crop2"))
    check("a covered window comes out whole", size(OUT / "27-covered-window.png") == f"{w}x{h}" and score < 0.02, f"difference {score:.3f}")
    running.pop().kill()
    time.sleep(0.5)

    many = [subprocess.Popen([EXE.with_name("bsnap"), "shot"], stdout=subprocess.PIPE) for _ in range(6)]
    paths = {Path(p.communicate(timeout=60)[0].decode().strip()) for p in many}
    saved = set((HOME / "Pictures/Screenshots").iterdir())
    check("six shots at once make six whole files", len(paths) == 6 and paths == saved and all(difference(before, p) == 0 for p in paths), str(saved))

    kept = out.read_bytes()
    for args, code, reason in (
        (["shot", "--screen", "2", "-o", out], 1, "Screen 2 not found"),
        (["shot", "--window", "99999999", "-o", out], 1, "Window 99999999 not found"),
        (["shot", "--region", "1200,0,81,10", "-o", out], 1, "one screen"),
        (["shot", "-o", folder / "none/a.png"], 1, "Folder not found"),
        (["shot", "-o", "/proc/a.png"], 1, "Could not write"),
        (["shot", "-o", out / "a.png"], 1, "not a folder"),
        (["shot", "-o", ""], 2, "-o"),
        (["record", "--seconds", "1", "--screen", "2", "-o", folder / "a.mp4"], 1, "Screen 2 not found"),
        (["shot", "-o", folder / "a.jpg"], 2, ".png"),
        (["record"], 2, "--seconds"),
        ([], 2, "command"),
    ):
        got = bsnap(*args)
        check(f"bsnap {' '.join(map(str, args[:3]))} is refused", got[0] == code and got[1] == "" and got[2].startswith("bsnap: ") and reason in got[2], str(got))
    hidden = {k: v for k, v in os.environ.items() if k != "DISPLAY"}
    p = sh(EXE.with_name("bsnap"), "screens", env=hidden)
    check("without a display it says so", p.returncode == 1 and b"DISPLAY" in p.stderr, p.stderr.decode())
    p = sh(EXE.with_name("bsnap"), "shot", "-o", out, env={**os.environ, "WAYLAND_DISPLAY": "wayland-0"})
    check("on Wayland it says so on stderr", p.returncode == 1 and b"Wayland" in p.stderr and p.stdout == b"", p.stderr.decode())
    check("no refusal opened a window or touched a file", difference(before, shot("00-after")) == 0 and out.read_bytes() == kept and [p.name for p in folder.iterdir()] == ["screen.png"])

    film = OUT / "28-recording.mp4"
    p = subprocess.Popen([EXE.with_name("bsnap"), "record", "--seconds", "3", "--region", "300,200,601,400", "-o", film, "--json"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    wait_until(lambda: list(OUT.glob("28-recording.mp4.*")))
    drag(60, 600, 100, 640)
    keys("Print")
    drag(60, 600, 100, 640)
    shake(1)
    said, errors = p.communicate(timeout=60)
    streams, length = probe(film)
    v = streams["video"]
    check("record makes a film of the asked length", p.returncode == 0 and errors == b"" and abs(length - 3) < 0.02, f"{length:.2f} s {said.decode()}")
    check("--json gives its size and length", json.loads(said) == {"path": str(film), "width": v["width"], "height": v["height"], "seconds": json.loads(said)["seconds"]} and (v["width"], v["height"]) == (600, 400) and abs(json.loads(said)["seconds"] - length) < 0.1)
    if sound_on():
        check("it is silent while the speakers play", volume(film) < -80, f"{volume(film)} dB")
    late = folder / "late.mp4"
    p = subprocess.Popen([EXE.with_name("bsnap"), "record", "--seconds", "2", "-o", late, "--json"], stdout=subprocess.PIPE)
    wait_until(lambda: list(folder.glob("late.mp4.*.frames.mp4")))
    time.sleep(1.4)
    p.send_signal(signal.SIGSTOP)
    time.sleep(2)
    p.send_signal(signal.SIGCONT)
    said = p.communicate(timeout=60)[0]
    check("a computer that hangs near the end doesn't make it longer", json.loads(said)["seconds"] == 2 and abs(probe(late)[1] - 2) < 0.02, f"{probe(late)[1]:.2f} s {said.decode()}")
    late.unlink()

    for name, how, ready in (("stopped.mp4", signal.SIGINT, "*.frames.mp4"), ("stopped.gif", signal.SIGTERM, "*.part.mp4"), ("hung-up.mp4", signal.SIGHUP, "*.frames.mp4"), ("quit.mp4", signal.SIGQUIT, "*.frames.mp4")):
        p = subprocess.Popen([EXE.with_name("bsnap"), "record", "--seconds", "5", "-o", folder / name], stdout=subprocess.PIPE, stderr=subprocess.PIPE, start_new_session=True)
        # The recording is whole when `ready` is there for the GIF, so that signal comes while the GIF is made.
        seen = wait_until(lambda: list(folder.glob(name + ready)), 20)
        time.sleep(0.2 if name.endswith("gif") else 1)
        began = time.time()
        os.killpg(p.pid, how)
        said, errors = p.communicate(timeout=30)
        took = time.time() - began
        left = [f.name for f in folder.iterdir() if f.name != "screen.png"]
        check(f"{how.name} ends {name} and leaves nothing", seen and p.returncode == 1 and said == b"" and errors == b"bsnap: stopped\n" and left == [] and took < 3, f"{p.returncode} {errors.decode().strip()} {left} {took:.1f} s")
    check("no encoder goes on", text("pgrep", "-f", f"^ffmpeg.*{folder}") == "")

    script = f'echo mine > "{folder}/own.mp4.$$.part.mp4.frames.mp4"; exec "{EXE.with_name("bsnap")}" record --seconds 1 -o "{folder}/own.mp4"'
    p = sh("sh", "-c", script)
    mine = list(folder.glob("own.mp4.*"))
    check("a file with the name of an encoder's part stays as it is", p.returncode == 0 and len(mine) == 1 and mine[0].read_text() == "mine\n", str(mine))
    p = sh(EXE.with_name("bsnap"), "shot", "-o", "/bsnap-root.png")
    check("a file at the root has a plain path", p.stdout == b"/bsnap-root.png\n", p.stdout.decode() + p.stderr.decode())
    for path in (Path("/bsnap-root.png"), *mine, folder / "own.mp4"):
        path.unlink(missing_ok=True)

    animation = OUT / "29-recording.gif"
    p = subprocess.Popen([EXE.with_name("bsnap"), "record", "--seconds", "2", "--region", "300,200,600,400", "-o", animation], stdout=subprocess.PIPE)
    shake(2.5)
    check("a GIF works too", p.communicate(timeout=60)[0].decode() == f"{animation}\n" and p.returncode == 0)
    v, length = probe(animation)[0]["video"], probe(animation)[1]
    check("it moves", (v["width"], v["height"]) == (600, 400) and int(v["nb_read_frames"]) > 10 and 1.8 < length < 2.3, f"{v['nb_read_frames']} frames {length:.2f} s")
    p = subprocess.Popen([EXE.with_name("bsnap"), "record", "--seconds", "60", "--window", str(window), "--json"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    wait_until(lambda: list((HOME / "Videos/Screen Recordings").glob("*.part.mp4*")))
    time.sleep(2)
    sh("xdotool", "windowkill", window)
    said, errors = p.communicate(timeout=60)
    made = json.loads(said)
    check("a window that closes ends the recording with its real length", p.returncode == 0 and 1 < made["seconds"] < 5 and abs(probe(made["path"])[1] - made["seconds"]) < 0.2 and b"ended after" in errors, f"{said.decode()} {errors.decode()}")
    for made in OUT.iterdir():
        made.chmod(0o644)
    left = [p.name for d in (OUT, folder, HOME / "Videos/Screen Recordings") for p in d.iterdir() if "part" in p.name]
    check("no part of a file and no process is left", left == [] and text("pgrep", "-f", f"bsnap .*{folder}") == "", str(left))

    for proc in copies():
        os.kill(proc, 9)
    launch()
    begin((300, 200, 899, 599))
    wait_until(recording, 15)
    time.sleep(1)
    temp = APP_DIR / "temp"
    parts = [p.name for p in temp.iterdir()]
    for proc in copies():
        os.kill(proc, 9)
    time.sleep(1.5)
    launch()
    check("the next start clears what a crashed recording left", len(parts) > 0 and list(temp.iterdir()) == [], str(parts))

    sh("xrandr", "--setmonitor", "left", "640/170x800/210+0+0", "none")
    sh("xrandr", "--setmonitor", "*right", "640/170x800/210+640+0", "screen")
    check("the main screen comes first", bsnap("screens")[1] == "1\t640,0,640,800\n2\t0,0,640,800\n", bsnap("screens")[1] + text("xrandr", "--listmonitors"))
    now = shot("00-two-screens")
    bsnap("shot", "--screen", "2", "-o", out)
    check("--screen takes the other one", difference(crop(now, 0, 0, 640, 800), out) == 0)
    check("a region across two screens is refused", bsnap("shot", "--region", "600,0,100,100", "-o", out)[0] == 1)


ALL = {"quick": quick, "preview": preview, "editor": editor, "preferences": preferences, "tray": tray, "record": record, "full_screen": full_screen, "window": window, "trim": trim, "gif": gif, "command_line": command_line, "microphone": microphone, "effects": effects}


def main():
    start("xmessage", "-geometry", "300x120+700+450", "A test window")
    time.sleep(0.8)
    move(10, H - 10)
    start(sys.executable, Path(__file__).with_name("watcher.py"), RUN / "tray-item")
    if sound_on() and PART != "effects":
        tone(440, "speakers")
        tone(1000, "room")
        tone(2500, "attic")
    APP_DIR.mkdir(parents=True, exist_ok=True)
    (APP_DIR / "settings.ini").write_text("show_card=on\n" if PART == "preview" else "show_card=off\n")
    launch()
    try:
        print(f"-- {PART}", flush=True)
        ALL[PART]()
    finally:
        for p in reversed(running):
            p.kill()
        shutil.rmtree(HOME, ignore_errors=True)
        shutil.rmtree(RUN, ignore_errors=True)
    print(f"{sum(results)} of {len(results)} checks passed")
    return 0 if all(results) else 1


sys.exit(main())

"""Temporary: drives the real Windows app on a CI runner. Usage: seam-smoke.py EXE OUTDIR"""
import ctypes
import subprocess
import sys
import time
from ctypes import wintypes
from pathlib import Path

from PIL import ImageGrab

exe, out = sys.argv[1], Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
u = ctypes.WinDLL("user32", use_last_error=True)
u.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
u.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, ctypes.c_size_t, ctypes.c_ssize_t]
Proc = ctypes.WINFUNCTYPE(ctypes.c_bool, wintypes.HWND, ctypes.c_ssize_t)
CAPTURE, QUIT, RECORD, SETTINGS = 1, 2, 3, 4


def windows():
    found = []

    def each(h, _):
        name = ctypes.create_unicode_buffer(64)
        u.GetClassNameW(h, name, 64)
        if name.value == "BloodsnapSurface":
            r = wintypes.RECT()
            u.GetWindowRect(h, ctypes.byref(r))
            found.append((h, bool(u.IsWindowVisible(h)), r.right - r.left, r.bottom - r.top))
        return True

    u.EnumWindows(Proc(each), 0)
    return found


def tray():
    return next(h for h, _, w, _ in windows() if w == 0)


def shown():
    return sorted(f"{w}x{h}" for _, v, w, h in windows() if v)


def processes():
    text = subprocess.run(["tasklist", "/fi", f"imagename eq {Path(exe).name}", "/nh"], capture_output=True, text=True).stdout
    return text.count(Path(exe).name)


def tap(*keys):
    for k in keys:
        u.keybd_event(k, 0, 0, 0)
        time.sleep(0.03)
    for k in reversed(keys):
        u.keybd_event(k, 0, 2, 0)
        time.sleep(0.03)
    time.sleep(1.2)


def drag(x, y, x2, y2):
    u.SetCursorPos(x, y)
    time.sleep(0.2)
    u.mouse_event(2, 0, 0, 0, 0)
    for i in range(1, 11):
        u.SetCursorPos(x + (x2 - x) * i // 10, y + (y2 - y) * i // 10)
        time.sleep(0.03)
    u.mouse_event(4, 0, 0, 0, 0)
    time.sleep(1.2)


def tell(command):
    u.PostMessageW(tray(), 0x111, command, 0)
    time.sleep(1.8)


def report(step, extra=""):
    name = step.replace(" ", "-")
    ImageGrab.grab().save(out / f"{name}.png")
    print(f"{step}: processes={processes()} windows={shown()} {extra}", flush=True)


def clipboard():
    png = u.RegisterClipboardFormatW("PNG")
    return f"png={u.IsClipboardFormatAvailable(png)} dib={u.IsClipboardFormatAvailable(8)} file={u.IsClipboardFormatAvailable(15)}"


app = subprocess.Popen([exe])
time.sleep(4)
report("1 idle")
second = subprocess.Popen([exe])
print("2 second copy exits with", second.wait(10), flush=True)
tap(0x2C)
report("3 quick shot")
drag(200, 200, 500, 400)
report("4 quick shot copied", clipboard())
tap(0x11, 0x2C)
report("5 full capture")
drag(200, 200, 600, 450)
report("6 editor")
tap(0x1B)
report("7 editor closed")
tell(SETTINGS)
report("8 settings")
tap(0x1B)
tap(0x1B)
report("9 settings closed")
tell(RECORD)
drag(200, 200, 600, 500)
report("10 countdown")
time.sleep(5)
report("11 recording")
tap(0x2C)
time.sleep(2)
report("12 trim")
tap(0x1B)
time.sleep(1)
report("13 trim closed")
tell(QUIT)
try:
    print("14 quit with", app.wait(10), flush=True)
except subprocess.TimeoutExpired:
    print("14 still running", flush=True)
    app.kill()

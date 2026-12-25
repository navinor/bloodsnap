"""Temporary: drives and measures the real Windows app on a CI runner. Usage: seam-smoke.py OUTDIR BASE_EXE SEAM_EXE"""
import ctypes
import os
import statistics
import subprocess
import sys
import time
from ctypes import wintypes
from pathlib import Path

from PIL import ImageGrab

out = Path(sys.argv[1])
builds = {"base": sys.argv[2], "seam": sys.argv[3]}
settings = Path(os.environ["LOCALAPPDATA"]) / "Bloodsnap/settings.ini"
settings.parent.mkdir(parents=True, exist_ok=True)
settings.write_text("quick_key=F9\nfull_key=Ctrl+PrtSc\n")
u = ctypes.WinDLL("user32", use_last_error=True)
k = ctypes.WinDLL("kernel32")
u.SetProcessDpiAwarenessContext(ctypes.c_void_p(-4))
u.PostMessageW.argtypes = [wintypes.HWND, wintypes.UINT, ctypes.c_size_t, ctypes.c_ssize_t]
k.K32GetProcessMemoryInfo.argtypes = [wintypes.HANDLE, ctypes.c_void_p, wintypes.DWORD]
Proc = ctypes.WINFUNCTYPE(ctypes.c_bool, wintypes.HWND, ctypes.c_ssize_t)
F9, ESC, ENTER, CTRL, PRTSC = 0x78, 0x1B, 0x0D, 0x11, 0x2C
QUIT, RECORD, SETTINGS = 2, 3, 4


class Memory(ctypes.Structure):
    _fields_ = [("cb", wintypes.DWORD), ("faults", wintypes.DWORD)] + [(n, ctypes.c_size_t) for n in "peak_ws ws qpp qp qnpp qnp pagefile peak_pagefile private".split()]


def memory(app):
    m = Memory(cb=ctypes.sizeof(Memory))
    k.K32GetProcessMemoryInfo(int(app._handle), ctypes.byref(m), m.cb)
    return m.ws / 1048576, m.private / 1048576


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
    return subprocess.run(["tasklist", "/fi", "imagename eq bloodsnap.exe", "/nh"], capture_output=True, text=True).stdout.count("bloodsnap.exe")


def tap(*keys, pause=1.2):
    for key in keys:
        u.keybd_event(key, 0, 0, 0)
        time.sleep(0.03)
    for key in reversed(keys):
        u.keybd_event(key, 0, 2, 0)
        time.sleep(0.03)
    time.sleep(pause)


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


def clipboard():
    png = u.RegisterClipboardFormatW("PNG")
    return f"png={u.IsClipboardFormatAvailable(png)} dib={u.IsClipboardFormatAvailable(8)}"


def clear_clipboard():
    u.OpenClipboard(0)
    u.EmptyClipboard()
    u.CloseClipboard()


def drive(name, exe):
    lines = []

    def report(step, extra=""):
        (out / name).mkdir(parents=True, exist_ok=True)
        ImageGrab.grab().save(out / name / f"{step.replace(' ', '-')}.png")
        lines.append(f"{step}: processes={processes()} windows={shown()} {extra}")

    app = subprocess.Popen([exe])
    time.sleep(3)
    report("1 idle")
    clear_clipboard()
    tap(F9)
    report("2 quick shot", clipboard())
    drag(200, 200, 500, 400)
    report("3 quick shot copied", clipboard())
    tap(CTRL, PRTSC)
    report("4 full capture")
    drag(200, 200, 600, 450)
    tap(0x42)
    report("5 editor")
    clear_clipboard()
    tap(CTRL, 0x43)
    report("6 editor copied", clipboard())
    tell(SETTINGS)
    report("7 settings")
    tap(ESC)
    tap(ESC)
    u.PostMessageW(tray(), 0x8002, 0x7B, 0)
    time.sleep(0.8)
    report("8 tray menu")
    tap(F9)
    report("9 shortcut with the menu open")
    tap(ESC)
    tell(RECORD)
    drag(200, 200, 600, 500)
    report("10 recorder process")
    tap(ENTER)
    time.sleep(1)
    report("11 recorder closed")
    tell(QUIT)
    try:
        lines.append(f"12 quit with {app.wait(10)}")
    except subprocess.TimeoutExpired:
        lines.append("12 still running")
        app.kill()
    return lines


def measure(exe):
    app = subprocess.Popen([exe])
    time.sleep(8)
    idle = memory(app)
    times = []
    for _ in range(12):
        u.keybd_event(F9, 0, 0, 0)
        began = time.perf_counter()
        while not shown() and time.perf_counter() - began < 3:
            pass
        times.append((time.perf_counter() - began) * 1000)
        u.keybd_event(F9, 0, 2, 0)
        time.sleep(0.25)
        busy = memory(app)
        tap(ESC, pause=0.25)
    tell(QUIT)
    app.wait(10)
    return times, idle, busy


results = {name: drive(name, exe) for name, exe in builds.items()}
for a, b in zip(results["base"], results["seam"]):
    print(("same  " if a == b else "DIFF  ") + a + ("" if a == b else "  |  " + b), flush=True)
samples = {name: [] for name in builds}
for _ in range(2):
    for name, exe in builds.items():
        samples[name].append(measure(exe))
for name, runs in samples.items():
    times = [t for run in runs for t in run[0]]
    print(f"{name}: shortcut to overlay median {statistics.median(times):.1f} ms, min {min(times):.1f}, max {max(times):.1f}, n={len(times)}")
    print(f"{name}: idle working set {[round(r[1][0], 1) for r in runs]} MB, private {[round(r[1][1], 1) for r in runs]} MB; open private {[round(r[2][1], 1) for r in runs]} MB")
    print(f"{name}: exe {Path(builds[name]).stat().st_size} bytes")

"""Drives the real app on GNOME on Wayland, with input through GNOME itself. wayland.sh starts the desktop. Usage: wayland.py OUTDIR PART"""
import json
import os
import re
import shutil
import subprocess
import signal
import sys
import threading
import time
from pathlib import Path

import dbus

EXE = "/usr/bin/bloodsnap"
APP = "io.github.navinor.bloodsnap"
OUT, PART = Path(sys.argv[1]), sys.argv[2]
HOME = Path.home()
SCREEN = (1280, 800, 0, 0)
REMOTE, CAST, DISPLAYS = (f"org.gnome.Mutter.{name}" for name in ("RemoteDesktop", "ScreenCast", "DisplayConfig"))
KEYS = {"ctrl": 0xFFE3, "shift": 0xFFE1, "alt": 0xFFE9, "Escape": 0xFF1B, "Return": 0xFF0D, "Tab": 0xFF09, "F4": 0xFFC1, "Print": 0xFF61}
# The button of the question that GNOME asks about our shortcuts.
ADD = (843, 280)
CUSTOM_KEYS = "/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/"
results, app = [], None
bus = dbus.SessionBus()


def sh(*args):
    return subprocess.run([str(a) for a in args], capture_output=True, timeout=30)


def text(*args):
    return sh(*args).stdout.decode(errors="replace").strip()


def check(name, ok, detail=""):
    results.append(bool(ok))
    print(f"{'ok  ' if ok else 'FAIL'} {PART}: {name} {detail}", flush=True)


def wait_until(test, seconds=8):
    until = time.time() + seconds
    while time.time() < until:
        if test():
            return True
        time.sleep(0.05)
    return False


def service(name, path):
    return bus.get_object(name, path)


def shell(code):
    """Runs JavaScript in GNOME Shell."""
    return json.loads(service("org.gnome.Shell", "/org/gnome/Shell").Eval(code, dbus_interface="org.gnome.Shell")[1] or "null")


def monitors():
    """Name and current mode of each monitor, the widest one last."""
    state = service(DISPLAYS, "/org/gnome/Mutter/DisplayConfig").GetCurrentState(dbus_interface=DISPLAYS)[1]
    return sorted(((m[0][0], next(mode for mode in m[1] if mode[6].get("is-current"))) for m in state), key=lambda m: m[1][1])


def arrange(wanted_scale, kept=slice(None)):
    """Puts the kept monitors next to each other. GNOME's own order isn't always the same."""
    config = dbus.Interface(service(DISPLAYS, "/org/gnome/Mutter/DisplayConfig"), DISPLAYS)
    serial = config.GetCurrentState()[0]
    empty = dbus.Dictionary({}, signature="sv")
    layout, left = [], 0
    for name, mode in monitors()[kept]:
        scale = min(mode[5], key=lambda s: abs(s - wanted_scale))
        layout.append((left, 0, scale, dbus.UInt32(0), left == 0, [(name, mode[0], empty)]))
        left += int(mode[1])
    config.ApplyMonitorsConfig(serial, dbus.UInt32(1), dbus.Array(layout, signature="(iiduba(ssa{sv}))"), empty)
    time.sleep(2.5)


def connect_input():
    """The pointer moves on a stream of a monitor, so there is one stream for each."""
    global remote, streams
    path = service(REMOTE, "/org/gnome/Mutter/RemoteDesktop").CreateSession(dbus_interface=REMOTE)
    remote = dbus.Interface(service(REMOTE, path), REMOTE + ".Session")
    session = service(REMOTE, path).Get(REMOTE + ".Session", "SessionId", dbus_interface="org.freedesktop.DBus.Properties")
    cast = service(CAST, "/org/gnome/Mutter/ScreenCast").CreateSession({"remote-desktop-session-id": session}, dbus_interface=CAST)
    streams = [service(CAST, cast).RecordMonitor(name, dbus.Dictionary({}, signature="sv"), dbus_interface=CAST + ".Session") for name, _ in monitors()]
    remote.Start()
    time.sleep(0.5)
    keys("Escape", 1.5)


def keys(combination, wait=0.7):
    codes = [KEYS.get(k) or ord(k) for k in combination.split("+")]
    for down, order in ((True, codes), (False, codes[::-1])):
        for code in order:
            remote.NotifyKeyboardKeysym(dbus.UInt32(code), down)
            time.sleep(0.03)
    time.sleep(wait)


def move(x, y, monitor=0):
    remote.NotifyPointerMotionAbsolute(streams[monitor], float(x), float(y))
    time.sleep(0.06)


def button(down):
    remote.NotifyPointerButton(272, down)
    time.sleep(0.08)


def click(x, y, monitor=0):
    move(x - 40, y + 8, monitor)
    move(x - 5, y, monitor)
    move(x, y, monitor)
    time.sleep(0.3)
    button(True)
    button(False)
    time.sleep(0.8)


def drag(x, y, x2, y2, monitor=0):
    move(x, y, monitor)
    button(True)
    for i in range(1, 7):
        move(x + (x2 - x) * i // 6, y + (y2 - y) * i // 6, monitor)
    button(False)
    time.sleep(0.8)


def shot(name):
    path = OUT / f"{PART}-{name}.png"
    service("org.gnome.Shell.Screenshot", "/org/gnome/Shell/Screenshot").Screenshot(False, False, str(path), dbus_interface="org.gnome.Shell.Screenshot")
    return path


def crop(path, x, y, w, h, name="crop"):
    out = Path("/tmp") / f"{name}.png"
    sh("convert", path, "-crop", f"{w}x{h}+{x}+{y}", "+repage", out)
    return out


def difference(a, b):
    found = re.match(r"[\d.e+]+", sh("compare", "-metric", "AE", a, b, "null:").stderr.decode())
    return int(float(found[0])) if found else -1


def size(path):
    return text("identify", "-format", "%wx%h", path)


def pasted(name):
    """What a Wayland app gets from the clipboard."""
    path = OUT / f"{PART}-{name}.png"
    path.write_bytes(sh("timeout", "5", "wl-paste", "-t", "image/png").stdout)
    return path


def windows():
    """Places of the app's windows, the front one first."""
    found = re.findall(r'(0x[0-9a-f]+) "Bloodsnap".* (\d+)x(\d+)\+-?\d+\+-?\d+\s+\+(-?\d+)\+(-?\d+)', text("xwininfo", "-root", "-tree"))
    return [tuple(map(int, f[1:])) for f in found if "IsViewable" in text("xwininfo", "-id", f[0])]


def overlay(place=SCREEN):
    return place in windows()


def message():
    return next((w for w in windows() if 400 < w[0] < 700), None)


def said(pattern):
    """Finds what a message says in the app's memory, because the text is only drawn. The newest process shows it."""
    pid = text("pgrep", "-n", "-x", "bloodsnap")
    with open(f"/proc/{pid}/maps") as maps, open(f"/proc/{pid}/mem", "rb", 0) as memory:
        for line in maps:
            place, rights, _, _, _, *name = line.split()
            if not rights.startswith("rw") or name not in ([], ["[heap]"]):
                continue
            start, end = (int(n, 16) for n in place.split("-"))
            memory.seek(start)
            found = re.search(pattern, memory.read(end - start))
            if found:
                return found
    return None


def message_in_front(picture):
    """The OK button is where the message has it, so nothing covers it."""
    if not message():
        return False
    x, y = message()[2] + message()[0] - 98, message()[3] + message()[1] - 39
    red, green = map(int, text("convert", picture, "-format", f"%[fx:int(255*p{{{x},{y}}}.r)] %[fx:int(255*p{{{x},{y}}}.g)]", "info:").split())
    return red > 230 and green < 140


def processes():
    if app:
        app.poll()
    return len(text("pgrep", "-x", "bloodsnap").split())


def again(*args):
    """Starts Bloodsnap once more, as the launcher's menu does."""
    subprocess.Popen([EXE, *args], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(0.4)


def start(*args):
    global app
    settings = HOME / ".local/share/Bloodsnap/settings.ini"
    if not settings.exists():
        settings.parent.mkdir(parents=True, exist_ok=True)
        settings.write_text("show_card=off\n")
    app = subprocess.Popen([EXE, *args], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def quit_app():
    again("--quit")
    wait_until(lambda: app.poll() is not None)
    time.sleep(0.5)


def allow(answer, names=("", APP)):
    """Stores the person's answer to GNOME's question. Portals before 1.20 don't know the app's name."""
    store = service("org.freedesktop.impl.portal.PermissionStore", "/org/freedesktop/impl/portal/PermissionStore")
    for name in names:
        store.SetPermission("screenshot", True, "screenshot", name, [answer], dbus_interface="org.freedesktop.impl.portal.PermissionStore")


def asks_for_shortcuts():
    return shell("global.get_window_actors().some(a => (a.meta_window.get_wm_class() || '').includes('GlobalShortcutsProvider'))")


def start_quietly():
    """Starts it and closes what it has to say about shortcuts."""
    start()
    wait_until(lambda: message() or asks_for_shortcuts())
    time.sleep(1)
    if asks_for_shortcuts():
        keys("Escape")
        wait_until(message)
    keys("Return")
    check("Bloodsnap starts", processes() == 1 and not windows())


def native_window():
    """A window of a Wayland app that has the keyboard."""
    subprocess.Popen(["nautilus", "--new-window"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(4)
    click(700, 560)


def question():
    """The very first screenshot, before the person has allowed anything."""
    start_quietly()
    again("--screenshot")
    check("GNOME asks for the permission", wait_until(is_asking))
    time.sleep(1)
    shot("asked")
    keys("Tab")
    keys("Return")
    check("the overlay opens after it", wait_until(overlay), windows())
    keys("Escape")
    check("Esc closes it", not windows())
    again("--screenshot")
    check("the next time it doesn't ask", wait_until(overlay))
    keys("Escape")


def is_asking():
    return shell("Main.modalCount") > 0


def denied():
    """One Deny is one question."""
    start_quietly()
    again("--screenshot")
    check("GNOME asks for the permission", wait_until(is_asking))
    time.sleep(1)
    keys("Return", 0)
    wait_until(lambda: not is_asking(), 3)
    asked_again = wait_until(lambda: is_asking() or message(), 8) and is_asking()
    check("and doesn't ask again after Deny", not asked_again and message(), windows())
    time.sleep(1)
    check("nor later", not is_asking())


def gone(screen):
    """The person unplugs the screen while GNOME asks. Without the left one, the other one takes its place."""
    start_quietly()
    move(800, 400, screen)
    move(820, 420, screen)
    again("--screenshot")
    wait_until(is_asking)
    time.sleep(1)
    arrange(1.0, slice(1 - screen, 2 - screen))
    keys("Tab")
    keys("Return")
    wait_until(message)
    time.sleep(0.5)
    shot("message")
    check("it says that the screen is gone", message() and processes() == 1, f"{windows()} {processes()} running")


def follows():
    """It opens on the screen with the pointer, also when the pointer got there over Wayland windows, which X11 doesn't see."""
    allow("yes")
    start_quietly()
    places = [SCREEN, (1600, 900, 1280, 0)]
    seen = []
    for screen in (0, 1, 0, 1, 0):
        move(800, 400, screen)
        move(820, 420, screen)
        time.sleep(0.5)
        again("--screenshot")
        wait_until(lambda: any(overlay(place) for place in places))
        seen.append((screen, windows()))
        keys("Escape")
    check("it opens on the screen with the pointer", all(found == [places[screen]] for screen, found in seen), seen)


def asks_for_screen():
    return shell("global.get_window_actors().some(a => a.meta_window.get_title() === 'Share Screen')")


def bar():
    """The recording bar has no name, so its size tells."""
    found = re.findall(r"(0x[0-9a-f]+) .* (\d+)x(\d+)\+-?\d+\+-?\d+\s+\+(-?\d+)\+(-?\d+)", text("xwininfo", "-root", "-tree"))
    return next((f for f in found if 200 < int(f[1]) < 400 and 40 < int(f[2]) < 100 and "IsViewable" in text("xwininfo", "-id", f[0])), None)


def videos():
    return sorted((HOME / ".local/share/Bloodsnap/temp").glob("*.mp4"))


def likeness(video, second, picture, name):
    """The mean difference between a picture and a frame of the video, from 0 to 1."""
    out = HOME / f"{name}.png"
    sh("ffmpeg", "-loglevel", "error", "-y", *second, "-i", video, "-update", "1", "-frames:v", "1", out)
    shutil.copy(out, OUT / f"{PART}-{name}.png")
    found = subprocess.run(["compare", "-metric", "MAE", str(out), str(picture), "null:"], capture_output=True, text=True).stderr
    return float(re.search(r"\((.*)\)", found)[1])


def record_region(*area):
    again("--record")
    wait_until(overlay)
    time.sleep(0.5)
    drag(*(area or (200, 80, 799, 479)))
    return wait_until(asks_for_screen, 4)


def share():
    """Says yes to GNOME. The recording runs when this returns."""
    time.sleep(1.5)
    click(925, 189)
    time.sleep(3.8)


def stop_in_gnome():
    """GNOME's orange button makes this call for every session, but one of them is the input of these checks."""
    shell("[...Main.panel.statusArea.screenSharing._handles].at(-1).stop()")


def trimming():
    return wait_until(overlay) and len(videos()) == 1


def about(video):
    found = json.loads(text("ffprobe", "-v", "error", "-count_frames", "-select_streams", "v", "-show_entries", "stream=width,height,nb_read_frames,r_frame_rate:format=duration", "-of", "json", video))
    return found["streams"][0], float(found["format"]["duration"])


def start_with_key():
    """Accepts GNOME's shortcuts, or closes the message where GNOME has none."""
    start()
    wait_until(lambda: message() or asks_for_shortcuts())
    time.sleep(1.5)
    has_key = asks_for_shortcuts()
    if has_key:
        click(*ADD)
        time.sleep(1)
    else:
        keys("Return")
    return has_key


def cpu(pid, seconds):
    """How much of one processor core a process takes, in percent."""
    def used():
        return sum(map(int, Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[11:13]))
    before = used()
    time.sleep(seconds)
    return (used() - before) / os.sysconf("SC_CLK_TCK") / seconds * 100


def full():
    """Every window of ours would be in the recording of a whole screen, so there is no bar."""
    allow("yes")
    has_key = start_with_key()
    move(1000, 700)
    time.sleep(0.5)
    screen = shot("before")
    again("--record")
    wait_until(overlay)
    time.sleep(0.5)
    click(689, 34)
    way = rb"Press (Ctrl|Control)\+Print" if has_key else rb"Press your shortcut for a full capture or a quick copy, or run /usr/bin/bloodsnap --copy"
    check("a message says how to stop it", wait_until(message) and said(rb"To stop it:\n\n" + way), said(rb"To stop it:[^\0]*"))
    time.sleep(0.5)
    shot("message")
    keys("Return")
    check("then GNOME asks", wait_until(asks_for_screen))
    share()
    check("it has no bar", not bar(), bar())
    shot("recording")
    busy = cpu(text("pgrep", "-n", "-x", "bloodsnap"), 4)
    check("the recorder rests between the frames", busy < 60, f"{busy:.0f} % of a core")
    stop_in_gnome()
    check("GNOME's Stop opens the trim window", trimming(), f"{windows()} {videos()}")
    time.sleep(1)
    shot("trim")
    stream, length = about(videos()[0])
    check("with what was recorded", (stream["width"], stream["height"]) == (1280, 800) and 2 < length < 8, f"{stream} {length}")
    before = crop(screen, 0, 40, 1280, 760, "full")
    for name, second in (("first", ["-ss", "0"]), ("last", ["-sseof", "-0.3"])):
        frame = HOME / f"{name}.png"
        sh("ffmpeg", "-loglevel", "error", "-y", *second, "-i", videos()[0], "-update", "1", "-frames:v", "1", "-vf", "crop=1280:760:0:40", frame)
        shutil.copy(frame, OUT / f"{PART}-{name}.png")
        far = subprocess.run(["compare", "-metric", "AE", "-fuzz", "20%", str(frame), str(before), "null:"], capture_output=True, text=True).stderr
        check(f"the {name} frame has no window of ours", float(far.split()[0]) < 1500, far)


def hint():
    """Without a bar, the countdown says how to stop."""
    allow("yes")
    start_with_key()
    move(1000, 700)
    time.sleep(0.5)
    screen = shot("asked-before")
    again("--record")
    wait_until(overlay)
    time.sleep(0.5)
    click(689, 34)
    wait_until(message)
    keys("Return")
    wait_until(asks_for_screen)
    time.sleep(1.5)
    click(925, 189)
    time.sleep(0.2)
    two = shot("asked-two")
    check("GNOME asks the first time", not message() and not asks_for_screen(), windows())
    strip = (440, 440, 400, 60)
    there = difference(crop(screen, *strip, "strip"), crop(two, *strip, "strip-two"))
    check("the countdown says how to stop", there > 2000, f"{there} px")
    time.sleep(4)
    stop_in_gnome()
    check("it stops", wait_until(overlay) and videos())
    first = OUT / f"{PART}-asked-first.png"
    sh("ffmpeg", "-loglevel", "error", "-y", "-ss", "0", "-i", videos()[-1], "-frames:v", "1", first)
    far = subprocess.run(["compare", "-metric", "AE", "-fuzz", "20%", str(crop(first, *strip, "strip-first")), str(crop(screen, *strip, "strip")), "null:"], capture_output=True, text=True).stderr
    check("and that is not in the first frame", float(far.split()[0]) < 50, far)
    keys("Escape")
    keys("Escape")
    wait_until(lambda: processes() == 1)


def again_quietly():
    """GNOME asks once for each screen."""
    allow("yes")
    start_quietly()
    record_region()
    share()
    again("--copy")
    trimming()
    keys("Escape")
    keys("Escape")
    wait_until(lambda: processes() == 1)
    kept = list((HOME / ".local/share/Bloodsnap").glob("screen *"))
    check("one file keeps the permission, for this user only", len(kept) == 1 and kept[0].stat().st_mode & 0o777 == 0o600, [oct(k.stat().st_mode) for k in kept])
    asked = record_region()
    check("the next recording asks nothing", not asked and bar(), bar())
    time.sleep(3.5)
    again("--screenshot")
    check("and --screenshot stops it", trimming())
    keys("Escape")
    keys("Escape")
    wait_until(lambda: processes() == 1)
    kept[0].write_text("6b1f4f0e-5a0f-4b5e-9c0e-0123456789ab")
    check("with a permission that GNOME refuses it asks again", record_region())
    time.sleep(1.5)
    keys("Escape")
    check("and the bad one is gone", wait_until(lambda: processes() == 1) and not kept[0].exists() and not windows(), windows())


def paused():
    """The person pauses, and then GNOME ends the stream."""
    allow("yes")
    start_quietly()
    record_region()
    share()
    time.sleep(2)
    click(719, 510)
    time.sleep(3)
    shot("paused")
    stop_in_gnome()
    check("the trim window opens", trimming(), f"{windows()} {videos()}")
    time.sleep(1)
    shot("trim")
    length = about(videos()[0])[1]
    check("with what was recorded before the pause", 1.5 < length < 6, length)


def cut():
    """PipeWire goes away during a recording."""
    allow("yes")
    start_quietly()
    record_region()
    share()
    time.sleep(2)
    sh("pkill", "-9", "-x", "pipewire")
    check("the trim window opens", trimming(), f"{windows()} {videos()}")
    time.sleep(1)
    shot("trim")
    length = about(videos()[0])[1]
    check("with what was recorded", 1.5 < length < 6, length)


def blank():
    """The stream never gives a picture."""
    global EXE
    allow("yes")
    copy = HOME / "bloodsnap"
    code = Path(EXE).read_bytes()
    asks, never = b"pw_stream_dequeue_buffer", b"sched_yield"
    copy.write_bytes(code.replace(asks, never.ljust(len(asks), b"\0")))
    check("this Bloodsnap gets no frames", code.count(asks) == 1)
    copy.chmod(0o755)
    EXE = str(copy)
    start_quietly()
    record_region()
    share()
    check("a message says that no picture came", wait_until(message, 10), windows())
    time.sleep(0.5)
    shot("message")
    keys("Return")
    check("and nothing is left", wait_until(lambda: processes() == 1) and not windows() and not videos(), f"{windows()} {videos()}")


def edge():
    """The border is not in the recording of a region in the corner of the screen."""
    allow("yes")
    start_quietly()
    move(1000, 200)
    time.sleep(0.5)
    before = crop(shot("before"), 0, 400, 600, 400, "corner")
    record_region(0, 400, 599, 799)
    share()
    shot("recording")
    check("the bar is above it", bar() and int(bar()[4]) + int(bar()[2]) <= 400 + 8, bar())
    time.sleep(1)
    again("--copy")
    check("it stops", trimming())
    frame = HOME / "edge.png"
    sh("ffmpeg", "-loglevel", "error", "-y", "-ss", "0", "-i", videos()[0], "-frames:v", "1", frame)
    shutil.copy(frame, OUT / f"{PART}-first.png")
    far = subprocess.run(["compare", "-metric", "AE", "-fuzz", "20%", str(frame), str(before), "null:"], capture_output=True, text=True).stderr
    check("no border in the picture", float(far.split()[0]) < 500, far)


def other_screen():
    """The person shares the wrong screen."""
    allow("yes")
    start_quietly()
    check("GNOME asks", record_region())
    time.sleep(1.5)
    shot("asked")
    click(757, 420)
    time.sleep(0.5)
    shot("chosen")
    click(925, 189)
    check("a message says which screen it needs", wait_until(message) and said(rb"screen 1 from the left, with 1280 x 800"), said(rb"That is a different[^\0]*"))
    time.sleep(0.5)
    shot("message")
    keys("Return")
    check("and GNOME asks again", wait_until(asks_for_screen))
    time.sleep(1.5)
    click(484, 475)
    time.sleep(0.5)
    share()
    check("the right one is recorded", bar() and not message(), f"{bar()} {windows()}")
    again("--copy")
    check("and opens in the trim window", trimming())
    keys("Escape")
    keys("Escape")
    wait_until(lambda: processes() == 1)
    next((HOME / ".local/share/Bloodsnap").glob("screen *")).write_text("6b1f4f0e-5a0f-4b5e-9c0e-0123456789ab")
    check("with an old permission GNOME asks", record_region())
    time.sleep(1.5)
    click(757, 420)
    time.sleep(0.5)
    click(925, 189)
    check("and the message about the wrong screen comes too", wait_until(message) and said(rb"screen 1 from the left, with 1280 x 800"), windows())


def pace():
    """New pictures a second while something moves."""
    allow("yes")
    start_quietly()
    player = subprocess.Popen(["env", "SDL_VIDEODRIVER=x11", "ffplay", "-loglevel", "error", "-an", "-noborder", "-left", "300", "-top", "130", "-f", "lavfi", "testsrc2=s=400x300:r=60"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(2)
    record_region()
    share()
    time.sleep(5)
    again("--copy")
    check("it stops", trimming())
    player.kill()
    stream, length = about(videos()[0])
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", videos()[0], "-f", "rawvideo", "-pix_fmt", "gray", "-"], capture_output=True).stdout
    frames = [raw[i:i + 240000] for i in range(0, len(raw), 240000)]
    changed = [sum(abs(a - b) > 24 for a, b in zip(one[::7], two[::7])) for one, two in zip(frames, frames[1:])]
    rate = sum(n > 20 for n in changed) / length
    check("the picture moves", rate > 15, f"{rate:.1f} new pictures a second, {int(stream['nb_read_frames']) / length:.1f} frames a second")


def missing():
    """A system without PipeWire."""
    global EXE
    allow("yes")
    copy = HOME / "bloodsnap"
    copy.write_bytes(Path(EXE).read_bytes().replace(b"libpipewire-0.3.so.0", b"libpipewire-0.3.so.9"))
    copy.chmod(0o755)
    EXE = str(copy)
    start_quietly()
    check("GNOME isn't asked", not record_region())
    shot("message")
    check("a short message says what to install", message() and message()[1] < 200, windows())
    keys("Return")
    check("and nothing is left", wait_until(lambda: processes() == 1) and not windows() and not videos(), f"{windows()} {videos()}")


def sound():
    """A film with a flash and a beep at the same moment, once a second, stays in step."""
    sh("pw-cli", "create-node", "adapter", "{ factory.name=support.null-audio-sink node.name=speakers media.class=Audio/Sink object.linger=true audio.position=[ FL FR ] }")
    film = HOME / "flash.mp4"
    sh("ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "color=black:s=400x300:r=60:d=8", "-f", "lavfi", "-i", "sine=frequency=1000:r=48000:d=8",
       "-vf", "drawbox=c=white:t=fill:enable='lt(mod(t,1),0.2)'", "-af", "volume='lt(mod(t,1),0.2)':eval=frame", "-c:v", "libx264", "-c:a", "aac", film)
    allow("yes")
    start_quietly()
    player = subprocess.Popen(["env", "SDL_VIDEODRIVER=x11", "SDL_AUDIODRIVER=pulse", "ffplay", "-loglevel", "error", "-loop", "0", "-noborder", "-left", "300", "-top", "130", str(film)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1.5)
    record_region()
    share()
    shot("recording")
    time.sleep(4.5)
    again("--copy")
    check("it stops", trimming())
    player.kill()
    video = videos()[0]
    light = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", video, "-vf", "crop=100:100:200:150,scale=1:1:flags=area", "-f", "rawvideo", "-pix_fmt", "gray", "-"], capture_output=True).stdout
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", video, "-ac", "1", "-ar", "8000", "-f", "u8", "-"], capture_output=True).stdout
    loud = [max(abs(b - 128) for b in raw[i:i + 40]) for i in range(0, len(raw) - 40, 40)]
    flashes = [i / 60 for i in range(1, len(light)) if light[i] > 128 >= light[i - 1]]
    beeps = [i / 200 for i in range(20, len(loud)) if loud[i] > 8 and max(loud[i - 20:i]) <= 8]
    check("the sound is there", len(beeps) >= 3, f"{len(beeps)} beeps, {len(flashes)} flashes, loudest {max(loud, default=0)}")
    apart = [min((b - f for b in beeps), key=abs) for f in flashes[1:-1]] if beeps else [9]
    check("and in step with the picture", len(apart) >= 2 and max(map(abs, apart)) < 0.15, [f"{a * 1000:.0f} ms" for a in apart])

    # Real PipeWire filter-chain (-30 dB) at 30 fps: verifies node.virtual / node.link-group filtering and ring buffering.
    keys("Escape")
    time.sleep(0.5)
    sh("pkill", "-x", "bloodsnap")
    wait_until(lambda: processes() == 0)
    fc_dir = HOME / ".config/pipewire/filter-chain.conf.d"
    fc_dir.mkdir(parents=True, exist_ok=True)
    (fc_dir / "eq.conf").write_text(
        'context.modules = [{ name = libpipewire-module-filter-chain args = {\n'
        '  node.description = "EQ" media.name = "EQ"\n'
        '  filter.graph = { nodes = [{ type = builtin name = cut label = bq_highshelf control = { "Freq" = 20.0 "Q" = 0.7 "Gain" = -30.0 } }] }\n'
        '  audio.channels = 2 audio.position = [ FL FR ]\n'
        '  capture.props = { node.name = "eq_sink" media.class = Audio/Sink }\n'
        '  playback.props = { node.name = "eq_out" node.passive = true target.object = "speakers" }\n'
        '} }]\n'
    )
    fc = subprocess.Popen(["pipewire", "-c", "filter-chain.conf"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    tone = HOME / "tone.wav"
    sh("ffmpeg", "-loglevel", "error", "-y", "-f", "lavfi", "-i", "sine=frequency=1000:r=48000:d=8", "-af", "volume=4", tone)
    time.sleep(1.5)
    player = subprocess.Popen(["env", "SDL_AUDIODRIVER=pulse", "PULSE_SINK=eq_sink", "ffplay", "-loglevel", "error", "-nodisp", "-loop", "0", str(tone)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(1.5)
    settings = HOME / ".local/share/Bloodsnap/settings.ini"
    settings.parent.mkdir(parents=True, exist_ok=True)
    levels = []
    for skip in ("off", "on"):
        settings.write_text(f"fps=30\nskip_effects={skip}\n")
        start_quietly()
        record_region()
        time.sleep(6)
        again("--copy")
        check(f"filter-chain ({skip}) stops", trimming())
        v = sorted(videos(), key=lambda p: p.stat().st_mtime)[-1]
        raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", v, "-ss", "0.5", "-t", "1.5", "-ac", "1", "-ar", "8000", "-f", "u8", "-"], capture_output=True).stdout
        levels.append(max((abs(b - 128) for b in raw), default=0))
        keys("Escape")
        time.sleep(0.5)
        sh("pkill", "-x", "bloodsnap")
        wait_until(lambda: processes() == 0)
    player.kill()
    fc.kill()
    check("PipeWire bypass skips the filter chain without doubling", levels[0] < 15 and 40 < levels[1] < 90, f"off={levels[0]}, on={levels[1]}")


def region():
    """A region is recorded out of the stream of its screen."""
    allow("yes")
    start_quietly()
    move(1000, 700)
    time.sleep(0.5)
    screen = shot("before")
    check("GNOME asks for the screen", record_region())
    time.sleep(1.5)
    shot("asked")
    check("and our windows make room", not windows() and not bar(), f"{windows()} {bar()}")
    click(925, 189)
    check("the bar comes back for the countdown", wait_until(bar), bar())
    began = time.time() + 2
    move(1000, 700)
    time.sleep(0.5)
    shot("countdown")
    time.sleep(3)
    shot("recording")
    time.sleep(3)
    for i in range(20):
        move(300 + i * 15, 300)
        time.sleep(0.1)
    move(1000, 700)
    time.sleep(1)
    again("--copy")
    took = time.time() - 0.4 - began
    check("the shortcut stops it and opens the trim window", wait_until(overlay), windows())
    time.sleep(1)
    shot("trim")
    video = videos()[-1]
    stream, length = about(video)
    check("it has the region's size", (stream["width"], stream["height"]) == (600, 400), stream)
    check("and the right length", abs(length - took) < 1, f"{length:.2f} s, about {took:.2f} s went by")
    check("and every frame", abs(int(stream["nb_read_frames"]) - length * 60) < 6, stream)
    before = crop(screen, 200, 80, 600, 400, "before")
    first, last = likeness(video, ["-ss", "0"], before, "first"), likeness(video, ["-sseof", "-0.3"], before, "last")
    check("the first and the last frame show the region", first < 0.01 and last < 0.01, f"{first:.4f} {last:.4f}")
    keys("Escape")
    keys("Escape")
    check("one Bloodsnap is left", wait_until(lambda: processes() == 1), processes())


def unnamed(w, h):
    """The app's windows of this size that have no name, such as the preview."""
    found = re.findall(rf"(0x[0-9a-f]+) \(has no name\).* {w}x{h}\+", text("xwininfo", "-root", "-children"))
    return [f for f in found if "IsViewable" in text("xwininfo", "-id", f)]


def preview():
    """The preview after a quick copy knows where the pointer is without a window over the whole screen."""
    allow("yes")
    settings = HOME / ".local/share/Bloodsnap/settings.ini"
    settings.parent.mkdir(parents=True, exist_ok=True)
    settings.write_text("show_card=on\n")
    start_quietly()
    card = lambda: unnamed(228, 178)

    def copy_quickly():
        again("--copy")
        wait_until(overlay)
        time.sleep(0.5)
        drag(200, 200, 599, 499)
        return wait_until(card, 3)

    check("a preview shows after a quick copy", copy_quickly())
    shot("preview")
    covers, end = 0, time.time() + 6
    while card() and time.time() < end:
        covers += len(unnamed(1280, 800))
    check("nothing covers the screen meanwhile", covers == 0, covers)
    check("and it goes away by itself", not card())
    copy_quickly()
    for i in range(6):
        move(1100 + i, 610)
    time.sleep(5)
    check("it stays while the pointer is on it", card())
    move(400, 300)
    check("and goes away after that", wait_until(lambda: not card(), 9), f"{card()} {text('xdotool', 'getmouselocation')}")


def cancelled():
    """Cancel in GNOME's question is not an error."""
    allow("yes")
    start_quietly()
    record_region()
    time.sleep(1.5)
    click(357, 189)
    check("Cancel closes everything without a message", wait_until(lambda: processes() == 1) and not windows(), f"{windows()} {processes()}")
    check("and leaves no video", not videos(), videos())
    check("the next recording asks again", record_region())
    time.sleep(1.5)
    keys("Escape")
    check("Escape does the same", wait_until(lambda: processes() == 1) and not windows(), f"{windows()} {processes()}")


def cold():
    """The launcher's menu or a custom shortcut starts Bloodsnap for the first time."""
    allow("yes")
    start("--screenshot")
    opened = wait_until(overlay)
    asked = wait_until(asks_for_shortcuts, 3)
    shot("overlay")
    check("the picture comes first", opened and not asked and overlay(), f"asked {asked} {windows()}")
    keys("Escape")
    check("the question about shortcuts comes after it", wait_until(asks_for_shortcuts))
    time.sleep(1.5)
    click(*ADD)
    check("and Add closes it", wait_until(lambda: not asks_for_shortcuts()) and not windows(), windows())
    quit_app()
    start("--copy")
    check("--copy opens the overlay", wait_until(overlay))
    time.sleep(0.5)
    drag(200, 200, 599, 499)
    check("and a drag copies at once", not windows() and size(pasted("quick")) == "400x300")
    time.sleep(2)
    check("it doesn't ask again", not asks_for_shortcuts())
    keys("ctrl+Print", 0)
    check("the shortcuts work after such a start", wait_until(overlay))
    keys("Escape")


def refused():
    allow("no")
    start_quietly()
    again("--screenshot")
    wait_until(message)
    time.sleep(0.5)
    check("a refusal gives a message", message_in_front(shot("message")), windows())
    keys("Return")
    check("Return closes it", not windows() and processes() == 1)


def screenshots(place=SCREEN):
    monitor, left = (1, place[2]) if place != SCREEN else (0, 0)
    mine = [HOME / "Screenshot.png", HOME / "Screenshot-9.png"]
    for path in mine:
        path.write_bytes(b"mine")
    allow("yes")
    start_quietly()
    good, seen = 0, set()
    for i in range(10):
        if i % 2:
            click(700, 560)
        move(900, 620, monitor)
        again("--screenshot")
        opened = wait_until(lambda: overlay(place))
        seen.update(windows())
        focused = wait_until(lambda: "Bloodsnap" in text("xdotool", "getwindowfocus", "getwindowname"), 3)
        time.sleep(0.1)
        keys("Escape")
        good += opened and focused and not windows()
    check("ten times over a Wayland app: it opens in place and Esc closes it", good == 10, f"{good} of 10 {seen}")
    move(640, 790, monitor)
    time.sleep(0.5)
    before = shot("before")
    again("--screenshot")
    wait_until(lambda: overlay(place))
    time.sleep(0.5)
    drag(200, 80, 799, 479, monitor)
    editor = shot("editor")
    keys("ctrl+c", 1)
    check("Ctrl+C copies and closes", not windows())
    copy = pasted("copy")
    check("a Wayland app pastes the exact pixels", difference(crop(before, left + 200, 80, 600, 400), copy) == 0, size(copy))
    again("--screenshot")
    wait_until(lambda: overlay(place))
    drag(200, 80, 799, 479, monitor)
    click(170, 80 + 185, monitor)
    click(400, 250, monitor)
    keys("H", 0.1)
    keys("i", 0.3)
    typed = difference(crop(editor, left + 390, 230, 80, 50), crop(shot("text"), left + 390, 230, 80, 50, "typed"))
    check("the text tool writes", typed > 60, f"{typed} px")
    while windows():
        keys("Escape")
    again("--screenshot")
    wait_until(lambda: overlay(place))
    keys("alt+F4", 1)
    check("Alt+F4 closes the overlay and not the app", not windows() and processes() == 1)
    copy = pasted("last-copy")
    quit_app()
    check("the copy is still there after quitting", difference(copy, pasted("after-quitting")) == 0 and processes() == 1, f"{size(copy)} {processes()} running")
    subprocess.run("echo -n other | wl-copy >/dev/null 2>&1", shell=True)
    check("the leftover ends when a Wayland app copies", wait_until(lambda: processes() == 0, 3))
    left_over = sorted(p.name for p in HOME.rglob("*creenshot*.png"))
    check("the portal's files are gone and other ones are not", left_over == ["Screenshot-9.png", "Screenshot.png"], left_over)


def scaled(wanted, works):
    allow("yes")
    start_quietly()
    move(5, 795)
    before = shot("before")
    again("--screenshot")
    if works:
        check("the overlay covers the screen", wait_until(lambda: overlay((2560, 1600, 0, 0))), windows())
        time.sleep(0.5)
        drag(200, 200, 499, 399)
        keys("ctrl+c", 1)
        copy = pasted("copy")
        check("something was copied", size(copy))
        same = size(copy) and [scale for scale in (1, 2) if difference(crop(before, 200 * scale, 200 * scale, *map(int, size(copy).split("x"))), copy) == 0]
        check("the copy has the exact pixels", same, size(copy))
        check("GNOME asks for the screen", record_region(400, 200, 999, 599))
        time.sleep(1.5)
        shot("asked")
        click(1850, 378)
        time.sleep(5)
        shot("recording")
        again("--copy")
        check("a recording stops", wait_until(lambda: overlay((2560, 1600, 0, 0))) and videos(), windows())
        stream, length = about(videos()[0])
        far = likeness(videos()[0], ["-ss", "0"], crop(before, 400, 200, 600, 400, "part"), "first")
        check("and shows the region", (stream["width"], stream["height"]) == (600, 400) and far < 0.02, f"{stream} {far:.4f}")
        while windows():
            keys("Escape")
        move(5, 795)
        allow_commands()

        def answer(p):
            check("GNOME asks for bsnap too", wait_until(asks_for_screen))
            time.sleep(1.5)
            click(1850, 378)

        made = film("--seconds", 1, "--region", "400,200,600,400", "-o", FILM, during=answer)
        far = likeness(FILM, ["-ss", "0"], crop(before, 400, 200, 600, 400, "part"), "bsnap") if FILM.exists() else 1
        check("bsnap record shows the region too", made[0] == 0 and far < 0.02, f"{made} {far:.4f}")
    else:
        wait_until(message)
        time.sleep(0.5)
        shot("message")
        reason = message()
        check("it says why it doesn't take a wrong picture", reason, windows())
        keys("Return")
        check("Return closes it", not windows(), windows())
        again("--record")
        check("nor a wrong recording", wait_until(message) and message() == reason and not asks_for_screen(), windows())
        keys("Return")
        allow_commands()

        def answer(p):
            check("GNOME asks for bsnap", wait_until(asks_for_screen))
            time.sleep(1.5)
            shot("asked")
            x, y, w = shell("(r => [r.x, r.y, r.width])(global.get_window_actors().find(a => a.meta_window.get_title() === 'Share Screen').meta_window.get_frame_rect())")
            click((x + w - 44) * wanted, (y + 23) * wanted)

        nothing_left(film("--seconds", 1, "-o", FILM, during=answer), "scales a screen in fractions")
        nothing_left(film("--seconds", 1, "-o", FILM, during=asks_nothing), "scales a screen in fractions")


def takes_pictures(quick, full, whole, first=""):
    keys(quick, 0)
    check(f"the shortcut for a quick copy opens the overlay{first}", wait_until(overlay))
    time.sleep(0.5)
    drag(200, 200, 599, 499)
    copy = pasted("quick")
    check("and a drag copies at once", not windows() and size(copy) == "400x300", size(copy))
    keys(full, 0)
    check("the shortcut for a full capture opens it", wait_until(overlay))
    time.sleep(0.5)
    drag(200, 200, 599, 499)
    check("and it stays for editing", overlay())
    while windows():
        keys("Escape")
    keys(whole, 0)
    check("the shortcut for the whole screen copies it at once", wait_until(lambda: size(pasted("whole")) == "1280x800", 5) and not windows(), windows())


def explains_in_settings(name):
    again("--settings")
    wait_until(overlay)
    time.sleep(0.6)
    lit = int(text("convert", crop(shot(f"{name}-settings"), 550, 132, 300, 20), "-threshold", "60%", "-format", "%[fx:int(mean*w*h)]", "info:"))
    check("the settings say that the desktop keeps the shortcuts", lit > 450, f"{lit} lit pixels")
    click(700, 142)
    check("a click says how to change them", message_in_front(shot(f"{name}-help")), windows())
    keys("Return")
    while windows():
        keys("Escape")


def custom():
    """GNOME before 48: the person adds three commands as custom shortcuts."""
    global EXE
    allow("yes")
    folder = HOME / "Sam's apps"
    folder.mkdir()
    EXE = shutil.copy(EXE, folder)
    start()
    check("a plain start explains the shortcuts", wait_until(message))
    time.sleep(0.5)
    shot("start")
    commands = said(rb"Quick copy:   ([^\n]*--copy)\nFull capture:   ([^\n]*--capture)\nWhole screen:   ([^\n]*--copy-screen)").groups()
    keys("Return")
    quit_app()
    schema = "org.gnome.settings-daemon.plugins.media-keys"
    for name, binding, command in (("copy", "<Control><Shift>Print", commands[0]), ("screenshot", "<Control>Print", commands[1]), ("whole", "<Alt><Shift>Print", commands[2])):
        for field, value in (("name", name), ("command", json.dumps(command.decode())), ("binding", binding)):
            sh("gsettings", "set", f"{schema}.custom-keybinding:{CUSTOM_KEYS}{name}/", field, value)
    sh("gsettings", "set", schema, "custom-keybindings", f"['{CUSTOM_KEYS}copy/', '{CUSTOM_KEYS}screenshot/', '{CUSTOM_KEYS}whole/']")
    subprocess.Popen(["/usr/libexec/gsd-media-keys"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    time.sleep(3)
    click(700, 560)
    takes_pictures("ctrl+shift+Print", "ctrl+Print", "alt+shift+Print", " and starts Bloodsnap")
    explains_in_settings("custom")
    check("one Bloodsnap runs", processes() == 1, processes())


def portal():
    """GNOME 48 and newer: it asks for the shortcuts once."""
    allow("yes")
    start()
    check("GNOME asks for the shortcuts", wait_until(asks_for_shortcuts))
    time.sleep(1.5)
    shot("asked")
    click(*ADD)
    check("Add closes the question", wait_until(lambda: not asks_for_shortcuts()) and not windows(), windows())
    click(700, 560)
    takes_pictures("ctrl+shift+Print", "ctrl+Print", "alt+shift+Print")
    explains_in_settings("portal")
    quit_app()
    start()
    time.sleep(3)
    check("the next start asks nothing", not asks_for_shortcuts() and not windows(), windows())
    keys("ctrl+Print", 0)
    check("and the shortcut works again", wait_until(overlay))
    keys("Escape")
    quit_app()
    keys("ctrl+Print", 1)
    check("it is free after quitting", not windows())


def portal_refused():
    allow("yes")
    start()
    wait_until(asks_for_shortcuts)
    time.sleep(1.5)
    keys("Escape")
    check("a refusal explains the other way", wait_until(message))
    time.sleep(0.5)
    shot("message")
    keys("Return")
    again("--screenshot")
    check("and screenshots still work", wait_until(overlay) and processes() == 1)
    keys("Escape")


def bsnap(*args):
    p = sh("/usr/bin/bsnap", *args)
    return p.returncode, p.stdout.decode(), p.stderr.decode()


def allow_commands():
    settings = HOME / ".local/share/Bloodsnap/settings.ini"
    settings.parent.mkdir(parents=True, exist_ok=True)
    settings.write_text("agent_capture=on\n")


def command_line():
    """bsnap, without the app. GNOME asks the person before the first picture."""
    out = HOME / "made.png"
    check("screens lists both, the main one first", bsnap("screens") == (0, "1\t0,0,1280,800\n2\t1280,0,1600,900\n", ""), bsnap("screens"))
    code, said, errors = bsnap("shot", "-o", out)
    check("without the switch it refuses and GNOME asks nothing", code == 1 and said == "" and "Captures from the command line are off" in errors and not is_asking(), errors)
    allow_commands()
    first = subprocess.Popen(["/usr/bin/bsnap", "shot", "-o", out], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    check("GNOME asks for the permission", wait_until(is_asking))
    time.sleep(1)
    shot("asked")
    keys("Tab")
    keys("Return")
    said, errors = first.communicate(timeout=20)
    check("the first picture comes after it", first.returncode == 0 and said.decode() == f"{out}\n", errors.decode())
    front = "global.display.focus_window && global.display.focus_window.get_wm_class()"
    click(700, 560)
    owner = shell(front)
    bsnap("shot", "-o", out)
    check("the window in front gets the keyboard back", owner and wait_until(lambda: shell(front) == owner, 3), f"{owner} {shell(front)}")
    # Without it, because before portal 1.20 bsnap takes the focus for a moment, and GNOME draws the window differently then.
    sh("pkill", "nautilus")
    move(700, 780)
    time.sleep(1.5)
    before = shot("before")
    asked = False
    for name, args, area in (("--screen 1", ["--screen", "1"], (0, 0, 1280, 800)), ("--screen 2", ["--screen", "2"], (1280, 0, 1600, 900)), ("--region", ["--region", "1380,100,501,301"], (1380, 100, 501, 301))):
        p = subprocess.Popen(["/usr/bin/bsnap", "shot", *args, "-o", out], stderr=subprocess.PIPE)
        while p.poll() is None:
            asked = asked or is_asking()
        # The clock in the top bar can change between the two pictures.
        x, y, w, h = area
        top = max(40 - y, 0)
        same = difference(crop(before, x, y + top, w, h - top), crop(out, 0, top, w, h - top, "mine"))
        check(f"{name} has the exact pixels", p.returncode == 0 and size(out) == f"{w}x{h}" and same == 0, f"{size(out)} {same} {p.stderr.read().decode()}")
    check("it doesn't ask again", not asked)
    kept = out.read_bytes()
    for args in (["windows"], ["shot", "--window", "1", "-o", out], ["record", "--seconds", "1", "--window", "1", "-o", HOME / "made.mp4"]):
        code, said, errors = bsnap(*args)
        check(f"bsnap {args[0]} {args[1] if len(args) > 1 else ''} is refused", code == 1 and said == "" and errors.startswith("bsnap: On Wayland, GNOME shows no app the windows of others"), errors)
    allow("no")
    began = time.time()
    code, said, errors = bsnap("shot", "-o", out)
    check("a refusal gives a reason", code == 1 and said == "" and "didn't allow" in errors, f"{errors} {time.time() - began:.1f} s")
    check("no failure left a file or a window", out.read_bytes() == kept and not list(HOME.glob("made.mp4*")) and not list(HOME.glob("made.png.*")) and not windows() and not is_asking())


FILM = HOME / "made.mp4"
appeared = set()


def x11_windows():
    return {f[0] for f in re.findall(r"(0x[0-9a-f]+) .*?\s(\d+)x(\d+)\+", text("xwininfo", "-root", "-children")) if int(f[1]) > 1}


def film(*args, during=lambda p: None):
    """Runs bsnap record while a thread notes every new window."""
    known = x11_windows()
    p = subprocess.Popen(["/usr/bin/bsnap", "record", *map(str, args)], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)

    def look():
        while p.poll() is None:
            appeared.update(x11_windows() - known)
            time.sleep(0.05)

    watcher = threading.Thread(target=look)
    watcher.start()
    during(p)
    said, errors = p.communicate(timeout=60)
    watcher.join()
    return p.returncode, said, errors


def choose(x):
    """Shares one of two screens: the first one is at 484, the second one at 757."""
    time.sleep(1.5)
    click(x, 450)
    click(925, 189)


def shares(x, name):
    def answer(p):
        check(f"GNOME asks {name}", wait_until(asks_for_screen))
        choose(x)
    return answer


def asks_nothing(p):
    asked = False
    while p.poll() is None:
        asked = asked or asks_for_screen()
        time.sleep(0.05)
    check("GNOME asks nothing", not asked)


def nothing_left(made, reason):
    code, said, errors = made
    left = [p.name for p in HOME.glob("made*")]
    check(f"it ends with a reason and leaves nothing: {reason}", code == 1 and said == "" and errors.startswith("bsnap: ") and reason in errors and not left, f"{made} {left}")


def film_made():
    """bsnap record, without the app."""
    nothing_left(film("--seconds", 1, "-o", FILM, during=asks_nothing), "Captures from the command line are off")
    allow_commands()
    sh("pkill", "nautilus")
    # GNOME turns them off without a graphics card, but the question fades out on a real computer.
    shell("imports.gi.St.Settings.get().uninhibit_animations()")
    check("GNOME animates its windows", shell("imports.gi.St.Settings.get().enable_animations"))
    move(1000, 700)
    time.sleep(1.5)
    before = shot("before")

    def first(p):
        check("GNOME asks for the screen", wait_until(asks_for_screen))
        time.sleep(1.5)
        shot("asked")
        choose(484)

    def looks_right(name, area, seconds):
        stream, length = about(FILM)
        x, y, w, h = area
        check(f"{name} has the exact size and length", (stream["width"], stream["height"], int(stream["nb_read_frames"])) == (w, h, seconds * 60) and abs(length - seconds) < 0.05, f"{stream} {length}")
        top = max(40 - y, 0)
        want = crop(before, x, y + top, w, h - top, "want")
        for at, second in (("first", ["-ss", "0"]), ("last", ["-sseof", "-0.1"])):
            frame = HOME / "frame.png"
            sh("ffmpeg", "-loglevel", "error", "-y", *second, "-i", FILM, "-update", "1", "-frames:v", "1", frame)
            shutil.copy(frame, OUT / f"{PART}-{name}-{at}.png")
            found = subprocess.run(["compare", "-metric", "MAE", crop(frame, 0, top, w, h - top, "got"), want, "null:"], capture_output=True, text=True).stderr
            check(f"{name}: the {at} frame shows only what was on the screen", float(re.search(r"\((.*)\)", found)[1]) < 0.025, found)

    region = ("--region", "300,180,600,400")
    check("it prints only the path", film("--seconds", 3, *region, "-o", FILM, during=first) == (0, f"{FILM}\n", ""))
    looks_right("region", (300, 180, 600, 400), 3)
    check("it works again", film("--seconds", 1, *region, "-o", FILM, during=asks_nothing)[0] == 0)
    looks_right("again", (300, 180, 600, 400), 1)
    check("the second screen works", film("--seconds", 2, "--screen", 2, "-o", FILM, during=shares(757, "for the second screen"))[0] == 0)
    looks_right("second", (1280, 0, 1600, 900), 2)
    check("the first screen needs no new answer", film("--seconds", 1, "-o", FILM, during=asks_nothing)[0] == 0)
    looks_right("whole", (0, 0, 1280, 800), 1)
    gif = HOME / "made.gif"
    made = film("--seconds", 2, "--region", "1400,100,300,200", "-o", gif, "--json", during=asks_nothing)
    stream, length = about(gif)
    check("a GIF works", made[0] == 0 and json.loads(made[1])["seconds"] == 2 and (stream["width"], stream["height"]) == (300, 200) and abs(length - 2) < 0.15, f"{made} {stream} {length}")
    check("only the finished files are there", sorted(p.name for p in HOME.glob("made*")) == ["made.gif", "made.mp4"], list(HOME.glob("made*")))
    check("bsnap never opened a window", not appeared, appeared)


def film_ended():
    """bsnap record ends early."""
    allow_commands()

    def after_question(then):
        def answer(p):
            check("GNOME asks", wait_until(asks_for_screen))
            time.sleep(1.5)
            then(p)
        return answer

    def after(seconds, then):
        def act(p):
            time.sleep(seconds)
            then(p)
        return act

    long = ("--seconds", 20, "-o", FILM)
    nothing_left(film(*long, during=after_question(lambda p: click(357, 189))), "Nobody shared the screen")
    nothing_left(film(*long, during=after_question(lambda p: choose(757))), "needs screen 1 from the left, with 1280 x 800")
    check("and GNOME doesn't ask again", not asks_for_screen())
    began = []

    def interrupt(p):
        began.append(time.time())
        p.send_signal(signal.SIGINT)

    nothing_left(film(*long, during=after_question(interrupt)), "stopped")
    check("Ctrl+C ends an open question at once", time.time() - began[0] < 2 and wait_until(lambda: not asks_for_screen(), 3), f"{time.time() - began[0]:.1f} s")
    # GNOME 46's portal can crash when an app ends with an open question, and its first call after that fails: https://gitlab.gnome.org/GNOME/xdg-desktop-portal-gnome/-/blob/46.0/src/screencast.c#L210
    if "46." in text("gnome-shell", "--version"):
        time.sleep(3)
        sh("gdbus", "call", "--session", "--dest", "org.freedesktop.impl.portal.desktop.gnome", "--object-path", "/org/freedesktop/portal/desktop", "--method", "org.freedesktop.DBus.Peer.Ping")
        time.sleep(3)

    def share_then_stop(p):
        choose(484)
        time.sleep(3)
        check("it records", list(HOME.glob("made*")) and p.poll() is None)
        p.send_signal(signal.SIGINT)

    nothing_left(film(*long, during=after_question(share_then_stop)), "stopped")
    nothing_left(film(*long, during=after(2.5, lambda p: p.send_signal(signal.SIGTERM))), "stopped")
    made = film(*long, during=after(4, lambda p: stop_in_gnome()))
    length = about(FILM)[1]
    check("GNOME's Stop keeps what was recorded", made[0] == 0 and made[1] == f"{FILM}\n" and "someone stopped it" in made[2] and 1.5 < length < 5, f"{made} {length}")
    check("bsnap never opened a window", not appeared, appeared)


def film_beside():
    """The app and bsnap each keep their own permission."""
    allow("yes")
    allow_commands()
    start_quietly()

    def app_records(asks):
        asked = record_region()
        check(f"the app's recording {'asks' if asks else 'asks nothing'}", asked == asks)
        if asks:
            choose(484)
        time.sleep(4)
        again("--copy")
        check("and works", trimming())
        keys("Escape")
        keys("Escape")
        wait_until(lambda: processes() == 1)

    app_records(True)
    check("bsnap works beside it", film("--seconds", 1, "-o", FILM, during=shares(484, "for bsnap too"))[0] == 0)
    app_records(False)
    check("and again", film("--seconds", 1, "-o", FILM, during=asks_nothing)[0] == 0)
    app_records(False)


ALL = {
    "film_made": film_made, "film_ended": film_ended, "film_beside": film_beside,
    "region": region, "preview": preview, "cancelled": cancelled, "full": full, "again_quietly": again_quietly, "paused": paused, "edge": edge, "other_screen": other_screen, "pace": pace, "missing": missing, "cut": cut, "blank": blank, "hint": hint, "sound": sound,
    "command_line": command_line,
    "question": question, "question_alone": question, "denied": denied, "gone_left": lambda: gone(0), "follows": follows, "cold": cold, "refused": refused, "screenshots": screenshots, "two": lambda: screenshots((1600, 900, 1280, 0)),
    "double": lambda: scaled(2.0, True), "fraction": lambda: scaled(1.25, False), "custom": custom, "portal": portal, "portal_refused": portal_refused,
}


def main():
    arrange({"double": 2.0, "fraction": 1.25}.get(PART, 1.0))
    connect_input()
    if PART not in ("double", "fraction") and not PART.endswith("alone"):
        native_window()
    try:
        ALL[PART]()
    finally:
        shot("end")
        print(f"{sum(results)} of {len(results)} checks passed", flush=True)
    sys.exit(not all(results))


main()

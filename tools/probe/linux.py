"""Records with the built package next to a real effects app. KIND is easyeffects, jamesdsp, chain or plain."""
import array, cmath, json, math, os, subprocess as S, sys, time, wave
from pathlib import Path

R = 48000
KIND, BSNAP = os.environ["KIND"], sys.argv[1]
INI = Path("~/.local/share/Bloodsnap/settings.ini").expanduser()
INI.parent.mkdir(parents=True, exist_ok=True)


def sh(*a, t=15):
    try:
        return S.run(a, capture_output=True, text=True, timeout=t).stdout.strip()
    except Exception as e:
        return f"ERR {e}"


def bg(*a, err=S.DEVNULL):
    return S.Popen(a, stdout=S.DEVNULL, stderr=err)


def wav(name, hz, secs):
    w = wave.open(name, "wb")
    w.setparams((2, 2, R, 0, "NONE", None))
    w.writeframes(array.array("h", (int(6000 * math.sin(2 * math.pi * hz * i / R)) for i in range(int(R * secs)) for _ in (0, 1))).tobytes())
    w.close()


def db(x, hz):
    size = 2 * abs(sum(v * cmath.exp(-2j * math.pi * hz * i / R) for i, v in enumerate(x))) / max(len(x), 1)
    return 20 * math.log10(max(size, 0.01) / 6000)


def choose(on):
    INI.write_text(f"agent_capture=on\nskip_effects={'on' if on else 'off'}\n")


def record():
    return bg(BSNAP, "record", "--seconds", "5", "--region", "0,0,100,100", "--sound", "-o", "film.mp4", err=None)


def film(on, during=None):
    """bsnap listens for a second before a recording with sound, so `during` runs about 2 s into it."""
    choose(on)
    p = record()
    time.sleep(3)
    if during:
        during()
    p.wait(40)
    raw = S.run(["ffmpeg", "-loglevel", "error", "-i", "film.mp4", "-ac", "1", "-ar", "48000", "-f", "s16le", "-"], capture_output=True).stdout
    a = array.array("h")
    a.frombytes(raw[: len(raw) // 2 * 2])
    return a


def tell(title, x, *tones):
    print(f"   {title}: {len(x) / R:.2f} s")
    step = 960
    for hz in tones:
        levels = [db(x[k : k + step], hz) for k in range(0, len(x) - step + 1, step)]
        there = [n for n, v in enumerate(levels) if v > -40]
        if not there:
            print(f"      {hz} Hz: never")
            continue
        inside = levels[there[0] + 1 : there[-1]]
        halves = [round(db(x[k : k + R // 2], hz)) for k in range(0, len(x) - R // 2 + 1, R // 2)]
        print(f"      {hz} Hz: {there[0] * 20} to {there[-1] * 20 + 20} ms, inside that missing {sum(v < -40 for v in inside) * 20} ms, below -3 dB {sum(-40 <= v < -3 for v in inside) * 20} ms, above +2 dB {sum(v > 2 for v in inside) * 20} ms, per half second {halves}")


kept = []


def app(*a):
    kept.append(bg(*a))
    return kept[-1]


def stop():
    while kept:
        kept.pop().kill()
    time.sleep(1)


def inputs():
    names = {l.split("\t")[0]: l.split("\t")[1] for l in sh("pactl", "list", "short", "sinks").splitlines()}
    return [(l.split("\t")[0], names.get(l.split("\t")[1])) for l in sh("pactl", "list", "short", "sink-inputs").splitlines()]


def direct(name, to):
    """An app that an effects app can't move."""
    return app("pw-play", "-P", "{ node.dont-move=true node.dont-reconnect=true }", "--target", to, name)


for name, hz, secs in (("a.wav", 440, 120), ("b.wav", 1000, 60), ("c.wav", 2500, 60), ("beep.wav", 1000, 0.1)):
    wav(name, hz, secs)
for c in ("pipewire", "wireplumber", "pipewire-pulse"):
    bg(c)
    time.sleep(1.5)
for name in ("speakers", "room"):
    sh("pw-cli", "create-node", "adapter", "{ factory.name=support.null-audio-sink node.name=%s media.class=Audio/Sink object.linger=true audio.position=[ FL FR ] }" % name)
time.sleep(1)
sh("pactl", "set-default-sink", "speakers")
sh("pactl", "set-default-source", "room.monitor")

fx, first = None, ["paplay", "a.wav"]
SINK = {"easyeffects": "easyeffects_sink", "jamesdsp": "jamesdsp_sink"}[KIND]
if KIND == "easyeffects":
    preset = {"output": {"blocklist": ["blocked", "pw-play"], "plugins_order": ["filter#0"], "filter#0": {"bypass": False, "input-gain": 0.0, "output-gain": 0.0, "frequency": 200.0, "type": "Low-pass", "mode": "RLC (BT)", "slope": "x1", "balance": 0.0, "resonance": 0.0, "equal-mode": "IIR"}}}
    for d in ("~/.config/easyeffects/output", "~/.local/share/easyeffects/output"):
        p = Path(d).expanduser()
        p.mkdir(parents=True, exist_ok=True)
        (p / "low.json").write_text(json.dumps(preset))
    fx = bg("easyeffects", "--gapplication-service")
    time.sleep(5)
    if fx.poll() is not None:
        fx = bg("easyeffects", "--service-mode")
        time.sleep(6)
    sh("easyeffects", "-l", "low")
    print(sh("easyeffects", "--version"), "running:", fx.poll() is None)
if KIND == "jamesdsp":
    fx = bg("jamesdsp", "--tray")
    time.sleep(6)
    sh("jamesdsp", "--set", "master_enable=true")
    sh("jamesdsp", "--set", "master_postgain=-12")
    print("jamesdsp running:", fx.poll() is None)
if KIND == "chain":
    first = ["paplay", "--device=chain", "a.wav"]

BEEPS = [900 + 150 * k for k in range(8)]
for hz in BEEPS:
    wav(f"{hz}.wav", hz, 0.1)


def beeps():
    for hz in BEEPS:
        code = S.run([*first[:-1], f"{hz}.wav"], capture_output=True, text=True)
        if code.returncode or code.stderr:
            print("      paplay", hz, code.returncode, code.stderr.strip())


def hear(title, x):
    out = []
    for hz in BEEPS:
        levels = [db(x[k : k + 960], hz) for k in range(0, len(x) - 960, 480)]
        top = max(levels)
        out.append(f"{hz}: {top:.0f} dB at {levels.index(top) * 10} ms, {sum(v > top - 10 for v in levels) * 10} ms")
    print(f"   {title}: " + " | ".join(out))


for round in range(3):
    for playing in (False, True):
        if playing:
            app(*first)
            time.sleep(2)
        for on in (False, True):
            truth = S.Popen(f"timeout 12 parec --raw --format=s16le --rate=48000 --channels=1 -d {SINK}.monitor > truth.raw", shell=True)
            x = film(on, beeps)
            sh("pkill", "parec")
            truth.wait()
            hear(f"{'with' if playing else 'without'} another app, {'on ' if on else 'off'}", x)
            a = array.array("h")
            raw = Path("truth.raw").read_bytes()
            a.frombytes(raw[: len(raw) // 2 * 2])
            hear("      what reached the output of the effects app", a)
        stop()

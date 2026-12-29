import array, cmath, json, math, subprocess as S, time, wave
from pathlib import Path

R = 48000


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


def rec(*a):
    return S.Popen(["timeout", "20", "parec", "--raw", "--format=s16le", "--rate=48000", "--channels=2", "--latency-msec=10", *a], stdout=S.PIPE, stderr=S.DEVNULL)


def end(p):
    p.terminate()
    d = p.stdout.read()
    p.wait()
    a = array.array("h")
    a.frombytes(d[: len(d) // 4 * 4])
    return a[::2]


def strength(x, hz):
    return 2 * abs(sum(v * cmath.exp(-2j * math.pi * hz * i / R) for i, v in enumerate(x))) / max(len(x), 1)


def hear(name, args):
    p = rec(*args)
    time.sleep(1.6)
    x = end(p)[-R:]
    said = "  ".join(f"{hz} Hz {20 * math.log10(max(strength(x, hz), 0.01) / 6000):6.1f} dB" for hz in (440, 1000)) if len(x) > 4800 else f"only {len(x)} samples"
    print(f"   {name:<36}{said}")


def sinks():
    return {l.split("\t")[0]: l.split("\t")[1] for l in sh("pactl", "list", "short", "sinks").splitlines() if "\t" in l}


def inputs():
    names = sinks()
    try:
        found = json.loads(sh("pactl", "-f", "json", "list", "sink-inputs") or "[]")
    except ValueError:
        return []
    return [(i["index"], names.get(str(i["sink"])), i.get("owner_module"), i["properties"].get("application.name"), i["properties"].get("node.name"), i["properties"].get("node.link-group")) for i in found]


def look(title):
    print(f"\n== {title}\n   default sink: {sh('pactl', 'get-default-sink')}")
    for i in inputs():
        print("   sink input (index, sink, module, app, node, group)", i)
    hear("@DEFAULT_MONITOR@", ["-d", "@DEFAULT_MONITOR@"])
    for s in sinks().values():
        hear(f"{s}.monitor", ["-d", f"{s}.monitor"])
    for i in inputs():
        hear(f"stream {i[0]} {i[4]}", [f"--monitor-stream={i[0]}"])


def beep(k):
    a, b = rec("-d", "easyeffects_sink.monitor"), rec("-d", "speakers.monitor")
    time.sleep(0.8)
    sh("paplay", "beep.wav")
    time.sleep(0.6)
    for name, p in (("easyeffects_sink", a), ("speakers", b)):
        x = end(p)
        loud = sum(strength(x[i : i + 240], 2500) > 300 for i in range(0, len(x) - 240, 240))
        print(f"   beep {k} of 100 ms, {name}: {loud * 5} ms of it")


wav("a.wav", 440, 100)
wav("b.wav", 1000, 100)
wav("beep.wav", 2500, 0.1)
for c in ("pipewire", "wireplumber", "pipewire-pulse"):
    bg(c)
    time.sleep(1.5)
sh("pw-cli", "create-node", "adapter", "{ factory.name=support.null-audio-sink node.name=speakers media.class=Audio/Sink object.linger=true audio.position=[ FL FR ] }")
time.sleep(1)
sh("pactl", "set-default-sink", "speakers")
print(sh("pipewire", "--version"), "|", sh("easyeffects", "--version"))

one = bg("paplay", "a.wav")
time.sleep(1)
look("1 no equalizer (a filter chain exists, idle)")
one.kill()
sh("pactl", "set-default-sink", "chain")
one = bg("paplay", "a.wav")
time.sleep(1.5)
look("2 the filter chain is the default, 60 Hz low-pass")
one.kill()
sh("pactl", "set-default-sink", "speakers")

preset = {"output": {"blocklist": [], "plugins_order": ["filter#0"], "filter#0": {"bypass": False, "input-gain": 0.0, "output-gain": 0.0, "frequency": 60.0, "type": "Low-pass", "mode": "RLC (BT)", "slope": "x4", "balance": 0.0, "resonance": 0.0, "equal-mode": "IIR"}}}
for d in ("~/.config/easyeffects/output", "~/.local/share/easyeffects/output"):
    p = Path(d).expanduser()
    p.mkdir(parents=True, exist_ok=True)
    (p / "low.json").write_text(json.dumps(preset))
log = open("ee.log", "w")
ee = bg("easyeffects", "--gapplication-service", err=log)
time.sleep(5)
if ee.poll() is not None:
    ee = bg("easyeffects", "--service-mode", err=log)
    time.sleep(6)
print("easyeffects running:", ee.poll() is None, sh("easyeffects", "-l", "low"))
time.sleep(1)
look("3 EasyEffects runs, nothing plays")
one = bg("paplay", "a.wav")
time.sleep(3)
look("4 EasyEffects, one app")
two = bg("paplay", "--device=speakers", "b.wav")
time.sleep(3)
look("5 EasyEffects, and an app that asks for the speakers")
two.kill()
two = bg("pw-play", "--target", "speakers", "b.wav")
time.sleep(3)
look("6 EasyEffects, and a PipeWire app that asks for the speakers")
two.kill()
one.kill()
time.sleep(1)
for k in range(3):
    beep(k)
ee.kill()
time.sleep(1)
one = bg("paplay", "a.wav")
time.sleep(2)
look("8 EasyEffects has ended")
one.kill()
print(open("ee.log").read()[-1500:])

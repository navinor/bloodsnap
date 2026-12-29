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


def links():
    lines = sh("pw-link", "-l").splitlines()
    print("   into the speakers:", sorted({l.split("|<-")[1].strip().rsplit(":", 1)[0] for i, l in enumerate(lines) if "|<-" in l and next((x for x in reversed(lines[:i]) if "|" not in x), "").startswith("speakers:playback")}))


def onset(x, hz):
    return next((i / 48 for i in range(0, len(x) - 240, 48) if strength(x[i : i + 240], hz) > 100), None)


sh("pw-cli", "create-node", "adapter", "{ factory.name=support.null-audio-sink node.name=room media.class=Audio/Sink object.linger=true audio.position=[ FL FR ] }")
time.sleep(1)
sh("pactl", "set-default-source", "room.monitor")
sh("pactl", "set-default-sink", "speakers")
preset = {"output": {"blocklist": ["blocked"], "plugins_order": ["filter#0"], "filter#0": {"bypass": False, "input-gain": 0.0, "output-gain": 0.0, "frequency": 200.0, "type": "Low-pass", "mode": "RLC (BT)", "slope": "x1", "balance": 0.0, "resonance": 0.0, "equal-mode": "IIR"}}}
for d in ("~/.config/easyeffects/output", "~/.local/share/easyeffects/output"):
    p = Path(d).expanduser()
    p.mkdir(parents=True, exist_ok=True)
    (p / "low.json").write_text(json.dumps(preset))
log = open("ee.log", "w")


def effects():
    p = bg("easyeffects", "--gapplication-service", err=log)
    time.sleep(5)
    if p.poll() is not None:
        p = bg("easyeffects", "--service-mode", err=log)
        time.sleep(6)
    print("easyeffects running:", p.poll() is None, sh("easyeffects", "-l", "low"))
    return p


ee = effects()
time.sleep(1)
one = bg("paplay", "a.wav")
time.sleep(3)
look("1 EasyEffects, one app")
links()
two = bg("paplay", "--client-name=blocked", "b.wav")
time.sleep(3)
look("2 and an app on its blocklist")
links()
one.kill()
time.sleep(1)
look("3 only the app on the blocklist")
two.kill()
two = bg("pw-play", "--target", "speakers", "b.wav")
time.sleep(3)
look("4 a PipeWire app that asks for the speakers")
links()
two.kill()
time.sleep(1)
print("\n== 5 how much later the processed copy is")
a, b = rec("-d", "easyeffects_sink.monitor"), rec("-d", "speakers.monitor")
time.sleep(0.8)
one = bg("paplay", "a.wav")
time.sleep(1)
print("   ms from the start of each recording:", onset(end(a), 440), onset(end(b), 440))
one.kill()
print("\n== 6 EasyEffects ends during a recording of its sink, while the default microphone hears 1000 Hz")
two = bg("pw-play", "--target", "room", "b.wav")
time.sleep(2)
print("   default source:", sh("pactl", "get-default-source"))
hear("room.monitor before", ["-d", "room.monitor"])
for name, more in (("plain", []), ("dont-reconnect", ["--property=node.dont-reconnect=true"])):
    p = rec("-d", "easyeffects_sink.monitor", *more)
    time.sleep(1)
    ee.terminate()
    time.sleep(1)
    ee.kill()
    time.sleep(2)
    alive = p.poll() is None
    x = end(p)
    print(f"   {name}: still open {alive}, {len(x) / R:.1f} s, 1000 Hz at the end {20 * math.log10(max(strength(x[-24000:], 1000), 0.01) / 6000):.1f} dB")
    if name == "plain":
        ee = effects()
two.kill()
print(open("ee.log").read()[-800:])

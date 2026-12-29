import array, cmath, json, math, os, subprocess as S, time, wave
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


def facts(kind):
    try:
        return json.loads(sh("pactl", "-f", "json", "list", kind) or "[]")
    except ValueError:
        return []


KEYS = ("client.id", "node.link-group", "node.virtual", "node.group", "stream.dont-remix", "device.class", "application.name", "media.name", "node.name", "node.autoconnect", "node.dont-reconnect")


def inputs():
    names = {i["index"]: i["name"] for i in facts("sinks")}
    return [(i["index"], names.get(i["sink"]), i["properties"].get("node.name") or i["properties"].get("media.name")) for i in facts("sink-inputs")]


def look(title):
    print(f"\n== {title}\n   default sink: {sh('pactl', 'get-default-sink')}")
    for i in facts("sinks"):
        print("   sink", i["index"], i["name"], "flags", i.get("flags"), "module", i.get("owner_module"), {k: i["properties"][k] for k in KEYS if k in i["properties"]})
    for i in facts("sink-inputs"):
        print("   input", i["index"], "sink", i["sink"], "client", i.get("client"), "module", i.get("owner_module"), {k: i["properties"][k] for k in KEYS if k in i["properties"]})
    for s in sinks().values():
        hear(f"{s}.monitor", ["-d", f"{s}.monitor"])


KIND = os.environ["KIND"]
PULSE = KIND == "jamesdsp-pulse-on-pulseaudio"
wav("a.wav", 440, 100)
wav("b.wav", 1000, 100)
if PULSE:
    bg("pulseaudio", "--exit-idle-time=-1", "-n", "-F", "/work/tools/linux/pulse.pa")
    time.sleep(2)
else:
    for c in ("pipewire", "wireplumber", "pipewire-pulse"):
        bg(c)
        time.sleep(1.5)
    sh("pw-cli", "create-node", "adapter", "{ factory.name=support.null-audio-sink node.name=speakers media.class=Audio/Sink object.linger=true audio.position=[ FL FR ] }")
    time.sleep(1)
sh("pactl", "set-default-sink", "speakers")
if KIND == "chain":
    one = bg("paplay", "--device=chain", "a.wav")
    time.sleep(1.5)
    look("filter chain, one app sent to it, speakers stay the default")
    two = bg("pactl", "load-module", "module-loopback", "source=room.monitor", "sink=speakers")
    time.sleep(1.5)
    look("and a loopback from a source to the speakers")
    sh("pactl", "load-module", "module-combine-sink", "sink_name=both", "slaves=speakers")
    three = bg("paplay", "--device=both", "b.wav")
    time.sleep(1.5)
    look("and an app on a combined sink")
    raise SystemExit
log = open("fx.log", "w")
if KIND.startswith("jamesdsp"):
    fx = bg("jamesdsp", "--tray", err=log)
    time.sleep(6)
    print("jamesdsp running:", fx.poll() is None, sh("jamesdsp", "--set", "master_enable=true"), sh("jamesdsp", "--set", "master_postgain=-12"), sh("jamesdsp", "--get", "master_postgain"))
one = bg("paplay", "a.wav")
time.sleep(3)
look(f"{KIND}, one app")
two = bg("paplay", "b.wav")
time.sleep(2)
look(f"{KIND}, two apps")
print(open("fx.log").read()[-1500:])

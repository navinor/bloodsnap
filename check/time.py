"""Times and mistakes on the 4K page and on one small picture."""
import os, platform, subprocess, sys, cv2
for name in ("check/pics/en-03.png", "check/page-4k.png"):
    im = cv2.imread(name); h, w = im.shape[:2]
    open("p.raw", "wb").write(cv2.cvtColor(im, cv2.COLOR_BGR2BGRA).tobytes())
    out = subprocess.run(["./bloodocr", "check/kit", "p.raw", str(w), str(h), str(h // 2), "times=5"], capture_output=True, text=True, encoding="utf8")
    if os.name != "nt":
        import resource
        print("peak MB", resource.getrusage(resource.RUSAGE_CHILDREN).ru_maxrss / (2**20 if sys.platform == "darwin" else 1024))
    print(name, w, h, out.returncode, out.stderr[-500:])
    print("\n".join(l for l in out.stdout.splitlines() if l.startswith("TIME")))
    print("lines", sum(l.startswith("LINE") for l in out.stdout.splitlines()), "characters", sum(len("".join(l.split("\t")[5].split())) for l in out.stdout.splitlines() if l.startswith("LINE")))

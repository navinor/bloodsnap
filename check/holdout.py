"""Wrong characters on the hidden pictures. Usage: holdout.py FOLDER NAME=EXE,KIT... [NAME=answers.json] ["paddle"]
An answers.json maps a picture to [[left, top, right, bottom, text], ...]."""
import json, logging, math, os, subprocess, sys, tempfile, unicodedata
from collections import defaultdict
from multiprocessing import Pool
from pathlib import Path

import cv2

FOLDER = Path(sys.argv[1])
TRUTH = json.loads((FOLDER / "truth.json").read_text("utf8"))
READERS = sys.argv[2:]


def norm(s):
    return "".join(unicodedata.normalize("NFKC", s).split())


def distance(a, b):
    p = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        q = [i]
        for j, y in enumerate(b, 1):
            q.append(min(p[j] + 1, q[-1] + 1, p[j - 1] + (x != y)))
        p = q
    return p[-1]


def rows(items, angle):
    """Texts in reading order, after the centers are turned back by the angle of the picture."""
    c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    spots = []
    for l, t, r, b, text in items:
        x, y = (l + r) / 2, (t + b) / 2
        spots.append((x * s + y * c, x * c - y * s, text))
    out = []
    for y, x, text in sorted(spots):
        if out and abs(out[-1][0] - y) < 7:
            out[-1][1].append((x, text))
        else:
            out.append([y, [(x, text)]])
    return ["".join(norm(t) for _, t in sorted(r)) for _, r in out]


def score(items, t):
    want = [norm(l) for l in t["lines"]]
    got = rows(items, t["angle"])
    if len(got) == len(want):
        return sum(distance(a, b) for a, b in zip(want, got))
    return min(distance("".join(want), "".join(got)), len("".join(want)))


paddle = None


def read(job):
    reader, name = job
    kind, _, how = reader.partition("=")
    image = cv2.imread(str(FOLDER / f"{name}.png"))
    if how.endswith(".json"):
        items = json.loads(Path(how).read_text("utf8"))[name]
    elif kind == "paddle":
        global paddle
        if paddle is None:
            logging.disable(logging.CRITICAL)
            from rapidocr import RapidOCR
            paddle = RapidOCR(params={"EngineConfig.onnxruntime.intra_op_num_threads": 2})
        r = paddle(image)
        items = [(*b.min(0).tolist(), *b.max(0).tolist(), t) for b, t in zip(r.boxes, r.txts)] if r.txts else []
    else:
        exe, kit = how.split(",")
        h, w = image.shape[:2]
        raw = Path(tempfile.gettempdir()) / f"bloodsnap-holdout-{os.getpid()}.raw"
        raw.write_bytes(cv2.cvtColor(image, cv2.COLOR_BGR2BGRA).tobytes())
        p = subprocess.run([exe, kit, str(raw), str(w), str(h), "0", "threads=2"], capture_output=True, timeout=60)
        raw.unlink()
        if p.returncode:
            raise SystemExit(f"{name}: {p.stderr.decode('utf8', 'replace')[:300]}")
        items = [(*map(float, a[1:5]), a[5]) for a in (l.split("\t") for l in p.stdout.decode("utf8").splitlines()) if a[0] == "LINE"]
    return kind, name, score(items, TRUTH[name])


if __name__ == "__main__":
    with Pool(4) as pool:
        done = pool.map(read, [(r, n) for r in READERS for n in TRUTH], chunksize=4)
    wrong = {(k, n): s for k, n, s in done}
    kinds = [r.partition("=")[0] for r in READERS]
    groups = defaultdict(list)
    for n, t in TRUTH.items():
        for g in ("ALL", "text " + n.split("-")[0], "by " + t["by"], "size " + ("11-13" if t["size"] < 14 else "14-16" if t["size"] < 17 else "18-28")):
            groups[g].append(n)
    print(f"{'percent of characters wrong':28} {'letters':>8} " + " ".join(f"{k:>10}" for k in kinds))
    for g, names in sorted(groups.items()):
        n = sum(len(norm("".join(TRUTH[x]["lines"]))) for x in names)
        print(f"{g:28} {n:8} " + " ".join(f"{100 * sum(wrong[k, x] for x in names) / n:10.2f}" for k in kinds))
    print("worst for", kinds[-1], sorted(((wrong[kinds[-1], n], n, TRUTH[n]["font"], TRUTH[n]["size"], TRUTH[n]["angle"]) for n in TRUTH), reverse=True)[:8])
    (FOLDER / "wrong.json").write_text(json.dumps({k: {n: wrong[k, n] for n in TRUTH} for k in kinds}))

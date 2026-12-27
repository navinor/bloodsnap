#!/usr/bin/env python3
import glob
import json
import os
import re
import subprocess
import sys
import tarfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DIST = ROOT / "dist"
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "perf-out" / "perf-linux.json"


def find_single(pattern: str) -> Path:
    matches = sorted(glob.glob(str(DIST / pattern)))
    if not matches:
        raise RuntimeError(f"Missing {pattern} in {DIST}")
    return Path(matches[0])


def read_tar_binary_sizes(tar_path: Path) -> tuple[int, int]:
    app_size = None
    cli_size = None
    with tarfile.open(tar_path, "r:gz") as tf:
        for member in tf.getmembers():
            base = os.path.basename(member.name)
            if base == "bloodsnap" and member.isfile():
                app_size = member.size
            elif base == "bsnap" and member.isfile():
                cli_size = member.size
    if app_size is None or cli_size is None:
        raise RuntimeError(f"Missing bloodsnap or bsnap inside {tar_path}")
    return app_size, cli_size


def run_blood_perf() -> dict[str, int]:
    env = os.environ.copy()
    env["BLOOD_NO_VERDICT_CACHE"] = "1"
    cmd = ["blood", "test", "--release", "--tag", "perf", "--show-output"]
    proc = subprocess.run(cmd, cwd=ROOT, env=env, text=True, capture_output=True)
    if proc.returncode != 0:
        sys.stdout.write(proc.stdout)
        sys.stderr.write(proc.stderr)
        raise RuntimeError(f"{' '.join(cmd)} failed with exit code {proc.returncode}")
    metrics: dict[str, int] = {}
    for line in (proc.stdout + "\n" + proc.stderr).splitlines():
        m = re.match(r"^PERF_METRIC\s+([a-z0-9-]+)\s+(\d+)\s*$", line.strip())
        if m:
            metrics[m.group(1)] = int(m.group(2))
    return metrics


def main() -> None:
    deb_path = find_single("bloodsnap_*_amd64.deb")
    tar_path = find_single("bloodsnap-*-linux-x86_64.tar.gz")
    app_bytes, cli_bytes = read_tar_binary_sizes(tar_path)
    measured = run_blood_perf()

    required = [
        "edit-pointer-move-paints",
        "x11-paused-snapshots",
        "trim-backdrop-draws",
        "edit-opaque-image-draws",
        "edit-opaque-dim-pixels",
        "mp4-crop-decode-bytes",
        "linux-edit-4k-paint-us",
        "linux-trim-4k-paint-us",
        "linux-mp4-crop-export-ms",
    ]
    missing = [key for key in required if key not in measured]
    if missing:
        raise RuntimeError(f"Missing PERF_METRIC values: {', '.join(missing)}")

    payload = {
        "schemaVersion": 1,
        "platform": "linux",
        "metrics": [
            {"id": "linux-bloodsnap-bytes", "group": "sizes", "label": "Linux bloodsnap binary size", "unit": "bytes", "observed": app_bytes, "ceiling": 1_400_000, "kind": "deterministic"},
            {"id": "linux-bsnap-bytes", "group": "sizes", "label": "Linux bsnap binary size", "unit": "bytes", "observed": cli_bytes, "ceiling": 1_200_000, "kind": "deterministic"},
            {"id": "linux-deb-bytes", "group": "sizes", "label": "Linux .deb package size", "unit": "bytes", "observed": deb_path.stat().st_size, "ceiling": 1_000_000, "kind": "deterministic"},
            {"id": "edit-pointer-move-paints", "group": "counters", "label": "Edit pointer-move repaints (24 moves)", "unit": "count", "observed": measured["edit-pointer-move-paints"], "ceiling": 0, "kind": "deterministic"},
            {"id": "x11-paused-snapshots", "group": "counters", "label": "Paused X11 snapshots (20 ticks)", "unit": "count", "observed": measured["x11-paused-snapshots"], "ceiling": 0, "kind": "deterministic"},
            {"id": "trim-backdrop-draws", "group": "counters", "label": "Trim frame image draws (Linux)", "unit": "count", "observed": measured["trim-backdrop-draws"], "ceiling": 1, "kind": "deterministic"},
            {"id": "edit-opaque-image-draws", "group": "counters", "label": "Edit opaque image draws (Linux)", "unit": "count", "observed": measured["edit-opaque-image-draws"], "ceiling": 1, "kind": "deterministic"},
            {"id": "edit-opaque-dim-pixels", "group": "counters", "label": "Edit 4K dim pixels (half-screen shot)", "unit": "count", "observed": measured["edit-opaque-dim-pixels"], "ceiling": 6_220_800, "kind": "deterministic"},
            {"id": "mp4-crop-decode-bytes", "group": "counters", "label": "MP4 640x360 crop decode bytes/frame", "unit": "bytes", "observed": measured["mp4-crop-decode-bytes"], "ceiling": 1_000_000, "kind": "deterministic"},
            {"id": "linux-edit-4k-paint-us", "group": "runtime", "label": "Linux 4K Edit paint (Cairo median)", "unit": "us", "observed": measured["linux-edit-4k-paint-us"], "ceiling": 50_000, "kind": "timed"},
            {"id": "linux-trim-4k-paint-us", "group": "runtime", "label": "Linux 4K to 1080p Trim paint (Cairo median)", "unit": "us", "observed": measured["linux-trim-4k-paint-us"], "ceiling": 50_000, "kind": "timed"},
            {"id": "linux-mp4-crop-export-ms", "group": "runtime", "label": "Linux 30f 1080p to 640x360 MP4 export", "unit": "ms", "observed": measured["linux-mp4-crop-export-ms"], "ceiling": 5_000, "kind": "timed"},
        ],
    }

    OUT.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(payload, indent=2) + "\n"
    OUT.write_text(text, encoding="utf-8")
    print(f"Wrote Linux perf report to {OUT}")
    print(text)


if __name__ == "__main__":
    main()

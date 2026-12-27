#!/usr/bin/env python3
import glob
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DIST = ROOT / "dist"
APP_BIN = DIST / "Bloodsnap.app" / "Contents" / "MacOS" / "bloodsnap"
CLI_BIN = DIST / "Bloodsnap.app" / "Contents" / "MacOS" / "bsnap"
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "perf-out" / "perf-macos.json"


def find_zip() -> Path:
    matches = sorted(glob.glob(str(DIST / "Bloodsnap-*-macos-arm64.zip")))
    if not matches:
        raise RuntimeError(f"Missing Bloodsnap-*-macos-arm64.zip in {DIST}")
    return Path(matches[0])


def run_blood_perf() -> dict[str, int]:
    env = os.environ.copy()
    env["BLOOD_NO_VERDICT_CACHE"] = "1"
    cmd = ["blood", "test", "--release", "--tag", "perf", "--skip-tag", "windows", "--skip-tag", "linux", "--show-output"]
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


def measure_idle_ram_kb(app_bin: Path) -> int:
    proc = subprocess.Popen([str(app_bin)], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    try:
        time.sleep(3.0)
        if proc.poll() is not None:
            err = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
            raise RuntimeError(f"bloodsnap exited early ({proc.returncode}): {err}")
        drive = ROOT / "drive"
        if drive.exists():
            out = subprocess.check_output([str(drive), "memory", str(proc.pid)], text=True).strip()
            return round(float(out) * 1024)
        out = subprocess.check_output(["ps", "-o", "rss=", "-p", str(proc.pid)], text=True).strip()
        return int(out)
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=3)


def measure_bsnap_ms(cli_bin: Path, args: list[str], runs: int = 5) -> int:
    samples: list[int] = []
    for i in range(runs + 1):
        t0 = time.perf_counter()
        proc = subprocess.run([str(cli_bin), *args], text=True, capture_output=True, timeout=30)
        dt_ms = round((time.perf_counter() - t0) * 1000)
        if proc.returncode != 0:
            raise RuntimeError(f"bsnap {' '.join(args)} failed ({proc.returncode}): {proc.stderr}")
        if i > 0:
            samples.append(dt_ms)
    samples.sort()
    return samples[len(samples) // 2]


def main() -> None:
    if not APP_BIN.exists() or not CLI_BIN.exists():
        raise RuntimeError(f"Missing packaged app binaries under {DIST / 'Bloodsnap.app'}")
    zip_path = find_zip()
    measured = run_blood_perf()

    required = ["edit-pointer-move-paints", "x11-paused-snapshots", "macos-warm-capture-us"]
    missing = [key for key in required if key not in measured]
    if missing:
        raise RuntimeError(f"Missing PERF_METRIC values: {', '.join(missing)}")

    support_dir = Path.home() / "Library" / "Application Support" / "Bloodsnap"
    support_dir.mkdir(parents=True, exist_ok=True)
    settings_file = support_dir / "settings.ini"
    had_settings = settings_file.exists()
    old_settings = settings_file.read_text(encoding="utf-8") if had_settings else None

    try:
        settings_file.write_text("agent_capture=on\n", encoding="utf-8")
        idle_ram_kb = measure_idle_ram_kb(APP_BIN)
        with tempfile.TemporaryDirectory(prefix="bloodsnap-macos-perf-") as tmp:
            tmp_path = Path(tmp)
            shot_full_ms = measure_bsnap_ms(CLI_BIN, ["shot", "-o", str(tmp_path / "full.png")])
            shot_region_ms = measure_bsnap_ms(CLI_BIN, ["shot", "--region", "100,100,400,300", "-o", str(tmp_path / "region.png")])
    finally:
        if had_settings and old_settings is not None:
            settings_file.write_text(old_settings, encoding="utf-8")
        else:
            settings_file.unlink(missing_ok=True)

    payload = {
        "schemaVersion": 1,
        "platform": "macos",
        "metrics": [
            {"id": "macos-bloodsnap-bytes", "group": "sizes", "label": "macOS bloodsnap binary size", "unit": "bytes", "observed": APP_BIN.stat().st_size, "ceiling": 950_000, "kind": "deterministic"},
            {"id": "macos-bsnap-bytes", "group": "sizes", "label": "macOS bsnap binary size", "unit": "bytes", "observed": CLI_BIN.stat().st_size, "ceiling": 800_000, "kind": "deterministic"},
            {"id": "macos-zip-bytes", "group": "sizes", "label": "macOS zip size", "unit": "bytes", "observed": zip_path.stat().st_size, "ceiling": 950_000, "kind": "deterministic"},
            {"id": "edit-pointer-move-paints", "group": "counters", "label": "Edit pointer-move repaints (24 moves)", "unit": "count", "observed": measured["edit-pointer-move-paints"], "ceiling": 0, "kind": "deterministic"},
            {"id": "x11-paused-snapshots", "group": "counters", "label": "Paused X11 snapshots (20 ticks)", "unit": "count", "observed": measured["x11-paused-snapshots"], "ceiling": 0, "kind": "deterministic"},
            {"id": "macos-idle-ram-kb", "group": "runtime", "label": "macOS idle RAM (3s footprint)", "unit": "kb", "observed": idle_ram_kb, "ceiling": 65_536, "kind": "timed"},
            {"id": "macos-warm-capture-us", "group": "runtime", "label": "macOS warm capture (ScreenCaptureKit)", "unit": "us", "observed": measured["macos-warm-capture-us"], "ceiling": 100_000, "kind": "timed"},
            {"id": "macos-bsnap-shot-full-ms", "group": "runtime", "label": "bsnap shot full screen (macOS)", "unit": "ms", "observed": shot_full_ms, "ceiling": 1_000, "kind": "timed"},
            {"id": "macos-bsnap-shot-region-ms", "group": "runtime", "label": "bsnap shot 400x300 region (macOS)", "unit": "ms", "observed": shot_region_ms, "ceiling": 1_000, "kind": "timed"},
        ],
    }

    OUT.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(payload, indent=2) + "\n"
    OUT.write_text(text, encoding="utf-8")
    print(f"Wrote macOS perf report to {OUT}")
    print(text)


if __name__ == "__main__":
    main()

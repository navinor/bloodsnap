#!/usr/bin/env python3
import glob
import json
import os
import re
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DIST = ROOT / "dist"
APP_BIN = DIST / "Bloodsnap.app" / "Contents" / "MacOS" / "bloodsnap"
CLI_BIN = DIST / "Bloodsnap.app" / "Contents" / "MacOS" / "bsnap"
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "perf-out" / "perf-macos.json"
ONLY = set(os.environ.get("PERF_ONLY", "").split())


def wants(*ids: str) -> bool:
    return not ONLY or any(i in ONLY for i in ids)


def find_zip() -> Path:
    matches = sorted(glob.glob(str(DIST / "Bloodsnap-*-macos-arm64.zip")))
    if not matches:
        raise RuntimeError(f"Missing Bloodsnap-*-macos-arm64.zip in {DIST}")
    return Path(matches[0])


def run_blood_perf() -> dict[str, int]:
    env = os.environ.copy()
    env["BLOOD_NO_VERDICT_CACHE"] = "1"
    env["BLOOD_TEST_COHORT"] = "0"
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


def cpu_seconds(pid: int) -> float:
    total = 0.0
    for part in subprocess.check_output(["ps", "-o", "time=", "-p", str(pid)], text=True).strip().split(":"):
        total = total * 60 + float(part)
    return total


def measure_idle(app_bin: Path) -> tuple[int, int]:
    proc = subprocess.Popen([str(app_bin)], stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    try:
        time.sleep(2.0)
        if proc.poll() is None:
            cpu, t0 = cpu_seconds(proc.pid), time.perf_counter()
            time.sleep(3.0)
        if proc.poll() is not None:
            err = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
            raise RuntimeError(f"bloodsnap exited early ({proc.returncode}): {err}")
        cpu_pct10 = round(1000 * (cpu_seconds(proc.pid) - cpu) / (time.perf_counter() - t0))
        drive = ROOT / "drive"
        if drive.exists():
            out = subprocess.check_output([str(drive), "memory", str(proc.pid)], text=True).strip()
            return cpu_pct10, round(float(out) * 1024)
        out = subprocess.check_output(["ps", "-o", "rss=", "-p", str(proc.pid)], text=True).strip()
        return cpu_pct10, int(out)
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=3)


def run_bsnap(cli_bin: Path, args: list[str]) -> tuple[float, int, int]:
    t0 = time.perf_counter()
    proc = subprocess.Popen([str(cli_bin), *args], text=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    timeout = threading.Timer(30, proc.kill)
    timeout.start()
    _, status, usage = os.wait4(proc.pid, 0)
    seconds = time.perf_counter() - t0
    timeout.cancel()
    proc.returncode = os.waitstatus_to_exitcode(status)
    err = proc.stderr.read()
    if proc.returncode != 0:
        raise RuntimeError(f"bsnap {' '.join(args)} failed ({proc.returncode}): {err}")
    return seconds, round(1000 * (usage.ru_utime + usage.ru_stime) / seconds), usage.ru_maxrss // 1024


def measure_shot(cli_bin: Path, args: list[str], runs: int = 5) -> tuple[int, int]:
    samples = [run_bsnap(cli_bin, ["shot", *args]) for _ in range(runs + 1)][1:]
    times = sorted(round(seconds * 1000) for seconds, _, _ in samples)
    peaks = sorted(peak_kb for _, _, peak_kb in samples)
    return times[runs // 2], peaks[runs // 2]


def measure_recording(cli_bin: Path, out: Path) -> list[dict]:
    try:
        _, cpu_pct10, peak_kb = run_bsnap(cli_bin, ["record", "--seconds", "3", "-o", str(out)])
    except RuntimeError as e:
        print(f"::warning::No recording metrics: {e}")
        return []
    return [
        {"id": "macos-record-cpu-pct10", "group": "runtime", "label": "bsnap record CPU (macOS 3s)", "unit": "pct10", "observed": cpu_pct10, "ceiling": 3_000, "kind": "timed"},
        {"id": "macos-record-peak-ram-kb", "group": "runtime", "label": "bsnap record peak RAM (macOS)", "unit": "kb", "observed": peak_kb, "ceiling": 524_288, "kind": "timed"},
    ]


def main() -> None:
    if not APP_BIN.exists() or not CLI_BIN.exists():
        raise RuntimeError(f"Missing packaged app binaries under {DIST / 'Bloodsnap.app'}")
    zip_path = find_zip()
    required = ["edit-pointer-move-paints", "x11-paused-snapshots", "macos-warm-capture-us", "macos-edit-paint-us", "macos-edit-paint-p95-us", "macos-edit-ram-peak-kb"]
    measured = run_blood_perf() if wants(*required) else {}
    missing = [key for key in required if wants(key) and key not in measured]
    if missing:
        raise RuntimeError(f"Missing PERF_METRIC values: {', '.join(missing)}")

    support_dir = Path.home() / "Library" / "Application Support" / "Bloodsnap"
    support_dir.mkdir(parents=True, exist_ok=True)
    settings_file = support_dir / "settings.ini"
    had_settings = settings_file.exists()
    old_settings = settings_file.read_text(encoding="utf-8") if had_settings else None

    try:
        settings_file.write_text("agent_capture=on\n", encoding="utf-8")
        idle_cpu_pct10 = idle_ram_kb = shot_full_ms = shot_peak_kb = shot_region_ms = None
        recording = []
        if wants("macos-idle-cpu-pct10", "macos-idle-ram-kb"):
            idle_cpu_pct10, idle_ram_kb = measure_idle(APP_BIN)
        with tempfile.TemporaryDirectory(prefix="bloodsnap-macos-perf-") as tmp:
            tmp_path = Path(tmp)
            if wants("macos-bsnap-shot-full-ms", "macos-capture-peak-ram-kb"):
                shot_full_ms, shot_peak_kb = measure_shot(CLI_BIN, ["-o", str(tmp_path / "full.png")])
            if wants("macos-bsnap-shot-region-ms"):
                shot_region_ms, _ = measure_shot(CLI_BIN, ["--region", "100,100,400,300", "-o", str(tmp_path / "region.png")])
            if wants("macos-record-cpu-pct10", "macos-record-peak-ram-kb"):
                recording = measure_recording(CLI_BIN, tmp_path / "film.mp4")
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
            {"id": "macos-bsnap-bytes", "group": "sizes", "label": "macOS bsnap link size", "unit": "bytes", "observed": CLI_BIN.lstat().st_size, "ceiling": 100, "kind": "deterministic"},
            {"id": "macos-zip-bytes", "group": "sizes", "label": "macOS zip size", "unit": "bytes", "observed": zip_path.stat().st_size, "ceiling": 950_000, "kind": "deterministic"},
            {"id": "edit-pointer-move-paints", "group": "counters", "label": "Edit pointer-move repaints (24 moves)", "unit": "count", "observed": measured.get("edit-pointer-move-paints"), "ceiling": 0, "kind": "deterministic"},
            {"id": "x11-paused-snapshots", "group": "counters", "label": "Paused X11 snapshots (20 ticks)", "unit": "count", "observed": measured.get("x11-paused-snapshots"), "ceiling": 0, "kind": "deterministic"},
            {"id": "macos-idle-ram-kb", "group": "runtime", "label": "macOS idle RAM (5s footprint)", "unit": "kb", "observed": idle_ram_kb, "ceiling": 65_536, "kind": "timed"},
            {"id": "macos-idle-cpu-pct10", "group": "runtime", "label": "macOS idle CPU (3s average)", "unit": "pct10", "observed": idle_cpu_pct10, "ceiling": 20, "kind": "timed"},
            {"id": "macos-warm-capture-us", "group": "runtime", "label": "macOS warm capture (ScreenCaptureKit)", "unit": "us", "observed": measured.get("macos-warm-capture-us"), "ceiling": 100_000, "kind": "timed"},
            {"id": "macos-bsnap-shot-full-ms", "group": "runtime", "label": "bsnap shot full screen (macOS)", "unit": "ms", "observed": shot_full_ms, "ceiling": 1_000, "kind": "timed"},
            {"id": "macos-bsnap-shot-region-ms", "group": "runtime", "label": "bsnap shot 400x300 region (macOS)", "unit": "ms", "observed": shot_region_ms, "ceiling": 1_000, "kind": "timed"},
            {"id": "macos-capture-peak-ram-kb", "group": "runtime", "label": "bsnap shot peak RAM (macOS)", "unit": "kb", "observed": shot_peak_kb, "ceiling": 262_144, "kind": "timed"},
            *recording,
            {"id": "macos-edit-paint-us", "group": "runtime", "label": "macOS 1080p edit frame (median)", "unit": "us", "observed": measured.get("macos-edit-paint-us"), "ceiling": 100_000, "kind": "timed"},
            {"id": "macos-edit-paint-p95-us", "group": "runtime", "label": "macOS 1080p edit frame (p95)", "unit": "us", "observed": measured.get("macos-edit-paint-p95-us"), "ceiling": 200_000, "kind": "timed"},
            {"id": "macos-edit-ram-peak-kb", "group": "runtime", "label": "macOS edit peak RAM", "unit": "kb", "observed": measured.get("macos-edit-ram-peak-kb"), "ceiling": 262_144, "kind": "timed"},
        ],
    }

    payload["metrics"] = [m for m in payload["metrics"] if wants(m["id"])]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(payload, indent=2) + "\n"
    OUT.write_text(text, encoding="utf-8")
    print(f"Wrote macOS perf report to {OUT}")
    print(text)


if __name__ == "__main__":
    main()

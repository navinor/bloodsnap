#!/usr/bin/env python3
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DIST = ROOT / "dist"
OUT = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "perf-out" / "perf-linux.json"
ONLY = set(os.environ.get("PERF_ONLY", "").split())


def wants(*ids: str) -> bool:
    return not ONLY or any(i in ONLY for i in ids)


def find_single(pattern: str) -> Path:
    matches = sorted(glob.glob(str(DIST / pattern)))
    if not matches:
        raise RuntimeError(f"Missing {pattern} in {DIST}")
    return Path(matches[0])


def unpack_binaries(tar_path: Path, dest: Path) -> tuple[Path, Path]:
    app_path = None
    cli_path = None
    with tarfile.open(tar_path, "r:gz") as tf:
        for member in tf.getmembers():
            base = os.path.basename(member.name)
            target = dest / base
            if base == "bloodsnap" and member.isfile():
                with tf.extractfile(member) as src, open(target, "wb") as dst:
                    shutil.copyfileobj(src, dst)
                target.chmod(0o755)
                app_path = target
            elif base == "bsnap" and member.issym():
                target.symlink_to(member.linkname)
                cli_path = target
    if app_path is None or cli_path is None:
        raise RuntimeError(f"Missing bloodsnap or bsnap inside {tar_path}")
    return app_path, cli_path


def run_blood_perf() -> dict[str, int]:
    env = os.environ.copy()
    env["BLOOD_NO_VERDICT_CACHE"] = "1"
    env["BLOOD_TEST_COHORT"] = "0"
    cmd = ["blood", "test", "--release", "--tag", "perf", "--skip-tag", "windows", "--skip-tag", "macos", "--show-output"]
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


def status_kb(pid: int, field: str) -> int:
    status = Path(f"/proc/{pid}/status").read_text(encoding="utf-8")
    m = re.search(rf"^{field}:\s+(\d+)\s+kB$", status, re.MULTILINE)
    if not m:
        raise RuntimeError(f"Could not read {field} for pid {pid}")
    return int(m.group(1))


def cpu_seconds(pid: int) -> float:
    fields = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8").rsplit(")", 1)[1].split()
    return (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK")


def tree_peak_kb(pid: int) -> int:
    """Adds up bsnap and its ffmpeg processes. A child that has not started its own program yet still shows bsnap's memory."""
    try:
        exe = os.readlink(f"/proc/{pid}/exe")
        total = status_kb(pid, "VmHWM")
    except (OSError, RuntimeError):
        return 0
    for children in glob.glob(f"/proc/{pid}/task/*/children"):
        try:
            pids = Path(children).read_text(encoding="utf-8").split()
        except OSError:
            continue
        for child in pids:
            try:
                if os.readlink(f"/proc/{child}/exe") != exe:
                    total += status_kb(int(child), "VmHWM")
            except (OSError, RuntimeError):
                pass
    return total


def measure_idle(app_path: Path, env: dict[str, str]) -> tuple[int, int]:
    proc = subprocess.Popen([str(app_path)], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    try:
        time.sleep(2.0)
        if proc.poll() is None:
            cpu, t0 = cpu_seconds(proc.pid), time.perf_counter()
            time.sleep(3.0)
        if proc.poll() is not None:
            err = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
            raise RuntimeError(f"bloodsnap exited early ({proc.returncode}): {err}")
        cpu_pct10 = round(1000 * (cpu_seconds(proc.pid) - cpu) / (time.perf_counter() - t0))
        return cpu_pct10, status_kb(proc.pid, "VmRSS")
    finally:
        if proc.poll() is None:
            proc.terminate()
            try:
                proc.wait(timeout=3)
            except subprocess.TimeoutExpired:
                proc.kill()
                proc.wait(timeout=3)


def measure_bsnap_ms(cli_path: Path, args: list[str], env: dict[str, str], runs: int = 5) -> int:
    samples: list[int] = []
    for i in range(runs + 1):
        t0 = time.perf_counter()
        proc = subprocess.run([str(cli_path), *args], env=env, text=True, capture_output=True, timeout=30)
        dt_ms = round((time.perf_counter() - t0) * 1000)
        if proc.returncode != 0:
            raise RuntimeError(f"bsnap {' '.join(args)} failed ({proc.returncode}): {proc.stderr}")
        if i > 0:
            samples.append(dt_ms)
    samples.sort()
    return samples[len(samples) // 2]


def measure_bsnap_usage(cli_path: Path, args: list[str], env: dict[str, str], pause: float) -> tuple[int, int]:
    peak_kb = 0
    t0 = time.perf_counter()
    proc = subprocess.Popen([str(cli_path), *args], env=env, text=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)
    while True:
        pid, status, usage = os.wait4(proc.pid, os.WNOHANG)
        if pid:
            break
        peak_kb = max(peak_kb, tree_peak_kb(proc.pid))
        if time.perf_counter() - t0 > 30:
            proc.kill()
        time.sleep(pause)
    seconds = time.perf_counter() - t0
    proc.returncode = os.waitstatus_to_exitcode(status)
    err = proc.stderr.read()
    if proc.returncode != 0:
        raise RuntimeError(f"bsnap {' '.join(args)} failed ({proc.returncode}): {err}")
    return round(1000 * (usage.ru_utime + usage.ru_stime) / seconds), peak_kb


def main() -> None:
    deb_path = find_single("bloodsnap_*_amd64.deb")
    tar_path = find_single("bloodsnap-*-linux-x86_64.tar.gz")
    required = [
        "edit-pointer-move-paints",
        "x11-paused-snapshots",
        "trim-backdrop-draws",
        "edit-opaque-image-draws",
        "edit-opaque-dim-pixels",
        "mp4-crop-decode-bytes",
        "linux-warm-capture-us",
        "linux-edit-4k-paint-us",
        "linux-edit-4k-paint-p95-us",
        "linux-edit-ram-peak-kb",
        "linux-trim-4k-paint-us",
        "linux-mp4-crop-export-ms",
    ]
    measured = run_blood_perf() if wants(*required) else {}
    missing = [key for key in required if wants(key) and key not in measured]
    if missing:
        raise RuntimeError(f"Missing PERF_METRIC values: {', '.join(missing)}")

    with tempfile.TemporaryDirectory(prefix="bloodsnap-linux-perf-") as tmp:
        tmp_path = Path(tmp)
        app_path, cli_path = unpack_binaries(tar_path, tmp_path)
        app_bytes = app_path.stat().st_size
        cli_bytes = cli_path.lstat().st_size

        xdg_data = tmp_path / "data"
        (xdg_data / "Bloodsnap").mkdir(parents=True, exist_ok=True)
        (xdg_data / "Bloodsnap" / "settings.ini").write_text("agent_capture=on\n", encoding="utf-8")
        env = os.environ.copy()
        env["XDG_DATA_HOME"] = str(xdg_data)

        idle_cpu_pct10 = idle_ram_kb = shot_full_ms = shot_region_ms = shot_peak_kb = record_cpu_pct10 = record_peak_kb = None
        if wants("linux-idle-cpu-pct10", "linux-idle-ram-kb"):
            idle_cpu_pct10, idle_ram_kb = measure_idle(app_path, env)
        if wants("linux-bsnap-shot-full-ms"):
            shot_full_ms = measure_bsnap_ms(cli_path, ["shot", "-o", str(tmp_path / "full.png")], env)
        if wants("linux-bsnap-shot-region-ms"):
            shot_region_ms = measure_bsnap_ms(cli_path, ["shot", "--region", "100,100,400,300", "-o", str(tmp_path / "region.png")], env)
        if wants("linux-capture-peak-ram-kb"):
            shot_peak_kb = sorted(measure_bsnap_usage(cli_path, ["shot", "-o", str(tmp_path / "full.png")], env, 0.001)[1] for _ in range(5))[2]
        if wants("linux-record-cpu-pct10", "linux-record-peak-ram-kb"):
            record_cpu_pct10, record_peak_kb = measure_bsnap_usage(cli_path, ["record", "--seconds", "3", "-o", str(tmp_path / "film.mp4")], env, 0.02)

    payload = {
        "schemaVersion": 1,
        "platform": "linux",
        "metrics": [
            {"id": "linux-bloodsnap-bytes", "group": "sizes", "label": "Linux bloodsnap binary size", "unit": "bytes", "observed": app_bytes, "ceiling": 1_400_000, "kind": "deterministic"},
            {"id": "linux-bsnap-bytes", "group": "sizes", "label": "Linux bsnap link size", "unit": "bytes", "observed": cli_bytes, "ceiling": 100, "kind": "deterministic"},
            {"id": "linux-deb-bytes", "group": "sizes", "label": "Linux .deb package size", "unit": "bytes", "observed": deb_path.stat().st_size, "ceiling": 1_000_000, "kind": "deterministic"},
            {"id": "edit-pointer-move-paints", "group": "counters", "label": "Edit pointer-move repaints (24 moves)", "unit": "count", "observed": measured.get("edit-pointer-move-paints"), "ceiling": 0, "kind": "deterministic"},
            {"id": "x11-paused-snapshots", "group": "counters", "label": "Paused X11 snapshots (20 ticks)", "unit": "count", "observed": measured.get("x11-paused-snapshots"), "ceiling": 0, "kind": "deterministic"},
            {"id": "trim-backdrop-draws", "group": "counters", "label": "Trim frame image draws (Linux)", "unit": "count", "observed": measured.get("trim-backdrop-draws"), "ceiling": 1, "kind": "deterministic"},
            {"id": "edit-opaque-image-draws", "group": "counters", "label": "Edit opaque image draws (Linux)", "unit": "count", "observed": measured.get("edit-opaque-image-draws"), "ceiling": 1, "kind": "deterministic"},
            {"id": "edit-opaque-dim-pixels", "group": "counters", "label": "Edit 4K dim pixels (half-screen shot)", "unit": "count", "observed": measured.get("edit-opaque-dim-pixels"), "ceiling": 6_220_800, "kind": "deterministic"},
            {"id": "mp4-crop-decode-bytes", "group": "counters", "label": "MP4 640x360 crop decode bytes/frame", "unit": "bytes", "observed": measured.get("mp4-crop-decode-bytes"), "ceiling": 1_000_000, "kind": "deterministic"},
            {"id": "linux-idle-ram-kb", "group": "runtime", "label": "Linux idle RAM (5s VmRSS)", "unit": "kb", "observed": idle_ram_kb, "ceiling": 65_536, "kind": "timed"},
            {"id": "linux-idle-cpu-pct10", "group": "runtime", "label": "Linux idle CPU (3s average)", "unit": "pct10", "observed": idle_cpu_pct10, "ceiling": 20, "kind": "timed"},
            {"id": "linux-warm-capture-us", "group": "runtime", "label": "Linux warm capture (X11 frame grab)", "unit": "us", "observed": measured.get("linux-warm-capture-us"), "ceiling": 50_000, "kind": "timed"},
            {"id": "linux-bsnap-shot-full-ms", "group": "runtime", "label": "bsnap shot full screen (Linux)", "unit": "ms", "observed": shot_full_ms, "ceiling": 500, "kind": "timed"},
            {"id": "linux-bsnap-shot-region-ms", "group": "runtime", "label": "bsnap shot 400x300 region (Linux)", "unit": "ms", "observed": shot_region_ms, "ceiling": 500, "kind": "timed"},
            {"id": "linux-capture-peak-ram-kb", "group": "runtime", "label": "bsnap shot peak RAM (Linux)", "unit": "kb", "observed": shot_peak_kb, "ceiling": 262_144, "kind": "timed"},
            {"id": "linux-record-cpu-pct10", "group": "runtime", "label": "bsnap record CPU with ffmpeg (Linux 3s)", "unit": "pct10", "observed": record_cpu_pct10, "ceiling": 4_000, "kind": "timed"},
            {"id": "linux-record-peak-ram-kb", "group": "runtime", "label": "bsnap record peak RAM with ffmpeg (Linux)", "unit": "kb", "observed": record_peak_kb, "ceiling": 1_048_576, "kind": "timed"},
            {"id": "linux-edit-4k-paint-us", "group": "runtime", "label": "Linux 4K edit frame (Cairo median)", "unit": "us", "observed": measured.get("linux-edit-4k-paint-us"), "ceiling": 100_000, "kind": "timed"},
            {"id": "linux-edit-4k-paint-p95-us", "group": "runtime", "label": "Linux 4K edit frame (Cairo p95)", "unit": "us", "observed": measured.get("linux-edit-4k-paint-p95-us"), "ceiling": 200_000, "kind": "timed"},
            {"id": "linux-edit-ram-peak-kb", "group": "runtime", "label": "Linux 4K edit peak RAM", "unit": "kb", "observed": measured.get("linux-edit-ram-peak-kb"), "ceiling": 262_144, "kind": "timed"},
            {"id": "linux-trim-4k-paint-us", "group": "runtime", "label": "Linux 4K to 1080p Trim paint (Cairo median)", "unit": "us", "observed": measured.get("linux-trim-4k-paint-us"), "ceiling": 50_000, "kind": "timed"},
            {"id": "linux-mp4-crop-export-ms", "group": "runtime", "label": "Linux 30f 1080p to 640x360 MP4 export", "unit": "ms", "observed": measured.get("linux-mp4-crop-export-ms"), "ceiling": 5_000, "kind": "timed"},
        ],
    }

    payload["metrics"] = [m for m in payload["metrics"] if wants(m["id"])]
    OUT.parent.mkdir(parents=True, exist_ok=True)
    text = json.dumps(payload, indent=2) + "\n"
    OUT.write_text(text, encoding="utf-8")
    print(f"Wrote Linux perf report to {OUT}")
    print(text)


if __name__ == "__main__":
    main()

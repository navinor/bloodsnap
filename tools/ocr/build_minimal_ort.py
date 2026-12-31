"""Reproducible minimal Windows x64 ONNX Runtime builder for Blood PaddleOCR.

Source: microsoft/onnxruntime v1.32.0 (commit fab30a4649, MIT license).
Applies `ort_v1.32.0_minimal_x64.patch` (re-enables AVX-512F/VNNI in minimal builds,
dead-strips unused LLM/FP64/FP16/AMX MLAS dispatches, keeps /O2 on MLAS and CPU providers
inside MinSizeRel, adds ORT magic-byte auto-detect, QLinearGelu/QLinearQuickGelu LUT ops,
NHWC propagation through QLinearConcat/QLinearGelu/QLinearQuickGelu, and fused SoftmaxArgMax).

Typical two-step build:
  1. Build serializer DLL (for converting v2 .onnx -> .ort):
     python build_minimal_ort.py --work-dir <DIR> --name full-rel --config Release --minimal none --ops-config ocr_ops_serializer.config
  2. Build shipping minimal DLL (~2.75 MB raw / ~1.13 MB zip9):
     python build_minimal_ort.py --work-dir <DIR> --name min-basic-msr --config MinSizeRel --minimal basic --ops-config ocr_ops_v2.config
"""
from __future__ import annotations

import argparse
import os
import subprocess
import sys
import tempfile
import time
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ORT_TAG = "v1.32.0"
ORT_REPO = "https://github.com/microsoft/onnxruntime.git"

VCVARS_CANDIDATES = [
    Path(r"C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat"),
    Path(r"C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat"),
    Path(r"C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat"),
    Path(r"C:\Program Files\Microsoft Visual Studio\2022\Enterprise\VC\Auxiliary\Build\vcvars64.bat"),
]


def find_vcvars(explicit: Path | None) -> Path:
    if explicit and explicit.exists():
        return explicit
    for p in VCVARS_CANDIDATES:
        if p.exists():
            return p
    raise FileNotFoundError("Could not find Visual Studio 2022 vcvars64.bat; pass --vcvars")


def zip9_size_bytes(path: Path) -> int:
    with tempfile.NamedTemporaryFile(suffix=".zip", delete=False) as tf:
        zp = Path(tf.name)
    try:
        with zipfile.ZipFile(zp, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
            zf.write(path, path.name)
        return zp.stat().st_size
    finally:
        zp.unlink(missing_ok=True)


def ensure_source(src_dir: Path, apply_patch: bool, patch_file: Path) -> None:
    if not src_dir.exists():
        print(f"Cloning ONNX Runtime {ORT_TAG} into {src_dir} ...", flush=True)
        subprocess.check_call(["git", "clone", "--depth", "1", "--branch", ORT_TAG, ORT_REPO, str(src_dir)])
    if apply_patch and patch_file.exists():
        already = subprocess.run(
            ["git", "-C", str(src_dir), "apply", "--check", "--reverse", str(patch_file)],
            capture_output=True,
        )
        if already.returncode == 0:
            print(f"Patch already applied: {patch_file.name}", flush=True)
        else:
            print(f"Applying patch: {patch_file.name}", flush=True)
            subprocess.check_call(["git", "-C", str(src_dir), "apply", str(patch_file)])


def run_in_vcvars(cmd: list[str], cwd: Path, vcvars: Path, work_dir: Path) -> int:
    local_bin = Path.home() / ".local" / "bin"
    extra_path = f'set "PATH={local_bin};%PATH%"\r\n' if local_bin.exists() else ""
    bat_content = (
        "@echo off\r\n"
        f'call "{vcvars}" >nul\r\n'
        "if errorlevel 1 exit /b 1\r\n"
        f"{extra_path}"
        f"{subprocess.list2cmdline(cmd)}\r\n"
    )
    with tempfile.NamedTemporaryFile("w", suffix=".cmd", delete=False, dir=str(work_dir)) as f:
        f.write(bat_content)
        bat_path = Path(f.name)
    try:
        return subprocess.run(["cmd", "/c", str(bat_path)], cwd=str(cwd)).returncode
    finally:
        bat_path.unlink(missing_ok=True)


def main() -> int:
    ap = argparse.ArgumentParser(description="Build minimal reduced-operator ONNX Runtime library for this system")
    ap.add_argument("--work-dir", type=Path, required=True, help="Directory for ORT clone and build artifacts")
    ap.add_argument("--name", default="min-basic-msr", help="Build directory suffix (build-<name>)")
    ap.add_argument("--config", default="MinSizeRel", choices=["Release", "MinSizeRel", "RelWithDebInfo"])
    ap.add_argument("--minimal", choices=["none", "basic", "extended"], default="basic")
    ap.add_argument("--ops-config", type=Path, default=HERE / "ocr_ops_v2.config")
    ap.add_argument("--patch", type=Path, default=HERE / "ort_v1.32.0_minimal_x64.patch")
    ap.add_argument("--vcvars", type=Path, default=None)
    ap.add_argument("--no-patch", action="store_true")
    ap.add_argument("--no-type-reduction", action="store_true")
    ap.add_argument("--no-lto", action="store_true")
    ap.add_argument("--disable-exceptions", action="store_true")
    ap.add_argument("--jobs", type=int, default=6)
    ap.add_argument("--build-only", action="store_true")
    args = ap.parse_args()

    work_dir = args.work_dir.resolve()
    work_dir.mkdir(parents=True, exist_ok=True)
    src_dir = work_dir / "src"
    ensure_source(src_dir, apply_patch=not args.no_patch, patch_file=args.patch.resolve())

    build_dir = work_dir / f"build-{args.name}"
    ops_config = args.ops_config.resolve()
    if not ops_config.exists():
        raise FileNotFoundError(f"Operator config not found: {ops_config}")

    cmd = [
        sys.executable,
        str(src_dir / "tools" / "ci_build" / "build.py"),
        "--build_dir", str(build_dir),
        "--config", args.config,
        "--build_shared_lib",
        "--cmake_generator", "Ninja",
        "--parallel", str(args.jobs),
        "--skip_tests",
        "--skip_submodule_sync",
        "--disable_ml_ops",
        "--disable_generation_ops",
        "--disable_rtti",
        "--compile_no_warning_as_error",
        "--include_ops_by_config", str(ops_config),
        "--target", "onnxruntime",
    ]
    if args.build_only:
        cmd.append("--build")
    if not args.no_type_reduction:
        cmd.append("--enable_reduced_operator_type_support")
    if not args.no_lto:
        cmd.append("--enable_lto")
    if args.minimal == "basic":
        cmd.append("--minimal_build")
    elif args.minimal == "extended":
        cmd.extend(["--minimal_build", "extended"])
    if args.disable_exceptions or args.minimal != "none":
        cmd.append("--disable_exceptions")

    cmd.extend([
        "--cmake_extra_defines",
        "CMAKE_POLICY_VERSION_MINIMUM=3.5",
        "onnxruntime_BUILD_UNIT_TESTS=OFF",
        "onnxruntime_ENABLE_TRAINING=OFF",
        "onnxruntime_USE_TELEMETRY=OFF",
    ])

    t0 = time.perf_counter()
    if sys.platform == "win32":
        rc = run_in_vcvars(cmd, src_dir, find_vcvars(args.vcvars), work_dir)
    else:
        rc = subprocess.run(cmd, cwd=src_dir).returncode
    elapsed = time.perf_counter() - t0
    print(f"\nBuild exited with code {rc} in {elapsed:.1f}s ({elapsed/60:.2f} min)", flush=True)
    if rc != 0:
        return rc

    name = {"win32": "onnxruntime.dll", "darwin": "libonnxruntime.dylib"}.get(sys.platform, "libonnxruntime.so")
    dll = build_dir / args.config / name
    if dll.exists():
        print(f"DLL: {dll} (raw={dll.stat().st_size/2**20:.2f} MB, zip9={zip9_size_bytes(dll)/2**20:.2f} MB)", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

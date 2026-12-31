"""Minimal ctypes .onnx -> .ort serializer using any ONNX Runtime DLL (OrtApi v23).

Usage:
  serialize_ort.py DLL_PATH INPUT.onnx OUTPUT.ort [--opt-level 99] [--threads 4]

Uses:
  OrtGetApiBase -> GetApi(23) -> CreateEnv + CreateSessionOptions
  + SetSessionGraphOptimizationLevel(99) + SetOptimizedModelFilePath(out)
  + AddSessionConfigEntry("session.save_model_format", "ORT")
  + AddSessionConfigEntry("optimization.disable_specified_optimizers", "NchwcTransformer")
  + CreateSession(in)
"""
from __future__ import annotations

import argparse
import ctypes
from pathlib import Path

ORT_API_VERSION = 23

# Verified OrtApi v23 vtable indices from ocr-ref/ort_api.h
IDX_GET_ERROR_MESSAGE = 2
IDX_CREATE_ENV = 3
IDX_CREATE_SESSION = 7
IDX_CREATE_SESSION_OPTIONS = 10
IDX_SET_OPTIMIZED_MODEL_FILEPATH = 11
IDX_SET_GRAPH_OPT_LEVEL = 23
IDX_SET_INTRA_OP_THREADS = 24
IDX_RELEASE_ENV = 92
IDX_RELEASE_STATUS = 93
IDX_RELEASE_SESSION = 95
IDX_RELEASE_SESSION_OPTIONS = 100
IDX_ADD_SESSION_CONFIG_ENTRY = 130


class OrtApiBase(ctypes.Structure):
    _fields_ = [
        ("GetApi", ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_uint32)),
        ("GetVersionString", ctypes.CFUNCTYPE(ctypes.c_char_p)),
    ]


def serialize_onnx_to_ort(dll_path: Path, src_onnx: Path, dst_ort: Path, opt_level: int = 99, threads: int = 4) -> None:
    dll = ctypes.WinDLL(str(dll_path.resolve()))
    get_base = dll.OrtGetApiBase
    get_base.restype = ctypes.POINTER(OrtApiBase)
    base = get_base().contents
    ver = base.GetVersionString().decode("utf8", "replace")
    api_ptr = base.GetApi(ORT_API_VERSION)
    if not api_ptr:
        raise RuntimeError(f"OrtGetApi({ORT_API_VERSION}) returned NULL (DLL version={ver})")
    table = ctypes.cast(api_ptr, ctypes.POINTER(ctypes.c_void_p))

    fn_err_msg = ctypes.CFUNCTYPE(ctypes.c_char_p, ctypes.c_void_p)(table[IDX_GET_ERROR_MESSAGE])
    fn_rel_status = ctypes.CFUNCTYPE(None, ctypes.c_void_p)(table[IDX_RELEASE_STATUS])
    fn_create_env = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_int, ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p))(table[IDX_CREATE_ENV])
    fn_create_opts = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p))(table[IDX_CREATE_SESSION_OPTIONS])
    fn_set_opt_path = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_wchar_p)(table[IDX_SET_OPTIMIZED_MODEL_FILEPATH])
    fn_set_opt_lvl = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int)(table[IDX_SET_GRAPH_OPT_LEVEL])
    fn_set_threads = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int)(table[IDX_SET_INTRA_OP_THREADS])
    fn_add_cfg = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_char_p, ctypes.c_char_p)(table[IDX_ADD_SESSION_CONFIG_ENTRY])
    fn_create_sess = ctypes.CFUNCTYPE(ctypes.c_void_p, ctypes.c_void_p, ctypes.c_wchar_p, ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p))(table[IDX_CREATE_SESSION])
    fn_rel_sess = ctypes.CFUNCTYPE(None, ctypes.c_void_p)(table[IDX_RELEASE_SESSION])
    fn_rel_opts = ctypes.CFUNCTYPE(None, ctypes.c_void_p)(table[IDX_RELEASE_SESSION_OPTIONS])
    fn_rel_env = ctypes.CFUNCTYPE(None, ctypes.c_void_p)(table[IDX_RELEASE_ENV])

    def check(status, what: str):
        if status:
            msg = fn_err_msg(status).decode("utf8", "replace")
            fn_rel_status(status)
            raise RuntimeError(f"ORT {what} failed: {msg}")

    dst_ort.parent.mkdir(parents=True, exist_ok=True)
    if dst_ort.exists():
        dst_ort.unlink()

    env = ctypes.c_void_p()
    opts = ctypes.c_void_p()
    sess = ctypes.c_void_p()
    try:
        check(fn_create_env(3, b"serialize_ort", ctypes.byref(env)), "CreateEnv")
        check(fn_create_opts(ctypes.byref(opts)), "CreateSessionOptions")
        check(fn_set_threads(opts, threads), "SetIntraOpNumThreads")
        check(fn_set_opt_lvl(opts, opt_level), "SetSessionGraphOptimizationLevel")
        check(fn_add_cfg(opts, b"session.save_model_format", b"ORT"), "AddSessionConfigEntry(save_model_format=ORT)")
        # NchwcTransformer bakes host SIMD block size (8 on AVX2, 16 on AVX-512) into saved weights.
        check(
            fn_add_cfg(opts, b"optimization.disable_specified_optimizers", b"NchwcTransformer"),
            "AddSessionConfigEntry(disable NchwcTransformer)",
        )
        check(fn_set_opt_path(opts, str(dst_ort.resolve())), "SetOptimizedModelFilePath")
        check(fn_create_sess(env, str(src_onnx.resolve()), opts, ctypes.byref(sess)), f"CreateSession({src_onnx.name})")
    finally:
        if sess.value:
            fn_rel_sess(sess)
        if opts.value:
            fn_rel_opts(opts)
        if env.value:
            fn_rel_env(env)

    if not dst_ort.exists() or dst_ort.stat().st_size == 0:
        raise RuntimeError(f"Expected .ort file was not created at {dst_ort}")
    print(f"[OK ORT {ver}] {src_onnx.name} -> {dst_ort.name} ({dst_ort.stat().st_size / 2**20:.2f} MB)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dll", type=Path)
    ap.add_argument("src", type=Path)
    ap.add_argument("dst", type=Path)
    ap.add_argument("--opt-level", type=int, default=99)
    ap.add_argument("--threads", type=int, default=4)
    args = ap.parse_args()
    serialize_onnx_to_ort(args.dll, args.src, args.dst, args.opt_level, args.threads)


if __name__ == "__main__":
    main()

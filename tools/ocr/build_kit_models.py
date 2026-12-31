"""Reproducible builder for Blood PaddleOCR INT8 kit models.

Source models (Apache-2.0 license, PaddlePaddle/PaddleOCR converted by RapidAI/RapidOCR v3.10.0):
  - PP-OCRv6_det_tiny.onnx  (SHA256 f42c0fbd294d95eac1a550e131b277dac97462c8025fa4b6c3cec1b7894bd3d5)
  - PP-OCRv6_rec_small.onnx (SHA256 6f327246b50388f3c176ae304bd95767ea6dc0c9ae92153ef8cbe210b3c14884)

Pipeline:
  1. Download and verify SHA-256 of official Apache-2.0 PP-OCRv6 models.
  2. Upgrade opset 11 -> 13, fuse Gelu/Swish subgraphs, replace SE-block ReduceMean[2,3] with GlobalAveragePool.
  3. Calibrate static INT8 QDQ (U8S8 per-channel, reduce_range=True) on synthetic multi-style data (`calibrate_data.py`),
     quantize recognizer linear MatMuls dynamically to INT8 (6-bit weights on final 18710-class head).
  4. Apply post-quantization rewrites: DQ->Gelu->Q to com.microsoft.QLinearGelu,
     DQ->QuickGelu->Q to com.microsoft.QLinearQuickGelu, DQ->MaxPool->Q to com.microsoft.NhwcMaxPool,
     and final Softmax to com.microsoft.SoftmaxArgMax.
  5. If `--serializer-dll` (from `build_minimal_ort.py --minimal none --ops-config ocr_ops_serializer.config`) is given,
     serialize both models into `ORT_ENABLE_ALL` `.ort` files with `NchwcTransformer` disabled for x64 portability.
"""
from __future__ import annotations

import argparse
import hashlib
import shutil
import tempfile
from collections import defaultdict
from pathlib import Path

import numpy as np
import onnx
from onnx import TensorProto, helper, numpy_helper, version_converter
from onnxruntime.quantization import (
    CalibrationDataReader,
    CalibrationMethod,
    QuantFormat,
    QuantType,
    quantize_dynamic,
    quantize_static,
)
from onnxruntime.quantization.shape_inference import quant_pre_process

from calibrate_data import generate_det_tensors, generate_rec_tensors
from serialize_ort import serialize_onnx_to_ort

OFFICIAL_MODELS = {
    "det_tiny": (
        "PP-OCRv6_det_tiny.onnx",
        "https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/v3.10.0/onnx/PP-OCRv6/det/PP-OCRv6_det_tiny.onnx",
        "f42c0fbd294d95eac1a550e131b277dac97462c8025fa4b6c3cec1b7894bd3d5",
    ),
    "rec_small": (
        "PP-OCRv6_rec_small.onnx",
        "https://www.modelscope.cn/models/RapidAI/RapidOCR/resolve/v3.10.0/onnx/PP-OCRv6/rec/PP-OCRv6_rec_small.onnx",
        "6f327246b50388f3c176ae304bd95767ea6dc0c9ae92153ef8cbe210b3c14884",
    ),
}


class _Reader(CalibrationDataReader):
    def __init__(self, tensors):
        self._it = iter(tensors)

    def get_next(self):
        t = next(self._it, None)
        return None if t is None else {"x": t}


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with p.open("rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def ensure_official(cache_dir: Path, key: str) -> Path:
    import requests

    fname, url, want_sha = OFFICIAL_MODELS[key]
    cache_dir.mkdir(parents=True, exist_ok=True)
    dst = cache_dir / fname
    if dst.exists() and sha256_file(dst) == want_sha:
        return dst
    r = requests.get(url, stream=True, timeout=120)
    r.raise_for_status()
    tmp = dst.with_suffix(".tmp")
    with tmp.open("wb") as f:
        for chunk in r.iter_content(1 << 20):
            if chunk:
                f.write(chunk)
    got = sha256_file(tmp)
    if got != want_sha:
        tmp.unlink(missing_ok=True)
        raise RuntimeError(f"SHA256 mismatch for {fname}: got {got}, expected {want_sha}")
    tmp.replace(dst)
    return dst


def copy_metadata(src: Path, dst: Path) -> None:
    sm = onnx.load(str(src), load_external_data=False)
    if not sm.metadata_props:
        return
    dm = onnx.load(str(dst))
    have = {kv.key for kv in dm.metadata_props}
    changed = False
    for kv in sm.metadata_props:
        if kv.key not in have:
            p = dm.metadata_props.add()
            p.key = kv.key
            p.value = kv.value
            changed = True
    if changed:
        onnx.save(dm, str(dst))


def clean_unused_initializers(path: Path) -> None:
    m = onnx.load(str(path))
    used = {inp for n in m.graph.node for inp in n.input} | {o.name for o in m.graph.output}
    kept = [i for i in m.graph.initializer if i.name in used]
    if len(kept) != len(m.graph.initializer):
        del m.graph.initializer[:]
        m.graph.initializer.extend(kept)
        onnx.save(m, str(path))


def _ensure_domain(m: onnx.ModelProto, domain: str, version: int) -> None:
    if any(o.domain == domain for o in m.opset_import):
        return
    o = m.opset_import.add()
    o.domain = domain
    o.version = version


def prep_op13_fused_gap(src: Path, work_dir: Path, fuse_swish: bool) -> Path:
    pre = work_dir / f"{src.stem}_pre.onnx"
    quant_pre_process(
        input_model_path=str(src),
        output_model_path=str(pre),
        skip_optimization=False,
        skip_onnx_shape=False,
        skip_symbolic_shape=True,
        auto_merge=False,
    )
    m = version_converter.convert_version(onnx.load(str(pre)), 13)
    g = m.graph
    prod = {o: n for n in g.node for o in n.output}
    cons = defaultdict(list)
    for n in g.node:
        for inp in n.input:
            cons[inp].append(n)

    to_remove: set[str] = set()
    replacements: dict[str, onnx.NodeProto] = {}
    gelu_n = swish_n = 0

    for n in g.node:
        if n.op_type != "Erf":
            continue
        div_n = prod.get(n.input[0])
        if div_n is None or div_n.op_type != "Div":
            continue
        x_name = div_n.input[0]
        add_cs = cons.get(n.output[0], [])
        if len(add_cs) != 1 or add_cs[0].op_type != "Add":
            continue
        add_n = add_cs[0]
        mul1_cs = cons.get(add_n.output[0], [])
        if len(mul1_cs) != 1 or mul1_cs[0].op_type != "Mul" or x_name not in mul1_cs[0].input:
            continue
        mul1_n = mul1_cs[0]
        mul2_cs = cons.get(mul1_n.output[0], [])
        if len(mul2_cs) != 1 or mul2_cs[0].op_type != "Mul":
            continue
        mul2_n = mul2_cs[0]
        for rn in (div_n, n, add_n, mul1_n, mul2_n):
            to_remove.add(rn.name)
        _ensure_domain(m, "com.microsoft", 1)
        replacements[mul2_n.name] = helper.make_node("Gelu", [x_name], [mul2_n.output[0]], name=f"FusedGelu.{gelu_n}", domain="com.microsoft")
        gelu_n += 1

    if fuse_swish:
        for n in g.node:
            if n.op_type != "Sigmoid":
                continue
            x_name = n.input[0]
            cs = cons.get(n.output[0], [])
            if len(cs) == 1 and cs[0].op_type == "Mul" and x_name in cs[0].input and cs[0].name not in to_remove:
                _ensure_domain(m, "com.microsoft", 1)
                to_remove.update([n.name, cs[0].name])
                replacements[cs[0].name] = helper.make_node("QuickGelu", [x_name], [cs[0].output[0]], name=f"FusedSwish.{swish_n}", domain="com.microsoft", alpha=1.0)
                swish_n += 1

    new_nodes = []
    for n in g.node:
        if n.name in replacements:
            new_nodes.append(replacements[n.name])
            continue
        if n.name in to_remove:
            continue
        if n.op_type == "ReduceMean" and len(n.input) == 1:
            axes = next((list(a.ints) for a in n.attribute if a.name == "axes"), None)
            keepdims = next((a.i for a in n.attribute if a.name == "keepdims"), 1)
            if axes == [2, 3] and keepdims == 1:
                new_nodes.append(helper.make_node("GlobalAveragePool", [n.input[0]], list(n.output), name=f"GAP_from_{n.name}"))
                continue
        new_nodes.append(n)
    del g.node[:]
    g.node.extend(new_nodes)

    out = work_dir / f"{src.stem}_op13_fused_gap.onnx"
    onnx.save(m, str(out))
    clean_unused_initializers(out)
    copy_metadata(src, out)
    return out


def apply_head6bit(src: Path, dst: Path) -> None:
    m = onnx.load(str(src))
    for init in m.graph.initializer:
        if init.name == "linear_8.w_0_quantized":
            arr = numpy_helper.to_array(init).astype(np.float32)
            init.CopyFrom(numpy_helper.from_array(np.clip(np.rint(arr / 2.0), -127, 127).astype(np.int8), init.name))
        elif init.name == "linear_8.w_0_scale":
            init.CopyFrom(numpy_helper.from_array(numpy_helper.to_array(init).astype(np.float32) * 2.0, init.name))
    onnx.save(m, str(dst))
    copy_metadata(src, dst)


def rewrite_fused_v2(src: Path, dst: Path, fuse_softmax_argmax: bool) -> None:
    m = onnx.load(str(src))
    g = m.graph
    _ensure_domain(m, "com.microsoft", 1)
    prod = {o: n for n in g.node for o in n.output}
    cons = defaultdict(list)
    for n in g.node:
        for inp in n.input:
            cons[inp].append(n)

    to_remove: set[str] = set()
    replace_at: dict[str, onnx.NodeProto] = {}
    gelu_i = qgelu_i = 0

    for n in g.node:
        if n.op_type not in ("Gelu", "QuickGelu"):
            continue
        dq = prod.get(n.input[0])
        qs = cons.get(n.output[0], [])
        if dq is None or dq.op_type != "DequantizeLinear" or len(cons.get(dq.output[0], [])) != 1:
            continue
        if len(qs) != 1 or qs[0].op_type != "QuantizeLinear":
            continue
        q = qs[0]
        if len(dq.input) < 3 or len(q.input) < 3:
            continue
        inputs = [dq.input[0], dq.input[1], dq.input[2], q.input[1], q.input[2]]
        if n.op_type == "Gelu":
            node = helper.make_node("QLinearGelu", inputs, [q.output[0]], name=f"QLinearGelu.{gelu_i}", domain="com.microsoft")
            gelu_i += 1
        else:
            alpha = next((a.f for a in n.attribute if a.name == "alpha"), 1.0)
            node = helper.make_node("QLinearQuickGelu", inputs, [q.output[0]], name=f"QLinearQuickGelu.{qgelu_i}", domain="com.microsoft", alpha=alpha)
            qgelu_i += 1
        to_remove.update([dq.name, n.name, q.name])
        replace_at[q.name] = node

    inits = {i.name: i for i in g.initializer}
    mp_i = 0
    for n in g.node:
        if n.op_type != "MaxPool" or len(n.output) != 1:
            continue
        dq = prod.get(n.input[0])
        qs = cons.get(n.output[0], [])
        if dq is None or dq.op_type != "DequantizeLinear" or len(dq.input) < 3:
            continue
        if len(qs) != 1 or qs[0].op_type != "QuantizeLinear" or len(qs[0].input) < 3:
            continue
        q = qs[0]
        if dq.input[1] not in inits or dq.input[2] not in inits:
            continue
        s_in = numpy_helper.to_array(inits[dq.input[1]])
        zp_in = numpy_helper.to_array(inits[dq.input[2]])
        if q.input[1] in inits:
            inits[q.input[1]].CopyFrom(numpy_helper.from_array(s_in, q.input[1]))
        if q.input[2] in inits:
            inits[q.input[2]].CopyFrom(numpy_helper.from_array(zp_in, q.input[2]))
        attrs = {}
        for a in n.attribute:
            if a.name == "storage_order":
                continue
            if a.type == onnx.AttributeProto.INTS:
                attrs[a.name] = list(a.ints)
            elif a.type == onnx.AttributeProto.INT:
                attrs[a.name] = a.i
            elif a.type == onnx.AttributeProto.STRING:
                attrs[a.name] = a.s.decode()
        nhwc_in = f"NhwcMaxPool.{mp_i}_in"
        nhwc_out = f"NhwcMaxPool.{mp_i}_out"
        replace_at[n.name] = [
            helper.make_node("Transpose", [dq.input[0]], [nhwc_in], name=f"NhwcMaxPool.{mp_i}_ToNHWC", perm=[0, 2, 3, 1]),
            helper.make_node("NhwcMaxPool", [nhwc_in], [nhwc_out], name=f"NhwcMaxPool.{mp_i}", domain="com.microsoft", **attrs),
            helper.make_node("Transpose", [nhwc_out], [q.output[0]], name=f"NhwcMaxPool.{mp_i}_ToNCHW", perm=[0, 3, 1, 2]),
        ]
        to_remove.add(q.name)
        mp_i += 1

    if fuse_softmax_argmax:
        out_name = g.output[0].name
        sm = prod.get(out_name)
        if sm is None or sm.op_type != "Softmax":
            raise RuntimeError(f"Expected final Softmax node in {src}")
        d0 = g.output[0].type.tensor_type.shape.dim[0]
        d1 = g.output[0].type.tensor_type.shape.dim[1]
        dim0 = d0.dim_param or d0.dim_value
        dim1 = d1.dim_param or d1.dim_value
        to_remove.add(sm.name)
        replace_at[sm.name] = helper.make_node("SoftmaxArgMax", [sm.input[0]], ["fetch_name_0", "fetch_name_1"], name="Head_SoftmaxArgMax", domain="com.microsoft")
        del g.output[:]
        g.output.extend([
            helper.make_tensor_value_info("fetch_name_0", TensorProto.INT64, [dim0, dim1]),
            helper.make_tensor_value_info("fetch_name_1", TensorProto.FLOAT, [dim0, dim1]),
        ])

    new_nodes = []
    for n in g.node:
        if n.name in replace_at:
            rep = replace_at[n.name]
            if isinstance(rep, list):
                new_nodes.extend(rep)
            else:
                new_nodes.append(rep)
        elif n.name not in to_remove:
            new_nodes.append(n)
    del g.node[:]
    g.node.extend(new_nodes)

    onnx.save(m, str(dst))
    clean_unused_initializers(dst)
    copy_metadata(src, dst)


def build_all(out_dir: Path, cache_dir: Path, serializer_dll: Path | None) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    det_orig = ensure_official(cache_dir, "det_tiny")
    rec_orig = ensure_official(cache_dir, "rec_small")

    with tempfile.TemporaryDirectory() as td:
        work = Path(td)

        det_pre = prep_op13_fused_gap(det_orig, work, fuse_swish=False)
        det_q = work / "det_q.onnx"
        quantize_static(
            str(det_pre),
            str(det_q),
            _Reader(generate_det_tensors(96, seed=20260410)),
            quant_format=QuantFormat.QDQ,
            activation_type=QuantType.QUInt8,
            weight_type=QuantType.QInt8,
            per_channel=True,
            reduce_range=True,
            calibrate_method=CalibrationMethod.MinMax,
            op_types_to_quantize=["Conv", "Relu", "MaxPool", "GlobalAveragePool", "Concat"],
        )
        clean_unused_initializers(det_q)
        det_v2 = out_dir / "PP-OCRv6_det_tiny_int8_v2.onnx"
        rewrite_fused_v2(det_q, det_v2, fuse_softmax_argmax=False)

        rec_pre = prep_op13_fused_gap(rec_orig, work, fuse_swish=True)
        mf = onnx.load(str(rec_pre), load_external_data=False)
        inits = {i.name for i in mf.graph.initializer}
        act_mm = [n.name for n in mf.graph.node if n.op_type == "MatMul" and n.input[0] not in inits and n.input[1] not in inits]
        first_conv = next(n.name for n in mf.graph.node if n.op_type == "Conv")

        rec_conv = work / "rec_conv.onnx"
        rec_7bit = work / "rec_7bit.onnx"
        rec_6bit = work / "rec_6bit.onnx"
        quantize_static(
            str(rec_pre),
            str(rec_conv),
            _Reader(generate_rec_tensors(128, seed=20260420, fixed_w=640)),
            quant_format=QuantFormat.QDQ,
            activation_type=QuantType.QUInt8,
            weight_type=QuantType.QInt8,
            per_channel=True,
            reduce_range=True,
            calibrate_method=CalibrationMethod.Percentile,
            op_types_to_quantize=["Conv", "Relu", "MaxPool", "AveragePool", "GlobalAveragePool", "Concat"],
            nodes_to_exclude=act_mm + [first_conv],
            extra_options={"CalibPercentile": 99.999},
        )
        quantize_dynamic(
            str(rec_conv),
            str(rec_7bit),
            weight_type=QuantType.QInt8,
            per_channel=True,
            reduce_range=True,
            op_types_to_quantize=["MatMul"],
            nodes_to_exclude=act_mm,
        )
        clean_unused_initializers(rec_7bit)
        copy_metadata(rec_orig, rec_7bit)
        apply_head6bit(rec_7bit, rec_6bit)
        rec_v2 = out_dir / "PP-OCRv6_rec_small_int8_head6bit_v2.onnx"
        rewrite_fused_v2(rec_6bit, rec_v2, fuse_softmax_argmax=True)

        if serializer_dll is not None:
            serialize_onnx_to_ort(serializer_dll, det_v2, out_dir / "PP-OCRv6_det_small.ort", opt_level=99)
            serialize_onnx_to_ort(serializer_dll, rec_v2, out_dir / "PP-OCRv6_rec_small.ort", opt_level=99)

    print("Built models in", out_dir)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, required=True, help="Output directory for built models")
    ap.add_argument("--cache", type=Path, default=Path(tempfile.gettempdir()) / "bloodsnap-ocr-official")
    ap.add_argument("--serializer-dll", type=Path, default=None, help="Patched full ORT DLL to serialize .ort files")
    args = ap.parse_args()
    build_all(args.out, args.cache, args.serializer_dll)

"""Rich synthetic calibration dataset generator for PP-OCRv6 det and rec static INT8 quantization.

Covers standard and hard screenshot styles WITHOUT using any image or text from
`.spike/ocr-test/pics`, `.spike/ocr-ref/hard.py`, or `.spike/ocr-swarm/pics`:
- Light, dark, low-contrast, faint gray on white, gradients, synthetic photo textures
- Saturated chromatic pairs (red on green, red/blue on black, bright multicolor per word/letter)
- Outlined text, drop-shadow text, italic/bold, underlined, strikethrough, highlighted selection
- Mixed font sizes on a single line, sizes 10..36px
- Rotated pages/lines (2, 5, 10, 20, 45, 90, 180 deg)
- Vertical Japanese and Chinese columns
- English prose, code symbols, numbers, Chinese, Japanese, mixed Latin+CJK

Applies the exact same BGR [-1, 1] NCHW preprocessing as bloodocr (`ocr.blood::planes`).
"""
from __future__ import annotations

import math
import random
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

FONTS_DIR = Path(r"C:\Windows\Fonts")

LATIN_REGULAR = ["arial.ttf", "calibri.ttf", "tahoma.ttf", "cambria.ttc"]
LATIN_BOLD = ["arialbd.ttf", "calibrib.ttf", "cambriab.ttf", "consolab.ttf"]
LATIN_ITALIC = ["ariali.ttf", "calibrii.ttf", "arialbi.ttf", "calibriz.ttf", "consolai.ttf"]
CODE_FONTS = ["consola.ttf", "consolab.ttf", "cour.ttf", "courbd.ttf"]
ZH_FONTS = ["msyh.ttc", "msyhbd.ttc", "simsun.ttc"]
JA_FONTS = ["YuGothR.ttc", "YuGothM.ttc", "YuGothB.ttc", "msgothic.ttc"]

EN_SENTENCES = [
    "Automated telemetry captured 14,820 frames at 60.0 fps.",
    "Packet loss dropped below 0.04% after enabling pacing.",
    "Archive verification succeeded: SHA-256 digest matches.",
    "Order #ORD-91842 shipped via Express Courier ($89.40).",
    "Schedule nightly snapshots at 02:30 UTC on Tuesdays.",
    "Memory footprint stayed under 92 MB across 500 pages.",
    "Press Alt+F4 to close the active window immediately.",
    "Warning: Certificate expires in 14 days (2027-06-30).",
    "Build completed with 0 errors and 2 minor warnings.",
    "Exporting 3,412 records to D:\\Exports\\report_q4.csv.",
    "Hardware decoder active: AV1 Main Profile 10-bit.",
    "Battery saver kicks in automatically below 20% charge.",
    "Click Refresh to reload pending notifications (7 new).",
    "Latency percentiles: p50=4.2ms, p95=11.8ms, p99=19.4ms.",
    "Connection refused on port 8443; retrying in 5 seconds.",
]

CODE_SENTENCES = [
    "fn clamp(v: i32, lo: i32, hi: i32) -> i32 { max(lo, min(v, hi)) }",
    "SELECT dept, AVG(salary) FROM staff GROUP BY dept HAVING COUNT(*) > 5;",
    "const uint8_t q = (uint8_t)lrintf(x / scale) + zp; // U8S8",
    "export RUSTFLAGS='-C target-cpu=native -C opt-level=3'",
    "for (auto& [k, v] : cache) { if (v.ttl <= now) expired.push_back(k); }",
    "regex = re.compile(r'^[A-Z]{2,4}-\\d{4,6}(?:_[a-z]+)?$')",
    "kubectl rollout status deployment/api-gateway -n prod --timeout=90s",
    "{\"ok\":true,\"latency_ms\":12.4,\"tokens\":[104,209,8812]}",
    "tar --zstd -cf backup-2026.tar.zst ./configs ./schemas",
    "mask = (arr[:, 0] > 0.35) & (arr[:, 1] <= 0.95) | flags",
]

TERMINAL_CALIB_SENTENCES = [
    "def __hash__(self) -> int: return hash((self._key, self._val))",
    "def __eq__(self, other: object) -> bool: return self._id == other._id",
    "class _SocketPool: _active = 0; __version__ = '2.0.1'",
    "ls -la: -rw-r--r-- 1 adm adm 4096 Jun 10 08:00 _config.py",
    "chmod 0755 ./scripts/deploy--prod.sh && ./scripts/deploy--prod.sh --dry-run",
    "error[E0425]: cannot find value `ctx_ptr` in scope `mod_io`",
    "hint: replace `len(xs) == 0` with `not xs` in `utils/parse.py`",
    "0x00ff10a0 | 0O1lI_test | --no-verify --max-jobs=0 --strict",
    "drwxr-x--- 2 ops ops 4096 /var/log/svc/worker_00.log",
    "if (rc != 0 || fd < 0) return -EINVAL; /* __builtin_expect */",
    "00000000: 504b 0304 1400 0000 0800 0000 0000 0000  PK..............",
    "git commit --amend --no-edit -m 'Fix _parse_int in cli.py'",
]

MONO_CALIB_FONTS = [
    ("consola.ttf", None),
    ("consolab.ttf", None),
    ("cour.ttf", None),
    ("courbd.ttf", None),
    ("CascadiaCode.ttf", "Regular"),
    ("CascadiaCode.ttf", "Bold"),
    ("CascadiaMono.ttf", "Regular"),
    ("CascadiaMono.ttf", "Bold"),
    ("LTYPE.TTF", None),
    ("LTYPEB.TTF", None),
    ("lucon.ttf", None),
]

ZH_SENTENCES = [
    "系统已完成每日增量备份，共校验文件三千二百余份。",
    "请在网络连接稳定后点击同步按钮以更新本地缓存。",
    "二零二六年第二季度研发投入占比提升至百分之十五。",
    "快捷键说明：按住控制键并滚动滚轮可缩放当前视图。",
    "提示：检测到高分辨率显示器，已自动启用清晰字体渲染。",
    "订单编号：CN-20260819，预计明日上午十点前送达。",
    "错误提示：目标磁盘剩余空间不足，请清理后重新尝试。",
    "支持横排与竖排文字检测，兼容深色主题与彩色背景。",
    "当前温度二十四摄氏度，湿度百分之五十二，微风。",
    "数据导入完成：成功九百八十条，跳过重复项十二条。",
]

JA_SENTENCES = [
    "新しいバージョンの準備が整いました。今すぐ更新しますか？",
    "システム設定から通知音と表示時間を調整できます。",
    "検索キーワードを入力してエンターキーを押してください。",
    "バックアップの作成が完了しました（合計１．４ギガバイト）。",
    "通信エラーが発生したため、処理を中断しました。",
    "縦書きと横書きの両方のレイアウトに対応しています。",
    "午前九時三十分より定例ミーティングを開始します。",
    "東京都港区六本木四丁目　受付番号：Ａ－０９４２",
    "変換候補から正しい漢字またはカタカナを選択してください。",
    "メモリ使用量は九十六メガバイトで安定しています。",
]

PALETTE_LIGHT = [(210, 30, 30), (20, 100, 210), (25, 145, 55), (225, 120, 10), (140, 35, 175), (0, 140, 150)]
PALETTE_DARK = [(255, 85, 85), (80, 250, 123), (139, 233, 253), (255, 184, 108), (255, 121, 198), (241, 250, 140)]

CHROMATIC_PAIRS = [
    ((35, 115, 45), (235, 45, 40)),     # red on green
    ((10, 10, 12), (245, 20, 20)),      # pure red on black
    ((10, 10, 12), (45, 55, 255)),      # saturated blue on black
    ((15, 25, 65), (255, 230, 50)),     # yellow on navy
    ((120, 20, 30), (245, 245, 245)),   # white on crimson
    ((20, 70, 130), (255, 255, 255)),   # white on blue
    ((255, 255, 255), (175, 178, 182)), # faint gray on white
    ((250, 250, 250), (190, 192, 196)), # very faint gray on white
    ((24, 24, 28), (95, 98, 105)),      # faint dark gray on dark
    ((255, 255, 255), (25, 25, 25)),    # crisp black on white
    ((28, 30, 36), (225, 228, 235)),    # crisp light on dark
]


def _load_font(candidates: list[str], size: int, rng: random.Random) -> ImageFont.FreeTypeFont:
    order = candidates[:]
    rng.shuffle(order)
    for name in order:
        p = FONTS_DIR / name
        if p.exists():
            try:
                return ImageFont.truetype(str(p), size)
            except OSError:
                continue
    return ImageFont.load_default()


def _make_bg(w: int, h: int, bg_rgb: tuple[int, int, int], bg_kind: str, rng: random.Random) -> Image.Image:
    if bg_kind == "gradient":
        c0 = np.array(bg_rgb, dtype=np.float32)
        c1 = np.array([rng.randint(20, 235) for _ in range(3)], dtype=np.float32)
        if rng.random() < 0.5:
            t = np.linspace(0.0, 1.0, w, dtype=np.float32)[None, :, None]
        else:
            t = np.linspace(0.0, 1.0, h, dtype=np.float32)[:, None, None]
        arr = np.clip(c0 * (1.0 - t) + c1 * t, 0, 255).astype(np.uint8)
        arr = np.broadcast_to(arr, (h, w, 3)).copy()
        return Image.fromarray(arr, mode="RGB")
    if bg_kind == "photo":
        # Synthetic textured photo-like backdrop (smooth clouds + soft colored blobs + mild grain)
        np_rng = np.random.default_rng(rng.randint(0, 1_000_000))
        small_h, small_w = max(4, h // 16), max(4, w // 16)
        base = np_rng.integers(25, 165, size=(small_h, small_w, 3), dtype=np.uint8)
        arr = cv2.resize(base, (w, h), interpolation=cv2.INTER_CUBIC).astype(np.int16)
        grain = np_rng.integers(-10, 11, size=(h, w, 3))
        arr = np.clip(arr + grain, 0, 255).astype(np.uint8)
        return Image.fromarray(arr, mode="RGB")
    img = Image.new("RGB", (w, h), bg_rgb)
    if rng.random() < 0.2:
        np_rng = np.random.default_rng(rng.randint(0, 1_000_000))
        arr = np.array(img, dtype=np.int16)
        arr = np.clip(arr + np_rng.integers(-5, 6, size=arr.shape), 0, 255).astype(np.uint8)
        return Image.fromarray(arr, mode="RGB")
    return img


def _pick_text_and_fonts(rng: random.Random, force_lang: str | None = None, style: str = "normal") -> tuple[str, list[str], str]:
    lang = force_lang or rng.choices(["en", "code", "zh", "ja", "mix"], weights=[34, 20, 18, 18, 10])[0]
    if lang == "en":
        fonts = LATIN_ITALIC if style == "italic" else (LATIN_BOLD if style == "bold" else LATIN_REGULAR)
        return rng.choice(EN_SENTENCES), fonts, "en"
    if lang == "code":
        return rng.choice(CODE_SENTENCES), CODE_FONTS, "code"
    if lang == "zh":
        return rng.choice(ZH_SENTENCES), ZH_FONTS, "zh"
    if lang == "ja":
        return rng.choice(JA_SENTENCES), JA_FONTS, "ja"
    base = rng.choice(ZH_SENTENCES if rng.random() < 0.5 else JA_SENTENCES)
    prefix = rng.choice(["[OK] ", "v4.2: ", "ID#88 ", "2026/05 "])
    return prefix + base[:20], (ZH_FONTS if base in ZH_SENTENCES else JA_FONTS), "mix"


def _draw_styled_line(
    draw: ImageDraw.ImageDraw,
    x: int,
    y: int,
    text: str,
    font: ImageFont.FreeTypeFont,
    fg: tuple[int, int, int],
    bg: tuple[int, int, int],
    style: str,
    rng: random.Random,
    fonts_pool: list[str],
    font_size: int,
) -> tuple[int, int]:
    """Draw one text line with a chosen visual effect and return (width, height)."""
    bbox = draw.textbbox((x, y), text, font=font)
    tw, th = max(8, bbox[2] - bbox[0]), max(8, bbox[3] - bbox[1])

    if style == "highlight":
        hl_col = rng.choice([(185, 220, 255), (255, 245, 130), (60, 110, 210), (190, 245, 200)])
        draw.rectangle([bbox[0] - 2, bbox[1] - 2, bbox[2] + 2, bbox[3] + 2], fill=hl_col)
        text_col = (255, 255, 255) if sum(hl_col) < 420 else (20, 20, 20)
        draw.text((x, y), text, fill=text_col, font=font)
        return tw, th

    if style == "outline":
        stroke_col = (10, 10, 10) if sum(fg) > 380 else (245, 245, 245)
        draw.text((x, y), text, fill=fg, font=font, stroke_width=rng.choice([1, 2]), stroke_fill=stroke_col)
        return tw, th

    if style == "shadow":
        sh_col = (15, 15, 15) if sum(fg) > 380 else (150, 150, 150)
        off = rng.choice([1, 2])
        draw.text((x + off, y + off), text, fill=sh_col, font=font)
        draw.text((x, y), text, fill=fg, font=font)
        return tw, th

    if style in ("multicolor_word", "multicolor_letter"):
        pal = PALETTE_DARK if sum(bg) < 300 else PALETTE_LIGHT
        parts = list(text) if style == "multicolor_letter" else [w + " " for w in text.split(" ")]
        cx = float(x)
        for idx, part in enumerate(parts):
            draw.text((cx, y), part, fill=pal[idx % len(pal)], font=font)
            cx += draw.textlength(part, font=font)
        return int(cx - x), th

    if style == "mixed_size":
        words = text.split(" ") if " " in text else [text[: len(text) // 2], text[len(text) // 2 :]]
        cx = float(x)
        max_h = th
        for idx, w_part in enumerate(words):
            sz = max(10, int(font_size * (1.45 if idx % 3 == 0 else 0.78)))
            f2 = _load_font(fonts_pool, sz, rng)
            dy = max(0, int((font_size * 1.45 - sz) * 0.7))
            draw.text((cx, y + dy), w_part + (" " if " " in text else ""), fill=fg, font=f2)
            cx += draw.textlength(w_part + (" " if " " in text else ""), font=f2)
            max_h = max(max_h, sz + dy)
        return int(cx - x), max_h

    # normal / italic / bold / underline / strikethrough
    draw.text((x, y), text, fill=fg, font=font)
    if style == "underline":
        draw.line([(bbox[0], bbox[3] + 1), (bbox[2], bbox[3] + 1)], fill=fg, width=max(1, font_size // 14))
    elif style == "strikethrough":
        mid_y = (bbox[1] + bbox[3]) // 2
        draw.line([(bbox[0], mid_y), (bbox[2], mid_y)], fill=fg, width=max(1, font_size // 14))
    return tw, th


def rgb_to_blood_tensor(rgb: np.ndarray, out_w: int, out_h: int, padded_w: int) -> np.ndarray:
    """Match bloodocr `planes()` / `planes_cubic()` preprocessing: BGR, /127.5 - 1.0, right-pad 0.0."""
    bgr = rgb[:, :, ::-1]
    interp = cv2.INTER_CUBIC if rgb.shape[0] < out_h else cv2.INTER_LINEAR
    resized = cv2.resize(bgr, (out_w, out_h), interpolation=interp)
    normed = np.clip(resized.astype(np.float32) / 127.5 - 1.0, -1.0, 1.0)
    tensor = np.zeros((1, 3, out_h, padded_w), dtype=np.float32)
    tensor[0, 0, :, :out_w] = normed[:, :, 0]
    tensor[0, 1, :, :out_w] = normed[:, :, 1]
    tensor[0, 2, :, :out_w] = normed[:, :, 2]
    return tensor


def generate_det_tensors(count: int = 96, seed: int = 20260410, fixed_shape: tuple[int, int] | None = None) -> list[np.ndarray]:
    """Generate diverse synthetic strip/page tensors covering standard + rotated + chromatic + vertical CJK."""
    rng = random.Random(seed)
    shapes = [fixed_shape] if fixed_shape else [(640, 320), (960, 320), (1280, 384), (1280, 320), (800, 480), (512, 256), (1024, 384)]
    styles = [
        "normal", "normal", "bold", "italic", "underline", "strikethrough",
        "highlight", "outline", "shadow", "multicolor_word", "multicolor_letter",
        "mixed_size", "rotated", "vertical_cjk",
    ]
    tensors: list[np.ndarray] = []

    for i in range(count):
        w, h = shapes[i % len(shapes)]
        style = styles[i % len(styles)]
        bg, fg = CHROMATIC_PAIRS[i % len(CHROMATIC_PAIRS)]

        if style in ("outline", "shadow") and i % 3 == 0:
            bg_kind = "photo"
            fg = (250, 250, 250)
        elif i % 7 == 0:
            bg_kind = "gradient"
            fg = (250, 250, 250) if sum(bg) < 350 else (20, 20, 20)
        elif i % 11 == 0:
            bg_kind = "photo"
            fg = (255, 255, 255)
        else:
            bg_kind = "solid"

        img = _make_bg(w, h, bg, bg_kind, rng)
        draw = ImageDraw.Draw(img)

        if style == "vertical_cjk":
            # Vertical Japanese/Chinese columns
            x = w - 48
            while x > 24:
                text, fonts, _ = _pick_text_and_fonts(rng, force_lang=rng.choice(["ja", "zh"]))
                sz = rng.choice([16, 20, 24, 28])
                font = _load_font(fonts, sz, rng)
                y = 16
                for ch in text:
                    if y + sz > h - 12:
                        break
                    draw.text((x, y), ch, fill=fg, font=font)
                    y += sz + 2
                x -= int(sz * 1.6)
        elif style == "rotated":
            # Draw horizontal lines then rotate by 2, 5, 10, 20, 45, 90, or 180 deg
            angle = rng.choice([2, 5, 10, 20, 45, 90, 180, -5, -15, -35])
            y = max(20, h // 5)
            for _ in range(rng.randint(3, 6)):
                if y > h - 40:
                    break
                sz = rng.choice([14, 18, 22, 26])
                text, fonts, _ = _pick_text_and_fonts(rng)
                font = _load_font(fonts, sz, rng)
                draw.text((w // 6, y), text[:36], fill=fg, font=font)
                y += int(sz * 1.8)
            img = img.rotate(angle, resample=Image.BICUBIC, fillcolor=bg)
        else:
            if rng.random() < 0.25:
                line_col = tuple(int((a + b) / 2) for a, b in zip(bg, fg))
                for gy in range(rng.randint(28, 48), h, rng.randint(32, 60)):
                    draw.line([(8, gy), (w - 8, gy)], fill=line_col, width=1)
            y = rng.randint(8, 24)
            while y < h - 24:
                sz = rng.choice([10, 12, 14, 16, 18, 22, 26, 32])
                text, fonts, _ = _pick_text_and_fonts(rng, style=style)
                font = _load_font(fonts, sz, rng)
                x = rng.randint(12, max(16, w // 5))
                _, lh = _draw_styled_line(draw, x, y, text, font, fg, bg, style, rng, fonts, sz)
                if w >= 900 and rng.random() < 0.3:
                    t2, f2p, _ = _pick_text_and_fonts(rng, style=style)
                    f2 = _load_font(f2p, sz, rng)
                    _draw_styled_line(draw, w // 2 + 20, y, t2[:24], f2, fg, bg, style, rng, f2p, sz)
                y += int(max(sz, lh) * rng.uniform(1.35, 1.9))

        rgb = np.array(img, dtype=np.uint8)
        tensors.append(rgb_to_blood_tensor(rgb, w, h, w))
    return tensors


def generate_rec_tensors(count: int = 160, seed: int = 20260411, fixed_w: int | None = None) -> list[np.ndarray]:
    """Generate diverse synthetic single-line crop tensors covering ALL standard + hard + extended styles."""
    rng = random.Random(seed)
    styles = [
        "normal", "normal", "bold", "italic", "underline", "strikethrough",
        "highlight", "outline", "shadow", "multicolor_word", "multicolor_letter",
        "mixed_size", "tilted", "long_line", "single_cjk", "rotated_180",
    ]
    tensors: list[np.ndarray] = []

    base_count = min(count, 128) if count > 128 else count
    for i in range(base_count):
        style = styles[i % len(styles)]
        bg, fg = CHROMATIC_PAIRS[i % len(CHROMATIC_PAIRS)]

        if style in ("outline", "shadow") and i % 2 == 0:
            bg_kind = "photo"
            fg = (255, 255, 255)
        elif i % 6 == 0:
            bg_kind = "gradient"
            fg = (255, 255, 255) if sum(bg) < 350 else (18, 18, 18)
        elif i % 9 == 0:
            bg_kind = "photo"
            fg = (255, 255, 255)
        else:
            bg_kind = "solid"

        sz = rng.choice([10, 11, 12, 14, 16, 18, 20, 24, 28, 34])
        if style == "single_cjk":
            text, fonts, _ = _pick_text_and_fonts(rng, force_lang=rng.choice(["ja", "zh"]))
            k = rng.choice([1, 1, 2])
            start = rng.randint(0, max(0, len(text) - k))
            text = text[start : start + k]
        else:
            text, fonts, _ = _pick_text_and_fonts(rng, style=style)
        if style == "long_line":
            text = (text + " " + rng.choice(EN_SENTENCES))[:110]
        elif style not in ("single_cjk", "rotated_180") and rng.random() < 0.25:
            words = text.split(" ")
            if len(words) > 2:
                text = " ".join(words[: rng.randint(1, min(4, len(words)))])
            else:
                text = text[: rng.randint(4, max(6, len(text) // 2))]

        font = _load_font(fonts, sz, rng)
        tmp = Image.new("RGB", (16, 16))
        d0 = ImageDraw.Draw(tmp)
        bbox = d0.textbbox((0, 0), text, font=font)
        tw = max(12, int((bbox[2] - bbox[0]) * (1.25 if style == "mixed_size" else 1.05)))
        th = max(10, int((bbox[3] - bbox[1]) * (1.55 if style == "mixed_size" else 1.15)))
        pad_x = rng.randint(4, max(8, sz // 2))
        pad_y = rng.randint(3, max(6, sz // 3))
        cw = tw + 2 * pad_x
        ch = th + 2 * pad_y

        img = _make_bg(cw, ch, bg, bg_kind, rng)
        draw = ImageDraw.Draw(img)
        eff_style = "normal" if style in ("tilted", "long_line", "single_cjk", "rotated_180") else style
        _draw_styled_line(draw, pad_x - min(0, bbox[0]), pad_y - min(0, bbox[1]), text, font, fg, bg, eff_style, rng, fonts, sz)

        if style == "tilted":
            angle = rng.choice([-8, -5, -2, 2, 5, 8])
            img = img.rotate(angle, resample=Image.BICUBIC, fillcolor=bg, expand=True)
            cw, ch = img.size
        elif style == "rotated_180":
            img = img.rotate(180, resample=Image.BICUBIC, fillcolor=bg)
            cw, ch = img.size

        rgb = np.array(img, dtype=np.uint8)
        if fixed_w is not None:
            scaled_w = min(fixed_w, max(8, int(math.ceil(48.0 * cw / ch))))
            padded_w = fixed_w
        else:
            scaled_w = min(1200, max(8, int(math.ceil(48.0 * cw / ch))))
            padded_w = max(scaled_w, 320)
        tensors.append(rgb_to_blood_tensor(rgb, scaled_w, 48, padded_w))

    if count > base_count:
        term_rng = random.Random(seed + 77)
        themes = [
            ((30, 30, 30), (212, 212, 212)),
            ((12, 12, 12), (200, 200, 200)),
            ((30, 30, 30), (156, 220, 254)),
            ((40, 42, 54), (248, 248, 242)),
            ((0, 43, 54), (131, 148, 150)),
            ((255, 255, 255), (30, 30, 30)),
            ((253, 246, 227), (88, 110, 117)),
            ((248, 248, 248), (36, 41, 47)),
        ]
        for i in range(count - base_count):
            text = TERMINAL_CALIB_SENTENCES[i % len(TERMINAL_CALIB_SENTENCES)]
            fname, var = MONO_CALIB_FONTS[i % len(MONO_CALIB_FONTS)]
            sz = term_rng.choice([10, 11, 12, 13, 14, 15, 16, 18, 22, 26])
            bg, fg = themes[i % len(themes)]
            p = FONTS_DIR / fname
            if p.exists():
                font = ImageFont.truetype(str(p), sz)
                if var is not None:
                    try:
                        font.set_variation_by_name(var)
                    except OSError:
                        pass
            else:
                font = _load_font(CODE_FONTS, sz, term_rng)
            tmp = ImageDraw.Draw(Image.new("RGB", (16, 16)))
            bbox = tmp.textbbox((0, 0), text, font=font)
            tw, th = max(12, bbox[2] - bbox[0]), max(8, bbox[3] - bbox[1])
            px = term_rng.randint(3, max(6, sz // 2))
            py = term_rng.randint(2, max(5, sz // 3))
            cw, ch = tw + 2 * px, th + 2 * py
            img = Image.new("RGB", (cw, ch), bg)
            draw = ImageDraw.Draw(img)
            draw.text((px - min(0, bbox[0]), py - min(0, bbox[1])), text, fill=fg, font=font)
            rgb = np.array(img, dtype=np.uint8)
            if fixed_w is not None:
                scaled_w = min(fixed_w, max(8, int(math.ceil(48.0 * cw / ch))))
                padded_w = fixed_w
            else:
                scaled_w = min(1200, max(8, int(math.ceil(48.0 * cw / ch))))
                padded_w = max(scaled_w, 320)
            tensors.append(rgb_to_blood_tensor(rgb, scaled_w, 48, padded_w))
    return tensors


if __name__ == "__main__":
    det = generate_det_tensors(28)
    rec = generate_rec_tensors(28)
    print(f"det samples: {len(det)}, shapes={[t.shape for t in det[:4]]}")
    print(f"rec samples: {len(rec)}, shapes={[t.shape for t in rec[:4]]}")

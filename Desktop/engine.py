"""Shared portable project format, Rust ABI and silent motion compositor."""

from __future__ import annotations

import ctypes as ffi
import json
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
from uuid import uuid4

from PIL import Image, ImageDraw, ImageFont, features

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "Sources" / "ArgonStudio" / "Resources"
RATIOS = ("16:9", "9:16", "1:1", "4:5")
RATES = (24, 25, 30, 50, 60)
SCENES = (
    "Ringed orbit",
    "Kinetic balance",
    "Tidal field",
    "Radial identity",
    "Bar chart",
    "Line chart",
    "Playback bar",
    "Name plate",
    "Countdown",
    "Floating dust",
)
PALETTES = [
    "090B15262E55259ACEF89C53FFE9C5",
    "0C121B2A464F2CAA9CEF9B52F7F2DE",
    "0D0E24402C706169DE71EFD7F6CBE1",
    "EDE8DDBDAD97294E48D15939171D25",
    "090B0F303338747885E4E6EBFFFFFF",
]
GRADES = {
    "Original": "",
    "Solar dusk": "colorbalance=rs=0.10:gs=0.02:bs=-0.09,eq=saturation=1.12",
    "Glacial blue": "colorbalance=rs=-0.08:bs=0.12",
    "Lunar silver": "hue=s=0",
    "Archive 70": "eq=saturation=0.76:contrast=0.9,colorbalance=rm=0.09:bm=-0.06",
    "Borealis": "colorbalance=gm=0.05:bm=0.08",
    "Stellar bloom": "eq=brightness=0.06:saturation=1.2",
    "Amber glass": "colorbalance=rm=0.08:bm=-0.08",
}
MOVES = ("Still", "Push in", "Pull out", "Pan left", "Pan right")
TRANSITIONS = ("Cut", "Fade", "White flash")
FOLEY = (
    "Air sweep",
    "Soft tap",
    "Low impact",
    "Camera shutter",
    "Paper slide",
    "Rain",
    "Wind",
    "Distant rumble",
    "Room tone",
    "Water drop",
    "Key press",
    "Soft brush",
)


def uid():
    return str(uuid4()).upper()


def blank():
    return {
        "name": "Untitled",
        "media": [],
        "clips": [],
        "sounds": [],
        "layers": [],
        "cues": [],
        "duck": True,
        "hardware": False,
        "calendar": "",
        "palette": "",
        "people": "",
        "mood": "",
        "audience": "",
        "destination": "",
        "instructions": "",
        "ratio": "9:16",
        "font": "System",
        "subtitleSize": 1.0,
        "position": 0.71,
        "burn": True,
        "backdrop": True,
        "fit": False,
        "brand": "",
        "brief": "",
        "post": "",
        "favorites": [],
        "metrics": [],
        "rate": 30,
        "allowed": [],
        "budget": 25,
        "charges": {},
    }


def visual(path, kind, length, audio=False):
    return {
        "id": uid(),
        "path": str(path),
        "kind": kind,
        "length": length,
        "audio": audio,
    }


def shot(asset, caption="", length=3):
    return {
        "id": uid(),
        "asset": asset,
        "start": 0,
        "seconds": min(length, asset["length"]),
        "caption": caption,
        "grade": "Original",
        "motion": "Still",
        "transition": "Cut",
        "speed": 1,
        "gain": 1,
    }


def demo():
    p = blank()
    p.update(name="Beyond Earth", ratio="16:9", rate=24)
    for n, line in zip(
        [3, 0, 6, 2, 1, 4],
        [
            "Close your eyes.",
            "On the last flight from Earth,",
            "what waits beyond the dark?",
            "A world carved out of ice?",
            "Or a sky we recognize?",
            "Our journey has just begun.",
        ],
    ):
        asset = visual("sample:" + str(n), "image", 5)
        p["media"].append(asset)
        p["clips"].append(shot(asset, line))
    return p


class Core:
    def __init__(self):
        lib = {"win32": "argon_core.dll", "darwin": "libargon_core.dylib"}.get(
            sys.platform, "libargon_core.so"
        )
        self.dll = ffi.CDLL(str(ROOT / "target" / "release" / lib))
        if self.dll.argon_core_abi() != 3:
            raise ValueError("Rebuild the media engine")
        sz = ffi.c_size_t
        d = ffi.c_double
        ptr = ffi.POINTER
        self.dll.argon_screen_layout.argtypes = [sz, sz, d, d, d, ptr(d), sz]
        self.dll.argon_offsets.argtypes = [ptr(d), sz, ptr(d)]
        self.dll.argon_paint.argtypes = [
            sz,
            sz,
            d,
            ffi.c_uint32,
            ptr(ffi.c_ubyte),
            ptr(d),
            sz,
            ptr(ffi.c_ubyte),
            sz,
        ]
        self.dll.argon_audio_analyze.argtypes = [
            ptr(ffi.c_int16),
            sz,
            ptr(d),
            sz,
            ptr(d),
            sz,
            ptr(sz),
            ptr(sz),
            ptr(d),
        ]
        self.dll.argon_foley.argtypes = [
            ffi.c_uint32,
            ffi.c_uint32,
            ptr(ffi.c_int16),
            sz,
        ]
        self.dll.argon_snap.argtypes = [ptr(d), ptr(d), sz, ptr(d), sz, d, ptr(d)]

    def stage(self, w, h, clip):
        d = clip["detail"]
        aspect = num(clip["asset"].get("displayAspect", 16 / 9), 0.001, 1000)
        if clip.get("adjustment", {}).get("quarterTurns", 0) in [1, 3]:
            aspect = 1 / aspect
        out = (ffi.c_double * 10)()
        if self.dll.argon_screen_layout(
            w, h, aspect, num(d["x"], 0, 1), num(d["y"], 0, 1), out, 10
        ):
            raise ValueError(
                "Invalid screen geometry. Check the source and focus point."
            )
        return tuple(map(int, out[:4])), tuple(map(int, out[4:8])), tuple(out[8:])

    def boundaries(self, clips):
        if not clips:
            return [0.0]
        n = len(clips)
        data = (ffi.c_double * n)(*(clip["seconds"] for clip in clips))
        out = (ffi.c_double * (n + 1))()
        if self.dll.argon_offsets(data, n, out):
            raise ValueError("Invalid shot timing")
        return list(out)

    def paint(
        self, w, h, t, style, palette=1, values=(12.0, 36.0, 25.0, 54.0, 48.0, 76.0)
    ):
        if not (
            2 <= w <= 8192
            and 2 <= h <= 8192
            and 0 <= style < len(SCENES)
            and 0 <= palette < len(PALETTES)
            and 0 < len(values) <= 1024
        ):
            raise ValueError("Invalid scene")
        image = (ffi.c_ubyte * (w * h * 4))()
        colors = (ffi.c_ubyte * 15).from_buffer_copy(bytes.fromhex(PALETTES[palette]))
        vals = (ffi.c_double * len(values))(*values)
        if self.dll.argon_paint(
            w, h, t, style, colors, vals, len(values), image, len(image)
        ):
            raise ValueError("Cannot draw frame")
        return bytes(image)

    def effect(self, folder, index, seconds):
        import wave

        n = round(48000 * num(seconds, 0.12, 30))
        samples = (ffi.c_int16 * n)()
        if index not in range(len(FOLEY)) or self.dll.argon_foley(
            index, 1253, samples, n
        ):
            raise ValueError("Invalid effect")
        file = folder / (uid() + ".wav")
        with wave.open(str(file), "wb") as w:
            w.setparams((1, 2, 48000, 0, "NONE", "not compressed"))
            w.writeframes(bytes(samples))
        return probe(file)

    def analyze(self, path):
        data = run(
            "ffmpeg",
            [
                "-v",
                "error",
                *args_for(path),
                "-t",
                "1800",
                "-vn",
                "-ac",
                "1",
                "-ar",
                "8000",
                "-f",
                "s16le",
                "-",
            ],
        )
        samples = (ffi.c_int16 * (len(data) // 2)).from_buffer_copy(data)
        peaks = (ffi.c_double * 1200)()
        markers = (ffi.c_double * (len(data) // 3840 + 8))()
        used = ffi.c_size_t()
        count = ffi.c_size_t()
        bpm = ffi.c_double()
        if self.dll.argon_audio_analyze(
            samples,
            len(samples),
            peaks,
            len(peaks),
            markers,
            len(markers),
            ffi.byref(used),
            ffi.byref(count),
            ffi.byref(bpm),
        ):
            raise ValueError("Cannot detect audio onsets")
        return peaks[: used.value], markers[: count.value], bpm.value

    def snap(self, clips, beats):
        if not clips or not beats:
            raise ValueError("Analyze an audio track first")
        n = len(clips)
        buffers = ffi.c_double * n
        lengths = buffers(*(s["seconds"] for s in clips))
        limits = buffers(
            *(
                86399
                if s["asset"]["kind"] == "image"
                else (s["asset"]["length"] - s["start"]) / s["speed"]
                for s in clips
            )
        )
        out = buffers()
        if self.dll.argon_snap(
            lengths,
            limits,
            n,
            (ffi.c_double * len(beats))(*beats),
            len(beats),
            0.35,
            out,
        ):
            raise ValueError("Cannot align clips")
        return list(out)


def size(ratio, edge):
    if ratio not in RATIOS or edge not in (180, 270, 360, 540, 720, 1080, 2160):
        raise ValueError("Unsupported dimensions")
    a, b = map(int, ratio.split(":"))
    return edge * a // min(a, b) // 2 * 2, edge * b // min(a, b) // 2 * 2


def executable(name):
    path = shutil.which(name)
    if not path:
        raise ValueError(f"Install {name} and put it on PATH")
    # A package-manager shim can keep a raw frame pipe open even after the
    # Python writer closes it. Resolve the paired binaries from this install.
    if sys.platform == "win32" and name in {"ffmpeg", "ffprobe"}:
        base = Path(path).resolve().parent
        if base.name.lower() == "bin" and base.parent.name.lower() == "chocolatey":
            real = base.parent / "lib" / "ffmpeg" / "tools"
            if real.is_dir():
                for binary in sorted(real.rglob(name + ".exe")):
                    if binary.is_file() and binary.resolve().is_relative_to(
                        real.resolve()
                    ):
                        return str(binary)
    return path


def flags():
    return getattr(subprocess, "CREATE_NO_WINDOW", 0)


def run(tool, args, timeout=1800):
    p = subprocess.run(
        [executable(tool), *args],
        check=False,
        capture_output=True,
        stdin=subprocess.DEVNULL,
        creationflags=flags(),
        timeout=timeout,
    )
    if p.returncode:
        raise ValueError(p.stderr[-1200:].decode(errors="replace") or tool + " failed")
    return p.stdout


def probe(path):
    streams = json.loads(
        run(
            "ffprobe",
            [
                "-v",
                "error",
                "-protocol_whitelist",
                "file,pipe",
                "-show_streams",
                "-show_format",
                "-of",
                "json",
                str(path),
            ],
            30,
        )
    )
    video = any(
        i["codec_type"] == "video" and not i.get("disposition", {}).get("attached_pic")
        for i in streams["streams"]
    )
    audio = any(i["codec_type"] == "audio" for i in streams["streams"])
    still = video and path.suffix.lower() in (
        ".jpg",
        ".jpeg",
        ".tiff",
        ".webp",
        ".png",
        ".bmp",
        ".avif",
    )
    seconds = float(streams["format"].get("duration", 0)) if not still else 5
    if not (video or audio) or not 0.04 <= seconds < 86400:
        raise ValueError("Review media format and duration")
    result = visual(
        path.resolve(),
        "image" if still else "video" if video else "audio",
        seconds,
        audio,
    )
    if video:
        track = next(
            i
            for i in streams["streams"]
            if i["codec_type"] == "video"
            and not i.get("disposition", {}).get("attached_pic")
        )
        w, h = track.get("width", 0), track.get("height", 0)
        if w and h:
            aspect = w / h
            dar = track.get("display_aspect_ratio", "")
            if re.fullmatch(r"[1-9][0-9]*:[1-9][0-9]*", dar):
                width, height = map(int, dar.split(":"))
                aspect = width / height
            if any(
                int(z.get("rotation", 0)) % 180 for z in track.get("side_data_list", [])
            ):
                aspect = 1 / aspect
            result["displayAspect"] = num(aspect, 0.001, 1000)
    return result


def source(path):
    if re.fullmatch(r"sample:[0-6]", path):
        return RES / (path[-1] + ".png")
    if re.fullmatch(r"plate:[a-z0-9-]+", path):
        return RES / "Stills" / (path[6:] + ".jpg")
    if re.fullmatch(r"preview:[a-zA-Z0-9_-]+", path):
        return RES / "Previews" / (path[8:] + ".mp4")
    if not Path(path).is_absolute():
        raise ValueError("Unresolved media path")
    return Path(path)


def assets(p):
    yield from p["media"]
    for key in ["clips", "sounds", "layers"]:
        for item in p[key]:
            if item.get("asset"):
                yield item["asset"]


def validate(p):
    if p["ratio"] not in RATIOS or p.get("rate", 24) not in RATES:
        raise ValueError("Check format")
    if len(p["cues"]) > 10000 or len(p["clips"]) > 10000:
        raise ValueError("Project exceeds 10,000 cues or clips")
    num(p["subtitleSize"], 0.5, 2)
    num(p["position"], 0, 1)
    for a in assets(p):
        if a["kind"] not in ("audio", "video", "image"):
            raise ValueError("Invalid asset type")
        num(a["length"], 0.001)
    if len({c["id"] for c in p["clips"]}) != len(p["clips"]):
        raise ValueError("Each shot needs a different ID.")
    for c in p["clips"]:
        if d := c.get("detail"):
            num(d["x"], 0, 1)
            num(d["y"], 0, 1)
            num(d["magnification"], 1, 8)
            if (
                not re.fullmatch(r"[0-9A-Fa-f]{6}", d["accent"])
                or len(d["heading"]) > 160
                or len(d["brand"]) > 90
            ):
                raise ValueError(
                    "Use a brief heading, a short brand and a six-digit color."
                )
        secs = num(c["seconds"], 1e-6)
        speed = num(c["speed"], 0.5, 3)
        start = num(c["start"])
        num(c["gain"], 0, 3)
        if c["asset"]["kind"] == "audio":
            raise ValueError("Cannot use an audio clip as footage.")
        final = num(c.get("endSpeed", speed), 0.5, 3)
        if (
            c["asset"]["kind"] != "image"
            and secs > (c["asset"]["length"] - start) / ((speed + final) * 0.5) + 0.05
        ):
            raise ValueError("Adjust in point or duration to fit the footage.")
    for a in p["sounds"]:
        num(a["gain"], 0, 3)
        num(a["trim"])
        num(a["offset"])
        num(a["bpm"], 0, 1000)
        num(a.get("playFor", 1), 0.01, 86400)
        if not all(0 <= v <= 1 for v in a["peaks"]):
            raise ValueError("Invalid waveform")
    for c in p["cues"]:
        if not 0 <= c["start"] < c["end"] < 86400:
            raise ValueError("Check caption timing")
    if sum(s["seconds"] for s in p["clips"]) >= 86400:
        raise ValueError("The project must be shorter than a day.")


def project(path):
    if path.stat().st_size > 160_000_000:
        raise ValueError("Project exceeds 160 MB")
    p = json.loads(path.read_text(encoding="utf-8"))
    if p["ratio"] not in RATIOS or p.get("rate", 24) not in RATES:
        raise ValueError("Check format")
    root = path.parent.resolve() / "Media"
    validate(p)
    for asset in assets(p):
        value = asset["path"]
        if re.fullmatch(r"Media/[a-zA-Z0-9_-]+\.[a-zA-Z0-9]+", value):
            target = (path.parent / value).resolve()
            if target.parent != root or not target.is_file():
                raise ValueError("Invalid linked asset")
            asset["path"] = str(target)
        elif not re.fullmatch(
            r"(sample:[0-6]|plate:[a-z0-9-]+|preview:[a-zA-Z0-9_-]+)", value
        ):
            raise ValueError(
                "Open a portable folder saved with Argon Studio. Absolute media links are disabled."
            )
    p["allowed"] = []
    return p


def save_portable(project, folder):
    # Duplicate repeated references before rewriting each media location.
    p = json.loads(json.dumps(project, allow_nan=False))
    validate(p)
    p["allowed"] = []
    media = folder / "Media"
    media.mkdir(parents=True, exist_ok=False)
    names = {}
    for asset in assets(p):
        ref = asset["path"]
        if ref.startswith("sample:"):
            continue
        if ref not in names:
            original = source(ref)
            if not original.is_file() or not re.fullmatch(
                r"\.[a-zA-Z0-9]+", original.suffix
            ):
                raise ValueError("Choose a media file with a recognized extension")
            dst = media / (uid() + original.suffix.lower())
            shutil.copyfile(original, dst)
            names[ref] = "Media/" + dst.name
        asset["path"] = names[ref]
    output = folder / "Project.argon"
    output.write_text(
        json.dumps(p, indent=2, ensure_ascii=False, allow_nan=False) + "\n",
        encoding="utf-8",
    )
    return output


def animate(
    core, folder, style, seconds, ratio, fps, edge=720, palette=1, notify=lambda _: None
):
    if fps not in RATES or not 0.25 <= seconds <= 600:
        raise ValueError("Check fps or duration")
    w, h = size(ratio, edge)
    frames = round(fps * seconds)
    folder.mkdir(exist_ok=True, parents=True)
    overlay = style >= 4
    target = folder / (uid() + (".mov" if overlay else ".mp4"))
    codec = (
        ["-c:v", "qtrle", "-pix_fmt", "argb"]
        if overlay
        else ["-c:v", "libx264", "-crf", "16", "-pix_fmt", "yuv420p"]
    )
    values = [12.0, 36.0, 25.0, 54.0, 48.0, 76.0]
    cmd = [
        executable("ffmpeg"),
        "-v",
        "error",
        "-nostdin",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgba",
        "-s",
        f"{w}x{h}",
        "-r",
        str(fps),
        "-i",
        "-",
        "-frames:v",
        str(frames),
        "-an",
        *codec,
        str(target),
    ]
    with subprocess.Popen(cmd, stdin=subprocess.PIPE, creationflags=flags()) as proc:
        try:
            for i in range(frames):
                proc.stdin.write(core.paint(w, h, i / frames, style, palette, values))
                if i % fps == 0:
                    notify(f"Drawing frame {i + 1} of {frames}")
            proc.stdin.close()
            if proc.wait(timeout=90):
                raise ValueError("Could not encode motion scene")
        finally:
            if proc.poll() is None:
                proc.kill()
    result = probe(target)
    result["animation"] = {
        "style": style,
        "palette": palette,
        "seconds": seconds,
        "values": values,
    }
    return result


def bold_font():
    fonts = [
        Path(os.environ.get("WINDIR", r"C:\Windows")) / "Fonts" / "arialbd.ttf",
        Path("/System/Library/Fonts/Supplemental/Arial Bold.ttf"),
        Path("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"),
    ]
    chosen = next((f for f in fonts if f.is_file()), None)
    if not chosen:
        raise ValueError("Install Arial Bold or DejaVu Sans Bold for captions")

    return chosen


def shape(text):
    if re.search("[\u0590-\u08ff]", text) and not features.check("raqm"):
        import arabic_reshaper
        from bidi.algorithm import get_display

        return get_display(arabic_reshaper.reshape(text))
    return text


def subtitle_image(p, caption, w, h, file):
    img = Image.new("RGBA", (w, h))
    if not caption.strip():
        img.save(file, format="PNG")
        return
    chosen = bold_font()
    draw = ImageDraw.Draw(img)
    px = max(11, min(300, int(min(w, h) * 0.058 * float(p.get("subtitleSize", 1)))))
    width = w * min(0.94, max(0.3, float(p.get("subtitleWidth", 0.82))))
    while True:
        font = ImageFont.truetype(str(chosen), px)
        lines = []
        for para in caption.splitlines():
            line = ""
            for word in para.split():
                nxt = (line + " " + word).strip()
                if line and font.getlength(shape(nxt)) > width:
                    lines.append(shape(line))
                    line = word
                else:
                    line = nxt
            if line:
                lines.append(shape(line))
        if px <= 10 or (
            len(lines) * px * 1.3 <= h * 0.42
            and all(font.getlength(l) <= width for l in lines)
        ):
            break
        px -= 1
    text = "\n".join(lines)
    x = max(width / 2, min(w - width / 2, w * float(p.get("subtitleX", 0.5))))
    y = h * min(0.91, max(0.09, float(p.get("position", 0.72))))
    opts = {
        "font": font,
        "anchor": "mm",
        "align": "center",
        "spacing": round(px * 0.28),
    }
    a, b, c, d = draw.multiline_textbbox((x, y), text, **opts)
    y += max(0, 6 - b) - max(0, d - h + 6)
    if p.get("backdrop", True):
        a, b, c, d = draw.multiline_textbbox((x, y), text, **opts)
        pad = max(4, px // 4)
        draw.rounded_rectangle(
            (a - pad, b - pad, c + pad, d + pad), radius=pad, fill=(6, 9, 11, 210)
        )
    draw.multiline_text(
        (x, y),
        text,
        fill="white",
        stroke_width=max(1, px // 32),
        stroke_fill="#111318",
        **opts,
    )
    img.save(file, format="PNG")


def timecode(t):
    ms = round(1000 * t)
    return f"{ms // 3600000:02d}:{ms // 60000 % 60:02d}:{ms // 1000 % 60:02d},{ms % 1000:03d}"


def srt(cues):
    return "".join(
        f"{i}\n{timecode(c['start'])} --> {timecode(c['end'])}\n{c['text']}\n\n"
        for i, c in enumerate(cues, 1)
    )


def screen_plate(core, c, w, h, i, count, path):
    screen, inset, pointer = core.stage(w, h, c)
    sx, _, sw, _ = screen
    dx, dy, dw, _ = inset
    detail = c["detail"]
    accent = detail["accent"]
    if not re.fullmatch(r"[A-Fa-f0-9]{6}", accent):
        raise ValueError("Check the screen accent.")
    rgb = bytes.fromhex(accent)
    base = (12, 16, 21)
    top = tuple(round(b * 0.84 + x * 0.16) for b, x in zip(base, rgb))
    plate = Image.linear_gradient("L").resize((w, h))
    plate = plate.convert("P")
    plate.putpalette(
        [round(a + (b - a) * n / 255) for n in range(256) for a, b in zip(top, base)]
    )
    plate = plate.convert("RGB")
    pen = ImageDraw.Draw(plate)
    unit = min(w, h)
    pad = max(2, round(unit * 0.01))
    for n, (x, y, a, b) in enumerate((screen, inset)):
        pen.rounded_rectangle(
            (x - pad, y - pad, x + a + pad, y + b + pad),
            radius=pad,
            fill=base,
            outline=tuple(rgb) if n else (80, 88, 94),
            width=max(1, unit // 440),
        )

    def label(s, x, y, a, b, px, tone):
        if not isinstance(s, str) or len(s) > 180:
            raise ValueError("Use shorter screen labels.")
        px = max(6, round(px))
        while True:
            font = ImageFont.truetype(str(bold_font()), px)
            lines = []
            for word in s.split():
                if lines and font.getlength(shape(lines[-1] + " " + word)) <= a:
                    lines[-1] += " " + word
                else:
                    lines.append(word)
            if px <= 6 or (
                len(lines) * px * 1.2 <= b
                and all(font.getlength(shape(l)) <= a for l in lines)
            ):
                break
            px -= 1
        for j, line in enumerate(lines[: max(1, int(b / (1.2 * px)))]):
            pen.text(
                (round(x), round(y + px * j * 1.2)),
                shape(line),
                fill=tone,
                font=font,
                anchor="lt",
            )

    wide = w > h
    tall = h / w > 1.5
    left = w * 0.054 if wide else sx
    upper = h * (0.08 if wide else 0.12 if tall else 0.05)
    extent = w * 0.891 if wide else sw
    label(
        detail.get("brand") or "Feature walkthrough",
        left,
        upper,
        extent * 0.77,
        unit * 0.049,
        unit * 0.026,
        tuple(rgb),
    )
    label(
        f"{i + 1:02}  /  {count:02}",
        left + extent * 0.82,
        upper,
        extent * 0.2,
        unit * 0.049,
        unit * 0.022,
        (220, 227, 231),
    )
    if wide:
        label(
            detail["heading"], left, h * 0.18, w * 0.30, h * 0.23, unit * 0.074, "white"
        )
    else:
        label(
            detail["heading"],
            left,
            h * (0.159 if tall else 0.096),
            extent,
            h * (0.069 if tall else 0.112),
            unit * (0.072 if tall else 0.055),
            "white",
        )
    zoom = num(detail["magnification"], 1, 8)
    label(
        f"DETAIL   /   {zoom:.1f}×",
        dx,
        dy - unit * (0.077 if tall else 0.048),
        dw,
        unit * 0.04,
        unit * 0.021,
        tuple(rgb),
    )
    plate.save(path, "PNG")
    return pointer


def upright(c):
    style = c.get("adjustment") or {}
    turns = style.get("quarterTurns", 0)
    if not isinstance(turns, int) or turns not in range(4):
        raise ValueError("Check rotation.")
    return ("", "transpose=clock,", "hflip,vflip,", "transpose=cclock,")[turns] + (
        "hflip," if style.get("mirrored") else ""
    )


def screen_graph(core, c, w, h, n, fps, i, k, plate):
    screen, inset, _ = core.stage(w, h, c)
    sx, sy, sw, sh = screen
    dx, dy, dw, dh = inset
    d = c["detail"]
    mag = num(d["magnification"], 1, 8)
    a = f"min(iw,ih*{dw / dh:.9f})/{mag}"
    b = f"min(ih,iw/{dw / dh:.9f})/{mag}"
    x = f"max(0,min(iw-({a}),iw*{num(d['x'], 0, 1)}-({a})/2))"
    y = f"max(0,min(ih-({b}),ih*{num(d['y'], 0, 1)}-({b})/2))"
    border = ""
    if d["outline"]:
        border = f"drawbox=x='{x}':y='{y}':w='{a}':h='{b}':t='max(2,min(iw,ih)*0.005)':color=0x{d['accent']},"
    speed = num(c["speed"], 0.5, 3)
    base = f"[{k}:v:0]{upright(c)}setpts=(PTS-STARTPTS)/{speed},fps={fps},format=yuv444p,split=2[full{i}][focus{i}];"
    return base + (
        f"[full{i}]{border}scale={sw}:{sh}:force_original_aspect_ratio=decrease:flags=lanczos,pad={sw}:{sh}:(ow-iw)/2:(oh-ih)/2:0x0c1015,setsar=1[panel{i}];"
        f"[focus{i}]crop=w='{a}':h='{b}':x='{x}':y='{y}':exact=1,scale={dw}:{dh}:flags=lanczos,setsar=1[detail{i}];"
        f"[{plate}:v:0][panel{i}]overlay=x={sx}:y={sy}:shortest=1[desk{i}];"
        f"[desk{i}][detail{i}]overlay=x={dx}:y={dy}:shortest=1,setsar=1"
        + finish_shot(c, n, fps)
        + f"[v{i}]"
    )


def shot_filter(c, w, h, n, fps, fit):
    scale = f"scale={w}:{h}:force_original_aspect_ratio="
    result = (
        scale + "decrease,pad=" + f"{w}:{h}:(ow-iw)/2:(oh-ih)/2"
        if fit
        else scale + "increase,crop=" + f"{w}:{h}"
    )
    rate = float(c["speed"])
    if not 0.5 <= rate <= 3:
        raise ValueError("Invalid speed")
    result = f"setpts=(PTS-STARTPTS)/{rate},fps={fps}," + result + ",setsar=1"
    move = c["motion"]
    t = f"min(1,on/{max(1, n - 1)})"
    if move in MOVES[1:]:
        zoom = {"Push in": f"1+0.12*{t}", "Pull out": f"1.12-0.12*{t}"}.get(
            move, "1.12"
        )
        x = "(iw-iw/zoom)*" + (
            {"Pan left": t, "Pan right": f"(1-{t})"}.get(move, "0.5")
        )
        result += (
            f",zoompan=z='{zoom}':x='{x}':y='(ih-ih/zoom)/2':d=1:s={w}x{h}:fps={fps}"
        )
    return upright(c) + result + finish_shot(c, n, fps)


def finish_shot(c, n, fps):
    result = ""
    if grade := GRADES.get(c["grade"]):
        result += "," + grade
    if c["transition"] in TRANSITIONS[1:]:
        color = "white" if c["transition"] == "White flash" else "black"
        result += f",fade=t=in:st=0:d={min(0.24, n / fps * 0.3)}:color={color}"
    return (
        result
        + f",tpad=stop_mode=clone:stop_duration=1,trim=end_frame={n},setpts=N/({fps}*TB),format=yuv420p"
    )


def num(v, low=0, high=86400):
    value = float(v)
    if not math.isfinite(value) or not low <= value <= high:
        raise ValueError("Unsafe numeric media setting")
    return value


def args_for(path):
    return ["-protocol_whitelist", "file,pipe", "-i", str(path)]


def export(core, p, dest, edge=720, notify=lambda _: None):
    validate(p)
    clips = p["clips"]
    if not clips:
        raise ValueError("Add a shot first")
    fps = p.get("rate", 24)
    if fps not in RATES:
        raise ValueError("Invalid frame rate")
    w, h = size(p["ratio"], edge)
    positions = core.boundaries(clips)
    if not 0.05 <= positions[-1] < 86400:
        raise ValueError("Invalid duration")
    cues = sorted(p["cues"], key=lambda c: c["start"]) or [
        {"start": positions[i], "end": positions[i + 1], "text": c["caption"]}
        for i, c in enumerate(clips)
        if c["caption"]
    ]
    durations = [round(x * fps) for x in positions]
    duration = durations[-1] / fps
    with tempfile.TemporaryDirectory(prefix="argon-") as tmp:
        scratch = Path(tmp)
        inputs = []
        graph = []
        audio = []
        audio_graph = []
        audio_inputs = []
        log = []
        index = 0

        def read(asset, start, length, loop=False):
            nonlocal index
            if loop and asset["kind"] == "image":
                inputs.extend(["-loop", "1", "-framerate", str(fps)])
            inputs.extend(
                [
                    "-ss",
                    str(num(start)),
                    "-t",
                    str(num(length, 0, 260000)),
                    *args_for(source(asset["path"])),
                ]
            )
            index += 1
            return index - 1

        # Decode each audio stream into its own finite mix. Keeping audio out
        # of the picture filter graph avoids scheduler stalls on Windows.
        def mix(asset, start, length, gain, offset, rate=1, fx=""):
            k = len(audio)
            audio_inputs.extend(
                [
                    "-ss",
                    str(num(start)),
                    "-t",
                    str(num(length, 0, 260000)),
                    *args_for(source(asset["path"])),
                ]
            )
            if not 0.5 <= rate <= 3:
                raise ValueError("Invalid playback speed")
            tempo = f"atempo={rate}" if rate <= 2 else f"atempo=2,atempo={rate / 2}"
            audio_graph.append(
                f"[{k}:a:0]aresample=48000,asetpts=PTS-STARTPTS,{tempo},{fx}volume={num(gain, 0, 3)},adelay={round(num(offset) * 1000)}:all=1[a{k}]"
            )
            audio.append(f"[a{k}]")

        targets = {}
        for i, c in enumerate(clips):
            a = c["asset"]
            n = durations[i + 1] - durations[i]
            if n < 1:
                raise ValueError("Every shot needs at least one frame")
            notify(f"Preparing shot {i + 1} of {len(clips)}")
            rate = num(c["speed"], 0.5, 3)
            k = read(a, c["start"], (n / fps + 0.05) * rate, True)
            if c.get("detail"):
                background = scratch / f"stage-{i}.png"
                targets[c["id"]] = screen_plate(
                    core, c, w, h, i, len(clips), background
                )
                plate = read(
                    visual(background, "image", n / fps), 0, n / fps + 0.05, True
                )
                graph.append(screen_graph(core, c, w, h, n, fps, i, k, plate))
            else:
                graph.append(
                    f"[{k}:v:0]" + shot_filter(c, w, h, n, fps, p["fit"]) + f"[v{i}]"
                )
            if a["audio"] and c["gain"] > 0:
                mix(a, c["start"], n / fps * rate, c["gain"], durations[i] / fps, rate)
        graph.append(
            "".join(f"[v{i}]" for i in range(len(clips)))
            + f"concat=n={len(clips)}:v=1:a=0[base]"
        )
        last = "base"
        for layer in p["layers"]:
            if not layer["visible"] or layer["start"] >= duration:
                continue
            start = num(layer["start"])
            length = num(layer["duration"], 0.001)
            asset = layer.get("asset")
            marker = layer.get("marker")
            if marker and marker["shot"] not in targets:
                continue
            if asset:
                k = read(asset, 0, length, True)
                base_width = min(w, h) if marker else w
                if layer.get("artwork"):
                    base_width = int(
                        min(w, h)
                        * min(1, num(asset.get("displayAspect", 1), 0.001, 1000))
                    )
                width = max(2, int(num(layer["size"], 0.01, 1) * base_width / 2) * 2)
            else:
                file = scratch / f"label{index}.png"
                subtitle_image(
                    {
                        **p,
                        "position": 0.5,
                        "subtitleSize": num(layer["size"], 0.01, 1) * 4,
                    },
                    layer.get("text", ""),
                    w,
                    h,
                    file,
                )
                k = read(visual(file, "image", length), 0, length, True)
                width = w
            x = num(layer["x"], 0, 1)
            y = num(layer["y"], 0, 1)
            dx = num(layer["endX"], 0, 1) - x
            dy = num(layer["endY"], 0, 1) - y
            alpha = num(layer["opacity"], 0, 1)
            graph.append(
                f"[{k}:v:0]scale={width}:-2,format=rgba,colorchannelmixer=aa={alpha},setpts=PTS-STARTPTS+{start}/TB[fg{k}]"
            )
            px = f"W*({x}+{dx}*(t-{start})/{length})-w/2"
            py = f"H*({y}+{dy}*(t-{start})/{length})-h/2"
            if marker:
                tx, ty = targets[marker["shot"]]
                px += f"+W*({tx - 0.5})-w*({num(marker['point']['x'], 0, 1) - 0.5})"
                py += f"+H*({ty - 0.5})-h*({num(marker['point']['y'], 0, 1) - 0.5})"
            graph.append(
                f"[{last}][fg{k}]overlay=x='{px}':y='{py}':enable='gte(t,{start})*lt(t,{start + length})':eof_action=pass:repeatlast=0[layer{k}]"
            )
            last = f"layer{k}"
        if p["burn"] and cues:
            subtitle_image(p, "", w, h, scratch / "blank.png")
            concat = ["ffconcat version 1.0"]
            cursor = 0

            def add_file(name, frames):
                if frames > 0:
                    concat.extend(
                        [
                            f"file '{name}'",
                            f"option framerate {fps}",
                            f"duration {frames / fps:.8f}",
                        ]
                    )

            for i, cue in enumerate(cues):
                begin = max(cursor, round(num(cue["start"]) * fps))
                end = min(durations[-1], round(num(cue["end"]) * fps))
                if end <= begin:
                    continue
                add_file("blank.png", begin - cursor)
                name = f"caption{i}.png"
                subtitle_image(p, cue["text"], w, h, scratch / name)
                add_file(name, end - begin)
                cursor = end
            add_file("blank.png", durations[-1] - cursor)
            concat += ["file 'blank.png'", f"option framerate {fps}"]
            path = scratch / "captions.ffconcat"
            path.write_text("\n".join(concat) + "\n", encoding="utf-8")
            inputs += ["-f", "concat", "-safe", "0", *args_for(path)]
            graph.append(f"[{last}][{index}:v:0]overlay=eof_action=pass[titles]")
            last = "titles"
            index += 1
        for track in p["sounds"]:
            if track["offset"] >= duration or track["gain"] <= 0:
                continue
            offset = track["offset"]
            length = min(
                track.get("playFor", 86400),
                duration - offset,
                track["asset"]["length"] - track["trim"],
            )
            if length < 0.01:
                continue
            fx = "afftdn=nr=12:nf=-40," if track.get("denoise") else ""
            for key, op in (("fadeIn", "in"), ("fadeOut", "out")):
                d = min(length, num(track.get(key, 0), 0, 120))
                if d > 0:
                    fx += f"afade=t={op}:st={0 if op == 'in' else length - d}:d={d},"
            if p.get("duck", False) and track["role"] == "Music":
                windows = []
                for v in p["sounds"]:
                    if v["role"] == "Voice" and v["gain"] > 0:
                        begin = v["offset"] - offset
                        end = begin + min(
                            v.get("playFor", 86400), v["asset"]["length"] - v["trim"]
                        )
                        windows.append(f"between(t,{begin},{end})")
                if windows:
                    fx += "volume=0.28:enable='" + "+".join(windows) + "',"
            mix(track["asset"], track["trim"], length, track["gain"], offset, fx=fx)
        maps = ["-map", f"[{last}]"]
        if audio:
            audio_graph.append(
                "".join(audio)
                + f"amix=inputs={len(audio)}:duration=longest:normalize=0,alimiter=limit=0.94:latency=1,apad=whole_dur={duration},atrim=duration={duration}[mix]"
            )
            audio_file = scratch / "mix.m4a"
            audio_path = scratch / "audio.txt"
            audio_path.write_text(";\n".join(audio_graph) + "\n", encoding="utf-8")
            notify("Mixing narration and effects")
            run(
                "ffmpeg",
                [
                    "-v",
                    "error",
                    "-nostdin",
                    "-filter_complex_threads",
                    "2",
                    *audio_inputs,
                    "-/filter_complex",
                    str(audio_path),
                    "-map",
                    "[mix]",
                    "-vn",
                    "-t",
                    str(duration),
                    "-c:a",
                    "aac",
                    "-b:a",
                    "192k",
                    str(audio_file),
                ],
            )
            inputs.extend(args_for(audio_file))
            maps += ["-map", f"{index}:a:0", "-c:a", "copy"]
        path = scratch / "filters.txt"
        path.write_text(";\n".join(graph) + "\n", encoding="utf-8")
        notify(f"Rendering {w} × {h}")
        movie = scratch / "Master.mp4"
        run(
            "ffmpeg",
            [
                "-v",
                "error",
                "-nostdin",
                "-filter_complex_threads",
                "4",
                *inputs,
                "-/filter_complex",
                str(path),
                *maps,
                "-t",
                str(duration),
                "-r",
                str(fps),
                "-pix_fmt",
                "yuv420p",
                "-c:v",
                "libx264",
                "-preset",
                "veryfast",
                "-crf",
                "18",
                "-movflags",
                "+faststart",
                str(movie),
            ],
        )
        actual = probe(movie)
        if abs(actual["length"] - duration) > 0.15:
            raise ValueError("Check source durations and trims")
        dest.mkdir(parents=True, exist_ok=False)
        for asset in assets(p):
            if c := asset.get("credit"):
                line = "\n".join(
                    c.get(field, "")
                    for field in (
                        "title",
                        "author",
                        "platform",
                        "source",
                        "license",
                        "licenseURL",
                        "modifications",
                    )
                )
                if line not in log:
                    log.append(line)
        (dest / "Captions.srt").write_text(srt(cues), encoding="utf-8")
        (dest / "Credits.txt").write_text(
            "\n\n".join(log + [t["license"] for t in p["sounds"] if t.get("license")]),
            encoding="utf-8",
        )
        (dest / "Post.txt").write_text(p.get("post", ""), encoding="utf-8")
        shutil.move(str(movie), str(dest / "Master.mp4"))
        return dest / "Master.mp4"


def draft(p, script, seconds=3.0):
    """Make a local first cut from one spoken line per shot."""
    import copy

    result = copy.deepcopy(p)
    lines = [s.strip() for s in script.splitlines() if s.strip()]
    extras = {a.get("asset", {}).get("id") for a in result["layers"] if a.get("asset")}
    extras.add(result.get("logo"))
    for cast in result.get("characters") or []:
        extras.add(cast.get("reference"))
        extras.update(z["id"] for z in cast.get("poses") or [])
    extras.difference_update(c["asset"]["id"] for c in result["clips"])
    images = [
        a
        for a in result["media"]
        if a["kind"] in ("video", "image") and a["id"] not in extras
    ]
    if not lines or not images:
        raise ValueError("Enter a line of script and add a picture or clip first.")
    if len(lines) > 300:
        raise ValueError("Split the script into sections of up to 300 shots.")
    result.update(clips=[], cues=[], layers=[], brief=script)
    result.pop("soundDraft", None)
    result["sounds"] = [a for a in result["sounds"] if not a.get("generatedCue")]
    for i, line in enumerate(lines):
        asset = images[i % len(images)]
        item = shot(asset, line, num(seconds, 0.25, 600))
        if asset["kind"] == "image":
            item.update(seconds=seconds, motion=MOVES[1 + i % 4])
        if i > 0 and i % 3 == 0:
            item["transition"] = "Fade"
        result["clips"].append(item)
    return result


def focus_source(clip):
    from io import BytesIO

    path = source(clip["asset"]["path"])
    filters = (
        upright(clip) + "scale=792:435:force_original_aspect_ratio=decrease,setsar=1"
    )
    data = run(
        "ffmpeg",
        [
            "-v",
            "error",
            *(
                ["-ss", str(num(clip["start"]))]
                if clip["asset"]["kind"] == "video"
                else []
            ),
            *args_for(path),
            "-map",
            "0:V:0",
            "-an",
            "-frames:v",
            "1",
            "-vf",
            filters,
            "-f",
            "image2pipe",
            "-vcodec",
            "png",
            "-",
        ],
        20,
    )
    return Image.open(BytesIO(data)).convert("RGB")


def thumb(p, clip, edge=270, core=None):
    """Return the first composited frame of a shot for the portable inspector."""
    from io import BytesIO

    path = source(clip["asset"]["path"])
    w, h = size(p["ratio"], edge)
    fps = p.get("rate", 24)
    if fps not in RATES:
        raise ValueError("Unknown rate")
    view = {**clip, "transition": "Cut"}
    inputs = (
        ["-ss", str(num(clip["start"]))]
        if clip["asset"]["kind"] == "video"
        else ["-loop", "1", "-framerate", str(fps), "-t", "0.4"]
    ) + args_for(path)
    with tempfile.TemporaryDirectory(prefix="argon-preview-") as temp:
        if clip.get("detail"):
            core = core or Core()
            panel = Path(temp) / "plate.png"
            i = next((i for i, c in enumerate(p["clips"]) if c["id"] == clip["id"]), 0)
            screen_plate(core, view, w, h, i, len(p["clips"]), panel)
            inputs += [
                "-loop",
                "1",
                "-framerate",
                str(fps),
                "-t",
                "0.4",
                *args_for(panel),
            ]
            chain = [
                "-filter_complex",
                screen_graph(core, view, w, h, 1, fps, 0, 0, 1),
                "-map",
                "[v0]",
            ]
        else:
            chain = [
                "-vf",
                shot_filter(view, w, h, round(fps * clip["seconds"]), fps, p["fit"]),
            ]
        data = run(
            "ffmpeg",
            [
                "-v",
                "error",
                *inputs,
                "-an",
                "-frames:v",
                "1",
                *chain,
                "-f",
                "image2pipe",
                "-vcodec",
                "png",
                "-",
            ],
            20,
        )
    plate = Image.open(BytesIO(data)).convert("RGBA")
    if p.get("burn") and clip["caption"] and not p["cues"]:
        label = BytesIO()
        subtitle_image(p, clip["caption"], w, h, label)
        label.seek(0)
        plate.alpha_composite(Image.open(label))
    return plate


def card_media(card, play=False):
    field = "movie" if play else "poster"
    ext = ".mp4" if play else ".jpg"
    import hashlib

    code = card["id"] if card["example"] == "custom" else card["example"]
    if not re.fullmatch(r"[a-z0-9-]{1,88}", code):
        raise ValueError("Invalid example ID")
    base = (
        (ROOT / "Prompts" / "media")
        if card["example"] == "custom"
        else (RES / ("Previews" if play else "Posters"))
    )
    path = base / (code + ext)
    if (
        path.resolve().parent != base.resolve()
        or path.stat().st_size > 16_000_000
        or hashlib.sha256(path.read_bytes()).hexdigest() != card[field]["sha256"]
    ):
        raise ValueError("The local example does not match its catalog entry")
    return path

"""An independent Studio render extension. Only reads the JSON selected at the CLI."""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ACCENTS = {"Mint": "#8DF4C5", "Apricot": "#FFB581", "Lilac": "#CCBCFF"}
PAPER, INK, SUBTLE, TRACK = "#F1F5F0", "#101416", "#A6B2AF", "#313A3D"


def read_job(file: Path) -> dict:
    with file.open("rb") as stream:
        payload = stream.read(65537)
    if len(payload) > 65536:
        raise ValueError("Choose a job no larger than 64 KB.")
    obj = json.loads(payload)
    if not isinstance(obj, dict) or obj.get("schema") != 1 or obj.get("extension") != "build-progress":
        raise ValueError("Expected a Build progress dial job.")
    w, h, fps = obj.get("width"), obj.get("height"), obj.get("fps")
    if any(type(n) is not int or not 240 <= n <= 3840 or n % 2 for n in (w, h)):
        raise ValueError("Supply even dimensions between 240 and 3840.")
    if fps not in (24, 25, 30, 50, 60) or obj.get("seconds") != 3:
        raise ValueError("Use the supplied 3-second template and a project frame rate.")
    params = obj.get("parameters")
    if not isinstance(params, dict) or set(params) != {"accent", "label", "progress"}:
        raise ValueError("Check the job parameters.")
    label, color = params["label"], params["accent"]
    if color not in ACCENTS or not 0 <= float(params["progress"]) <= 100:
        raise ValueError("Check the accent and percentage.")
    if not isinstance(label, str) or not label.isascii() or not label.isprintable() or not 1 <= len(label.strip()) <= 36:
        raise ValueError("Use a label of 1–36 printable ASCII characters for this demo font.")
    return obj


class Dial:
    def __init__(self, job):
        params = job["parameters"]
        self.size = job["width"], job["height"]
        self.factor = 2 if min(self.size) <= 1080 else 1
        w, h = (v * self.factor for v in self.size)
        self.x, self.y = w / 2, h / 2
        u = min(w, h)
        self.u = u
        self.percent = float(params["progress"])
        self.accent = ACCENTS[params["accent"]]
        self.back = Image.new("RGB", (w, h), INK)
        d = ImageDraw.Draw(self.back)
        for x in range(int(self.x % (u / 24)), w, round(u / 24)):
            for y in range(int(self.y % (u / 24)), h, round(u / 24)):
                d.circle((x, y), radius=u * .00115, fill="#273234")
        for r, col in ((.472, "#1A2226"), (.401, "#242C2E"), (.292, TRACK)):
            d.ellipse(self.box(r), outline=col, width=max(1, round(u * .0014)))
        d.ellipse(self.box(.264), fill=INK)
        d.ellipse(self.box(.266), outline=TRACK, width=round(u * .025))
        d.ellipse(self.box(.227), outline=TRACK, width=round(u * .0015))
        label = params["label"].strip().upper()
        pts = int(u * .028)
        while True:
            font = ImageFont.load_default(size=pts)
            if d.textlength(label, font=font) <= .49 * u:
                break
            pts -= 1
        label_y = self.y - u * .392
        d.rounded_rectangle((self.x - .303*u, label_y - .037*u, self.x + .303*u, label_y + .037*u),
                            radius=.04*u, fill="#22292B", outline="#3E4648", width=max(1, round(.001*u)))
        d.circle((self.x - .266*u, label_y), radius=.006*u, fill=self.accent)
        d.text((self.x+.014*u, label_y), label, anchor="mm", font=font, fill=PAPER)
        self.large = ImageFont.load_default(size=int(.122 * u))
        self.small = ImageFont.load_default(size=int(.022 * u))
        self.unit = ImageFont.load_default(size=int(.048 * u))
        d.text((self.x, self.y + .1*u), "C O M P L E T E", font=self.small, fill=SUBTLE, anchor="mm")

    def box(self, fraction):
        r = self.u * fraction
        return self.x-r, self.y-r, self.x+r, self.y+r

    def point(self, turns, radius):
        a = math.tau * turns
        return self.x+math.sin(a)*self.u*radius, self.y-math.cos(a)*self.u*radius

    def draw(self, t):
        frame = self.back.copy()
        d = ImageDraw.Draw(frame)
        ease = min(1., max(0., (t - .04) / .74))
        step = ease**3*(ease*(ease*6-15)+10)
        progress = self.percent * step / 100
        u = self.u
        for i in range(100):
            col = self.accent if i < progress*100 else TRACK
            d.line((self.point(i/100, .307), self.point(i/100, .328 if i % 5 == 0 else .318)),
                   fill=col, width=max(1,round(.003 * u)))
        if progress > .0001:
            d.arc(self.box(.266), -90, -90 + 360 * progress, fill=self.accent, width=round(.025*u))
        for angle in (0, progress):
            d.circle(self.point(angle,.2535), radius=.0125*u, fill=self.accent)
        d.circle(self.point(progress,.2535), radius=.006*u, fill=INK)
        value = str(round(progress*100))
        if ease == 1 and self.percent != round(self.percent):
            value = f"{self.percent:.1f}"
        font = self.large if len(value) <= 3 else ImageFont.load_default(size=int(.099*u))
        left = self.x - (d.textlength(value, font=font)+.058*u)/2
        d.text((left, self.y - .023*u), value, fill=PAPER, font=font, anchor="lm",
               stroke_width=max(1,round(.0015*u)))
        d.text((left + d.textlength(value, font=font)+.012*u, self.y-.043*u), "%",
               fill=self.accent, font=self.unit, anchor="lm")
        for i in range(10):
            x = self.x + (i-5)*.052*u + .004*u
            y = self.y + .404*u
            r = .004*u
            d.rounded_rectangle((x, y-r, x+.044*u, y+r), r, fill=TRACK)
            f = min(1,max(0,progress*10-i))
            if f > 0:
                d.rounded_rectangle((x,y-r,x+max(1,.044*u*f),y+r), r, fill=self.accent)
        if self.factor == 1:
            return frame
        return frame.resize(self.size, Image.Resampling.LANCZOS)


def render(job, output):
    ffmpeg = shutil.which("ffmpeg")
    if not ffmpeg:
        raise ValueError("Install FFmpeg and put it on PATH.")
    if output.suffix.lower() != ".mp4" or output.exists() or output.is_symlink():
        raise ValueError("Choose a new MP4 file.")
    fps = int(job["fps"])
    count = 3 * fps
    scene = Dial(job)
    args = [ffmpeg, "-v", "error", "-nostdin", "-n", "-f", "rawvideo", "-pix_fmt", "rgb24",
            "-video_size", "%dx%d" % scene.size, "-framerate", str(fps), "-i", "pipe:0", "-an",
            "-c:v", "libx264", "-crf", "15", "-preset", "veryfast", "-pix_fmt", "yuv420p",
            "-movflags", "+faststart", str(output.absolute())]
    with subprocess.Popen(args, stdin=subprocess.PIPE) as encoder:
        for n in range(count):
            encoder.stdin.write(scene.draw(n/(count-1)).tobytes())
        encoder.stdin.close()
        if encoder.wait():
            raise RuntimeError("FFmpeg failed to finish the movie.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("job", type=Path)
    parser.add_argument("movie", type=Path)
    opts = parser.parse_args()
    render(read_job(opts.job), opts.movie)

"""Portable project and Rust integration checks. Uses no network or credentials."""

import faulthandler
import json
import sys
from copy import deepcopy
from pathlib import Path
from tempfile import TemporaryDirectory

from links import align, limitations, split_linked

from engine import (
    ROOT,
    Core,
    animate,
    demo,
    executable,
    export,
    focus_source,
    probe,
    project,
    run,
    save_portable,
    shot,
    thumb,
    uid,
)


def check_screen_exchange(core, tmp, sound, alpha):
    original = probe(ROOT / "Documentation" / "Images" / "guide.jpg")
    first = shot(original, "یک راهنمای تازه", 1.2)
    first["detail"] = {
        "heading": "Pick a color",
        "brand": "Argon Studio",
        "accent": "83F0C6",
        "x": 0.249,
        "y": 0.371,
        "magnification": 4.8,
        "outline": True,
    }
    screen, detail, target = core.stage(1080, 1920, first)
    assert screen == (68, 470, 804, 454) and detail == (68, 1060, 804, 216)
    assert 0.20 < target[0] < 0.28 and 0.29 < target[1] < 0.36
    assert focus_source(first).width > 600
    label = "C69EE7B9-CBB0-4CF2-BA20-C7A590E0FE74"
    p = demo()
    p["ratio"] = "9:16"
    p["media"] = [original, alpha["asset"], sound["asset"]]
    p["clips"] = [first, shot(original, "Another control", 1)]
    p["characters"] = [
        {
            "id": label,
            "name": "Sprig",
            "silhouette": "",
            "wardrobe": "",
            "voice": "",
            "avoid": "",
            "reference": original["id"],
        }
    ]
    base = {
        **alpha,
        "id": uid(),
        "asset": original,
        "size": 0.12,
        "duration": 1.2,
        "artwork": {"shot": first["id"], "character": label},
    }
    tip = {
        **alpha,
        "id": uid(),
        "start": 0.85,
        "duration": 0.35,
        "marker": {
            "shot": first["id"],
            "point": {"x": target[0], "y": target[1]},
            "delay": 0.85,
        },
    }
    p["layers"] = [base, tip]
    cue = {
        "id": uid(),
        "kind": "Effect",
        "effect": "Soft tap",
        "duration": 0.2,
        "text": "Soft tap",
        "gain": 0.2,
        "delay": 0.7,
        "shot": first["id"],
        "enabled": True,
    }
    p["soundDraft"] = [cue]
    p["sounds"] = [
        {
            **sound,
            "id": uid(),
            "offset": 0.7,
            "playFor": 0.2,
            "generatedCue": cue["id"],
        },
        sound,
    ]
    assert limitations(p)
    initial = deepcopy(p["clips"])
    p["clips"].reverse()
    align(core, p, initial)
    assert p["layers"][0]["start"] == 1 and p["layers"][1]["start"] == 1.85
    assert (
        p["sounds"][0]["offset"] == 1.7 and p["sounds"][1]["offset"] == sound["offset"]
    )
    earlier = deepcopy(p["clips"])
    first["seconds"] = 0.6
    second = deepcopy(first)
    second.update(id=uid(), transition="Cut")
    p["clips"].append(second)
    split_linked(p, first["id"], second["id"], 0.6)
    align(core, p, earlier)
    assert (
        p["layers"][1]["artwork"]["shot"] == second["id"]
        and p["layers"][1]["start"] == 1.6
    )
    assert p["layers"][2]["marker"]["shot"] == second["id"]
    assert abs(p["layers"][2]["start"] - 1.85) < 1e-6
    assert abs(p["sounds"][0]["offset"] - 1.7) < 1e-6
    assert p["soundDraft"][0]["shot"] == second["id"]
    incoming = project(save_portable(p, tmp / "Screen"))
    assert (
        incoming["clips"][2]["detail"] == first["detail"]
        and len(incoming["layers"]) == 3
    )
    preview = thumb(incoming, incoming["clips"][1], 270, core)
    assert preview.size == (270, 480)
    # The exposed button is mint in the inset. A plain letterboxed image has
    # no matching rectangle near this position.
    pixels = [
        preview.getpixel((x, y))[:3] for y in range(270, 315) for x in range(34, 184)
    ]
    assert sum(1 for r, g, b in pixels if g > 166 and g > r + 23 and b > 120) > 125
    movie = export(core, incoming, tmp / "DesktopWalkthrough", 270, notify=print)
    result = probe(movie)
    assert result["audio"] and abs(result["length"] - 2.2) < 0.08
    previous = deepcopy(p["clips"])
    p["clips"].pop()
    align(core, p, previous)
    assert not p["soundDraft"] and len(p["sounds"]) == 1 and len(p["layers"]) == 1
    print(
        "Desktop product inset, portable round trip, reordered sound and split artwork OK"
    )


def test(tmp):
    print(
        "Encoder", executable("ffmpeg"), "Inspector", executable("ffprobe"), flush=True
    )
    core = Core()
    p = demo()
    p["clips"] = p["clips"][:3]
    for i, c in enumerate(p["clips"]):
        c["seconds"] = 0.8
        c["motion"] = ["Push in", "Still", "Pan right"][i]
        c["grade"] = ["Solar dusk", "Glacial blue", "Original"][i]
    p["clips"][1]["caption"] = "سفر از زمین"
    p["clips"][1]["transition"] = "Fade"
    assert round(core.boundaries(p["clips"])[-1], 2) == 2.4
    assert len(core.paint(320, 180, 0.3, 1)) == 320 * 180 * 4
    print("FFmpeg and Rust raw frame streaming", flush=True)
    generated = animate(core, tmp, 1, 1, "16:9", 24, 270)
    p["media"].append(generated)
    p["clips"].append(shot(generated, "Kinetic", 0.75))
    overlay = animate(core, tmp, 6, 3.25, "16:9", 24, 180)
    p["media"].append(overlay)
    p["layers"] = [
        {
            "id": uid(),
            "asset": overlay,
            "text": "",
            "start": 0,
            "duration": 3.15,
            "x": 0.5,
            "y": 0.5,
            "endX": 0.5,
            "endY": 0.5,
            "size": 1,
            "opacity": 1,
            "visible": True,
            "fade": False,
        }
    ]
    dest = save_portable(p, tmp / "Moving")
    saved = project(dest)
    assert saved["clips"][1]["caption"] == p["clips"][1]["caption"]
    rendered = export(core, saved, tmp / "Output", 270, notify=print)
    assert not probe(rendered)["audio"]
    assert "زمین" in (rendered.parent / "Captions.srt").read_text(encoding="utf-8")
    clock = tmp / "Pulse.wav"
    run(
        "ffmpeg",
        [
            "-v",
            "error",
            "-f",
            "lavfi",
            "-i",
            "sine=frequency=220:duration=5",
            "-af",
            "volume='if(lt(mod(t,0.5),0.15),0.3,0.01)':eval=frame",
            str(clock),
        ],
    )
    peaks, beats, bpm = core.analyze(clock)
    assert peaks and len(beats) > 5 and 117 <= bpm <= 123
    assert len(core.snap(saved["clips"], beats)) == 4
    a = probe(clock)
    p["sounds"] = [
        {
            "id": uid(),
            "asset": a,
            "offset": 0.2,
            "trim": 0,
            "gain": 0.5,
            "role": "Effect",
            "denoise": False,
            "license": "Synthetic pulse test",
            "peaks": peaks,
            "beats": beats,
            "bpm": bpm,
        }
    ]
    check_screen_exchange(core, tmp, deepcopy(p["sounds"][0]), deepcopy(p["layers"][0]))
    mixed = export(core, p, tmp / "Mixed", 270, notify=print)
    assert probe(mixed)["audio"]
    # Decode the track to verify that the offset is audible, not just metadata.
    import array

    pcm = array.array(
        "h",
        run(
            "ffmpeg",
            [
                "-v",
                "error",
                "-i",
                str(mixed),
                "-map",
                "0:a",
                "-ac",
                "1",
                "-ar",
                "8000",
                "-f",
                "s16le",
                "pipe:1",
            ],
        ),
    )
    assert (
        len(pcm) >= 24000
        and max(map(abs, pcm[:1000])) < 45
        and max(map(abs, pcm[1800:2300])) > 100
    )
    embedded = probe(mixed)
    q = demo()
    q["media"] = [embedded]
    q["clips"] = [shot(embedded, "From source audio", 1)]
    q["clips"][0]["gain"] = 1
    assert probe(export(core, q, tmp / "Embedded", 270, notify=print))["audio"]
    source = json.loads(dest.read_text(encoding="utf-8"))
    source["clips"][0]["asset"]["path"] = "Media/../../escape.jpg"
    dest.write_text(json.dumps(source), encoding="utf-8")
    try:
        project(dest)
    except ValueError:
        pass
    else:
        raise AssertionError("Accepted invalid source")
    print(
        "Portable editor · Rust motion, offsets, beat sync, RTL captions, silent and mixed export, portable folder OK"
    )
    if "--cross" in sys.argv:
        base = ROOT / "work"
        for file, out in [
            (base / "showcase" / "In Motion" / "Project.argon", "CrossMotion"),
            (base / "live-film" / "Daylight" / "Project.argon", "CrossStock"),
        ]:
            imported = project(file)
            render = export(core, imported, base / (out + "-" + uid()), 360)
            print("Swift to Python", out, probe(render)["length"])
        target = base / "CrossPortable"
        if target.exists():
            target = base / ("CrossPortable-" + uid())
        new = save_portable(p, target)
        print("Ready for native Mac import", new)


if __name__ == "__main__":
    faulthandler.dump_traceback_later(120, exit=True)
    with TemporaryDirectory(prefix="argon-tests-") as t:
        test(Path(t))

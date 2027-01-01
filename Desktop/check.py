"""Portable project and Rust integration checks. Uses no network or credentials."""

import faulthandler
import json
import sys
from pathlib import Path
from tempfile import TemporaryDirectory

from engine import (
    ROOT,
    Core,
    animate,
    demo,
    executable,
    export,
    probe,
    project,
    run,
    save_portable,
    shot,
    uid,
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

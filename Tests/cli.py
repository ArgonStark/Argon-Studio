"""Exercise the actual signed Mac bundle without connecting to providers."""

import copy
import json
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
APP = ROOT / "outputs" / "Argon Studio.app" / "Contents"
BIN = APP / "MacOS" / "ArgonStudio"


def command(*arguments, fail=False):
    proc = subprocess.run(
        [BIN, "--studio", *arguments],
        capture_output=True,
        text=True,
        timeout=240,
        check=False,
    )
    if fail:
        assert proc.returncode == 1 and not proc.stdout.strip(), proc
        assert proc.stderr.strip(), arguments
        return proc.stderr
    if proc.returncode or not proc.stdout:
        sys.exit(f"Failed to run {arguments}\n{proc.stderr[-1500:]}")
    return json.loads(proc.stdout)


def write_json(path, obj):
    path.write_text(json.dumps(obj, ensure_ascii=False), encoding="utf-8")


def run(folder):
    skill = APP / "Resources" / "argon-studio"
    for part in ["SKILL.md", "agents/openai.yaml", "references/jobs.md"]:
        assert (skill / part).read_bytes() == (
            ROOT / "Skills" / "argon-studio" / part
        ).read_bytes()
    options = command("options")
    assert options["local"]["ffmpeg"] and options["local"]["ffprobe"]
    assert len(options["plates"]) >= 108 and len(options["foley"]) == 12
    assert "art-21" in options["plates"] and "cap-fa" in options["captions"]
    job = folder / "test sources"
    command("sample", job)
    input_file = job / "brief.json"
    sample = json.loads(input_file.read_bytes())
    assert sample == json.loads((ROOT / "Examples/ScreenCut/brief.json").read_bytes())
    draft = folder / "first cut"
    report = command("create", input_file, draft, "--edge", "360")
    assert report["movie"]["height"] == 640 and report["movie"]["audio"]
    assert report["effect"] == report["overlays"] == report["pendingSpeech"] == 3
    assert not report["voice"]
    for file in [
        "Movie.mp4",
        "Poster.jpg",
        "Project.argon",
        "Review.txt",
        "Captions.srt",
    ]:
        assert (draft / file).stat().st_size > 64
    document = draft / "Project.argon"
    original = document.read_bytes()
    assert str(folder).encode() not in original
    summary = command("inspect", document)
    assert "name" not in summary and "caption" not in summary["shots"][0]
    review = command("inspect", document, "--text")
    assert review["name"] == sample["name"]
    assert review["shots"][1]["caption"] == sample["shots"][1]["caption"]
    assert review["shots"][2]["voiceover"] == [sample["shots"][2]["voiceover"]]
    command("sample", job, fail=True)
    command("create", input_file, draft, fail=True)
    command("create", input_file, folder / "bad", "--edge", "0", fail=True)
    command("create", input_file, folder / "bad", "--voice", "remote", fail=True)
    command("inspect", document, "--text", "--text", fail=True)
    command("inspect", document, "--changes", input_file, fail=True)
    command("render", document, folder / "bad", fail=True)
    changes = folder / "changes.txt"
    changes.write_text(
        "شات ۱، زیرنویس «با سه تصویر شروع کن»\nShot 2, 4 seconds\n", encoding="utf-8"
    )
    revision = folder / "revision"
    edited = command("edit", document, revision, "--changes", changes)
    assert edited["seconds"] == 10.5 and "movie" not in edited
    assert "با سه تصویر شروع کن" in (revision / "Captions.srt").read_text(
        encoding="utf-8"
    )
    assert (revision / "Changes.txt").stat().st_size
    changes.write_text("Unknown action\n", encoding="utf-8")
    command("edit", document, folder / "bad", "--changes", changes, fail=True)
    assert document.read_bytes() == original
    assert not (folder / "bad").exists()
    # Use a generated tap as user-provided audio, with no music or voice provider.
    tap = next((draft / "Media").glob("*.wav"))
    shutil.copy(tap, job / "Media" / "tap.wav")
    shutil.copy(draft / "Movie.mp4", job / "Media" / "cut.mp4")
    second = {
        "name": "Quiet intro",
        "ratio": "16:9",
        "burn": False,
        "keepSourceAudio": False,
        "shots": [
            {
                "plate": "art-21",
                "seconds": 1.5,
                "motion": "Slow push",
                "effect": "Air sweep",
            },
            {
                "file": "cut.mp4",
                "start": 1.5,
                "seconds": 1,
                "caption": "Preview",
                "credit": "Example",
            },
        ],
        "tracks": [
            {
                "file": "tap.wav",
                "role": "Effect",
                "offset": 0.2,
                "gain": 0.3,
                "fadeOut": 0.01,
            }
        ],
    }
    write_json(input_file, second)
    portable = folder / "portable"
    build = command("create", input_file, portable)
    assert build["effect"] == 2 and not build["shots"][1]["sourceAudio"]
    assert build["shots"][0]["motion"] == "Slow push" and not build["burn"]
    assert "Example" in (portable / "Credits.txt").read_text(encoding="utf-8")
    source = portable / "Project.argon"
    export = command("render", source, folder / "render", "--edge", "360")
    assert export["movie"]["width"] == 640 and export["movie"]["audio"]
    assert abs(export["movie"]["seconds"] - 2.5) < 0.05
    # Retain explicit local speaker choices with no engine or model installed.
    lesson = ROOT / "Examples" / "CafeLesson" / "brief.json"
    mix = command("create", lesson, folder / "lesson")
    assert mix["voice"] == 0 and mix["pendingSpeech"] == 5
    plan = command("inspect", folder / "lesson/Project.argon", "--text")
    assert [row["speakers"] for row in plan["shots"]] == [
        ["piper"],
        ["mac"],
        ["piper"],
        ["mac"],
        [],
        ["mac"],
    ]
    for line in ("۱۲۳", "word کلمه"):
        write_json(
            input_file,
            {
                "name": "Ambiguous",
                "shots": [{"plate": "art-01", "seconds": 2, "voiceover": line}],
            },
        )
        note = command(
            "create", input_file, folder / "bad", "--voice", "mixed", fail=True
        )
        assert "speaker" in note and not (folder / "bad").exists()
    # Invalid specifications must not silently omit a requested effect or option.
    for update in [
        {"file": "../input.png"},
        {"file": "https://example.org/file.jpg"},
        {"seconds": 9000},
        {"start": 16},
        {"x": 0.5},
        {"x": 2, "y": -1},
        {"transition": "Unknown"},
        {"effect": "Unknown"},
        {"zoon": 3},
        {"file": "missing.mov"},
    ]:
        broken = copy.deepcopy(second)
        broken["shots"][1].update(update)
        write_json(input_file, broken)
        command("create", input_file, folder / "bad", fail=True)
        assert not (folder / "bad").exists()
    write_json(input_file, second)
    link = job / "Media" / "cut.mp4"
    link.unlink()
    link.symlink_to(draft / "Movie.mp4")
    command("create", input_file, folder / "bad", fail=True)
    payload = json.loads(source.read_bytes())
    payload["clips"][0]["asset"]["path"] = str(draft / "Poster.jpg")
    tampered = portable / "Escape.argon"
    write_json(tampered, payload)
    command("inspect", tampered, fail=True)
    picture = next((portable / "Media").glob("*.jpg"))
    picture.unlink()
    command("inspect", source, fail=True)
    picture.symlink_to(draft / "Poster.jpg")
    command("inspect", source, fail=True)
    assert not list(folder.glob(".argon-*")) and not (folder / "bad").exists()
    assert document.read_bytes() == original


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="Argon CLI ") as workspace:
        run(Path(workspace))
    print(
        "CLI PASS · example, overlays, Foley, local audio, plates, bilingual edits, render and safe failures"
    )

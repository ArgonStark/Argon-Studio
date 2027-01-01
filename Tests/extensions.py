"""Optional JSON Schema and bundled render job checks for contributors."""
from pathlib import Path
import json
import subprocess

from jsonschema import Draft7Validator

root = Path(__file__).resolve().parent.parent
folder = root / "Extensions"
spec = json.loads((folder / "schema.json").read_text(encoding="utf-8"))
Draft7Validator.check_schema(spec)
validator = Draft7Validator(spec)
files = sorted((folder / "Bundled").glob("*.json"))
assert len(files) >= 9
for path in files:
    manifest = json.loads(path.read_text(encoding="utf-8"))
    validator.validate(manifest)
    assert path.stem == manifest["id"]
    assert not validator.is_valid(dict(manifest, command="launch"))
    assert not validator.is_valid(dict(manifest, id="../path"))
    assert not validator.is_valid(dict(manifest, schema=2))

sample = root / "Examples" / "Progress"
job = json.loads((sample / "job.json").read_text(encoding="utf-8"))
card = json.loads((folder / "Bundled" / "build-progress.json").read_text(encoding="utf-8"))
assert job["parameters"] == {field["id"]: field["sample"] for field in card["fields"]}
assert job["extension"] == card["id"] and job["seconds"] == card["seconds"]
probe = subprocess.check_output([
    "ffprobe", "-v", "error", "-count_frames", "-show_entries",
    "stream=codec_type,width,height,nb_read_frames,duration", "-of", "json", str(sample / "example.mp4")
])
streams = json.loads(probe)["streams"]
assert len(streams) == 1 and streams[0]["codec_type"] == "video"
assert all(streams[0][key] == job[key] for key in ("width", "height"))
assert int(streams[0]["nb_read_frames"]) == job["seconds"] * job["fps"]
assert abs(float(streams[0]["duration"]) - job["seconds"]) < .01
print(f"{len(files)} extension schemas and silent external render verified")

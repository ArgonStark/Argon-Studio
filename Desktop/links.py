"""Preserve shot-bound overlays and generated sounds during portable edits."""

from copy import deepcopy
from uuid import uuid4


def split_linked(project, shot_id, new_id, offset):
    """Duplicate the pose. Keep each pointer or sound on the side it starts."""
    layers = []
    for item in project["layers"]:
        layers.append(item)
        if item.get("artwork", {}).get("shot") == shot_id:
            next_layer = deepcopy(item)
            next_layer["id"] = str(uuid4())
            next_layer["artwork"]["shot"] = new_id
            layers.append(next_layer)
        marker = item.get("marker")
        if marker and marker["shot"] == shot_id and marker["delay"] >= offset - 1e-7:
            marker.update(shot=new_id, delay=max(0, marker["delay"] - offset))
    project["layers"] = layers
    for cue in project.get("soundDraft") or []:
        if cue["shot"] == shot_id and cue["delay"] >= offset - 1e-7:
            cue.update(shot=new_id, delay=max(0, cue["delay"] - offset))
            if cue.get("voiceLine") == shot_id:
                cue["voiceLine"] = new_id
                for sound in project["sounds"]:
                    if (
                        sound.get("generatedCue") == cue["id"]
                        and sound.get("voiceLine") == shot_id
                    ):
                        sound["voiceLine"] = new_id


def align(core, project, previous):
    clips = project["clips"]
    positions = core.boundaries(clips)
    at = {c["id"]: (positions[i], c["seconds"]) for i, c in enumerate(clips)}
    removed = {c["id"] for c in previous}.difference(at)
    kept = []
    for layer in project["layers"]:
        pose, tip = layer.get("artwork"), layer.get("marker")
        if pose or tip:
            key = (pose or tip)["shot"]
            if key in removed:
                continue
            if key in at:
                time, seconds = at[key]
                if pose:
                    layer.update(start=time, duration=seconds)
                else:
                    delay = min(tip["delay"], max(0, seconds - 0.08))
                    limit = layer.get("asset", {}).get("length", layer["duration"])
                    layer.update(
                        start=time + delay, duration=min(limit, seconds - delay)
                    )
        kept.append(layer)
    project["layers"] = kept
    draft = project.get("soundDraft") or []
    dropped = {
        cue["id"] for cue in draft if cue["shot"] in removed and cue["kind"] != "Music"
    }
    if dropped:
        project["soundDraft"] = [cue for cue in draft if cue["id"] not in dropped]
        project["sounds"] = [
            a for a in project["sounds"] if a.get("generatedCue") not in dropped
        ]
    offsets = {}
    for cue in draft:
        if cue["shot"] in at:
            time, length = at[cue["shot"]]
            if cue["delay"] < length:
                offsets[cue["id"]] = time + cue["delay"]
    for sound in project["sounds"]:
        if sound.get("generatedCue") in offsets:
            sound["offset"] = offsets[sound["generatedCue"]]


def limitations(project):
    """Report choices the companion can carry but cannot reproduce exactly."""
    notes = set()
    if any(c.get("detail") for c in project["clips"]):
        notes.add("Screen typography can differ.")
    for c in project["clips"]:
        if c.get("adjustment") or c.get("endSpeed", c["speed"]) != c["speed"]:
            notes.add("Detailed picture adjustments and speed ramps are simplified.")
        if c.get("transition", "Cut") not in ["Cut", "Fade", "White flash"]:
            notes.add("Advanced transitions use a simpler join.")
    if any(
        l.get("keys") or l.get("startStyle") or l.get("finishStyle") or l.get("chroma")
        for l in project["layers"]
    ):
        notes.add("Advanced layer transforms, keying and keyframes are simplified.")
    if project.get("captionDesign"):
        notes.add("Captions use the local desktop style.")
    if project.get("sounds") and project.get("duck"):
        notes.add("Review the audio balance. Automatic ducking differs.")
    return sorted(notes)

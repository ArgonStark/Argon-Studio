"""Check offline examples. Set ARGON_DECODE=1 to decode all frames as well."""
from concurrent.futures import ThreadPoolExecutor
from hashlib import sha256
import json
import os
from pathlib import Path
import subprocess

root = Path(__file__).resolve().parents[1] / 'Sources/ArgonStudio/Resources'
cards = json.loads((root / 'Library.json').read_text())
examples = json.loads((root / 'Examples.json').read_text())
songs = json.loads((root / 'SongIndex.json').read_text())
assert set(examples) == {x['id'] for x in cards}
assert len(examples) == len(cards) and len(cards) >= 419
assert len({example['title'] for example in examples.values()}) == len(cards)
assert len({x['id'] for x in songs}) == len(songs)
assert all(x['source'].startswith('https://') for x in songs)
assert not any(item.suffix.lower() in {'.mp3', '.wav', '.m4a', '.flac'} for item in root.rglob('*'))

def check(card):
    key = card['id']
    example = examples[key]
    assert example['fa'] and len(example['beats']) == 3 and all(example['beats'])
    poster = root / 'Posters' / (key + '.jpg')
    media = root / 'Previews' / (key + '.mp4')
    assert poster.read_bytes()[:3] == b'\xff\xd8\xff', key
    probe = subprocess.run(['ffprobe','-v','error','-show_streams','-of','json',str(media)],
                           check=True,capture_output=True)
    streams = json.loads(probe.stdout)['streams']
    assert len(streams) == 1 and streams[0]['codec_type'] == 'video', key
    v = streams[0]
    assert v['codec_name'] == 'h264' and v['width'] == 640 and v['height'] == 360, key
    assert abs(float(v['duration']) - 3.6) < 0.001 and int(v['nb_frames']) == 72, key
    if os.environ.get('ARGON_DECODE') == '1':
        subprocess.run(['ffmpeg','-v','error','-xerror','-threads','1','-i',str(media),'-f','null','-'],check=True)
    return key,sha256(poster.read_bytes()).digest(),sha256(media.read_bytes()).digest()

with ThreadPoolExecutor(5) as pool:
    hashes = list(pool.map(check,cards))

for n,kind in [(1,'poster'),(2,'clip')]:
    groups = {}
    for row in hashes:
        groups.setdefault(row[n],[]).append(row[0])
    dupes = [v for v in groups.values() if len(v)>1]
    assert not dupes, f'Identical {kind} files {dupes}'
print(f'{len(cards)} distinct posters and silent videos, {len(songs)} dated song observations. OK')

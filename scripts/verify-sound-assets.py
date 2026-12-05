#!/usr/bin/env python3
"""Check all shipped sounds without playing audio or launching an app."""
import argparse
import array
import json
import math
from pathlib import Path
import sys
import wave

ROOT = Path(__file__).resolve().parent.parent
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--app-bundle', type=Path)
args = parser.parse_args()
manifest = json.loads((ROOT / 'DesignAssets/SoundEffects/manifest.json').read_text())
assert len(manifest) == 13 and len({row['id'] for row in manifest}) == 13
checks = 1
with wave.open(str(ROOT / 'DesignAssets/SoundEffects/listening-reel.wav'), 'rb') as preview:
    assert (preview.getnchannels(), preview.getsampwidth(), preview.getframerate()) == (1, 2, 24000)
    preview_pcm = preview.readframes(preview.getnframes())
for row in manifest:
    path = ROOT / 'PlantQuest/Resources/Sounds' / row['file']
    with wave.open(str(path), 'rb') as file:
        assert (file.getnchannels(), file.getsampwidth(), file.getframerate()) == (1, 2, 24000)
        pcm = file.readframes(file.getnframes())
        samples = array.array('h', pcm)
        if sys.byteorder != 'little':
            samples.byteswap()
    duration = len(samples) / 24000
    assert .04 <= duration <= .7 and abs(duration - row['duration']) < .001
    assert samples[0] == 0 and samples[-1] == 0, 'hard endpoints would cause clicks'
    peak = max(abs(x) for x in samples) / 32768
    assert 0.1 < peak <= .63, 'leave ample headroom; no clipped or empty clips'
    rms = math.sqrt(sum(x*x for x in samples) / len(samples)) / 32768
    assert .01 < rms < .3
    preview_start = round(row['previewStart'] * 24000) * 2
    assert preview_pcm[preview_start:preview_start + len(pcm)] == pcm, 'preview cue differs from the shipped clip'
    checks += 1
    if args.app_bundle:
        candidates = list(args.app_bundle.rglob(row['file']))
        assert len(candidates) == 1, f'{row["id"]} missing or duplicated in built app'
        assert candidates[0].read_bytes() == path.read_bytes(), 'built resource differs'
        checks += 1
    checks += 5
print(f'PASS: {checks} PCM/resource checks; no playback or simulator')

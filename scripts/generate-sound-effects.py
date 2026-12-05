#!/usr/bin/env python3
"""PlantQuest synthesized foley and recorded interaction audio.

Rebuild PCM assets and a spaced listening reel deterministically with Python's
standard library. Files are short, mono, 24 kHz/16-bit, with zero-crossing fades.
"""
import array
import json
import math
from pathlib import Path
import random
import sys
import wave

ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / 'PlantQuest/Resources/Sounds'
PREVIEW = ROOT / 'DesignAssets/SoundEffects'
RATE = 24000
TAU = 2 * math.pi


def tone(duration, frequency, decay=18, overtone=0.2, sweep=0):
    phase = 0
    result = []
    for i in range(round(duration * RATE)):
        t = i / RATE
        phase += TAU * (frequency + sweep * t) / RATE
        attack = min(1, t / 0.006)
        result.append(attack * math.exp(-decay * t) * (math.sin(phase) + overtone * math.sin(2.01 * phase)))
    return result


def noise(duration, seed, decay=12, cutoff=0.25):
    rng = random.Random(seed)
    result = []
    low = 0
    for i in range(round(duration * RATE)):
        t = i / RATE
        low += cutoff * (rng.uniform(-1, 1) - low)
        result.append(low * min(1, t / 0.006) * math.exp(-decay * t))
    return result


def recorded_clip(filename, volume=1):
    """Retain the supplied clip's pitch and timing, with headroom and endpoint fades."""
    path = PREVIEW / 'Sources' / filename
    with wave.open(str(path), 'rb') as file:
        if (file.getnchannels(), file.getsampwidth(), file.getframerate()) != (1, 2, RATE):
            raise ValueError('Recorded source must be mono 24 kHz, 16-bit PCM')
        samples = array.array('h', file.readframes(file.getnframes()))
    if sys.byteorder != 'little':
        samples.byteswap()
    values = [sample / 32768 for sample in samples]
    return [sample * volume for sample in mix(len(values) / RATE, [(0, 1, values)])]


def mix(duration, layers):
    result = [0.] * round(duration * RATE)
    for offset, amplitude, samples in layers:
        start = round(offset * RATE)
        for i, sample in enumerate(samples[:max(0, len(result) - start)]):
            result[start + i] += amplitude * sample
    # Bound all peaks with explicit headroom, never use compression/clipping.
    peak = max(map(abs, result), default=0)
    gain = 0.62 / max(peak, 0.001)
    for i in range(len(result)):
        fade = min(1, i / (RATE * 0.003), (len(result) - 1 - i) / (RATE * 0.015))
        result[i] *= gain * max(0, fade)
    return result


def write(path, samples):
    pcm = array.array('h', (round(max(-1, min(1, x)) * 32767) for x in samples))
    if sys.byteorder != 'little':
        pcm.byteswap()
    with wave.open(str(path), 'wb') as file:
        file.setparams((1, 2, RATE, 0, 'NONE', 'not compressed'))
        file.writeframes(pcm.tobytes())


def sounds():
    return {
        'tap': ('轻木点击', mix(.075, [(0, .75, tone(.075, 610, 80, .1)), (0, .22, noise(.05, 1, 80))])),
        'page': ('纸页轻翻', mix(.23, [(0, .5, noise(.23, 2, 14, .55)), (.035, .14, noise(.16, 3, 24, .7))])),
        'open': ('展开花园', mix(.17, [(0, .6, tone(.17, 440, 24, .12, 650)), (.025, .2, tone(.12, 660, 30, .05))])),
        'dig': ('落锄与松土', mix(.34, [(0, .12, noise(.09, 9, 6, .35)), (.09, .9, tone(.17, 125, 32, .1, -100)), (.102, .65, noise(.22, 4, 20, .13)), (.135, .24, noise(.11, 5, 35, .48))])),
        'water': ('壶嘴浇水', recorded_clip('water-recorded.wav', volume=.55)),
        'plant': ('种子清脆落位', mix(.22, [
            (0, .73, tone(.12, 740, 44, .34, -220)),
            (.039, .48, tone(.17, 1109, 30, .14)),
        ])),
        'place': ('木件落位', mix(.17, [(0, .6, tone(.16, 260, 35, .22)), (.018, .25, tone(.12, 370, 38, .08)), (0, .15, noise(.06, 8, 35))])),
        'harvest': ('收获两声轻铃', mix(.4, [(0, .5, tone(.3, 660, 13, .15)), (.095, .38, tone(.3, 880, 13, .12))])),
        'reward': ('奖励三音小钟', mix(.68, [(0, .5, tone(.52, 523.25, 10, .12)), (.105, .4, tone(.5, 659.25, 10, .12)), (.21, .35, tone(.47, 783.99, 10, .1))])),
        'success': ('完成两音确认', mix(.34, [(0, .52, tone(.3, 587.33, 14, .1)), (.08, .36, tone(.26, 783.99, 14, .08))])),
        'notice': ('温和的未完成提示', mix(.18, [(0, .4, tone(.18, 330, 22, .05)), (.04, .2, tone(.14, 294, 24, .03))])),
        'companion': ('种子伙伴，用户提供的音效', recorded_clip('companion-user.wav')),
        'bird': ('小鸟两声轻啾', mix(.31, [
            (0, .63, tone(.11, 1420, 24, .06, 7600)),
            (.123, .55, tone(.18, 2280, 26, .05, -5600)),
        ])),
    }


def main():
    OUTPUT.mkdir(parents=True, exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    reel = []
    manifest = []
    for key, (title, samples) in sounds().items():
        filename = f'pq-{key}.wav'
        write(OUTPUT / filename, samples)
        start = len(reel) / RATE
        reel.extend(samples)
        reel.extend([0.] * RATE)
        manifest.append(dict(id=key, title=title, file=filename,
                             duration=round(len(samples) / RATE, 3),
                             previewStart=round(start, 6), peak=round(max(map(abs, samples)), 4)))
        if key == 'companion':
            manifest[-1]['source'] = 'Sources/companion-user.wav'
        elif key == 'water':
            manifest[-1]['source'] = 'Sources/water-recorded.wav'
            manifest[-1]['recording'] = dict(
                title='Watering Sound', author='Nokta',
                url='https://freesound.org/people/Nokta/sounds/625061/',
                license='CC0-1.0',
                licenseURL='https://creativecommons.org/publicdomain/zero/1.0/',
                excerptStart=7.3, excerptDuration=.65,
                processing='mono 24 kHz PCM; 100 Hz high-pass; 6.5 kHz low-pass; short attack and soft release')
    write(PREVIEW / 'listening-reel.wav', reel)
    (PREVIEW / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n')
    print(f'Generated {len(manifest)} effects; {sum((OUTPUT / x["file"]).stat().st_size for x in manifest)} bytes')


if __name__ == '__main__':
    main()

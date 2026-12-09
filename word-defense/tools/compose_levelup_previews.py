#!/usr/bin/env python3
"""Render two original level-up auditions. Does not change any game asset."""
import argparse
import math
import random
import wave
from array import array
from pathlib import Path
from sys import byteorder

RATE = 44100
LENGTH = 2.24
BURSTS = (0.10, 0.25, 0.42, 0.59, 0.77, 0.98, 1.17)
TAU = math.tau


def tone(channels, start, midi, life, volume, pan, voice):
    freq = 440 * 2 ** ((midi - 69) / 12)
    left = math.sqrt((1 - pan) / 2)
    right = math.sqrt((1 + pan) / 2)
    attack = {"bell": 0.006, "harp": 0.004, "brass": 0.022, "silk": 0.032}[voice]
    partials = {
        "bell": ((1, .95, 6.0), (2, .31, 17), (3.01, .18, 28), (4.18, .10, 49)),
        "harp": ((1, .92, 8), (2, .34, 18), (3, .12, 28), (4.01, .045, 43)),
        "brass": ((1, .75, 1.9), (2, .35, 4), (3, .24, 6), (4, .095, 11), (5, .065, 13)),
        "silk": ((1, .88, 1.6), (2, .13, 5), (3, .046, 8)),
    }[voice]
    first = round(start * RATE)
    length = min(round(life * RATE), len(channels[0]) - first)
    for i in range(max(0, length)):
        t = i / RATE
        env = min(1.0, t / attack) * min(1.0, (life - t) / min(.115, life * .35))
        phase = TAU * freq * t
        if voice in ("brass", "silk"):
            phase += .045 * math.sin(TAU * 5.1 * t) * min(1.0, t / .09)
        value = sum(math.sin(phase * order) * gain * math.exp(-t * fall)
                    for order, gain, fall in partials) * env * volume
        channels[0][first + i] += value * left
        channels[1][first + i] += value * right


def render(path, big):
    channels = [array("f", [0]) * round(LENGTH * RATE) for _ in range(2)]
    rng = random.Random(420 if big else 419)
    melody = (74, 78, 81, 83, 86, 85, 90) if big else (72, 76, 79, 84, 81, 83, 88)
    key = 62 if big else 60
    brass = "brass" if big else "harp"
    tone(channels, .018, key + 7, .23, .12, -.06, brass)
    for i, (start, note) in enumerate(zip(BURSTS, melody)):
        pan = (-.48 if i % 2 == 0 else .48) * (1 - i / 15)
        tone(channels, start, note, .36 if i < 6 else .62, .22 if big else .26, pan, "bell")
        tone(channels, start + .011, note - 12, .26, .15 if big else .11, -.18 * pan, brass)
        # Three pitched lights per burst, above the melody, without a crack or thump.
        for j, interval in enumerate((12, 19, 24)):
            tone(channels, start + .033 + j * .034, note + interval,
                 .17 + j * .02, (.040 - j * .008) * rng.uniform(.84, 1.12),
                 max(-.72, min(.72, pan + rng.uniform(-.20, .20))), "bell")
    for start, bass, chord, life, intensity in (
        (.10, key - 12, (0, 4, 7), .33, .11),
        (.49, key - 15, (5, 9, 12), .30, .09),
        (.83, key - 17, (7, 11, 14), .32, .095),
        (1.17, key - 12, (0, 4, 7, 12, 14), .81, .17),
    ):
        tone(channels, start, bass, life, intensity * .9, 0.0, "silk")
        for i, interval in enumerate(chord):
            tone(channels, start + (i * .012 if big else i * .027), key + interval,
                 life - i * .023, intensity * (1 - i * .105), (i % 2 - .5) * .47,
                 brass if i < 3 else "bell")
    # A little stereo room, no recorded ambience or explosive layers.
    dry = [samples[:] for samples in channels]
    for delay, level in ((.057, .145), (.102, .093), (.149, .056)):
        offset = round(delay * RATE)
        for ch in range(2):
            for i in range(offset, len(channels[ch])):
                channels[ch][i] += dry[1 - ch][i - offset] * level
    peak = max(max(abs(v) for v in samples) for samples in channels)
    scale = 10 ** (-8 / 20) / peak
    samples = array("h")
    for i, (l, r) in enumerate(zip(*channels)):
        end = min(1.0, (len(channels[0]) - 1 - i) / (.11 * RATE))
        samples.extend((round(l * scale * end * 32767), round(r * scale * end * 32767)))
    if byteorder == "big":
        samples.byteswap()
    with wave.open(str(path), "wb") as handle:
        handle.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
        handle.writeframes(samples.tobytes())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=Path(__file__).resolve().parents[1] / "build/sfx-review-previews")
    out = parser.parse_args().output_dir
    out.mkdir(parents=True, exist_ok=True)
    render(out / "F4-star-parade.wav", False)
    render(out / "F5-grand-finale.wav", True)


if __name__ == "__main__":
    main()

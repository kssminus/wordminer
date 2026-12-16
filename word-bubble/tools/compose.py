#!/usr/bin/env python3
"""Render the original music and SFX. Needs Python 3 and ffmpeg (Vorbis)."""
from array import array
from math import exp, sin, tau
from pathlib import Path
import random
import subprocess
import sys
import wave

OUT = Path(__file__).resolve().parents[1] / 'assets' / 'sound'
RATE = 24000
BEAT = 60 / 96


def buffer(duration):
    return array('f', [0]) * round(RATE * duration)


def tone(track, start, length, freq, gain, *, bend=0, attack=.004, decay=6, overtone=2, air=0):
    # Linear pitch sweeps for drops. Long notes wrap over the loop boundary.
    offset = round(RATE * start)
    rng = random.Random(offset)
    for i in range(round(RATE * length)):
        t = i / RATE
        phase = tau * (freq + .5 * t / length * bend) * t
        env = min(1, t / attack, (length - t) / .033) * exp(-decay * t)
        value = sin(phase) + .19 * sin(overtone * phase) * exp(-9 * t)
        if air:
            value += air * rng.uniform(-1, 1) * exp(-16 * t)
        track[(offset + i) % len(track)] += value * env * gain


def chime(track, start, note, length, gain):
    tone(track, start, length, 440 * 2 ** ((note - 69) / 12), gain, overtone=3.96, decay=3.8)


def samples(source):
    gain = 19600 / max(abs(x) for x in source)
    pcm = array('h', (round(x * gain) for x in source))
    if sys.byteorder == 'big':
        pcm.byteswap()
    return pcm.tobytes()


def effects():
    # start, length, initial Hz, volume, pitch change in Hz, breath
    drops = {
        'bounce': [(0, .11, 275, .8, 355, .02)],
        'pop': [(0, .09, 470, 1, 790, .14), (.036, .12, 880, .4, 640, .05)],
        'big': [(0, .16, 165, 1, 520, .2), (.046, .11, 520, .63, 385, .1),
                (.082, .12, 890, .43, 225, .03)],
        'wrong': [(0, .29, 195, .6, 490, .25), (.18, .19, 495, .4, -209, .06)],
        'click': [(0, .066, 744, 1, -166, .03)],
    }
    tunes = {
        'fill': (.065, [79, 84]),
        'complete': (.095, [72, 76, 79, 84]),
        'score': (.040, [84, 91, 96]),
        'warning': (.135, [74, 71]),
        'win': (.125, [72, 76, 79, 84, 81, 84, 88, 91]),
        'lose': (.16, [79, 76, 74, 72]),
    }
    for name in drops.keys() | tunes.keys():
        if name in drops:
            sound = buffer(max(t + length for t, length, *_ in drops[name]) + .012)
            for t, length, freq, vol, bend, air in drops[name]:
                tone(sound, t, length, freq, vol, bend=bend, air=air,
                     attack=.065 if name == 'wrong' else .002)
        else:
            spacing, notes = tunes[name]
            tail = .78 if name in ('lose', 'win', 'score') else .4
            sound = buffer((len(notes) - 1) * spacing + tail)
            for i, note in enumerate(notes):
                chime(sound, spacing * i, note, tail, .48 + .07 * i)
        with wave.open(str(OUT / (name + '.wav')), 'wb') as file:
            file.setparams((1, 2, RATE, 0, 'NONE', ''))
            file.writeframes(samples(sound))


def meadow():
    # Four four-bar phrases in C. The rests let speech cut through the arrangement.
    bars = [
        (48, [60, 64, 67, 71], [(0, 76), (.6, 79), (1, 81), (2, 79), (3.6, 76)]),
        (45, [60, 64, 67, 69], [(0, 72), (1, 76), (2.6, 74)]),
        (41, [57, 60, 64, 67], [(0, 69), (.6, 72), (1, 76), (2, 79)]),
        (43, [59, 62, 67, 69], [(.6, 74), (1, 71), (2, 67)]),
        (48, [60, 64, 67, 71], [(0, 76), (.6, 79), (1, 81), (2, 84), (3.6, 83)]),
        (45, [60, 64, 67, 69], [(0, 81), (1.6, 76), (2, 72)]),
        (50, [60, 62, 65, 69], [(0, 74), (1, 77), (2.6, 76)]),
        (43, [59, 62, 67, 69], [(0, 74), (2, 79)]),
        (41, [57, 60, 64, 69], [(0, 81), (.6, 84), (1, 86), (2.6, 84)]),
        (40, [55, 59, 62, 67], [(0, 83), (1, 79), (3, 76)]),
        (50, [57, 60, 62, 65], [(.6, 77), (1, 81), (2, 79), (3.6, 77)]),
        (43, [59, 62, 67, 69], [(0, 74), (2.6, 71)]),
        (48, [60, 64, 67, 71], [(0, 76), (.6, 79), (1, 81), (2, 79), (3.6, 76)]),
        (45, [60, 64, 67, 69], [(0, 72), (1, 76), (2, 81), (3.6, 79)]),
        (43, [59, 62, 65, 67], [(0, 77), (1.6, 76), (2, 74)]),
        (48, [60, 64, 67, 69], [(0, 72)]),
    ]
    left, right = [buffer(len(bars) * 4 * BEAT) for _ in range(2)]
    for bar, (bass, chord, melody) in enumerate(bars):
        start = bar * 4 * BEAT
        for channel in (left, right):
            for beat, note in [(0, bass), (2, bass + 7)]:
                tone(channel, start + beat * BEAT, 1.05, 440 * 2 ** ((note - 69) / 12),
                     .45 if not beat else .28, attack=.022, decay=3.3)
            for i, note in enumerate(chord):
                if (channel is left) == (i % 2 == 0):
                    tone(channel, start + .014 * i, 2.6, 440 * 2 ** ((note - 69) / 12),
                         .12, attack=.23, decay=.87)
            for beat, note in melody:
                chime(channel, start + beat * BEAT, note, 1.23, .43)
        for i, beat in enumerate([.6, 1.6, 2.6, 3.6]):
            chime(left if i % 2 else right, start + beat * BEAT, chord[i], .55, .16)
    # Cross-channel echoes wrap too, keeping the transition continuous.
    pcm = array('f')
    for i in range(len(left)):
        for a, b in ((left, right), (right, left)):
            pcm.append(.8*a[i] + .2*b[i] + .12*b[i - 3700] + .09*a[i - 7500])
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-f', 's16le', '-ar', str(RATE),
                    '-ac', '2', '-i', 'pipe:0', '-c:a', 'vorbis', '-strict', 'experimental',
                    '-b:a', '64k', '-fflags', '+bitexact', str(OUT / 'meadow.ogg')],
                   input=samples(pcm), check=True)


if __name__ == '__main__':
    OUT.mkdir(exist_ok=True, parents=True)
    effects()
    meadow()

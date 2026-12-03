"""Build the original, loopable Dusk Watch bed used in Word Defense."""
from array import array
import math
from pathlib import Path
import subprocess
import sys
import tempfile
import wave

RATE = 24000
BEAT = 60 / 84
BARS = 16
FRAMES = round(BARS * 4 * BEAT * RATE)
LEFT = array('f', [0]) * FRAMES
RIGHT = array('f', [0]) * FRAMES
HARMONY = [
    (45, 57, 60, 64), (41, 53, 57, 60), (48, 55, 60, 64), (43, 55, 59, 62),
    (45, 57, 60, 64), (48, 55, 60, 64), (38, 53, 57, 62), (40, 56, 59, 64),
    (45, 57, 60, 64), (41, 53, 57, 60), (48, 55, 60, 64), (43, 55, 59, 62),
    (38, 53, 57, 62), (41, 53, 57, 60), (40, 56, 59, 64), (40, 52, 57, 59),
]
MELODY = {
    0: [(0.0, 69), (2.5, 72)], 1: [(1.0, 67)], 2: [(1.5, 64), (3.0, 67)],
    4: [(0.0, 69), (2.0, 76)], 5: [(1.5, 72)], 6: [(2.0, 74)], 7: [(0.5, 71)],
    8: [(0.0, 69), (2.5, 72)], 9: [(1.0, 67), (2.5, 65)], 10: [(1.5, 64)],
    11: [(2.5, 67)], 12: [(0.0, 65), (2.0, 74)], 13: [(1.0, 72)],
    14: [(1.0, 71), (2.5, 68)], 15: [(1.5, 69)],
}


def add(beat, length, note, strength, pan, patch):
    start = round(beat * BEAT * RATE)
    frequency = 440 * 2 ** ((note - 69) / 12)
    inc = math.tau * frequency / RATE
    attack = 0.35 if patch == 'bowed' else 0.018
    release = 0.7 if patch == 'bowed' else 0.18
    end = round(length * BEAT * RATE)
    lp, rp = math.sqrt(0.5 - pan / 2), math.sqrt(0.5 + pan / 2)
    for n in range(end):
        t = n / RATE
        phase = n * inc
        env = min(1.0, t / attack, (end - n) / (RATE * release))
        if patch == 'bowed':
            signal = (math.sin(phase + 0.6 * math.sin(t * 4.8)) + 0.18 * math.sin(2 * phase)) * (0.88 + 0.12 * math.sin(3.3 * t))
        else:
            signal = (math.sin(phase) + 0.29 * math.sin(2.005 * phase) + 0.12 * math.sin(3.99 * phase) * math.exp(-11 * t)) * math.exp(-t * (3.5 if patch == 'harp' else 2.2))
        v = strength * env * signal
        idx = (start + n) % FRAMES
        LEFT[idx] += lp * v
        RIGHT[idx] += rp * v


for bar, (bass, *chord) in enumerate(HARMONY):
    at = bar * 4
    add(at - .19, 4.5, bass - 12, .075, -.10, 'bowed')
    add(at + .34, 3.7, chord[0], .018, .24, 'bowed')
    for k, idx in enumerate((0, 1, 2, 1, 0, 2)):
        add(at + (0.0, .75, 1.5, 2.0, 2.75, 3.5)[k], 1.8, chord[idx], .032 if k % 2 else .043, (-.34 if k % 2 else .22), 'harp')
    for offset, note in MELODY.get(bar, []):
        add(at + offset, 2.5, note, .050, -.17, 'bell')
        add(at + offset + .32, 1.7, note, .016, .41, 'bell')

# Overlapping note tails wrap at the boundary to keep it a continuous loop.
frames = array('h')
for l, r in zip(LEFT, RIGHT):
    frames.extend((round(l * 29000), round(r * 29000)))
if sys.byteorder != 'little':
    frames.byteswap()
destination = Path(__file__).resolve().parents[1] / 'assets/music/dusk-watch.ogg'
destination.parent.mkdir(parents=True, exist_ok=True)
with tempfile.TemporaryDirectory() as tmp:
    wav = Path(tmp) / 'mix.wav'
    with wave.open(str(wav), 'wb') as out:
        out.setparams((2, 2, RATE, 0, 'NONE', 'not compressed'))
        out.writeframes(frames.tobytes())
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(wav), '-c:a', 'vorbis', '-strict', 'experimental', '-q:a', '4', '-metadata', 'title=Dusk Watch', str(destination)], check=True)
print(destination)

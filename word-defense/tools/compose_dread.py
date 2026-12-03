"""Compose and encode two original, seamless Word Defense loops.

No source samples, plug-ins, or Python packages. Requires FFmpeg with the native
Vorbis encoder. Voices and filtered noise are scheduled onto a circular mix so
release tails and phrase pickups continue naturally across the wrap point.
"""

from array import array
from math import exp, log10, sin, sqrt, tau
from pathlib import Path
from random import Random
import subprocess
import sys
import tempfile
import wave

RATE = 24000
OUT = Path(__file__).resolve().parents[1] / "assets" / "music"


class Score:
    def __init__(self, bpm, bars):
        self.beat = 60.0 / bpm
        self.frames = round(self.beat * bars * 4 * RATE)
        self.left = array("f", [0]) * self.frames
        self.right = array("f", [0]) * self.frames
        self.random = Random(48370 + bpm)

    def voice(self, at, beats, note, gain, pan, patch, detune=1.0):
        start = round(at * self.beat * RATE)
        length = round(beats * self.beat * RATE)
        hz = 440.0 * 2 ** ((note - 69) / 12) * detune
        phase_step = tau * hz / RATE
        lp, rp = gain * sqrt(0.5 - pan * 0.5), gain * sqrt(0.5 + pan * 0.5)
        left, right, total = self.left, self.right, self.frames
        random = self.random.random
        noise = 0.0
        drum_pitch = hz * 1.28
        for i in range(length):
            t = i / RATE
            phase = phase_step * i
            if patch == "drone":
                env = min(1.0, t * 0.97, (length - i) / (RATE * 1.15))
                drift = 0.65 * sin(t * 1.11 + note * 0.23)
                sig = (
                    sin(phase + drift) + 0.42 * sin(2.003 * phase + 0.9 * drift)
                    + 0.14 * sin(3.0 * phase - 0.5 * drift)
                ) * (0.79 + 0.21 * sin(t * 2.12 + note * 0.06))
            elif patch == "scrape":
                env = min(1.0, t / 0.44, (length - i) / (RATE * 0.68))
                noise += (random() * 2.0 - 1.0 - noise) * 0.077
                sig = (0.58 * sin(phase + 2.15 * sin(phase * 0.497 + t * 1.7))
                       + 0.22 * sin(phase * 1.009 + t * 0.41)) * (0.70 + noise) + noise * 1.8
            elif patch == "ostinato":
                env = min(1.0, t * 102.0, (length - i) / (RATE * 0.055)) * exp(-t * 9.4)
                sig = 0.79 * sin(phase) + 0.36 * sin(2.002 * phase) + 0.20 * sin(3.012 * phase) * exp(-t * 11.2)
            elif patch == "brush":
                env = min(1.0, t * 68.0, (length - i) / (RATE * 0.095)) * exp(-t * 8.2)
                noise += (random() * 2.0 - 1.0 - noise) * 0.17
                sig = 1.35 * noise + 0.12 * sin(phase) + 0.10 * sin(phase * 1.41)
            else:
                # Deep skin drum with a short pitch fall and a filtered material contact.
                env = min(1.0, t * 122.0, (length - i) / (RATE * 0.09)) * exp(-t * 8.9)
                drum_phase = phase + tau * drum_pitch * (1 - exp(-t * 29.0)) / 29.0
                noise += (random() * 2.0 - 1.0 - noise) * 0.22
                sig = sin(drum_phase) * 0.83 + sin(2.16 * drum_phase) * 0.31 * exp(-t * 10.0) + noise * 0.31 * exp(-t * 15.0)
            index = (start + i) % total
            sample = sig * env
            left[index] += sample * lp
            right[index] += sample * rp

    def write(self, name, title, target_db):
        rms = sqrt(sum(l * l + r * r for l, r in zip(self.left, self.right)) / (2 * self.frames))
        peak = max(max(map(abs, self.left)), max(map(abs, self.right)))
        gain = min(10 ** (target_db / 20.0) / max(0.0001, rms), 0.64 / max(0.0001, peak))
        stereo = array("h")
        for l, r in zip(self.left, self.right):
            stereo.extend((round(l * gain * 32767.0), round(r * gain * 32767.0)))
        if sys.byteorder != "little":
            stereo.byteswap()
        OUT.mkdir(parents=True, exist_ok=True)
        destination = OUT / name
        with tempfile.TemporaryDirectory() as working:
            path = Path(working) / "ring.wav"
            with wave.open(str(path), "wb") as wav:
                wav.setparams((2, 2, RATE, 0, "NONE", "not compressed"))
                wav.writeframes(stereo.tobytes())
            subprocess.run([
                "ffmpeg", "-v", "error", "-y", "-i", str(path), "-c:a", "vorbis",
                "-strict", "experimental", "-q:a", "5", "-metadata", f"title={title}",
                "-metadata", "comment=Original procedural composition for Word Defense", str(destination),
            ], check=True)
        print(f"{destination.name}: {self.frames / RATE:.4f}s, peak {20 * log10(peak * gain):.1f} dBFS, RMS {20 * log10(rms * gain):.1f} dBFS")


def dread_watch():
    s = Score(64, 12)
    beds = [
        (38, 45, 56), (38, 44, 51), (38, 45, 53), (37, 44, 53),
        (38, 45, 56), (38, 44, 57), (39, 45, 56), (38, 43, 49),
        (38, 45, 53), (37, 44, 53), (39, 44, 56), (38, 43, 49),
    ]
    for j, (root, bending, distant) in enumerate(beds):
        at = j * 4
        s.voice(at - 0.45, 5.5, root, 0.12, 0.0, "drone")
        s.voice(at + 0.05, 4.9, bending, 0.049, -0.27, "drone", 0.992)
        s.voice(at + 1.21, 3.6, distant, 0.030, 0.34, "scrape", 1.003)
        s.voice(at + (0.31 if j % 2 == 0 else 1.64), 1.14, 34 + int(j in (5, 9)), 0.092, 0.02, "drum")
        if j in (1, 4, 7, 11):
            s.voice(at + 2.85, 1.02, 36, 0.055, -0.10, "drum")
        if j in (2, 5, 8, 11):
            s.voice(at - 0.61, 2.72, root + 12, 0.048, -0.33 if j % 2 else 0.26, "scrape", 1.015)
    s.write("dread-watch.ogg", "Dread Watch", -20.0)


def boss_siege():
    s = Score(120, 16)
    patterns = [
        (38, 38, 41, 38, 44, 38, 37, 41), (38, 38, 41, 38, 46, 44, 41, 37),
        (38, 38, 44, 38, 41, 38, 37, 44), (41, 41, 44, 41, 46, 44, 37, 38),
        (38, 38, 41, 38, 44, 38, 37, 41), (38, 38, 41, 37, 38, 41, 44, 38),
        (39, 39, 44, 39, 42, 39, 37, 44), (38, 38, 41, 37, 38, 41, 44, 37),
    ]
    for j in range(16):
        at = j * 4
        pattern = patterns[j % len(patterns)]
        s.voice(at - 0.2, 4.95, pattern[0] - 2, 0.082, 0.04, "drone")
        s.voice(at + 0.54, 4.5, 51 if j % 4 == 3 else 56, 0.047, 0.24, "scrape", 0.995)
        for k, note in enumerate(pattern):
            gain = 0.125 if k in (0, 4) else 0.082 if k in (1, 5, 7) else 0.10
            s.voice(at + k * 0.5, 0.69, note, gain, 0.09 if k % 2 else -0.06, "ostinato")
        drums = (0.0, 1.5, 2.0, 3.0, 3.5) if j % 2 else (0.0, 0.75, 2.0, 3.25)
        for k, beat in enumerate(drums):
            low = k == 0 or beat == 2.0
            s.voice(at + beat, 0.91, 32 if low else 41 + (j + k) % 4,
                    0.162 if low else 0.071, 0.0 if low else -0.24, "drum")
        for beat in (1.0, 3.0):
            s.voice(at + beat, 0.64, 48, 0.054 if j % 4 != 3 else 0.062, 0.26, "brush")
        if j % 4 == 3:
            s.voice(at + 2.23, 2.42, 49 + (j // 4) % 2, 0.06, -0.25, "scrape")
    s.write("boss-siege.ogg", "Boss Siege", -16.7)


if __name__ == "__main__":
    dread_watch()
    boss_siege()

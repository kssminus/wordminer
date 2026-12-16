"""Render the boss's last groan from the bundled CC0 growl and a falling vowel."""
from math import cos, exp, pi, sin, tanh, tau
from pathlib import Path
from random import Random
import struct
import wave

SFX = Path(__file__).resolve().parents[1] / "assets" / "sfx"
RATE = 24000
DURATION = 1.68


def ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


class Formant:
    """A damped resonance with a moving center frequency."""

    def __init__(self, bandwidth):
        self.r = exp(-pi * bandwidth / RATE)
        self.y1 = self.y2 = 0.0

    def filter(self, x, hz):
        angle = tau * hz / RATE
        y = (1 - self.r) * sin(angle) * x + 2 * self.r * cos(angle) * self.y1 - self.r**2 * self.y2
        self.y2, self.y1 = self.y1, y
        return y


def render():
    with wave.open(str(SFX / "boss-colossal-growl.wav"), "rb") as src:
        assert src.getparams()[:3] == (1, 2, RATE)
        growl = struct.unpack(f"<{src.getnframes()}h", src.readframes(src.getnframes()))

    rng = Random(2701)
    throat, mouth, rasp = Formant(125), Formant(160), Formant(360)
    phase = position = jitter = 0.0
    samples = []
    for i in range(round(DURATION * RATE)):
        t = i / RATE
        # A brief cry opens into a chesty groan, then breaks into a second breath.
        attack = ease(t / 0.075)
        fall = ease((t - 0.11) / 1.12)
        breath = ease((t - 0.83) / 0.15) * (1 - ease((t - 0.98) / 0.52))
        level = attack * (1 - 0.68 * ease((t - 0.44) / 0.41) + 0.36 * breath)
        level *= 1 - ease((t - 1.04) / 0.47)
        jitter = jitter * 0.992 + rng.uniform(-0.28, 0.28)
        hz = 107 + 44 * attack - 98 * fall + 8 * breath + 3 * sin(32 * t) + jitter
        phase += hz / RATE
        pulse = exp(-9 * (phase % 1.0)) * (1 + 0.44 * sin(pi * phase + 1.2))
        air = rng.uniform(-1, 1) * (0.105 + 0.16 * fall)
        vowel = throat.filter(pulse + air, 660 - fall * 270)
        vowel += 0.64 * mouth.filter(pulse + air, 1060 - fall * 360)
        vowel += 0.22 * rasp.filter(pulse + air, 2020 - fall * 430)
        voice = 5.5 * vowel + 0.105 * sin(tau * phase)
        # Slow the recorded texture independently of the vowel's pitch.
        position += 1.23 - 0.70 * ease(t / 0.95)
        j = int(position)
        texture = 0.0
        if j + 1 < len(growl):
            texture = (growl[j] + (position - j) * (growl[j + 1] - growl[j])) / 32768
        samples.append(level * tanh(voice + 1.45 * texture))

    # Short, diffuse tail. Use only the dry voice as the source for echoes.
    mixed = samples.copy()
    for delay, gain in [(0.041, 0.16), (0.073, -0.12), (0.127, 0.085), (0.172, 0.05)]:
        offset = round(RATE * delay)
        for i in range(offset, len(samples)):
            mixed[i] += gain * samples[i - offset]
    peak = max(map(abs, mixed))
    pcm = [round(23197 * x / peak) for x in mixed]
    with wave.open(str(SFX / "boss-defeat.wav"), "wb") as out:
        out.setparams((1, 2, RATE, 0, "NONE", "not compressed"))
        out.writeframes(struct.pack(f"<{len(pcm)}h", *pcm))


if __name__ == "__main__":
    render()

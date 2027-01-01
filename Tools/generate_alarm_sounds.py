"""Generate the bundled long alarm tones.

Every file is mono 16-bit PCM WAV at 22.05 kHz and shorter than 30 seconds so
it works both as an iOS notification sound and as an AlarmKit custom alarm.
Run from the repository root: python Tools/generate_alarm_sounds.py
"""

from __future__ import annotations

import math
import struct
import wave
from pathlib import Path

RATE = 22_050
DURATION = 28.8
OUTPUT = Path(__file__).resolve().parents[1] / "App" / "Sounds"


def silence(seconds: float) -> list[float]:
    return [0.0] * round(seconds * RATE)


def tone(frequency: float, seconds: float, gain: float, harmonic: float = 0.0) -> list[float]:
    count = round(seconds * RATE)
    attack = min(round(0.006 * RATE), count // 3)
    release = min(round(0.012 * RATE), count // 3)
    samples: list[float] = []
    for index in range(count):
        envelope = 1.0
        if index < attack:
            envelope = index / max(attack, 1)
        elif index >= count - release:
            envelope = (count - 1 - index) / max(release, 1)
        phase = 2.0 * math.pi * frequency * index / RATE
        value = math.sin(phase) + harmonic * math.sin(3.0 * phase)
        samples.append(gain * envelope * value / (1.0 + harmonic))
    return samples


def bell(frequency: float, seconds: float, gain: float) -> list[float]:
    count = round(seconds * RATE)
    samples: list[float] = []
    for index in range(count):
        elapsed = index / RATE
        attack = min(index / max(round(0.008 * RATE), 1), 1.0)
        decay = math.exp(-elapsed * 4.2)
        phase = 2.0 * math.pi * frequency * elapsed
        value = (
            math.sin(phase)
            + 0.32 * math.sin(2.0 * phase)
            + 0.12 * math.sin(3.0 * phase)
        )
        samples.append(gain * attack * decay * value / 1.44)
    return samples


def mix_into(target: list[float], source: list[float], start_seconds: float) -> None:
    start = round(start_seconds * RATE)
    for offset, sample in enumerate(source):
        if start + offset < len(target):
            target[start + offset] += sample


def normalize(samples: list[float], peak: float = 0.82) -> list[float]:
    highest = max((abs(sample) for sample in samples), default=1.0)
    if highest <= peak:
        return samples
    factor = peak / highest
    return [sample * factor for sample in samples]


def write_wave(name: str, samples: list[float]) -> None:
    OUTPUT.mkdir(parents=True, exist_ok=True)
    frame_count = round(DURATION * RATE)
    samples = normalize(samples[:frame_count] + [0.0] * max(0, frame_count - len(samples)))
    with wave.open(str(OUTPUT / name), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(b"".join(struct.pack("<h", max(-32767, min(32767, round(sample * 32767)))) for sample in samples))


def classic_alarm() -> list[float]:
    cycle = 1.20
    beep = tone(880.0, 0.18, 0.70, harmonic=0.22)
    gap = silence(0.08)
    pulse = beep + gap + beep + gap + beep
    period = pulse + silence(cycle - len(pulse) / RATE)
    samples: list[float] = []
    while len(samples) < round(DURATION * RATE):
        samples.extend(period)
    return samples


def beacon_alarm() -> list[float]:
    cycle = 1.65
    low = tone(659.25, 0.24, 0.68, harmonic=0.18)
    high = tone(987.77, 0.24, 0.68, harmonic=0.18)
    shorter_gap = silence(0.09)
    pulse = low + shorter_gap + high + silence(0.18) + low + shorter_gap + high
    period = pulse + silence(cycle - len(pulse) / RATE)
    samples: list[float] = []
    while len(samples) < round(DURATION * RATE):
        samples.extend(period)
    return samples


def gentle_alarm() -> list[float]:
    cycle = 2.40
    period = silence(cycle)
    notes = [523.25, 659.25, 783.99, 1046.50]
    for index, frequency in enumerate(notes):
        mix_into(period, bell(frequency, 1.15, 0.58), index * 0.26)
    samples: list[float] = []
    while len(samples) < round(DURATION * RATE):
        samples.extend(period)
    return samples


def main() -> None:
    write_wave("alarm.wav", classic_alarm())
    write_wave("beacon.wav", beacon_alarm())
    write_wave("gentle.wav", gentle_alarm())
    for name in ("alarm.wav", "beacon.wav", "gentle.wav"):
        path = OUTPUT / name
        print(f"{name}: {path.stat().st_size / 1_048_576:.2f} MiB, {DURATION:.1f} seconds")


if __name__ == "__main__":
    main()

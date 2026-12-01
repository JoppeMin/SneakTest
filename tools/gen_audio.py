"""Generates the short procedural sound effects used by the project.

Run with:  python tools/gen_audio.py
Outputs 16-bit mono 44.1 kHz WAVs into res://audio/.
"""

import os
import wave
import numpy as np

SR = 44100
OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "audio")
rng = np.random.default_rng(1234)


def lowpass(x, k):
    ker = np.ones(int(k)) / float(k)
    return np.convolve(x, ker, mode="same")


def highpass(x, k):
    return x - lowpass(x, k)


def normalize(x, peak=0.9):
    m = np.max(np.abs(x))
    if m < 1e-8:
        return x
    return x * (peak / m)


def write_wav(name, sig):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, name)
    sig = np.clip(sig, -1.0, 1.0)
    data = (sig * 32767.0).astype(np.int16)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("wrote", path, "(", len(sig), "samples )")


def footstep(base_hz, duration, noise_amt, dull):
    n = int(SR * duration)
    t = np.arange(n) / SR
    freq = base_hz * np.exp(-t * 6.0) + base_hz * 0.45
    thump = np.sin(2.0 * np.pi * np.cumsum(freq) / SR) * np.exp(-t * 34.0)
    noise = lowpass(rng.standard_normal(n), dull) * np.exp(-t * 48.0)
    sig = 0.75 * thump + noise_amt * noise
    # tiny attack ramp to avoid a click
    attack = np.minimum(t / 0.004, 1.0)
    return normalize(sig * attack)


def gunshot():
    n = int(SR * 0.20)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    crack = highpass(noise, 3) * np.exp(-t * 65.0)
    body = lowpass(noise, 7) * np.exp(-t * 26.0)
    thump = np.sin(2.0 * np.pi * 68.0 * t) * np.exp(-t * 38.0)
    sig = 0.85 * crack + 0.7 * body + 0.55 * thump
    attack = np.minimum(t / 0.0015, 1.0)
    return normalize(sig * attack)


def enemy_alert():
    n = int(SR * 0.38)
    t = np.arange(n) / SR
    freq = 230.0 * np.exp(-t * 3.2) + 95.0
    tone = np.sin(2.0 * np.pi * np.cumsum(freq) / SR)
    tremolo = 0.65 + 0.35 * np.sin(2.0 * np.pi * 26.0 * t)
    hiss = lowpass(rng.standard_normal(n), 22) * 0.25
    env = np.minimum(t / 0.02, 1.0) * np.exp(-t * 5.5)
    return normalize((tone * tremolo + hiss) * env)


def throw_impact():
    n = int(SR * 0.22)
    t = np.arange(n) / SR
    freq = 150.0 * np.exp(-t * 5.0) + 60.0
    thump = np.sin(2.0 * np.pi * np.cumsum(freq) / SR) * np.exp(-t * 22.0)
    noise = lowpass(rng.standard_normal(n), 8) * np.exp(-t * 30.0)
    sig = 0.8 * thump + 0.6 * noise
    attack = np.minimum(t / 0.003, 1.0)
    return normalize(sig * attack)


def trap_alarm():
    n = int(SR * 0.7)
    t = np.arange(n) / SR
    tone = np.zeros(n)
    for k in range(4):
        start = int(k * 0.175 * SR)
        end = min(int((k + 1) * 0.175 * SR), n)
        f = 520.0 if k % 2 == 0 else 390.0
        tt = t[start:end] - t[start]
        tone[start:end] = np.sin(2.0 * np.pi * f * tt) * np.minimum(tt / 0.01, 1.0)
    noise = lowpass(rng.standard_normal(n), 30) * 0.12
    env = np.exp(-t * 1.2)
    return normalize((tone + noise) * env)


if __name__ == "__main__":
    write_wav("footstep_player.wav", footstep(120.0, 0.13, 0.5, 12))
    write_wav("footstep_enemy.wav", footstep(90.0, 0.16, 0.65, 18))
    write_wav("gunshot.wav", gunshot())
    write_wav("enemy_alert.wav", enemy_alert())
    write_wav("throw_impact.wav", throw_impact())
    write_wav("trap_alarm.wav", trap_alarm())

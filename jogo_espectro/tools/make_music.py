#!/usr/bin/env python3
"""Gera music/demo.wav (musica sintetica de 24 s, 120 BPM, loop) so com numpy + wave.
Cada instrumento ocupa uma faixa de frequencia diferente, para o espectro ficar bem visivel:
  bumbo (grave) | baixo | caixa (medio) | arpejo (medio/agudo) | chimbal (agudo)"""
import wave
import numpy as np

SR = 22050
BPM = 120
BEAT = 60.0 / BPM
BARS = 12
N = int(SR * BEAT * 4 * BARS)
out = np.zeros(N)
rng = np.random.default_rng(1)


def add(sig, t0):
    i = int(t0 * SR)
    j = min(N, i + len(sig))
    if i < N:
        out[i:j] += sig[: j - i]


def kick():
    t = np.arange(int(0.35 * SR)) / SR
    f = 45 + 90 * np.exp(-t * 30)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9) * 0.9


def snare():
    t = np.arange(int(0.2 * SR)) / SR
    noise = rng.standard_normal(len(t))
    noise = noise - np.convolve(noise, np.ones(8) / 8, mode="same")  # tira o grave
    return (noise * 0.5 + np.sin(2 * np.pi * 190 * t) * 0.4) * np.exp(-t * 22) * 0.6


def hat():
    t = np.arange(int(0.06 * SR)) / SR
    noise = rng.standard_normal(len(t))
    noise = noise - np.convolve(noise, np.ones(4) / 4, mode="same")
    return noise * np.exp(-t * 70) * 0.35


def tone(freq, dur, kind="sine", vol=0.3):
    t = np.arange(int(dur * SR)) / SR
    if kind == "square":
        s = np.sign(np.sin(2 * np.pi * freq * t)) * 0.5 + np.sin(2 * np.pi * freq * t) * 0.5
    else:
        s = np.sin(2 * np.pi * freq * t)
    env = np.minimum(1, t * 200) * np.exp(-t * 4)
    return s * env * vol


bass_notes = [55.0, 55.0, 73.4, 65.4]            # A1 A1 D2 C2 (por compasso)
arp = [440.0, 523.3, 659.3, 784.0, 880.0, 784.0, 659.3, 523.3]
for bar in range(BARS):
    t_bar = bar * 4 * BEAT
    for b in range(4):
        add(kick(), t_bar + b * BEAT)
    if bar >= 2:
        add(tone(bass_notes[bar % 4], BEAT * 2, "sine", 0.45), t_bar)
        add(tone(bass_notes[bar % 4], BEAT * 2, "sine", 0.45), t_bar + 2 * BEAT)
    if bar >= 4:
        add(snare(), t_bar + BEAT)
        add(snare(), t_bar + 3 * BEAT)
        for k in range(8):
            add(hat(), t_bar + k * BEAT / 2)
    if bar >= 6:
        for k in range(8):
            add(tone(arp[k] * (2 if bar >= 9 else 1), BEAT / 2, "square", 0.12), t_bar + k * BEAT / 2)

out = out / np.max(np.abs(out)) * 0.85
pcm = (out * 32767).astype("<i2")
with wave.open("music/demo.wav", "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(SR)
    w.writeframes(pcm.tobytes())
print("music/demo.wav gerado:", N / SR, "s")

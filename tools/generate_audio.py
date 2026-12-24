#!/usr/bin/env python3
"""Synthesizes all original Pocket Chess sound effects and the looping ambient music.

No recorded or third-party samples are used. Output: WebAssets/audio/*.wav (bundled in the app).
"""
from __future__ import annotations

import math
import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "WebAssets" / "audio"
OUT.mkdir(parents=True, exist_ok=True)
SR = 44100
RNG = np.random.default_rng(22)


def t(duration: float) -> np.ndarray:
    return np.linspace(0, duration, int(SR * duration), endpoint=False, dtype=np.float32)


def env(n: int, attack: float = 0.004, decay: float = 6.0) -> np.ndarray:
    x = np.linspace(0, 1, n, dtype=np.float32)
    a = np.clip(x / max(attack, 1e-5), 0, 1)
    return a * np.exp(-decay * x)


def lowpass(sig: np.ndarray, cutoff: float) -> np.ndarray:
    # one-pole low pass; enough for soft noise shaping
    a = math.exp(-2 * math.pi * cutoff / SR)
    out = np.empty_like(sig)
    prev = 0.0
    for i, s in enumerate(sig):
        prev = (1 - a) * float(s) + a * prev
        out[i] = prev
    return out


def norm(sig: np.ndarray, peak: float = 0.86) -> np.ndarray:
    m = float(np.max(np.abs(sig))) or 1.0
    return np.clip(sig / m * peak, -1, 1)


def write(name: str, sig: np.ndarray, peak: float = 0.86):
    sig = norm(sig.astype(np.float32), peak)
    # 4 ms fade out to avoid trailing clicks
    fade = min(len(sig), int(SR * 0.006))
    sig[-fade:] *= np.linspace(1, 0, fade)
    pcm = (sig * 32767).astype(np.int16)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    print(f"{name}.wav  {len(sig)/SR:.2f}s")


def wood_knock(freq=170, dur=0.11, noise_amt=0.35, bright=1.0):
    ts = t(dur)
    n = len(ts)
    body = (np.sin(2 * np.pi * freq * ts) * 0.7 + np.sin(2 * np.pi * freq * 2.14 * ts) * 0.28 +
            np.sin(2 * np.pi * freq * 3.7 * bright * ts) * 0.14)
    nz = RNG.normal(0, 1, n).astype(np.float32)
    nz = lowpass(nz, 2400 * bright)
    e = env(n, 0.002, 11)
    return (body + nz * noise_amt * np.exp(-22 * ts / dur)) * e


def bell(freq, dur, amp=1.0, decay=4.2, shimmer=0.0):
    ts = t(dur)
    s = np.sin(2 * np.pi * freq * ts) + 0.35 * np.sin(2 * np.pi * freq * 2.01 * ts) * np.exp(-6 * ts) + \
        0.18 * np.sin(2 * np.pi * freq * 3.0 * ts) * np.exp(-9 * ts)
    if shimmer:
        s += shimmer * np.sin(2 * np.pi * freq * 4.02 * ts) * np.exp(-3 * ts) * np.sin(2 * np.pi * 7 * ts) * 0.3
    return s * amp * env(len(ts), 0.008, decay * 2.2)


def mix(sounds, dur):
    out = np.zeros(int(SR * dur), dtype=np.float32)
    for sig, start in sounds:
        i = int(start * SR)
        j = min(len(out), i + len(sig))
        if j > i:
            out[i:j] += sig[:j - i]
    return out


def whoosh(dur=0.5, f0=260, f1=1600, decay=4.5):
    ts = t(dur)
    n = len(ts)
    nz = RNG.normal(0, 1, n).astype(np.float32)
    # time-varying lowpass via crossfade of two filtered noises
    lo = lowpass(nz, f0)
    hi = lowpass(nz, f1)
    k = np.clip(ts / dur, 0, 1) ** 1.4
    sweep = lo * (1 - k) + hi * k
    hum = np.sin(2 * np.pi * (f0 + (f1 * 0.25) * (ts / dur) ** 0.7) * ts) * 0.35
    return (sweep * 1.3 + hum) * env(n, 0.08, decay)


def main():
    write("select", wood_knock(520, 0.045, 0.2, 1.4), 0.35)
    write("move", wood_knock(155, 0.12, 0.4, 1.0), 0.78)
    write("capture", mix([(wood_knock(95, 0.17, 0.55, 0.75), 0), (wood_knock(320, 0.07, 0.3, 1.5), 0.012)], 0.22), 0.92)
    write("castle", mix([(wood_knock(150, 0.11, 0.3), 0), (wood_knock(175, 0.11, 0.3), 0.10)], 0.24), 0.72)
    # check: two quick warning tones
    write("check", mix([(bell(880, 0.16, 0.8, 7), 0), (bell(1174.7, 0.26, 0.85, 5.5), 0.11)], 0.44), 0.72)
    # checkmate: rising major fanfare
    write("checkmate", mix([
        (bell(392.0, 0.5, 0.8, 4.0), 0.0), (bell(523.25, 0.6, 0.8, 3.8), 0.12),
        (bell(659.25, 0.8, 0.85, 3.2), 0.24), (bell(783.99, 0.9, 0.95, 2.8), 0.36),
        (bell(1046.5, 1.1, 0.55, 2.6, 0.4), 0.48), (wood_knock(100, 0.2, 0.4), 0.36),
    ], 1.7), 0.84)
    write("draw", mix([(bell(440, 0.25, 0.8, 6), 0), (bell(440, 0.3, 0.7, 5), 0.14)], 0.5), 0.6)
    write("error", mix([(bell(180, 0.13, 0.9, 9), 0), (bell(150, 0.16, 0.8, 8), 0.10)], 0.3), 0.55)
    # card activation: paper swipe + bright ping
    swipe = lowpass(RNG.normal(0, 1, int(SR * 0.16)).astype(np.float32), 3600) * env(int(SR * 0.16), 0.05, 3.5)
    write("card", mix([(swipe, 0.0), (bell(659.25, 0.4, 0.7, 4.5, 0.5), 0.07), (bell(987.77, 0.5, 0.55, 3.8, 0.5), 0.15)], 0.7), 0.7)
    # teleport whoosh + chime
    write("teleport", mix([(whoosh(0.55, 280, 2200, 3.6), 0.0), (bell(1318.5, 0.45, 0.5, 4.2, 0.5), 0.20)], 0.72), 0.76)
    # shield: low swelling pad and sparkle
    ts = t(0.85)
    pad = (np.sin(2 * np.pi * 196 * ts) + 0.6 * np.sin(2 * np.pi * 293.66 * ts) + 0.3 * np.sin(2 * np.pi * 392 * ts))
    sw = np.sin(2 * np.pi * (196 + 90 * ts) * ts)
    pad = (pad * 0.5 + sw * 0.25) * env(len(ts), 0.22, 3.0)
    write("shield", mix([(pad, 0.0), (bell(1568, 0.5, 0.3, 4.5, 0.6), 0.32)], 0.95), 0.68)
    # sniper: lock beep + sharp shot
    shot = lowpass(RNG.normal(0, 1, int(SR * 0.2)).astype(np.float32), 5200) * env(int(SR * 0.2), 0.001, 18)
    write("sniper", mix([(bell(1760, 0.09, 0.5, 10), 0.0), (bell(1760, 0.09, 0.5, 10), 0.11), (shot * 0.9 + wood_knock(70, 0.2, 0.2, 0.6), 0.24)], 0.62), 0.8)
    # cannon boom
    ts = t(0.55)
    boom = np.sin(2 * np.pi * (85 * np.exp(-ts * 2.2) + 38) * ts) * env(len(ts), 0.002, 5.5)
    nz = lowpass(RNG.normal(0, 1, len(ts)).astype(np.float32), 900) * env(len(ts), 0.001, 10)
    write("cannon", boom * 0.9 + nz * 0.9, 0.92)
    # promotion: rising arpeggio + shine
    write("promotion", mix([(bell(523.25, 0.35, 0.7, 4), 0.0), (bell(659.25, 0.4, 0.7, 4), 0.08),
                            (bell(783.99, 0.45, 0.8, 3.6), 0.16), (bell(1046.5, 0.75, 0.85, 3.0, 0.5), 0.24)], 1.0), 0.8)
    # glitch / chaos
    ts = t(0.32)
    gate = np.sign(np.sin(2 * np.pi * 38 * ts))
    nz = RNG.normal(0, 1, len(ts)).astype(np.float32) * gate
    gl = lowpass(nz, 2400) * env(len(ts), 0.01, 5)
    write("chaos", mix([(gl, 0.0), (bell(233.08, 0.35, 0.5, 6, 0.4), 0.08)], 0.45), 0.7)
    # music: 20-second calm loop in D dorian, generated as soft plucks over a warm pad.
    bpm = 72.0
    beat = 60.0 / bpm
    bars = 6
    dur = bars * 4 * beat
    music = np.zeros(int(SR * dur), dtype=np.float32)
    # chord progression i - VII - VI - iv - i - VII (Dm, C, Bb, Gm, Dm, C)
    chords = [
        [146.83, 174.61, 220.00, 293.66],
        [130.81, 164.81, 196.00, 261.63],
        [116.54, 146.83, 174.61, 233.08],
        [98.00, 116.54, 146.83, 196.00],
        [146.83, 174.61, 220.00, 329.63],
        [130.81, 196.00, 261.63, 329.63],
    ]
    arps = [
        [293.66, 349.23, 440.00, 587.33, 440.00, 349.23, 440.00, 523.25],
        [261.63, 329.63, 392.00, 523.25, 392.00, 329.63, 392.00, 493.88],
        [233.08, 293.66, 349.23, 466.16, 349.23, 293.66, 349.23, 440.00],
        [196.00, 233.08, 293.66, 392.00, 293.66, 233.08, 293.66, 349.23],
        [293.66, 349.23, 440.00, 587.33, 659.25, 587.33, 440.00, 349.23],
        [261.63, 329.63, 392.00, 523.25, 587.33, 523.25, 392.00, 329.63],
    ]
    for b in range(bars):
        bar_start = b * 4 * beat
        # warm pad for the bar
        pad_len = int(SR * 4 * beat)
        tloc = np.linspace(0, 4 * beat, pad_len, dtype=np.float32)
        pad = np.zeros(pad_len, dtype=np.float32)
        for f in chords[b % len(chords)]:
            pad += np.sin(2 * np.pi * f * tloc) * 0.08 + np.sin(2 * np.pi * f * 2 * tloc + 0.4) * 0.025
        pad *= np.clip(tloc / 0.8, 0, 1) * np.clip((4 * beat - tloc) / 0.9, 0, 1)
        i = int(bar_start * SR)
        music[i:i + pad_len] += pad
        for k, f in enumerate(arps[b % len(arps)]):
            start = bar_start + k * beat * 0.5
            sig = bell(f, beat * 1.8, 0.6 if k % 2 == 0 else 0.42, 3.8, 0.15)
            # add soft pluck transient
            pl = np.sin(2 * np.pi * f * 2 * t(0.03)) * env(int(SR * 0.03), 0.001, 20) * 0.16
            j = int(start * SR)
            if j < len(music):
                end = min(len(music), j + len(sig))
                music[j:end] += sig[:end - j]
                end2 = min(len(music), j + len(pl))
                music[j:end2] += pl[:end2 - j]
    # subtle stereo-free soft echo
    delay = int(SR * beat * 0.75)
    echo = np.zeros_like(music)
    echo[delay:] += music[:-delay] * 0.22
    music = music + echo
    # normalize gently, leaving headroom for UX sounds
    m = float(np.max(np.abs(music))) or 1.0
    music = (music / m * 0.62).astype(np.float32)
    fade = int(SR * 1.2)
    music[:fade] *= np.linspace(0, 1, fade)
    music[-fade:] *= np.linspace(1, 0, fade)
    with wave.open(str(OUT / "music.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((music * 32767).astype(np.int16).tobytes())
    print(f"music.wav  {len(music)/SR:.2f}s")


if __name__ == "__main__":
    main()

#!/usr/bin/env python3
"""Synthesizes all original Pocket Chess sound effects and the looping ambient music.

No recorded or third-party samples are used. Output: WebAssets/audio/*.wav (bundled in the app
and served to the Safari opponent). Every sound is layered from simple oscillators, shaped
noise and short echoes, then normalized with headroom.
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

NOTE = {
    "C": 261.63, "C#": 277.18, "D": 293.66, "D#": 311.13, "E": 329.63, "F": 349.23,
    "F#": 369.99, "G": 392.00, "G#": 415.30, "A": 440.00, "A#": 466.16, "B": 493.88,
}


def t(duration: float) -> np.ndarray:
    return np.linspace(0, duration, int(SR * duration), endpoint=False, dtype=np.float32)


def env(n: int, attack: float = 0.004, decay: float = 6.0) -> np.ndarray:
    x = np.linspace(0, 1, n, dtype=np.float32)
    a = np.clip(x / max(attack, 1e-5), 0, 1)
    return a * np.exp(-decay * x)


def lowpass(sig: np.ndarray, cutoff: float) -> np.ndarray:
    a = math.exp(-2 * math.pi * cutoff / SR)
    out = np.empty_like(sig)
    prev = 0.0
    for i, s in enumerate(sig):
        prev = (1 - a) * float(s) + a * prev
        out[i] = prev
    return out


def highpass(sig: np.ndarray, cutoff: float) -> np.ndarray:
    return sig - lowpass(sig, cutoff)


def norm(sig: np.ndarray, peak: float = 0.86) -> np.ndarray:
    m = float(np.max(np.abs(sig))) or 1.0
    return np.clip(sig / m * peak, -1, 1)


def write(name: str, sig: np.ndarray, peak: float = 0.86):
    sig = norm(sig.astype(np.float32), peak)
    fade = min(len(sig), int(SR * 0.008))
    sig[:min(len(sig), 64)] *= np.linspace(0, 1, min(len(sig), 64))
    sig[-fade:] *= np.linspace(1, 0, fade)
    pcm = (sig * 32767).astype(np.int16)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    peak_db = 20 * math.log10(max(1e-6, float(np.max(np.abs(sig)))))
    print(f"{name}.wav  {len(sig) / SR:.2f}s  peak {peak_db:.1f} dBFS")


def mix(sounds, dur: float | None = None) -> np.ndarray:
    end = dur if dur is not None else max(start + len(sig) / SR for sig, start in sounds)
    out = np.zeros(int(SR * end), dtype=np.float32)
    for sig, start in sounds:
        i = int(start * SR)
        j = min(len(out), i + len(sig))
        if j > i:
            out[i:j] += sig[:j - i]
    return out


def room(sig: np.ndarray, taps=((0.017, 0.20), (0.029, 0.12), (0.043, 0.07)), tail: float = 0.12) -> np.ndarray:
    """Adds a few early reflections so dry synthesized hits sit in a small wooden room."""
    extra = int(SR * tail)
    out = np.zeros(len(sig) + extra, dtype=np.float32)
    out[:len(sig)] += sig
    for delay, gain in taps:
        d = int(SR * delay)
        if d + len(sig) <= len(out):
            out[d:d + len(sig)] += sig * gain
    return out


def saturate(sig: np.ndarray, drive: float = 1.6) -> np.ndarray:
    return np.tanh(sig * drive) / math.tanh(drive)


def noise(n: int) -> np.ndarray:
    return RNG.normal(0, 1, n).astype(np.float32)


# --------------------------------------------------------------------------- voices


def wood_knock(freq=170, dur=0.11, noise_amt=0.35, bright=1.0, body_ratio=1.0):
    """A piece landing on a wooden board: resonant modes plus a short felt-like noise tick."""
    ts = t(dur)
    n = len(ts)
    body = (np.sin(2 * np.pi * freq * ts) * 0.72
            + np.sin(2 * np.pi * freq * 2.14 * ts) * 0.26 * body_ratio
            + np.sin(2 * np.pi * freq * 3.71 * bright * ts) * 0.13 * body_ratio
            + np.sin(2 * np.pi * freq * 5.9 * bright * ts) * 0.06 * body_ratio * np.exp(-30 * ts))
    nz = lowpass(noise(n), 2600 * bright)
    click = highpass(noise(n), 2400) * np.exp(-90 * ts) * 0.10 * bright
    e = env(n, 0.0015, 11)
    return (body + nz * noise_amt * np.exp(-24 * ts / dur) + click) * e


def bell(freq, dur, amp=1.0, decay=4.2, shimmer=0.0, detune=0.0):
    ts = t(dur)
    f = freq * (1.0 + detune)
    s = (np.sin(2 * np.pi * f * ts) * 0.75
         + 0.35 * np.sin(2 * np.pi * f * 2.01 * ts) * np.exp(-6 * ts)
         + 0.20 * np.sin(2 * np.pi * f * 3.02 * ts) * np.exp(-9 * ts)
         + 0.10 * np.sin(2 * np.pi * f * 4.18 * ts) * np.exp(-12 * ts))
    if shimmer:
        s += shimmer * np.sin(2 * np.pi * f * 4.02 * ts) * np.exp(-3 * ts) * np.sin(2 * np.pi * 7 * ts) * 0.3
    return s * amp * env(len(ts), 0.006, decay * 2.2)


def chime(freq, dur, amp=1.0, decay=5.0):
    """Bright glassy chime with inharmonic partials."""
    ts = t(dur)
    s = (np.sin(2 * np.pi * freq * ts)
         + 0.45 * np.sin(2 * np.pi * freq * 2.76 * ts) * np.exp(-7 * ts)
         + 0.22 * np.sin(2 * np.pi * freq * 5.40 * ts) * np.exp(-12 * ts))
    return s * amp * env(len(ts), 0.004, decay * 2.0)


def pad(dur: float, freqs, attack=0.3, decay=2.2, detune=0.004, amp=0.3):
    ts = t(dur)
    s = np.zeros(len(ts), dtype=np.float32)
    for i, f in enumerate(freqs):
        s += np.sin(2 * np.pi * f * ts + i * 0.6) * 0.5
        s += np.sin(2 * np.pi * f * (1 + detune) * ts + i * 1.3) * 0.28
        s += np.sin(2 * np.pi * f * 2 * ts + 0.4) * 0.10
    return s * amp * env(len(ts), attack, decay)


def whoosh(dur=0.5, f0=260, f1=1600, decay=4.5):
    ts = t(dur)
    n = len(ts)
    nz = noise(n)
    lo = lowpass(nz, f0)
    hi = lowpass(nz, f1)
    k = np.clip(ts / dur, 0, 1) ** 1.4
    sweep = lo * (1 - k) + hi * k
    hum = np.sin(2 * np.pi * (f0 + (f1 * 0.25) * (ts / dur) ** 0.7) * ts) * 0.35
    return (sweep * 1.3 + hum) * env(n, 0.08, decay)


def thump(freq=70, dur=0.3, drop=0.5, decay=7.0):
    ts = t(dur)
    f = freq * np.exp(-ts * drop * 6.0) + freq * 0.45
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(len(ts), 0.002, decay)


def sparkle(base: float, dur: float, count: int = 7, seed: int = 5, spread=2.0, amp=0.3):
    rng = np.random.default_rng(seed)
    out = np.zeros(int(SR * dur), dtype=np.float32)
    ratios = [1.0, 1.26, 1.5, 2.0, 2.52, 3.0, 4.0, 5.04]
    for k in range(count):
        start = rng.uniform(0.0, dur * 0.6)
        f = base * ratios[k % len(ratios)] * rng.uniform(0.995, 1.005)
        sig = chime(f, dur * 0.5, amp * rng.uniform(0.5, 1.0), 5.5)
        i = int(start * SR)
        j = min(len(out), i + len(sig))
        out[i:j] += sig[:j - i]
    return out


# --------------------------------------------------------------------------- effects


def main():
    # select: soft wooden tick
    write("select", room(wood_knock(540, 0.045, 0.18, 1.5, 0.5), tail=0.04), 0.32)

    # move: warm knock with a small room tail
    write("move", room(wood_knock(150, 0.13, 0.42, 1.05)), 0.76)

    # capture: low thud, crunch and a bright crack
    capture = mix([
        (thump(96, 0.20, 0.8, 8.0) * 0.9, 0.0),
        (wood_knock(88, 0.19, 0.6, 0.72, 1.1), 0.0),
        (wood_knock(330, 0.075, 0.32, 1.6, 0.8), 0.014),
        (highpass(noise(int(SR * 0.06)), 3000) * env(int(SR * 0.06), 0.001, 22) * 0.5, 0.008),
    ], 0.26)
    write("capture", room(saturate(capture, 1.25)), 0.92)

    # castle: two knocks with a short slide between them
    slide = lowpass(noise(int(SR * 0.16)), 1400) * env(int(SR * 0.16), 0.05, 3.0) * 0.22
    castle = mix([
        (wood_knock(142, 0.11, 0.3), 0.0),
        (slide, 0.02),
        (wood_knock(178, 0.12, 0.3, 1.1), 0.115),
    ], 0.30)
    write("castle", room(castle), 0.72)

    # check: urgent two-tone warning with tension under it
    tension = pad(0.42, [NOTE["E"] * 2, NOTE["F"] * 2], attack=0.03, decay=4.5, amp=0.14)
    check = mix([
        (bell(NOTE["A"] * 2, 0.18, 0.8, 7.5), 0.0),
        (bell(NOTE["D"] * 2 * 1.02, 0.30, 0.85, 5.2), 0.105),
        (tension, 0.0),
        (thump(110, 0.16, 0.6) * 0.35, 0.105),
    ], 0.50)
    write("check", room(check), 0.74)

    # checkmate: timpani hit, rising D major fanfare, choir pad and sparkle
    fanfare = mix([
        (thump(64, 0.5, 0.35, 4.0) * 0.9, 0.0),
        (pad(1.5, [NOTE["D"], NOTE["F#"], NOTE["A"]], attack=0.12, decay=2.4, amp=0.22), 0.0),
        (bell(NOTE["D"], 0.55, 0.75, 4.0), 0.0),
        (bell(NOTE["F#"], 0.6, 0.75, 3.8), 0.10),
        (bell(NOTE["A"], 0.7, 0.8, 3.4), 0.20),
        (bell(NOTE["D"] * 2, 0.95, 0.94, 2.8), 0.32),
        (bell(NOTE["F#"] * 2, 1.0, 0.6, 2.7, 0.4), 0.44),
        (chime(NOTE["A"] * 4, 1.0, 0.28, 3.0), 0.50),
        (sparkle(NOTE["D"] * 4, 1.1, 9, 3), 0.38),
        (wood_knock(100, 0.2, 0.4), 0.32),
    ], 2.0)
    write("checkmate", room(saturate(fanfare, 1.15), tail=0.2), 0.86)

    # draw: calm two-note cadence
    write("draw", room(mix([
        (bell(NOTE["E"], 0.32, 0.7, 5.0), 0.0),
        (bell(NOTE["C"], 0.42, 0.65, 4.4), 0.16),
        (pad(0.5, [NOTE["C"], NOTE["E"]], attack=0.08, decay=3.5, amp=0.16), 0.0),
    ], 0.70)), 0.6)

    # error: muted descending double buzz
    ts = t(0.16)
    buzz = np.sign(np.sin(2 * np.pi * 150 * ts)) * 0.5 + np.sin(2 * np.pi * 150 * ts) * 0.5
    buzz = lowpass(buzz.astype(np.float32), 900) * env(len(ts), 0.004, 7.0)
    ts2 = t(0.2)
    buzz2 = lowpass((np.sign(np.sin(2 * np.pi * 112 * ts2)) * 0.5 + np.sin(2 * np.pi * 112 * ts2) * 0.5).astype(np.float32), 700) * env(len(ts2), 0.004, 7.0)
    write("error", mix([(buzz, 0.0), (buzz2, 0.110)], 0.34), 0.52)

    # card: paper sweep, rising shimmer and bright chime arpeggio
    swipe_len = int(SR * 0.20)
    swipe = highpass(noise(swipe_len), 900)
    swipe = lowpass(swipe, 5200) * env(swipe_len, 0.06, 3.2) * 0.5
    card = mix([
        (swipe, 0.0),
        (whoosh(0.42, 500, 3200, 4.0) * 0.35, 0.02),
        (chime(NOTE["E"] * 2, 0.42, 0.62, 4.4), 0.09),
        (chime(NOTE["G#"] * 2, 0.46, 0.55, 4.0), 0.16),
        (chime(NOTE["B"] * 2, 0.6, 0.6, 3.4), 0.23),
        (sparkle(NOTE["E"] * 4, 0.65, 6, 12, amp=0.22), 0.14),
    ], 0.88)
    write("card", room(card), 0.72)

    # teleport: rising whoosh, falling sparkle glissando and landing chime
    gl = np.zeros(int(SR * 0.42), dtype=np.float32)
    for k in range(10):
        f = 900 * (2.6 ** (k / 9.0))
        g = chime(f, 0.14, 0.32, 7.0)
        i = int(k * 0.032 * SR)
        j = min(len(gl), i + len(g))
        gl[i:j] += g[:j - i]
    write("teleport", room(mix([
        (whoosh(0.55, 260, 2400, 3.4), 0.0),
        (gl, 0.04),
        (chime(NOTE["E"] * 3, 0.45, 0.42, 4.0), 0.32),
    ], 0.85)), 0.76)

    # shield: warm swelling pad, lock-in thump and crystalline shimmer
    write("shield", room(mix([
        (pad(0.95, [NOTE["D"], NOTE["A"], NOTE["D"] * 2], attack=0.24, decay=2.8, amp=0.5), 0.0),
        (thump(88, 0.22, 0.5) * 0.55, 0.34),
        (bell(NOTE["D"] * 4, 0.55, 0.32, 4.2, 0.6), 0.34),
        (sparkle(NOTE["A"] * 2, 0.6, 7, 21, amp=0.22), 0.30),
    ], 1.05)), 0.70)

    # sniper: two sonar pings, sharp crack and falling whine
    crack = highpass(noise(int(SR * 0.16)), 1800) * env(int(SR * 0.16), 0.0008, 20.0)
    ts = t(0.24)
    whine = np.sin(2 * np.pi * np.cumsum(2400 * np.exp(-ts * 7.0) + 320) / SR) * env(len(ts), 0.01, 4.0) * 0.35
    snipe = mix([
        (bell(NOTE["A"] * 4, 0.085, 0.46, 10.0), 0.0),
        (bell(NOTE["A"] * 4, 0.085, 0.46, 10.0), 0.105),
        (thump(74, 0.2, 0.7) * 0.8, 0.235),
        (crack * 0.85, 0.235),
        (whine, 0.245),
    ], 0.66)
    write("sniper", room(snipe), 0.82)

    # cannon: deep boom, filtered blast and long rumble
    ts = t(0.95)
    boom = np.sin(2 * np.pi * np.cumsum(78 * np.exp(-ts * 5.0) + 34) / SR) * env(len(ts), 0.002, 5.0)
    blast = lowpass(noise(len(ts)), 900) * env(len(ts), 0.001, 11.0) * 0.9
    rumble = lowpass(noise(len(ts)), 140) * env(len(ts), 0.03, 3.0) * 1.6
    cannon = saturate(boom * 0.95 + blast + rumble, 1.3)
    write("cannon", room(cannon, tail=0.15), 0.94)

    # promotion: rising D major arpeggio, shine and soft pad
    promo = mix([
        (pad(0.9, [NOTE["D"], NOTE["F#"], NOTE["A"]], attack=0.1, decay=2.8, amp=0.18), 0.0),
        (bell(NOTE["D"], 0.34, 0.66, 4.2), 0.0),
        (bell(NOTE["F#"], 0.38, 0.66, 4.0), 0.075),
        (bell(NOTE["A"], 0.42, 0.72, 3.8), 0.15),
        (bell(NOTE["D"] * 2, 0.8, 0.9, 3.0, 0.5), 0.225),
        (sparkle(NOTE["D"] * 4, 0.85, 8, 9, amp=0.26), 0.26),
    ], 1.10)
    write("promotion", room(promo), 0.82)

    # chaos: glitch stutter over a detuned tritone
    ts = t(0.36)
    gate = np.sign(np.sin(2 * np.pi * 34 * ts))
    stutter = np.tile(np.sin(2 * np.pi * 210 * np.arange(int(SR * 0.035)) / SR).astype(np.float32), 10)[:len(ts)]
    nz = lowpass(noise(len(ts)) * gate, 2600) * env(len(ts), 0.01, 4.5)
    chaos = mix([
        (nz * 0.9, 0.0),
        (stutter * env(len(stutter), 0.005, 2.2) * 0.4, 0.015),
        (bell(NOTE["A#"] * 1.0, 0.34, 0.42, 5.5, 0.4), 0.07),
        (bell(NOTE["E"] * 1.06, 0.36, 0.4, 5.0, 0.4, detune=0.012), 0.11),
        (highpass(noise(int(SR * 0.05)), 4000) * env(int(SR * 0.05), 0.001, 20) * 0.5, 0.24),
    ], 0.56)
    write("chaos", room(chaos), 0.72)

    write_music()


def write_music():
    """Seamless 8-bar ambient loop in D dorian at 76 BPM: warm pad, sub bass, plucked
    arpeggio with circular echo and a soft brushed shaker."""
    bpm = 76.0
    beat = 60.0 / bpm
    bars = 8
    bar_len = 4 * beat
    dur = bars * bar_len
    n_total = int(round(SR * dur))
    music = np.zeros(n_total, dtype=np.float32)

    # Dm - C - Bb - F - Dm - Gm - Bb - A(sus) -> back to Dm
    chords = [
        [146.83, 174.61, 220.00, 293.66],
        [130.81, 164.81, 196.00, 261.63],
        [116.54, 146.83, 174.61, 233.08],
        [174.61, 220.00, 261.63, 349.23],
        [146.83, 174.61, 220.00, 293.66],
        [98.00, 116.54, 146.83, 233.08],
        [116.54, 146.83, 174.61, 233.08],
        [110.00, 164.81, 220.00, 293.66],
    ]
    basses = [73.42, 65.41, 58.27, 87.31, 73.42, 49.00, 58.27, 55.00]
    arps = [
        [293.66, 349.23, 440.00, 587.33, 440.00, 349.23, 440.00, 523.25],
        [261.63, 329.63, 392.00, 523.25, 392.00, 329.63, 392.00, 493.88],
        [233.08, 293.66, 349.23, 466.16, 349.23, 293.66, 349.23, 440.00],
        [349.23, 440.00, 523.25, 698.46, 523.25, 440.00, 523.25, 659.25],
        [293.66, 349.23, 440.00, 587.33, 659.25, 587.33, 440.00, 349.23],
        [392.00, 466.16, 587.33, 783.99, 587.33, 466.16, 587.33, 698.46],
        [233.08, 293.66, 349.23, 466.16, 440.00, 349.23, 293.66, 233.08],
        [440.00, 523.25, 659.25, 880.00, 659.25, 523.25, 659.25, 440.00],
    ]

    def add_circular(buf: np.ndarray, start_sec: float, sig: np.ndarray, gain: float = 1.0):
        start = int(round(start_sec * SR)) % n_total
        idx = (start + np.arange(len(sig))) % n_total
        np.add.at(buf, idx, sig * gain)

    for b in range(bars):
        bar_start = b * bar_len
        # warm pad with slow chorus-like detune
        pad_len = int(SR * bar_len)
        tloc = np.linspace(0, bar_len, pad_len, dtype=np.float32)
        swell = np.clip(tloc / 0.9, 0, 1) * np.clip((bar_len - tloc) / 1.0, 0, 1)
        voice = np.zeros(pad_len, dtype=np.float32)
        for i, f in enumerate(chords[b]):
            voice += np.sin(2 * np.pi * f * tloc + i * 0.5) * 0.085
            voice += np.sin(2 * np.pi * f * 1.004 * tloc + i * 1.1) * 0.055
            voice += np.sin(2 * np.pi * f * 0.996 * tloc + i * 0.3) * 0.045
            voice += np.sin(2 * np.pi * f * 2 * tloc + 0.4) * 0.022
            voice += np.sin(2 * np.pi * f * 3 * tloc + 0.9) * 0.008
        tremolo = 1.0 + 0.06 * np.sin(2 * np.pi * 0.31 * tloc)
        add_circular(music, bar_start, voice * swell * tremolo, 1.0)
        # sub bass: root for the whole bar with a soft re-attack on beat 3
        for half in range(2):
            seg = int(SR * bar_len / 2)
            tb = np.linspace(0, bar_len / 2, seg, dtype=np.float32)
            f = basses[b]
            bass = (np.sin(2 * np.pi * f * tb) * 0.30 + np.sin(2 * np.pi * f * 2 * tb) * 0.10) * env(seg, 0.035, 2.4)
            add_circular(music, bar_start + half * bar_len / 2, bass, 1.0)
        # plucked arpeggio, gentle swing on off-beats
        for k, f in enumerate(arps[b]):
            start = bar_start + k * beat * 0.5 + (0.0 if k % 2 == 0 else 0.012)
            sig = bell(f, beat * 1.9, 0.50 if k % 2 == 0 else 0.36, 3.6, 0.18)
            pluck = np.sin(2 * np.pi * f * 2 * t(0.028)) * env(int(SR * 0.028), 0.001, 22) * 0.15
            add_circular(music, start, sig, 1.0)
            add_circular(music, start, pluck, 1.0)
        # soft brushed shaker on beats 2 and 4
        for beat_i in (1.0, 3.0):
            sh_len = int(SR * 0.11)
            ts = np.linspace(0, 0.11, sh_len, dtype=np.float32)
            shaker = highpass(noise(sh_len), 5200) * env(sh_len, 0.02, 5.5) * 0.035
            add_circular(music, bar_start + beat_i * beat, shaker, 1.0)
        # a single bell accent on the first beat of every other bar
        if b % 2 == 0:
            accent = chime(NOTE["D"] * 4, beat * 2.4, 0.22, 2.6)
            add_circular(music, bar_start, accent, 1.0)

    # circular echoes so the loop point is seamless
    for delay_beats, gain in ((0.75, 0.20), (1.5, 0.09), (0.375, 0.10)):
        d = int(round(SR * beat * delay_beats))
        music += np.roll(music, d) * gain

    # gentle master: soft knee saturation, headroom for effects, no fades (the loop wraps)
    music = np.tanh(music * 1.1) / 1.1
    m = float(np.max(np.abs(music))) or 1.0
    music = (music / m * 0.60).astype(np.float32)
    with wave.open(str(OUT / "music.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((music * 32767).astype(np.int16).tobytes())
    print(f"music.wav  {len(music) / SR:.2f}s  seamless loop")


if __name__ == "__main__":
    main()

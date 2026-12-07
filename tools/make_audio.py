#!/usr/bin/env python3
"""Synthesizes Keystorm's sound effects and music into audio/ as 16-bit mono WAV.

Everything is generated from code (no samples), so it is original and free to
ship. Run it from anywhere:

    python3 tools/make_audio.py

then open the Godot editor once (or run `godot --headless --path . --import`)
so Godot imports the new files.
"""
import functools
import math
import os
import random
import wave
from array import array

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SFX_RATE = 44100
MUSIC_RATE = 22050
TAU = 2.0 * math.pi


# --- synthesis -----------------------------------------------------------------

def midi(note):
    return 440.0 * 2.0 ** ((note - 69) / 12.0)


def _blep(t, dt):
    """PolyBLEP correction: rounds off the jumps in saw/square waves (less harsh)."""
    if t < dt:
        t /= dt
        return t + t - t * t - 1.0
    if t > 1.0 - dt:
        t = (t - 1.0) / dt
        return t * t + t + t + 1.0
    return 0.0


def _osc(shape, p, dt):
    if shape == "sine":
        return math.sin(TAU * p)
    if shape == "tri":
        return 4.0 * abs(p - 0.5) - 1.0
    if shape == "saw":
        return 2.0 * p - 1.0 - _blep(p, dt)
    if shape == "square":
        return (1.0 if p < 0.5 else -1.0) + _blep(p, dt) - _blep((p + 0.5) % 1.0, dt)
    if shape == "bell":  # sine plus an inharmonic overtone
        return 0.7 * math.sin(TAU * p) + 0.3 * math.sin(TAU * p * 2.76)
    raise ValueError(shape)


@functools.lru_cache(maxsize=None)
def tone(rate, dur, freq, shape="saw", attack=0.004, decay=0.0, release=0.03, freq_end=0.0,
         cutoff=0.0, cutoff_end=0.0, detune=0.0, vibrato=0.0, swell=False):
    """Renders one note and returns its samples (cached, so repeated notes are free).

    decay > 0 makes a pluck that fades exponentially; otherwise the note holds
    for `dur` and fades over `release`. freq_end / cutoff_end sweep pitch and
    filter brightness across the note; detune (cents) adds a second oscillator;
    swell makes the volume rise towards the end (risers).
    """
    total = dur if decay else dur + release
    n = int(total * rate)
    ratios = (1.0, 2.0 ** (detune / 1200.0)) if detune else (1.0,)
    phases = [0.0] * len(ratios)
    out = [0.0] * n
    y = 0.0
    fade_n = 0.005 * rate
    for i in range(n):
        t = i / rate
        k = min(1.0, t / dur)
        f = freq * (freq_end / freq) ** k if freq_end else freq
        if vibrato:
            f *= 1.0 + vibrato * math.sin(TAU * 5.5 * t)
        s = 0.0
        for j, r in enumerate(ratios):
            dt = f * r / rate
            phases[j] = (phases[j] + dt) % 1.0
            s += _osc(shape, phases[j], dt)
        s /= len(ratios)
        if cutoff:
            c = cutoff * (cutoff_end / cutoff) ** k if cutoff_end else cutoff
            y += (1.0 - math.exp(-TAU * c / rate)) * (s - y)
            s = y
        env = min(1.0, t / attack) if attack > 0 else 1.0
        if decay:
            env *= math.exp(-t / decay)
        elif t > dur:
            env *= max(0.0, 1.0 - (t - dur) / release)
        if swell:
            env *= k ** 1.6
        env *= min(1.0, (n - i) / fade_n)  # no click at the end
        out[i] = s * env
    return out


@functools.lru_cache(maxsize=None)
def noise(rate, dur, decay=0.1, cutoff=0.0, cutoff_end=0.0, highpass=0.0, attack=0.001,
          swell=False, seed=1):
    """Renders a noise burst (cached). Low-pass sweeps from cutoff to cutoff_end."""
    rng = random.Random(seed)
    n = int(dur * rate)
    out = [0.0] * n
    lp = hp = 0.0
    a_hp = 1.0 - math.exp(-TAU * highpass / rate) if highpass else 0.0
    fade_n = 0.004 * rate
    for i in range(n):
        t = i / rate
        k = t / dur
        s = rng.uniform(-1.0, 1.0)
        if cutoff:
            c = cutoff * (cutoff_end / cutoff) ** k if cutoff_end else cutoff
            lp += (1.0 - math.exp(-TAU * c / rate)) * (s - lp)
            s = lp
        if highpass:
            hp += a_hp * (s - hp)
            s -= hp
        env = min(1.0, t / attack)
        if decay:
            env *= math.exp(-t / decay)
        if swell:
            env *= k ** 2.0
        env *= min(1.0, (n - i) / fade_n)
        out[i] = s * env
    return out


def add(buf, rate, start, samples, gain=1.0):
    i0 = int(start * rate)
    end = min(len(buf), i0 + len(samples))
    for i in range(max(0, i0), end):
        buf[i] += samples[i - i0] * gain


def echo(buf, rate, delay, feedback, mix):
    d = int(delay * rate)
    wet = [0.0] * len(buf)
    for i in range(d, len(buf)):
        wet[i] = buf[i - d] + wet[i - d] * feedback
    return [x + w * mix for x, w in zip(buf, wet)]


def save(name, buf, rate, peak):
    top = max(1e-9, max(abs(v) for v in buf))
    gain = peak / top
    data = array("h", (int(max(-1.0, min(1.0, v * gain)) * 32767) for v in buf))
    path = os.path.join(ROOT, "audio", name)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(data.tobytes())
    print(f"  {name:24} {len(buf) / rate:5.2f}s")


# --- sound effects -------------------------------------------------------------

def sfx(name, seconds, peak, build, wet=None):
    r = SFX_RATE
    buf = [0.0] * int(seconds * r)
    build(buf, r)
    if wet:
        buf = echo(buf, r, *wet)
    save(f"sfx/{name}.wav", buf, r, peak)


def make_sfx():
    print("sound effects:")
    # One per correct letter, so it has to be short and light.
    sfx("shoot", 0.08, 0.35, lambda b, r: (
        add(b, r, 0, tone(r, 0.07, 1500.0, "square", decay=0.025, freq_end=650.0, cutoff=6000.0)),
        add(b, r, 0, noise(r, 0.01, decay=0.003, highpass=3000.0), 0.3)))
    # Word finished; the game raises its pitch as the combo grows.
    sfx("ding", 0.6, 0.5, lambda b, r: (
        add(b, r, 0, tone(r, 0.5, midi(84), "bell", decay=0.18)),
        add(b, r, 0.03, tone(r, 0.45, midi(91), "bell", decay=0.14), 0.5)))
    sfx("miss", 0.16, 0.5, lambda b, r: (
        add(b, r, 0, tone(r, 0.14, 150.0, "square", decay=0.06, freq_end=105.0, cutoff=1300.0, detune=30.0)),))
    sfx("explode", 0.7, 0.8, lambda b, r: (
        add(b, r, 0, noise(r, 0.6, decay=0.15, cutoff=4500.0, cutoff_end=300.0)),
        add(b, r, 0, tone(r, 0.3, 120.0, "sine", decay=0.12, freq_end=40.0), 0.9)))
    sfx("explode_big", 1.4, 0.95, lambda b, r: (
        add(b, r, 0, noise(r, 1.3, decay=0.35, cutoff=3500.0, cutoff_end=150.0)),
        add(b, r, 0, tone(r, 0.8, 95.0, "sine", decay=0.3, freq_end=30.0), 1.1),
        add(b, r, 0.07, noise(r, 0.4, decay=0.1, highpass=2500.0, seed=7), 0.4)))
    sfx("hurt", 0.6, 0.9, lambda b, r: (
        add(b, r, 0, tone(r, 0.4, 420.0, "saw", freq_end=90.0, cutoff=2600.0, release=0.1)),
        add(b, r, 0, noise(r, 0.3, decay=0.12, cutoff=2500.0, seed=3), 0.6),
        add(b, r, 0, tone(r, 0.3, 60.0, "square", decay=0.15, cutoff=500.0), 0.6)))
    sfx("nova", 1.6, 0.95, lambda b, r: (
        add(b, r, 0, tone(r, 1.2, 60.0, "sine", decay=0.5, freq_end=32.0), 1.2),
        add(b, r, 0, noise(r, 1.2, decay=0.45, cutoff=7000.0, cutoff_end=200.0, seed=5), 0.8),
        add(b, r, 0.02, tone(r, 0.8, 1200.0, "bell", decay=0.35, freq_end=2400.0), 0.25)),
        wet=(0.12, 0.35, 0.35))
    sfx("nova_ready", 0.6, 0.5, lambda b, r: [
        add(b, r, i * 0.06, tone(r, 0.35, midi(n), "bell", decay=0.15)) for i, n in enumerate((84, 88, 91))])
    # Rises from the portal opening until the flash (WARP_SWITCH - WARP_OPEN = 1.7 s).
    sfx("warp", 1.75, 0.8, lambda b, r: (
        add(b, r, 0, noise(r, 1.7, decay=0.0, cutoff=300.0, cutoff_end=7000.0, attack=0.2, swell=True, seed=11), 0.7),
        add(b, r, 0, tone(r, 1.7, 110.0, "saw", freq_end=880.0, cutoff=600.0, cutoff_end=5000.0,
                          detune=12.0, vibrato=0.01, release=0.02, swell=True), 0.5)))
    sfx("arrive", 1.4, 0.85, lambda b, r: (
        add(b, r, 0, tone(r, 0.9, 75.0, "sine", decay=0.4, freq_end=35.0), 1.1),
        add(b, r, 0, noise(r, 1.0, decay=0.35, cutoff=5500.0, cutoff_end=400.0, seed=13), 0.5),
        add(b, r, 0.02, tone(r, 0.8, 1760.0, "bell", decay=0.35, freq_end=880.0), 0.3)),
        wet=(0.15, 0.3, 0.3))
    sfx("wave_clear", 0.9, 0.6, lambda b, r: [
        add(b, r, i * 0.08, tone(r, 0.3, midi(n), "square", decay=0.12, cutoff=5000.0))
        for i, n in enumerate((72, 76, 79, 84))], wet=(0.1, 0.25, 0.3))
    # One NOVA missile leaving the ship: a quick rising swoosh.
    sfx("missile", 0.35, 0.5, lambda b, r: (
        add(b, r, 0, noise(r, 0.3, decay=0.12, cutoff=900.0, cutoff_end=6000.0, seed=21), 0.8),
        add(b, r, 0, tone(r, 0.25, 260.0, "saw", decay=0.1, freq_end=900.0, cutoff=2500.0), 0.4)))
    # Power-ups: grabbing a capsule, switching one on, the overshield soaking a hit.
    sfx("pickup", 0.6, 0.5, lambda b, r: [
        add(b, r, i * 0.05, tone(r, 0.3, midi(n), "bell", decay=0.12)) for i, n in enumerate((79, 84, 88, 91))])
    sfx("power_on", 0.8, 0.6, lambda b, r: (
        add(b, r, 0, noise(r, 0.5, decay=0.18, cutoff=600.0, cutoff_end=5000.0, seed=31), 0.5),
        add(b, r, 0, tone(r, 0.5, midi(60), "saw", freq_end=midi(72), cutoff=1500.0, cutoff_end=4000.0,
                          detune=12.0, release=0.2), 0.45),
        add(b, r, 0.12, tone(r, 0.5, midi(84), "bell", decay=0.2), 0.4)), wet=(0.1, 0.3, 0.3))
    sfx("shield_block", 0.6, 0.7, lambda b, r: (
        add(b, r, 0, tone(r, 0.5, 880.0, "bell", decay=0.18, freq_end=700.0)),
        add(b, r, 0, tone(r, 0.5, 1320.0, "bell", decay=0.12), 0.5),
        add(b, r, 0, noise(r, 0.15, decay=0.04, highpass=2000.0, seed=33), 0.4)))
    # Menu buttons.
    sfx("click", 0.06, 0.4, lambda b, r: (
        add(b, r, 0, tone(r, 0.05, 1800.0, "sine", decay=0.012, freq_end=1200.0)),))
    sfx("start", 0.5, 0.6, lambda b, r: [
        add(b, r, i * 0.09, tone(r, 0.3, midi(n), "square", decay=0.1, cutoff=4500.0))
        for i, n in enumerate((67, 72))])
    sfx("game_over", 1.8, 0.8, lambda b, r: (
        [add(b, r, t, tone(r, d, midi(n), "saw", cutoff=2200.0, release=0.25, detune=10.0))
         for t, d, n in ((0.0, 0.2, 67), (0.25, 0.2, 63), (0.5, 0.8, 60))],
        add(b, r, 0, tone(r, 0.6, 70.0, "sine", decay=0.25, freq_end=35.0), 0.8)))


# --- music ---------------------------------------------------------------------

MINOR = (0, 3, 7, 12, 15, 19, 24)
MAJOR = (0, 4, 7, 12, 16, 19, 24)
_ = None  # rest, for readable step patterns

# One loop per galaxy, in the same order as scripts/galaxies.gd. Patterns are
# 16 steps (sixteenth notes) per bar; chords are (root note, chord tones).
TRACKS = [
    dict(name="frontier", bpm=112, chords=[(57, MINOR), (53, MAJOR), (48, MAJOR), (55, MAJOR)],
         arp=dict(shape="saw", cutoff=2600.0, decay=0.09, amp=0.18, notes=[0, 1, 2, 3, 4, 3, 2, 1]),
         bass=dict(shape="saw", cutoff=700.0, amp=0.35, steps=[0, _, 0, _, 12, _, 0, _, 0, _, 0, _, 12, _, 0, _], gate=1.6),
         pad=dict(shape="saw", cutoff=1100.0, amp=0.11),
         drums=dict(kick=[0, 8], snare=[4, 12], hat=list(range(0, 16, 2)), hat_amp=0.12),
         wet=(0.75, 0.3, 0.25)),
    dict(name="crimson", bpm=128, chords=[(50, MINOR), (46, MAJOR), (48, MAJOR), (45, MAJOR)],
         arp=dict(shape="square", cutoff=3200.0, decay=0.07, amp=0.13, notes=[0, 2, 4, 2, 0, 2, 4, 5]),
         bass=dict(shape="saw", cutoff=900.0, amp=0.35, steps=[0, _, 0, 0, 0, _, 0, 0, 0, _, 0, 0, 12, _, 0, 0], gate=0.8),
         pad=dict(shape="saw", cutoff=1500.0, amp=0.09),
         drums=dict(kick=[0, 4, 8, 12], snare=[4, 12], hat=list(range(16)), hat_amp=0.07, tom_fill=True),
         wet=(0.375, 0.25, 0.2)),
    dict(name="emerald", bpm=104, chords=[(52, MINOR), (48, MAJOR), (55, MAJOR), (50, MAJOR)],
         arp=dict(shape="tri", cutoff=0.0, decay=0.12, amp=0.22, notes=[0, 2, 4, 3, 1, 4, 2, 5],
                  mask=[1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1, 0, 1, 1, 0, 1]),
         bass=dict(shape="tri", cutoff=0.0, amp=0.45, steps=[0, _, _, 7, _, _, 0, _, _, _, 12, _, 7, _, _, _], gate=1.5),
         pad=dict(shape="tri", cutoff=1800.0, amp=0.08),
         drums=dict(kick=[0, 10], rim=[4, 12], hat=list(range(16)), hat_amp=0.05, swing=0.3),
         wet=(0.5, 0.25, 0.2)),
    dict(name="forge", bpm=136, chords=[(48, MINOR), (44, MAJOR), (51, MAJOR), (46, MAJOR)],
         arp=dict(shape="square", cutoff=1900.0, decay=0.06, amp=0.14, notes=[0, 3, 1, 4, 2, 5, 1, 4]),
         bass=dict(shape="saw", cutoff=800.0, amp=0.4, steps=[0, _, 0, _, 0, _, 0, _, 0, _, 0, _, 0, _, 12, _], gate=1.4),
         pad=dict(shape="saw", cutoff=900.0, amp=0.06),
         drums=dict(kick=[0, 4, 8, 12], snare=[4, 12], hat=[2, 6, 10, 14], hat_amp=0.11, anvil=[14]),
         wet=(0.375, 0.2, 0.15)),
    dict(name="ice", bpm=92, chords=[(47, MINOR), (43, MAJOR), (50, MAJOR), (45, MAJOR)],
         arp=dict(shape="bell", cutoff=0.0, decay=0.45, amp=0.16, notes=[0, 2, 4, 6, 5, 3, 4, 2], step=2, octave=24),
         bass=dict(shape="sine", cutoff=0.0, amp=0.5, steps=[0] + [_] * 15, gate=15.0),
         pad=dict(shape="tri", cutoff=2200.0, amp=0.1),
         drums=dict(kick=[0], snare=[8], snare_amp=0.25, hat=[0, 4, 8, 12], hat_amp=0.05),
         wet=(0.75, 0.45, 0.35)),
    dict(name="void", bpm=84, chords=[(53, MINOR), (49, MAJOR), (46, MINOR), (48, MAJOR)],
         arp=dict(shape="tri", cutoff=1400.0, decay=0.25, amp=0.2, notes=[0, 2, 1, 3, 2, 4, 1, 0], octave=0,
                  mask=[1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 1, 0, 0, 0]),
         bass=dict(shape="saw", cutoff=420.0, amp=0.5, steps=[0] + [_] * 15, gate=15.0),
         pad=dict(shape="saw", cutoff=750.0, amp=0.16),
         drums=dict(kick=[0, 6], hat=[4, 12], hat_amp=0.04),
         wet=(0.75, 0.5, 0.35)),
]


@functools.lru_cache(maxsize=None)
def kick(r):
    body = tone(r, 0.25, 150.0, "sine", decay=0.09, freq_end=45.0)
    click = noise(r, 0.25, decay=0.006, cutoff=4000.0)
    return [a + b * 0.3 for a, b in zip(body, click)]


def render_track(spec):
    r = MUSIC_RATE
    spb = 60.0 / spec["bpm"]  # seconds per beat
    step = spb / 4.0  # sixteenth note
    bars = 8
    loop = bars * 4 * spb
    tail = 3.0
    dry = [0.0] * int((loop + tail) * r)
    arp_buf = [0.0] * len(dry)
    d = spec["drums"]

    for bar in range(bars):
        root, tones = spec["chords"][bar % 4]
        t0 = bar * 4 * spb
        last_bar = bar == bars - 1

        # pad: the chord held for the whole bar
        p = spec["pad"]
        for interval in tones[:3]:
            add(dry, r, t0, tone(r, 4 * spb, midi(root + interval), p["shape"], attack=0.25, release=0.4,
                                 cutoff=p["cutoff"], detune=14.0), p["amp"])

        # bass, an octave below the chord
        b = spec["bass"]
        for s, off in enumerate(b["steps"]):
            if off is not None:
                add(dry, r, t0 + s * step, tone(r, step * b["gate"], midi(root - 12 + off), b["shape"],
                                                release=0.04, cutoff=b["cutoff"]), b["amp"])

        # arpeggio, cycling through the chord tones
        a = spec["arp"]
        every = a.get("step", 1)
        mask = a.get("mask")
        for s in range(0, 16, every):
            if mask and not mask[s]:
                continue
            note = root + a.get("octave", 12) + tones[a["notes"][(s // every) % len(a["notes"])]]
            # the last bar of the loop climbs an octave for a lift before it repeats
            if last_bar and s >= 8:
                note += 12
            add(arp_buf, r, t0 + s * step, tone(r, step * every * 0.9, midi(note), a["shape"],
                                                decay=a["decay"], cutoff=a["cutoff"]), a["amp"])

        # drums
        swing = d.get("swing", 0.0)
        at = lambda s: t0 + (s + (swing if s % 2 else 0.0)) * step
        for s in d.get("kick", []):
            add(dry, r, at(s), kick(r), 0.9)
        for s in d.get("snare", []):
            amp = d.get("snare_amp", 0.5)
            add(dry, r, at(s), noise(r, 0.3, decay=0.09, cutoff=7000.0, highpass=900.0, seed=2), amp)
            add(dry, r, at(s), tone(r, 0.12, 190.0, "tri", decay=0.05, freq_end=160.0), amp * 0.6)
        for s in d.get("rim", []):
            add(dry, r, at(s), noise(r, 0.08, decay=0.025, cutoff=5000.0, highpass=1500.0, seed=4), 0.3)
        for s in d.get("hat", []):
            accent = 1.0 if s % 4 == 2 else 0.7
            add(dry, r, at(s), noise(r, 0.06, decay=0.02, highpass=6000.0, seed=3), d["hat_amp"] * accent)
        for s in d.get("anvil", []):
            add(dry, r, at(s), tone(r, 0.25, 1760.0, "square", decay=0.09, cutoff=6000.0), 0.12)
            add(dry, r, at(s), tone(r, 0.25, 2637.0, "square", decay=0.07, cutoff=6000.0), 0.08)
        if d.get("tom_fill") and bar % 4 == 3:
            for i, s in enumerate((12, 13, 14, 15)):
                add(dry, r, at(s), tone(r, 0.25, 200.0 - i * 25.0, "sine", decay=0.12, freq_end=90.0), 0.6)

    mix = [x + y for x, y in zip(dry, echo(arp_buf, r, spec["wet"][0] * spb, spec["wet"][1], spec["wet"][2]))]
    # Fold the tail (echoes, releases) back onto the start so the loop is seamless.
    n = int(loop * r)
    for i in range(len(mix) - n):
        mix[i] += mix[n + i]
    save(f"music/{spec['name']}.wav", mix[:n], r, 0.85)


if __name__ == "__main__":
    make_sfx()
    print("music:")
    for track in TRACKS:
        render_track(track)

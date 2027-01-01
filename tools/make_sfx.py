"""Builds every sound in res://audio from CC0 recordings plus two small synths.

python tools/make_sfx.py <folder that contains kenney/ and freesound/> <output folder>

A recipe is a list of layers: (recording, gain dB, delay ms, pitch, max seconds, start seconds).
Every layer is trimmed to its attack, so the delays are real.
"""
import subprocess
import sys
import wave
from pathlib import Path

import numpy as np
from scipy.signal import butter, resample_poly, sosfilt

RATE = 44100
SRC = Path(sys.argv[1])
OUT = Path(sys.argv[2])
K = "kenney/impact_"
F = "freesound/fs"
used = set()


def load(name, start=0.0):
    used.add(name)
    found = sorted((SRC / Path(name).parent).rglob(Path(name).stem + ".*"), key=lambda p: p.suffix != ".wav")
    path = next(p for p in found if p.suffix in (".wav", ".ogg", ".mp3", ".flac", ".aiff"))
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(RATE),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    x = np.frombuffer(raw, np.float32).astype(np.float64)[int(start * RATE):]
    x = x / max(1e-6, np.abs(x).max())
    onset = int(np.argmax(np.abs(x) > 0.12))
    return x[max(0, onset - 40):]


def pitched(x, p):
    return x if p == 1.0 else resample_poly(x, 1000, int(1000 * p))


def highpass(x, hz):
    return sosfilt(butter(2, hz, "high", fs=RATE, output="sos"), x)


def mix(layers, peak=0.9, fade=0.08):
    parts = []
    for name, gain, delay, pitch, seconds, start in layers:
        x = pitched(load(name, start), pitch)[:int(seconds * RATE)].copy()
        n = min(len(x), int(min(0.25, seconds * 0.4) * RATE))
        x[-n:] *= np.linspace(1, 0, n) ** 1.5
        parts.append((int(delay / 1000 * RATE), x * 10 ** (gain / 20)))
    out = np.zeros(max(d + len(x) for d, x in parts))
    for d, x in parts:
        out[d:d + len(x)] += x
    out = highpass(out, 28)
    out = np.tanh(out * 1.25)
    n = min(len(out), int(fade * RATE))
    out[-n:] *= np.linspace(1, 0, n)
    return out / np.abs(out).max() * peak


def save(name, x):
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data)


def L(name, gain=0.0, delay=0.0, pitch=1.0, seconds=3.0, start=0.0):
    return (name, gain, delay, pitch, seconds, start)


def squeak(f0, f1, length, wobble):
    """A rubber toy: a reedy buzz through a small hollow body, not a sine."""
    t = np.arange(int(length * RATE)) / RATE
    env = np.minimum(1, t / 0.012) * np.clip((length - t) / 0.06, 0, 1)
    bend = f0 + (f1 - f0) * np.sin(np.pi * np.clip(t / length, 0, 1)) ** 0.7
    bend = bend * (1 + wobble * np.sin(2 * np.pi * 27 * t))
    phase = np.cumsum(bend) / RATE
    reed = np.sign(np.sin(2 * np.pi * phase)) * 0.5 + (2 * (phase % 1) - 1) * 0.6
    air = np.random.default_rng(4).normal(0, 0.16, len(t))
    x = reed + air
    body = sosfilt(butter(2, [900, 4200], "band", fs=RATE, output="sos"), x)
    body += 0.6 * sosfilt(butter(2, [2300, 3000], "band", fs=RATE, output="sos"), x)
    return body * env / np.abs(body).max() * 0.8


def alarm():
    out = []
    for i in range(3):
        t = np.arange(int(0.62 * RATE)) / RATE
        f = 430 + 210 * np.clip(t / 0.5, 0, 1)
        ph = np.cumsum(f) / RATE
        x = np.tanh(3 * np.sin(2 * np.pi * ph) + 1.2 * np.sin(4 * np.pi * ph))
        x *= np.minimum(1, t / 0.02) * np.clip((0.62 - t) / 0.08, 0, 1)
        out += [x, np.zeros(int(0.08 * RATE))]
    x = np.concatenate(out)
    horn = sosfilt(butter(2, [350, 3500], "band", fs=RATE, output="sos"), x)
    return horn / np.abs(horn).max() * 0.6


def ding():
    """Elevator bell: struck metal, partials that do not line up."""
    t = np.arange(int(1.1 * RATE)) / RATE
    x = sum(g * np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, g, d in
            [(1180, 1, 5), (2790, .5, 8), (4630, .3, 13), (6900, .16, 20)])
    x[:60] *= np.linspace(0, 1, 60)
    return x / np.abs(x).max() * 0.5


def motor():
    """Winch: a rough low buzz with gear chatter."""
    t = np.arange(int(0.62 * RATE)) / RATE
    noise = np.random.default_rng(9).normal(0, 1, len(t))
    buzz = np.tanh(2 * np.sin(2 * np.pi * 58 * t) + 1.1 * np.sin(2 * np.pi * 116 * t + 1))
    chatter = sosfilt(butter(2, [700, 2600], "band", fs=RATE, output="sos"), noise) * (np.sin(2 * np.pi * 23 * t) > 0.2)
    x = highpass(buzz * 0.7 + chatter * 0.8, 60)
    x *= np.minimum(1, t / 0.06) * np.clip((0.62 - t) / 0.08, 0, 1)
    return x / np.abs(x).max() * 0.55


def ratchet():
    """Jack being pumped: five quick metal clicks, each a bit tighter."""
    out = np.zeros(int(0.75 * RATE))
    rng = np.random.default_rng(3)
    for i in range(5):
        t = np.arange(int(0.09 * RATE)) / RATE
        f = 1500 + 160 * i
        c = (np.sin(2 * np.pi * f * t) + .7 * np.sin(2 * np.pi * f * 2.37 * t)) * np.exp(-t * 90) + rng.normal(0, .7, len(t)) * np.exp(-t * 160)
        at = int((0.02 + i * 0.13) * RATE)
        out[at:at + len(c)] += c
    return out / np.abs(out).max() * 0.6


def engine():
    """Pull cord, two misfires, and a small motor that catches."""
    t = np.arange(int(0.95 * RATE)) / RATE
    rng = np.random.default_rng(21)
    f = np.interp(t, [0, .12, .2, .32, .42, .95], [30, 70, 24, 62, 48, 96])
    phase = 2 * np.pi * np.cumsum(f) / RATE
    fire = np.maximum(0, np.sin(phase)) ** 6
    x = fire * (np.tanh(3 * np.sin(phase * 3)) + rng.normal(0, .8, len(t)))
    x *= np.interp(t, [0, .1, .19, .22, .33, .4, .5, .82, .95], [0, .8, .15, .7, .3, .8, 1, .8, 0])
    x += sosfilt(butter(2, [900, 4200], "band", fs=RATE, output="sos"), rng.normal(0, 1, len(t))) * np.exp(-((t - .06) / .035) ** 2) * .5
    x = highpass(x, 70)
    return x / np.abs(x).max() * 0.6


def saw():
    """A blade that has met something it should not have."""
    t = np.arange(int(0.16 * RATE)) / RATE
    rng = np.random.default_rng(22)
    grit = sosfilt(butter(2, [1500, 7500], "band", fs=RATE, output="sos"), rng.normal(0, 1, len(t)))
    teeth = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * 145 * t))
    x = grit * teeth + 0.35 * np.tanh(3 * np.sin(2 * np.pi * 290 * t)) + 0.3 * np.sin(2 * np.pi * 97 * t)
    x *= np.minimum(1, t / 0.012) * np.clip((0.16 - t) / 0.05, 0, 1)
    return highpass(x, 80) / np.abs(x).max() * 0.5


def hiss():
    """Pressure leaving somewhere it was supposed to stay."""
    t = np.arange(int(0.3 * RATE)) / RATE
    rng = np.random.default_rng(23)
    x = sosfilt(butter(2, [1200, 9000], "band", fs=RATE, output="sos"), rng.normal(0, 1, len(t)))
    x += 0.6 * sosfilt(butter(2, [150, 600], "band", fs=RATE, output="sos"), rng.normal(0, 1, len(t)))
    x *= np.minimum(1, t / 0.02) * np.clip((0.3 - t) / 0.12, 0, 1)
    return x / np.abs(x).max() * 0.5


def boing():
    """A taut membrane: the note drops and wobbles."""
    t = np.arange(int(0.7 * RATE)) / RATE
    f = 105 + 190 * np.exp(-t * 9) + 16 * np.sin(2 * np.pi * 9 * t) * np.exp(-t * 3)
    phase = 2 * np.pi * np.cumsum(f) / RATE
    x = (np.sin(phase) + .4 * np.sin(2 * phase + .4) + .15 * np.sin(3 * phase)) * np.exp(-t * 5.5)
    x += np.random.default_rng(24).normal(0, .5, len(t)) * np.exp(-t * 90)
    x[:80] *= np.linspace(0, 1, 80)
    return x / np.abs(x).max() * 0.6


def ceramic():
    """Porcelain giving up: a dull crack, then a handful of bright shards that all ring differently."""
    t = np.arange(int(0.8 * RATE)) / RATE
    rng = np.random.default_rng(31)
    x = sosfilt(butter(2, [500, 6500], "band", fs=RATE, output="sos"), rng.normal(0, 1, len(t))) * np.exp(-t * 55) * 1.6
    for i in range(16):
        at = int((0.004 + rng.random() ** 2 * 0.42) * RATE)
        n = len(t) - at
        f = rng.uniform(1700, 6200)
        ring = np.sin(2 * np.pi * f * t[:n]) + 0.6 * np.sin(2 * np.pi * f * 1.593 * t[:n] + 1)
        x[at:] += ring * np.exp(-t[:n] * rng.uniform(38, 90)) * rng.uniform(0.15, 0.5)
    x *= np.clip((0.8 - t) / 0.1, 0, 1)
    return highpass(x, 120) / np.abs(x).max() * 0.7


def splash():
    """A pipe that used to end in something."""
    t = np.arange(int(1.1 * RATE)) / RATE
    rng = np.random.default_rng(32)
    x = sosfilt(butter(2, [350, 7000], "band", fs=RATE, output="sos"), rng.normal(0, 1, len(t)))
    x *= np.minimum(1, t / 0.03) * np.exp(-t * 3.2) * (0.75 + 0.25 * np.sin(2 * np.pi * 11 * t + 3 * np.sin(2 * np.pi * 3 * t)))
    for i in range(22):
        at = int(rng.uniform(0.02, 0.85) * RATE)
        n = min(len(t) - at, int(0.07 * RATE))
        f = rng.uniform(500, 1500)
        x[at:at + n] += np.sin(2 * np.pi * (f * t[:n] + f * 4 * t[:n] ** 2)) * np.exp(-t[:n] * 60) * 0.7
    x *= np.clip((1.1 - t) / 0.2, 0, 1)
    return x / np.abs(x).max() * 0.55


def chord():
    """An upright piano landing on most of its keys at once."""
    t = np.arange(int(2.6 * RATE)) / RATE
    rng = np.random.default_rng(33)
    x = np.zeros(len(t))
    for i, note in enumerate([28, 33, 34, 39, 45, 46, 52, 57, 58, 63, 70, 76]):
        f = 440 * 2 ** ((note - 57) / 12) * rng.uniform(0.985, 1.015)
        at = int(rng.uniform(0, 0.09) * RATE)
        n = len(t) - at
        for h in range(1, 7):
            stretch = f * h * np.sqrt(1 + 0.0006 * h * h)
            if stretch < 9000:
                x[at:] += np.sin(2 * np.pi * stretch * t[:n] + rng.random() * 6) * np.exp(-t[:n] * (1.3 + h * 0.7)) / h ** 1.25
    wood = sosfilt(butter(2, [90, 1400], "band", fs=RATE, output="sos"), rng.normal(0, 1, len(t))) * np.exp(-t * 24)
    x = np.tanh(x / np.abs(x).max() * 1.6 + wood * 1.2)
    x *= np.minimum(1, t / 0.002) * np.clip((2.6 - t) / 0.8, 0, 1)
    return highpass(x, 45) / np.abs(x).max() * 0.75


def bell():
    """The works of a clock, all of them, at once."""
    t = np.arange(int(1.5 * RATE)) / RATE
    x = np.zeros(len(t))
    for i, at in enumerate([0, .11, .19, .3, .44, .63]):
        k = int(at * RATE)
        u = t[:len(t) - k]
        f = [820, 990, 760, 1130, 700, 880][i]
        x[k:] += sum(g * np.sin(2 * np.pi * f * r * u) * np.exp(-u * d) for r, g, d in
                     [(1, 1, 4), (2.76, .5, 7), (5.4, .25, 12), (0.5, .4, 3)]) * (1 - i * 0.12)
    x *= np.minimum(1, t / 0.001) * np.clip((1.5 - t) / 0.4, 0, 1)
    return x / np.abs(x).max() * 0.5


def loop(x, seconds, cross=1.0):
    n, c = int(seconds * RATE), int(cross * RATE)
    x = np.resize(x, n + c)
    ramp = np.linspace(0, 1, c)
    x[:c] = x[:c] * np.sqrt(ramp) + x[n:n + c] * np.sqrt(1 - ramp)
    return x[:n]


OUT.mkdir(parents=True, exist_ok=True)
SYNTH = {"ding": ding, "motor": motor, "ratchet": ratchet, "alarm": alarm, "engine": engine, "saw": saw, "hiss": hiss, "boing": boing,
         "ceramic": ceramic, "splash": splash, "chord": chord, "bell": bell}
if "--synth-only" in sys.argv:  # These need no recordings.
    for name, make in SYNTH.items():
        save(name, make())
    sys.exit()
S = {}
for i in range(3):
    p = [1.0, 0.93, 1.07][i]
    S[f"hit_concrete_{i}"] = mix([L(f"{K}impactPunch_heavy_00{i+1}.ogg", 0, 0, p * .9, .5), L(F + "691985.mp3", -4, 8, p, .7), L(F + "350749.mp3", -6, 2, p * 1.1, .5)])
    S[f"hit_wood_{i}"] = mix([L(F + "103997.mp3", 0, 0, p * .95, .55), L(f"{K}impactPunch_medium_00{i}.ogg", -5, 4, p, .4), L("kenney/rpg_creak3.ogg", -14, 60, p, .3)])
    S[f"hit_steel_{i}"] = mix([L(F + "784155.mp3", -2, 0, p * .72, .6), L(f"{K}impactMetal_heavy_00{i}.ogg", 0, 0, p * .8, .4), L(f"{K}impactPunch_heavy_00{i+1}.ogg", -4, 5, p * .85, .5)])
    S[f"hit_plaster_{i}"] = mix([L(f"{K}impactPlate_medium_00{i}.ogg", -3, 0, p * .85, .35), L(f"{K}impactPunch_medium_00{i}.ogg", 0, 0, p * 1.1, .35), L(F + "734669.mp3", -10, 40, 1.1, .5, i * 1.6)])
    S[f"break_concrete_{i}"] = mix([L(F + "711657.mp3", 0, 0, p * .95, 1.7), L(F + "691985.mp3", -2, 25, p * .8, .9), L(f"{K}impactPunch_heavy_00{i+1}.ogg", -1, 5, p * .7, .6), L(F + "569745.mp3", -9, 220, p, 1.6)])
    S[f"break_wood_{i}"] = mix([L(F + "764657.mp3", -1, 0, p * .62, .9), L(F + "103997.mp3", 0, 4, p * .8, .8), L("kenney/rpg_creak1.ogg", -9, 30, p * .8, .6), L(F + "734669.mp3", -12, 160, .7, .9, 1.0 + i)])
    S[f"break_glass_{i}"] = mix([L(F + ["554564.mp3", "848312.mp3", "566448.mp3"][i], 0, 0, 1.0, 1.7), L(f"{K}impactGlass_heavy_00{i}.ogg", -4, 0, 1.0, .4)])
    S[f"crack_{i}"] = mix([L(F + "621138.mp3", 0, 0, p * .7, .6), L(F + "764657.mp3", -1, 12, p * .85, .9), L(F + "222521.mp3", -11, 0, p, .8, [.4, 3.2, 6.1][i])])
    S[f"creak_{i}"] = mix([L("kenney/rpg_creak1.ogg", 0, 0, p * .5, 1.3), L("kenney/rpg_creak2.ogg", -4, 380, p * .42, 1.8)], .8, .3)
    S[f"groan_{i}"] = mix([L(F + "530075.mp3", 0, 0, p * .36, 2.8), L("kenney/rpg_creak2.ogg", -5, 260, p * .33, 2.4), L(F + "539968.mp3", -13, 0, .8, 2.4)], .8, .5)
    S[f"step_{i}"] = mix([L(f"{K}footstep_concrete_00{i}.ogg", 0, 0, p * .95, .14)], .6, .02)
    S[f"thud_{i}"] = mix([L(f"{K}impactPunch_heavy_00{i+1}.ogg", 0, 0, p * .75, .5), L(F + "659460.mp3", -4, 0, p * .8, .38), L(F + "350749.mp3", -9, 20, p, .8)])
    S[f"knock_{i}"] = mix([L(f"{K}impactPlate_light_00{i}.ogg", -3, 0, p * .9, .35), L("kenney/rpg_dropLeather.ogg", 0, 6, p * .8, .4)], .8)
    S[f"swing_{i}"] = mix([L(F + "422495.mp3", 0, 0, p * .75, .4)], .5)
S["explosion"] = mix([L(F + "760212.mp3", 0, 0, .85, 3.6), L("kenney/sci_explosionCrunch_000.ogg", -2, 0, .9, .8), L("kenney/sci_lowFrequency_explosion_001.ogg", 0, 10, .85, 1.1), L(F + "711657.mp3", -5, 90, .8, 2.4), L(F + "734669.mp3", -13, 700, .9, 2.6)], .97, .8)
S["collapse"] = mix([L(F + "222521.mp3", -1, 0, .7, 5.5), L(F + "711657.mp3", 0, 120, .6, 3.4), L(F + "539968.mp3", -1, 100, .7, 3.6), L(F + "734669.mp3", -8, 500, .75, 5.0, 1.0), L(F + "760212.mp3", -5, 300, .6, 5.5)], .97, 1.5)
S["debris"] = mix([L(F + "569745.mp3", 0, 0, .9, 3.0), L(F + "734669.mp3", -7, 200, .8, 2.6)], .55, .6)
S["stamp"] = mix([L(F + "470710.mp3", 0, 0, .9, .8), L(f"{K}impactPunch_medium_000.ogg", -4, 0, .9, .35)], .85)
S["click"] = mix([L("kenney/ui_switch7.ogg", 0, 0, 1.0, .19)], .5, .02)
S["place"] = mix([L("kenney/rpg_metalLatch.ogg", 0, 0, 1.0, .26), L("kenney/rpg_dropLeather.ogg", -6, 0, 1.1, .3)], .7)
S["beep"] = mix([L("kenney/interface_tick_004.ogg", 0, 0, .9, .06), L("kenney/ui_click3.ogg", -6, 0, 1.4, .08)], .45, .02)
S["paper"] = mix([L(F + "181054.mp3", 0, 0, 1.0, 1.0)], .6)
S["squeak_0"] = squeak(620, 1180, .26, .01)
S["squeak_1"] = np.concatenate([squeak(700, 1350, .15, .02), np.zeros(1500), squeak(640, 1500, .2, .03)])
S["squeak_final"] = np.concatenate([squeak(700, 1500, .18, .02), np.zeros(1800), squeak(900, 420, .95, .05)])
S.update({name: make() for name, make in SYNTH.items()})
room = loop(load(F + "734663.mp3"), 7.0)
S["ambience"] = room / np.abs(room).max() * .4
for name, x in S.items():
    save(name, x)
seconds = sum(len(x) for x in S.values()) / RATE
print(f"{len(S)} sounds, {seconds:.0f} s total, sources: {len(used)}")
(OUT / "CREDITS.md").write_text(
    "# Sound sources\n\nAll recordings below are CC0 (public domain): Kenney (kenney.nl) and Freesound contributors.\n"
    "`squeak_*`, `alarm`, `bell`, `boing`, `ceramic`, `chord`, `ding`, `engine`, `hiss`, `motor`, `ratchet`, `saw` and `splash` are synthesised by tools/make_sfx.py.\n\n"
    + "\n".join(f"- {n}" for n in sorted(used)) + "\n", encoding="utf-8")

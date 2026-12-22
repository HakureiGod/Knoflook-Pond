"""Placeholder sounds for Knoflook Pond, made from code (sine waves, filtered noise, envelopes).

Writes short effects as 16-bit mono WAV (sfx/) and seamless ambience loops as OGG (ambience/).
Every file can be swapped for a real recording with the same name.
Run: python3 make_sounds.py <output folder>
"""
import os
import subprocess
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

RATE = 22050
rng = np.random.default_rng(7)


def t_axis(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def env(n, attack=0.005, release=0.1, hold=None):
    """Attack-release envelope over n samples (seconds for attack/release)."""
    a = max(int(attack * RATE), 1)
    r = max(int(release * RATE), 1)
    e = np.ones(n)
    e[:a] = np.linspace(0, 1, a)
    e[-r:] *= np.linspace(1, 0, r) ** 2
    return e


def decay(n, seconds):
    return np.exp(-np.arange(n) / RATE / seconds)


def filt(x, kind, freq, order=2):
    if kind == "band":
        sos = butter(order, [f / (RATE / 2) for f in freq], btype="band", output="sos")
    else:
        sos = butter(order, freq / (RATE / 2), btype=kind, output="sos")
    return sosfilt(sos, x)


def noise(n):
    return rng.uniform(-1, 1, n)


def tone(freqs, seconds, harmonics=(1.0, 0.3, 0.1), phase=0.0):
    """A sine with a frequency curve (array or number) and a few harmonics."""
    n = int(seconds * RATE)
    f = np.broadcast_to(np.asarray(freqs, dtype=float), (n,)) if np.ndim(freqs) == 0 else np.asarray(freqs)
    ph = 2 * np.pi * np.cumsum(f) / RATE + phase
    out = np.zeros(n)
    for k, amp in enumerate(harmonics, start=1):
        out += amp * np.sin(k * ph)
    return out


def note(freq, seconds, bright=0.3):
    n = int(seconds * RATE)
    return tone(freq, seconds, (1.0, bright, bright * 0.3)) * env(n, 0.004, seconds * 0.9) * decay(n, seconds * 0.4)


def place(dst, src, at):
    i = int(at * RATE)
    end = min(len(dst), i + len(src))
    dst[i:end] += src[: end - i]


def normalize(x, peak=0.8):
    m = np.max(np.abs(x))
    return x if m == 0 else x / m * peak


def write_wav(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())


def write_loop_ogg(path, x, fade=1.0):
    """Makes x loop seamlessly (its end crossfades into its start), then encodes OGG."""
    k = int(fade * RATE)
    head, tail = x[:k], x[-k:]
    w = np.linspace(0, 1, k)
    looped = x[:-k].copy()
    looped[:k] = head * w + tail * (1 - w)
    tmp = path + ".tmp.wav"
    write_wav(tmp, looped)
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "3", path], check=True)
    os.remove(tmp)


# --- Effects ---------------------------------------------------------------------------------

def cast_whoosh():
    s = 0.45
    n = int(s * RATE)
    x = noise(n)
    # a band of noise sweeping up then down
    out = np.zeros(n)
    for i, f in enumerate(np.linspace(500, 2200, 6)):
        seg = filt(x, "band", (f * 0.7, f * 1.3))
        w = np.exp(-((np.linspace(0, 1, n) - (0.2 + i * 0.1)) ** 2) / 0.02)
        out += seg * w
    return normalize(out * env(n, 0.03, 0.15), 0.5)


def bobber_splash():
    s = 0.7
    n = int(s * RATE)
    body = filt(noise(n), "low", 2500) * decay(n, 0.12)
    out = body * 0.8
    for _ in range(6):  # bubbles
        f0 = rng.uniform(500, 1100)
        d = rng.uniform(0.04, 0.08)
        b = tone(np.linspace(f0, f0 * 1.6, int(d * RATE)), d, (1.0,)) * env(int(d * RATE), 0.002, d * 0.8)
        place(out, b * 0.3, rng.uniform(0.05, 0.45))
    return normalize(out * env(n, 0.002, 0.3), 0.7)


def bite_plop():
    s = 0.22
    n = int(s * RATE)
    x = tone(np.geomspace(700, 180, n), s, (1.0, 0.2)) * env(n, 0.002, 0.15) * decay(n, 0.07)
    return normalize(x + filt(noise(n), "low", 1500) * decay(n, 0.02) * 0.4, 0.75)


def hook_snap():
    s = 0.18
    n = int(s * RATE)
    whip = filt(noise(n), "band", (1500, 5000)) * decay(n, 0.03)
    zing = tone(np.geomspace(1200, 2400, n), s, (1.0, 0.4)) * decay(n, 0.05) * 0.4
    return normalize((whip + zing) * env(n, 0.001, 0.08), 0.7)


def reel_click():
    s = 0.05
    n = int(s * RATE)
    x = filt(noise(n), "band", (2000, 6000)) * decay(n, 0.006) + tone(3100, s, (1.0,)) * decay(n, 0.004) * 0.5
    return normalize(x, 0.5)


def catch_jingle():
    """The fanfare for showing off a fish: a run up while the player spins (0.6 s, CatchShow's
    SPIN_SECONDS), then a bright chord as the fish pops up."""
    out = np.zeros(int(2.1 * RATE))
    for i, f in enumerate([392.0, 493.88, 440.0, 587.33, 659.25, 739.99]):
        place(out, note(f, 0.3, 0.4) * 0.8, i * 0.1)
    for f, amp in [(392.0, 0.5), (783.99, 1.0), (987.77, 0.7), (1174.66, 0.7)]:
        place(out, note(f, 1.4, 0.35) * amp, 0.6)
    for i, f in enumerate([1567.98, 1975.53, 2349.32]):  # a sparkle on top
        place(out, note(f, 0.5, 0.1) * 0.25, 0.75 + i * 0.09)
    return normalize(out, 0.7)


def catch_lost():
    out = np.zeros(int(0.8 * RATE))
    for i, f in enumerate([392.0, 349.23, 293.66]):
        place(out, note(f, 0.4, 0.2), i * 0.16)
    return normalize(out, 0.55)


def coins():
    out = np.zeros(int(0.6 * RATE))
    for i, f in enumerate([2093.0, 2637.0, 3136.0]):
        n = int(0.35 * RATE)
        ping = tone(f, 0.35, (1.0, 0.0, 0.25, 0.0, 0.1)) * env(n, 0.001, 0.3) * decay(n, 0.08)
        place(out, ping, i * 0.07)
    return normalize(out, 0.55)


def level_up():
    out = np.zeros(int(1.6 * RATE))
    for i, f in enumerate([392.0, 523.25, 659.25, 783.99, 1046.5]):
        place(out, note(f, 0.7, 0.45), i * 0.12)
    for f in [523.25, 659.25, 783.99]:  # a held chord at the end
        place(out, note(f, 0.9, 0.3) * 0.5, 0.6)
    return normalize(out, 0.7)


def achievement():
    """Two bright bells and a soft chord."""
    out = np.zeros(int(1.5 * RATE))
    for at, f in [(0.0, 880.0), (0.13, 1318.5)]:
        n = int(0.9 * RATE)
        place(out, tone(f, 0.9, (1.0, 0.0, 0.3, 0.0, 0.1)) * env(n, 0.002, 0.8) * decay(n, 0.3), at)
    for f in [440.0, 554.37, 659.25]:
        place(out, note(f, 1.1, 0.2) * 0.35, 0.13)
    return normalize(out, 0.6)


def contest():
    """A short horn call: two low notes and a long high one."""
    out = np.zeros(int(1.5 * RATE))
    for at, f, seconds in [(0.0, 293.66, 0.18), (0.2, 293.66, 0.18), (0.4, 440.0, 0.9)]:
        n = int(seconds * RATE)
        horn = tone(f, seconds, (1.0, 0.6, 0.45, 0.25, 0.15)) * env(n, 0.03, seconds * 0.8)
        place(out, horn, at)
    return normalize(out, 0.55)


def footstep(kind):
    s = 0.12
    n = int(s * RATE)
    if kind == "wood":
        x = tone(rng.uniform(170, 210), s, (1.0, 0.5, 0.2)) * decay(n, 0.03) + filt(noise(n), "band", (400, 1800)) * decay(n, 0.015) * 0.6
    else:
        x = filt(noise(n), "band", (300, 3000)) * decay(n, 0.035)
    return normalize(x * env(n, 0.003, 0.05), 0.4)


def jump():
    s = 0.15
    n = int(s * RATE)
    x = filt(noise(n), "band", (300, 1500)) * decay(n, 0.04) + tone(np.geomspace(220, 330, n), s, (1.0,)) * decay(n, 0.05) * 0.3
    return normalize(x * env(n, 0.003, 0.06), 0.35)


def land():
    s = 0.18
    n = int(s * RATE)
    x = filt(noise(n), "low", 900) * decay(n, 0.05) + tone(90, s, (1.0, 0.3)) * decay(n, 0.04) * 0.6
    return normalize(x * env(n, 0.002, 0.08), 0.5)


def ui_click():
    s = 0.06
    n = int(s * RATE)
    x = tone(1400, s, (1.0, 0.2)) * decay(n, 0.012) + filt(noise(n), "high", 3000) * decay(n, 0.004) * 0.3
    return normalize(x * env(n, 0.001, 0.03), 0.35)


def ui_open():
    s = 0.25
    n = int(s * RATE)
    x = filt(noise(n), "band", (800, 4000)) * env(n, 0.05, 0.15) * 0.5 + note(880, s, 0.2) * 0.3
    return normalize(x, 0.35)


def chat_pop():
    s = 0.12
    n = int(s * RATE)
    x = tone(np.geomspace(600, 1100, n), s, (1.0, 0.15)) * env(n, 0.002, 0.08) * decay(n, 0.05)
    return normalize(x, 0.4)


def buy():
    out = coins()
    out = np.concatenate([out, np.zeros(int(0.2 * RATE))])
    place(out, note(1567.98, 0.4, 0.3) * 0.4, 0.2)
    return normalize(out, 0.6)


def quack():
    out = np.zeros(int(0.5 * RATE))
    for i, d in enumerate([0.16, 0.13]):
        n = int(d * RATE)
        f = np.linspace(520, 380, n)
        x = tone(f, d, (1.0, 0.8, 0.6, 0.5, 0.35, 0.25, 0.15))  # buzzy, many harmonics
        x = filt(x, "band", (500, 2500)) * env(n, 0.01, d * 0.5)
        place(out, x, i * 0.2)
    return normalize(out, 0.6)


def bird_flap():
    s = 0.45
    n = int(s * RATE)
    out = np.zeros(n)
    for i in range(7):  # quick wing beats, fading
        m = int(0.04 * RATE)
        beat = filt(noise(m), "band", (600, 3000)) * env(m, 0.005, 0.03)
        place(out, beat * (1.0 - i / 8), i * 0.055)
    return normalize(out, 0.45)


# --- Ambience loops --------------------------------------------------------------------------

def skip():
    """A small, bright plip: a stone touching the water and bouncing off."""
    s = 0.12
    n = int(s * RATE)
    x = tone(np.geomspace(1500, 900, n), s, (1.0, 0.3)) * env(n, 0.001, 0.08) * decay(n, 0.03)
    return normalize(x + filt(noise(n), "band", (2500, 7000)) * decay(n, 0.01) * 0.5, 0.6)


def plunk():
    """A deeper plunk: the stone going under."""
    s = 0.3
    n = int(s * RATE)
    x = tone(np.geomspace(420, 130, n), s, (1.0, 0.25)) * env(n, 0.002, 0.2) * decay(n, 0.09)
    return normalize(x + filt(noise(n), "low", 1100) * decay(n, 0.04) * 0.5, 0.75)


def guitar_note():
    """A plucked guitar string (C3), Karplus-Strong: a burst of noise in a short delay line that
    loses its brightness every pass. The game plays it faster for higher notes."""
    freq = 130.81
    seconds = 1.6
    n = int(seconds * RATE)
    period = int(RATE / freq)
    rng = np.random.default_rng(3)
    line = rng.uniform(-1.0, 1.0, period)
    out = np.zeros(n)
    for i in range(n):
        j = i % period
        out[i] = line[j]
        line[j] = 0.996 * 0.5 * (line[j] + line[(j + 1) % period])
    body = filt(out, "low", 3500)
    return normalize(body * env(n, 0.002, 0.3), 0.8)


def ocarina_note():
    """A soft clay-flute note (C5): a round tone with a little breath and a gentle wobble."""
    seconds = 0.9
    n = int(seconds * RATE)
    t = np.arange(n) / RATE
    wobble = 1.0 + 0.004 * np.sin(2 * np.pi * 5.0 * t) * np.clip(t * 3.0, 0.0, 1.0)
    phase = 2 * np.pi * np.cumsum(523.25 * wobble) / RATE
    x = np.sin(phase) + 0.12 * np.sin(2 * phase) + 0.04 * np.sin(3 * phase)
    breath = filt(noise(n), "band", (900, 3000)) * 0.08
    return normalize((x + breath) * env(n, 0.04, 0.25), 0.7)


def birds(seconds=24.0):
    n = int(seconds * RATE)
    out = np.zeros(n)
    t = 0.3
    while t < seconds - 1.5:
        kind = rng.integers(3)
        base = rng.uniform(2200, 4200)
        for k in range(rng.integers(2, 6)):  # a little phrase of chirps
            d = rng.uniform(0.05, 0.14)
            m = int(d * RATE)
            if kind == 0:
                f = np.linspace(base, base * rng.uniform(1.2, 1.6), m)
            elif kind == 1:
                f = np.linspace(base * 1.4, base, m)
            else:
                f = base + 300 * np.sin(np.linspace(0, 6 * np.pi, m))
            c = tone(f, d, (1.0, 0.1)) * env(m, 0.01, d * 0.6)
            place(out, c * rng.uniform(0.3, 1.0), t + k * (d + rng.uniform(0.02, 0.08)))
        t += rng.uniform(0.6, 2.5)
    return normalize(out, 0.45)


def crickets(seconds=16.0):
    n = int(seconds * RATE)
    out = np.zeros(n)
    t = t_axis(seconds)
    for _ in range(4):
        f = rng.uniform(4000, 5200)
        rate = rng.uniform(2.5, 4.0)  # chirps per second
        offset = rng.uniform(0, 1)
        gate = ((np.sin(2 * np.pi * rate * t + offset * 6.28) > 0.6) * 1.0)
        trill = 0.5 + 0.5 * np.sin(2 * np.pi * 60 * t)
        out += np.sin(2 * np.pi * f * t) * filt(gate, "low", 60, 1) * trill * rng.uniform(0.3, 0.8)
    return normalize(out, 0.3)


def water(seconds=16.0):
    n = int(seconds * RATE)
    t = t_axis(seconds)
    x = filt(noise(n), "low", 500, 2)
    swell = 0.55 + 0.45 * np.sin(2 * np.pi * t / 4.0) * np.sin(2 * np.pi * t / 2.7 + 1)
    out = x * swell
    for _ in range(int(seconds * 3)):  # small laps
        d = rng.uniform(0.1, 0.25)
        m = int(d * RATE)
        lap = filt(noise(m), "band", (300, 1200)) * env(m, 0.03, d * 0.7)
        place(out, lap * rng.uniform(0.2, 0.5), rng.uniform(0, seconds - d))
    return normalize(out, 0.4)


def wind(seconds=20.0):
    n = int(seconds * RATE)
    t = t_axis(seconds)
    x = noise(n)
    low = filt(x, "band", (150, 600))
    high = filt(x, "band", (700, 1600))
    gust = 0.5 + 0.5 * np.sin(2 * np.pi * t / 7.0) * np.sin(2 * np.pi * t / 3.1 + 2)
    return normalize(low * (0.6 + 0.4 * gust) + high * gust * 0.4, 0.4)


def rain(seconds=16.0):
    n = int(seconds * RATE)
    hiss = filt(noise(n), "band", (1200, 7000)) * 0.6
    out = hiss + filt(noise(n), "low", 800) * 0.3
    drops = np.zeros(n)
    for _ in range(int(seconds * 40)):
        m = int(0.02 * RATE)
        d = filt(noise(m), "high", 2500) * decay(m, 0.004)
        place(drops, d * rng.uniform(0.2, 1.0), rng.uniform(0, seconds - 0.03))
    return normalize(out + drops * 0.5, 0.5)


def main(out_dir):
    effects = {
        "cast_whoosh": cast_whoosh(), "bobber_splash": bobber_splash(), "bite_plop": bite_plop(),
        "hook": hook_snap(), "reel_click": reel_click(), "catch": catch_jingle(), "catch_lost": catch_lost(),
        "coins": coins(), "buy": buy(), "level_up": level_up(), "step_grass": footstep("grass"),
        "step_wood": footstep("wood"), "jump": jump(), "land": land(), "ui_click": ui_click(),
        "ui_open": ui_open(), "chat_pop": chat_pop(), "quack": quack(), "bird_flap": bird_flap(),
        "skip": skip(), "plunk": plunk(),
        "guitar_note": guitar_note(), "ocarina_note": ocarina_note(), "achievement": achievement(), "contest": contest(),
    }
    for name, x in effects.items():
        write_wav(os.path.join(out_dir, "sfx", name + ".wav"), x)
    loops = {"birds": birds(), "crickets": crickets(), "water": water(), "wind": wind(), "rain": rain()}
    for name, x in loops.items():
        write_loop_ogg(os.path.join(out_dir, "ambience", name + ".ogg"), x)
    print("Wrote %d effects and %d loops to %s" % (len(effects), len(loops), out_dir))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "audio")

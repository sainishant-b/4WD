"""Generate the game's sound effects as small 16-bit mono WAVs.

No external assets / libraries needed (stdlib only). Re-run after tweaking:
    python tools/generate_sfx.py
Outputs into ../audio relative to this file.
"""
import math
import os
import random
import struct
import wave

RATE = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "audio")


def write_wav(name, samples):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name)
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        frames = bytearray()
        for s in samples:
            v = max(-1.0, min(1.0, s))
            frames += struct.pack("<h", int(v * 32767))
        w.writeframes(bytes(frames))
    print("wrote", path, "(%.2fs)" % (len(samples) / RATE))


def with_pre_roll(loop):
    """A seamless loop with its last PRE_ROLL seconds in front (see PRE_ROLL)."""
    n = round(PRE_ROLL * RATE)
    return loop[-n:] + loop


def sawtooth(t, f):
    return 2.0 * (t * f - math.floor(0.5 + t * f))


# The engine (2026-11-30, the user: "add a real car noise for acceleration and
# revving"; it was three detuned sawtooth waves, a synth buzz). A model of a
# racing V8 instead: every cylinder's firing is a short pressure pulse, with
# the slightly uneven timing and strength of a real crankshaft (the burble),
# rung through the exhaust pipe (resonant filters and a pipe echo), with
# combustion roar (noise in bursts on each firing; gone since 2026-12-01, see
# below), a little gear whine and
# soft saturation. Made at four steady speeds (ENGINE_RPMS); the game plays
# all four and crossfades by rev (engine_audio.gd), so no loop is pitched far
# from the speed it was made at (one clip pitched over the whole range sounds
# like a chipmunk at the top). Each loop is a whole number of engine cycles,
# and its filters run over it three times so their state wraps: it loops
# without a click.
#
# 2026-12-01, the user (on an iPad): the engine ticked "per second and also
# randomly", with an "air noise" that "is not needed". So: no combustion roar
# (filtered noise: the hiss) and no random wobble in the firings (in a 1 s
# loop the same wobble came round every second); every engine cycle is the
# same, the burble is the cylinders' fixed spread. And each loop lasts exactly
# LOOP_SECONDS, a whole number of samples at 44.1 and 48 kHz alike: a web page
# plays it at the device's rate (48 kHz on iPads), and a loop that came out a
# fraction of a sample short there jumped at the join every time round. The
# rpms are multiples of 240 so whole engine cycles fill it.
#
# 2026-12-02, the user: still "static clicking" while it revs. Recorded off a
# web page, every loop dropped to zero for its first few samples each time
# round: a web build turns each WAV into the browser's audio by running it
# through Godot's own resampler (audio_driver_web.cpp register_sample), which
# starts from silence, so the first ~4 samples come out wrong, and the loop
# repeated them. So a looping sound is written with PRE_ROLL seconds of its own
# end in front (`with_pre_roll`), and the game loops from there to the end
# (engine_audio.gd and car_fx.gd set `loop_begin`; reddit/tools/export-godot.mjs
# makes the browser honour it): the bad samples fall in the lead-in, played
# once at the start, from silence. 10 ms is a whole number of samples at 44.1
# and 48 kHz too.
LOOP_SECONDS = 0.5
PRE_ROLL = 0.01   # keep in step with engine_audio.gd and car_fx.gd PRE_ROLL
ENGINE_RPMS = [1200, 3600, 6000, 8400]   # keep in step with engine_audio.gd LAYER_RPMS
ENGINE_CYLINDERS = 8
# Per cylinder: timing offset (degrees of crank) and strength.
ENGINE_SPREAD = [(0, 1.0), (7, 0.86), (-5, 1.08), (3, 0.92), (-6, 1.04), (4, 0.9), (-3, 1.1), (5, 0.95)]


class Biquad:
    """RBJ cookbook filter (lowpass / highpass / bandpass with constant 0 dB peak)."""

    def __init__(self, kind, freq, q):
        w = 2 * math.pi * freq / RATE
        cw, sw = math.cos(w), math.sin(w)
        alpha = sw / (2 * q)
        if kind == "lowpass":
            b = [(1 - cw) / 2, 1 - cw, (1 - cw) / 2]
        elif kind == "highpass":
            b = [(1 + cw) / 2, -(1 + cw), (1 + cw) / 2]
        else:   # bandpass
            b = [alpha, 0.0, -alpha]
        a0 = 1 + alpha
        self.b = [x / a0 for x in b]
        self.a = [-2 * cw / a0, (1 - alpha) / a0]
        self.x1 = self.x2 = self.y1 = self.y2 = 0.0

    def run(self, xs):
        b0, b1, b2 = self.b
        a1, a2 = self.a
        x1, x2, y1, y2 = self.x1, self.x2, self.y1, self.y2
        out = []
        for x in xs:
            y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
            x2, x1, y2, y1 = x1, x, y1, y
            out.append(y)
        self.x1, self.x2, self.y1, self.y2 = x1, x2, y1, y2
        return out


def engine_layer(rpm):
    """One seamless loop of the engine held at `rpm` (LOOP_SECONDS long)."""
    cycle = 120.0 / rpm                       # one 720-degree engine cycle (4-stroke)
    cycles = round(LOOP_SECONDS / cycle)
    n = round(LOOP_SECONDS * RATE)
    assert abs(cycles * cycle - LOOP_SECONDS) < 1e-9, "rpm must fit whole cycles in the loop"
    k = rpm / 8400.0                          # 0..1 across the range

    # Firing pulses: a fast rise and a decay, shorter and sharper at high rpm.
    tau = 0.0016 - 0.0010 * k
    shape = []
    for i in range(int(tau * 9 * RATE)):
        t = i / RATE / tau
        shape.append(t * math.exp(1.0 - t))
    pulses = [0.0] * n
    for c in range(cycles):
        for j, (offset, strength) in enumerate(ENGINE_SPREAD):
            angle = j * 720.0 / ENGINE_CYLINDERS + offset * (1.0 - 0.6 * k)
            at = (c + angle / 720.0) * cycle * RATE
            start = int(at)
            frac = at - start
            # Split between two samples so every cycle lands exactly alike.
            for i, s in enumerate(shape):
                pulses[(start + i) % n] += strength * s * (1.0 - frac)
                pulses[(start + i + 1) % n] += strength * s * frac

    # Through the exhaust: body (low-pass), pipe resonances, and the pipe's echo.
    body = Biquad("lowpass", 700.0 + 900.0 * k, 0.8)
    res1 = Biquad("bandpass", 150.0 + 60.0 * k, 1.6)
    res2 = Biquad("bandpass", 430.0 + 140.0 * k, 2.5)
    res3 = Biquad("bandpass", 1150.0 + 500.0 * k, 3.5)
    looped = pulses * 3
    mix = [0.0] * (3 * n)
    for f, g in ((body, 1.0), (res1, 1.6), (res2, 0.9), (res3, 0.35 + 0.3 * k)):
        for i, y in enumerate(f.run(looped)):
            mix[i] += g * y
    delay = int(0.0023 * RATE)
    for i in range(delay, 3 * n):
        mix[i] += 0.38 * mix[i - delay]
    mix = mix[n:2 * n]

    # Gear whine (rises with rpm) and soft saturation for the growl.
    whine_f = rpm / 60.0 * 6.0
    whine_cycles = max(1, round(whine_f * n / RATE))   # whole cycles per loop
    out = []
    peak = max(abs(x) for x in mix) or 1.0
    for i in range(n):
        v = mix[i] / peak
        v += (0.015 + 0.03 * k) * math.sin(2 * math.pi * whine_cycles * i / n)
        out.append(math.tanh(1.8 * v))
    # Off the top (an exhaust is dull next to a synth) and below 35 Hz, then
    # all four to the same loudness, kept under clipping.
    for f in (Biquad("lowpass", 2200.0 + 2800.0 * k, 0.7), Biquad("highpass", 35.0, 0.7)):
        out = f.run(out * 3)[n:2 * n]
    rms = math.sqrt(sum(x * x for x in out) / n) or 1.0
    peak = max(abs(x) for x in out) or 1.0
    gain = min(0.22 / rms, 0.95 / peak)
    return [gain * x for x in out]


def engine():
    return [engine_layer(rpm) for rpm in ENGINE_RPMS]


def ding():
    # Short bright two-note chime with a quick exponential decay.
    dur = 0.20
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        env = math.exp(-t * 16.0)
        v = math.sin(2 * math.pi * 988.0 * t) + 0.6 * math.sin(2 * math.pi * 1319.0 * t)
        out.append(v * env * 0.4)
    return out


def fanfare():
    # Ascending arpeggio for the finish.
    notes = [523.25, 659.25, 783.99, 1046.5]
    seg = 0.14
    out = []
    for idx, f in enumerate(notes):
        n = int(RATE * seg)
        for i in range(n):
            t = i / RATE
            env = math.exp(-t * 6.0) * min(1.0, t * 40.0)
            v = math.sin(2 * math.pi * f * t) + 0.4 * math.sin(2 * math.pi * f * 2 * t)
            out.append(v * env * 0.35)
    return out


def beep():
    # Short countdown tick.
    dur = 0.09
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        env = math.exp(-t * 22.0)
        out.append(math.sin(2 * math.pi * 660.0 * t) * env * 0.4)
    return out


def go_tone():
    # Brighter, slightly longer "GO!" tone.
    dur = 0.30
    n = int(RATE * dur)
    out = []
    for i in range(n):
        t = i / RATE
        env = math.exp(-t * 5.0) * min(1.0, t * 60.0)
        v = math.sin(2 * math.pi * 990.0 * t) + 0.4 * math.sin(2 * math.pi * 1980.0 * t)
        out.append(v * env * 0.4)
    return out


def _noise(seed):
    rng = random.Random(seed)
    return lambda: rng.uniform(-1.0, 1.0)


def boost():
    # Boost pad whoosh: noise swept open (a one-pole low-pass rising) under a
    # sine sliding up, 0.7 s.
    dur = 0.7
    n = int(RATE * dur)
    noise = _noise(1)
    lp = 0.0
    phase = 0.0
    out = []
    for i in range(n):
        t = i / RATE
        k = t / dur
        a = 0.04 + 0.4 * k
        lp += a * (noise() - lp)
        f = 180.0 + 760.0 * k * k
        phase += 2 * math.pi * f / RATE
        env = min(1.0, t * 30.0) * (1.0 - k) ** 1.4
        out.append((lp * 1.6 + 0.3 * math.sin(phase)) * env * 0.55)
    return out


def crash():
    # A counted wall hit: a low thud falling in pitch, a burst of grit and a
    # metallic clank (inharmonic partials), 0.6 s.
    dur = 0.6
    n = int(RATE * dur)
    noise = _noise(2)
    lp = 0.0
    phase = 0.0
    out = []
    for i in range(n):
        t = i / RATE
        f = 45.0 + 60.0 * math.exp(-t * 8.0)
        phase += 2 * math.pi * f / RATE
        thud = math.sin(phase) * math.exp(-t * 7.0)
        lp += 0.35 * (noise() - lp)
        grit = lp * math.exp(-t * 13.0) * 1.6
        clank = sum(math.sin(2 * math.pi * fr * t) for fr in (1730.0, 2410.0, 3170.0)) * math.exp(-t * 11.0) * 0.12
        out.append((thud * 0.8 + grit + clank) * min(1.0, t * 400.0) * 0.6)
    return out


def scrape():
    # Grinding along a wall: gritty noise, pulsing 24 times a second, 0.5 s
    # (a whole number of pulses, so it loops).
    dur = 0.5
    n = int(RATE * dur)
    noise = _noise(3)
    lp = 0.0
    out = []
    for i in range(n):
        t = i / RATE
        lp += 0.3 * (noise() - lp)
        hiss = noise() * 0.25
        pulse = 0.65 + 0.35 * math.sin(2 * math.pi * 24.0 * t)
        out.append((lp * 1.4 + hiss) * pulse * 0.4)
    return out


def jump():
    # Take-off (the dormant obstacle ramps' hop): a rising swoop, 0.4 s.
    dur = 0.4
    n = int(RATE * dur)
    noise = _noise(4)
    lp = 0.0
    phase = 0.0
    out = []
    for i in range(n):
        t = i / RATE
        k = t / dur
        f = 220.0 + 700.0 * k
        phase += 2 * math.pi * f / RATE
        lp += (0.05 + 0.3 * k) * (noise() - lp)
        env = min(1.0, t * 25.0) * (1.0 - k)
        out.append((0.45 * math.sin(phase) + lp) * env * 0.5)
    return out


def land():
    # Touching down: a short thump, 0.3 s.
    dur = 0.3
    n = int(RATE * dur)
    noise = _noise(5)
    lp = 0.0
    phase = 0.0
    out = []
    for i in range(n):
        t = i / RATE
        f = 50.0 + 70.0 * math.exp(-t * 18.0)
        phase += 2 * math.pi * f / RATE
        lp += 0.25 * (noise() - lp)
        v = math.sin(phase) * math.exp(-t * 12.0) + lp * math.exp(-t * 28.0) * 1.5
        out.append(v * min(1.0, t * 500.0) * 0.6)
    return out


def ui_click():
    # A button press (2026-12-01, the user: "a low volume satisfying clicking
    # noise"; it was a 1.75 kHz tone, more beep than click): a soft "tock" like
    # a good keyboard key, 0.04 s. A short burst of noise rung through a
    # band-pass (the snap), a little low thump that drops in pitch (the key
    # bottoming out) and a faint plastic ring. UiFeel plays it quietly, as the
    # button goes down.
    dur = 0.04
    n = int(RATE * dur)
    rng = random.Random(6)
    snap_raw = [rng.uniform(-1.0, 1.0) * math.exp(-i / RATE * 700.0) for i in range(n)]
    snap = Biquad("bandpass", 3200.0, 1.3).run(snap_raw)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / RATE
        attack = min(1.0, t / 0.0004)          # no hard edge
        f = 150.0 + 90.0 * math.exp(-t * 120.0)   # 240 -> 150 Hz
        phase += 2 * math.pi * f / RATE
        thump = math.sin(phase) * math.exp(-t * 70.0)
        ring = math.sin(2 * math.pi * 1250.0 * t) * math.exp(-t * 260.0)
        out.append(attack * (2.2 * snap[i] + 0.55 * thump + 0.12 * ring))
    peak = max(abs(x) for x in out) or 1.0
    fade = int(RATE * 0.004)   # the tail fades to nothing
    return [x / peak * 0.6 * min(1.0, (n - i) / fade) for i, x in enumerate(out)]


def ui_whoosh():
    # The sweep between screens: airy noise swelling and falling away, its
    # low-pass opening then closing, 0.34 s.
    dur = 0.34
    n = int(RATE * dur)
    noise = _noise(7)
    lp = 0.0
    out = []
    for i in range(n):
        t = i / RATE
        k = t / dur
        a = 0.03 + 0.22 * math.sin(math.pi * k)
        lp += a * (noise() - lp)
        env = math.sin(math.pi * min(1.0, k * 1.15)) ** 2
        out.append(lp * env * 0.55)
    return out


def ui_pop():
    # A pop-up landing (rank plate, streak chip): a quick upward blip, 0.12 s.
    dur = 0.12
    n = int(RATE * dur)
    phase = 0.0
    out = []
    for i in range(n):
        t = i / RATE
        f = 480.0 + 620.0 * (t / dur) ** 0.6
        phase += 2 * math.pi * f / RATE
        env = math.exp(-t * 26.0) * min(1.0, t * 700.0)
        out.append((math.sin(phase) + 0.25 * math.sin(2 * phase)) * env * 0.33)
    return out


def best():
    # A new best time: two bell notes a fourth apart, softly ringing, 0.75 s.
    out = [0.0] * int(RATE * 0.75)
    for start, f in ((0.0, 1318.5), (0.11, 1760.0)):
        for i in range(int(RATE * start), len(out)):
            t = i / RATE - start
            env = math.exp(-t * 5.5) * min(1.0, t * 900.0)
            v = math.sin(2 * math.pi * f * t) + 0.35 * math.sin(2 * math.pi * f * 2.76 * t) * math.exp(-t * 9.0)
            out[i] += v * env * 0.2
    return out


if __name__ == "__main__":
    for i, layer in enumerate(engine()):
        write_wav("engine_%d.wav" % i, with_pre_roll(layer))
    write_wav("checkpoint.wav", ding())
    write_wav("finish.wav", fanfare())
    write_wav("beep.wav", beep())
    write_wav("go.wav", go_tone())
    write_wav("boost.wav", boost())
    write_wav("crash.wav", crash())
    write_wav("scrape.wav", with_pre_roll(scrape()))
    write_wav("jump.wav", jump())
    write_wav("land.wav", land())
    write_wav("ui_click.wav", ui_click())
    write_wav("ui_whoosh.wav", ui_whoosh())
    write_wav("ui_pop.wav", ui_pop())
    write_wav("best.wav", best())

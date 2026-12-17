#!/usr/bin/env python3
"""Synthesize every sound effect and music track of GARIS DEPAN from scratch.

Run:  python3 tools/gen_audio.py      (needs numpy, scipy, soundfile)
Short effects are written as 16-bit WAV, loops and music as Ogg Vorbis.
"""
import math
import os

import numpy as np
import soundfile as sf
from scipy import signal

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio")
os.makedirs(OUT, exist_ok=True)
SR = 44100
rng = np.random.default_rng(1234)


# ------------------------------------------------------------------ helpers
def t_axis(dur, sr=SR):
    return np.arange(int(dur * sr)) / sr


def noise(dur, sr=SR):
    return rng.uniform(-1, 1, int(dur * sr))


def noisen(n):
    return rng.uniform(-1, 1, int(n))


def brown(dur, sr=SR):
    w = rng.normal(0, 1, int(dur * sr))
    b = np.cumsum(w)
    b = signal.lfilter([1, -1], [1, -0.995], b)  # leaky: remove DC drift
    return b / (np.abs(b).max() + 1e-9)


def lp(x, fc, order=2, sr=SR):
    b, a = signal.butter(order, min(fc / (sr / 2), 0.99), "low")
    return signal.lfilter(b, a, x)


def hp(x, fc, order=2, sr=SR):
    b, a = signal.butter(order, min(fc / (sr / 2), 0.99), "high")
    return signal.lfilter(b, a, x)


def bp(x, f1, f2, order=2, sr=SR):
    b, a = signal.butter(order, [f1 / (sr / 2), min(f2 / (sr / 2), 0.99)], "band")
    return signal.lfilter(b, a, x)


def env_exp(n, tau, sr=SR, attack=0.0):
    t = np.arange(n) / sr
    e = np.exp(-t / max(tau, 1e-4))
    if attack > 0:
        e *= np.clip(t / attack, 0, 1)
    return e


def pad_to(x, n):
    if len(x) >= n:
        return x[:n]
    return np.concatenate([x, np.zeros(n - len(x))])


def mix(*parts):
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[:len(p)] += p
    return out


def place(buf, x, at, sr=SR, gain=1.0):
    i = int(at * sr)
    if i >= len(buf):
        return
    j = min(len(buf), i + len(x))
    buf[i:j] += x[: j - i] * gain


def normalize(x, peak=0.95):
    m = np.abs(x).max()
    return x * (peak / m) if m > 0 else x


def soft(x, drive=1.5):
    return np.tanh(x * drive) / np.tanh(drive)


def fade(x, fin=0.002, fout=0.01, sr=SR):
    x = x.copy()
    a = int(fin * sr)
    b = int(fout * sr)
    if a > 0:
        x[:a] *= np.linspace(0, 1, a)
    if b > 0:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def reverb_ir(dur=1.8, tone=4000, stereo=False, sr=SR, seed=7):
    r = np.random.default_rng(seed)
    n = int(dur * sr)
    t = np.arange(n) / sr
    chans = []
    for c in range(2 if stereo else 1):
        w = r.normal(0, 1, n) * np.exp(-t / (dur / 6.5))
        w = lp(w, tone)
        w[: int(0.012 * sr)] *= np.linspace(0, 1, int(0.012 * sr))
        chans.append(w / np.sqrt(np.sum(w ** 2)))
    return chans


def reverb(x, wet=0.25, dur=1.6, tone=3500, seed=7):
    ir = reverb_ir(dur, tone, seed=seed)[0]
    y = signal.fftconvolve(x, ir)[: len(x) + len(ir)]
    out = pad_to(x, len(y)) * (1 - wet * 0.5) + y * wet
    return out


def write_wav(name, x, sr=SR):
    x = normalize(fade(x), 0.92)
    sf.write(os.path.join(OUT, name), x.astype(np.float32), sr, subtype="PCM_16")
    print("wrote", name, f"{len(x) / sr:.2f}s")


def write_ogg(name, x, sr=SR, peak=0.9):
    x = np.asarray(x)
    m = np.abs(x).max()
    if m > 0:
        x = x * (peak / m)
    # libsndfile's Vorbis encoder can crash on very large single writes: stream in blocks
    ch = 1 if x.ndim == 1 else x.shape[1]
    with sf.SoundFile(os.path.join(OUT, name), "w", sr, ch, format="OGG", subtype="VORBIS") as f:
        for i in range(0, x.shape[0], 8192):
            f.write(x[i:i + 8192].astype(np.float32))
    print("wrote", name, f"{x.shape[0] / sr:.2f}s")


def loopify(x, xfade=1.0, sr=SR):
    """Make a mono/stereo buffer loop seamlessly by crossfading its tail into the head."""
    n = int(xfade * sr)
    head = x[:n].copy()
    tail = x[-n:].copy()
    w = np.linspace(0, 1, n)
    if x.ndim == 2:
        w = w[:, None]
    body = x[n:-n] if len(x) > 2 * n else x[n:]
    start = tail * (1 - w) + head * w
    return np.concatenate([start, body[: len(body)]], axis=0) if len(body) else start


def fold_tail(x, length):
    """Fold anything past `length` back on to the start (for music loops with reverb tails)."""
    out = x[:length].copy()
    rest = x[length:]
    while len(rest):
        k = min(len(rest), length)
        out[:k] += rest[:k]
        rest = rest[k:]
    return out


# ------------------------------------------------------------------ weapons
def gunshot(body_hz=110, body_tau=0.06, crack=1.0, crack_tau=0.004, mid_lp=2500, mid_tau=0.05,
            tail_tau=0.35, tail_lp=900, tail_gain=0.45, echoes=((0.11, 0.25), (0.27, 0.12)),
            dur=1.3, drive=2.2, mech=0.0, seed=0):
    global rng
    rng = np.random.default_rng(seed)
    n = int(dur * SR)
    t = np.arange(n) / SR
    # supersonic crack / muzzle blast transient
    c = hp(noise(dur), 1800) * env_exp(n, crack_tau) * crack
    # pressure "body": pitch-dropping sine thump
    f = body_hz * (1 + 1.5 * np.exp(-t / 0.012))
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * env_exp(n, body_tau, attack=0.0008) * 1.3
    # mid blast noise
    mid = lp(noise(dur), mid_lp) * env_exp(n, mid_tau, attack=0.0005) * 1.2
    # outdoor tail and slapback echoes
    tail = lp(noise(dur), tail_lp, 2) * env_exp(n, tail_tau, attack=0.01) * tail_gain
    out = c + body + mid + tail
    for dt, g in echoes:
        e = lp(np.roll(c + mid, int(dt * SR)), 1600) * g
        e[: int(dt * SR)] = 0
        out += e
    if mech > 0:
        clk = bp(noise(0.03), 2500, 7000) * env_exp(int(0.03 * SR), 0.004) * mech
        place(out, clk, 0.045)
    return soft(out, drive)


def metal_click(freqs=(2300, 3700, 5100), tau=0.03, noise_amt=0.6, dur=0.12):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = bp(noise(dur), 1500, 8000) * env_exp(n, 0.003) * noise_amt
    for i, f in enumerate(freqs):
        x += np.sin(2 * np.pi * f * t + i) * env_exp(n, tau * (1 - i * 0.2)) * 0.35
    return x


def make_weapons():
    write_wav("pistol_shot.wav", gunshot(body_hz=150, body_tau=0.04, crack=0.8, mid_lp=3200, mid_tau=0.03,
                                         tail_tau=0.25, tail_lp=1100, tail_gain=0.35, dur=0.9, seed=1))
    write_wav("rifle_shot.wav", gunshot(body_hz=105, body_tau=0.055, crack=1.2, mid_lp=2600, mid_tau=0.045,
                                        tail_tau=0.42, tail_lp=950, tail_gain=0.5, dur=1.2, seed=2))
    write_wav("rifle_shot2.wav", gunshot(body_hz=98, body_tau=0.06, crack=1.1, mid_lp=2300, mid_tau=0.05,
                                         tail_tau=0.45, tail_lp=850, tail_gain=0.5, dur=1.2, seed=3))
    write_wav("smg_shot.wav", gunshot(body_hz=135, body_tau=0.035, crack=0.9, mid_lp=3000, mid_tau=0.03,
                                      tail_tau=0.25, tail_lp=1100, tail_gain=0.35, dur=0.8, seed=4))
    write_wav("shotgun_shot.wav", gunshot(body_hz=70, body_tau=0.1, crack=1.0, mid_lp=1800, mid_tau=0.09,
                                          tail_tau=0.6, tail_lp=700, tail_gain=0.6, dur=1.6, drive=2.8, seed=5))
    write_wav("sniper_shot.wav", gunshot(body_hz=80, body_tau=0.08, crack=1.6, crack_tau=0.006, mid_lp=2200,
                                         mid_tau=0.07, tail_tau=0.9, tail_lp=750, tail_gain=0.6,
                                         echoes=((0.18, 0.35), (0.42, 0.2), (0.8, 0.1)), dur=2.4, drive=2.6, seed=6))
    write_wav("mg_shot.wav", gunshot(body_hz=90, body_tau=0.06, crack=1.2, mid_lp=2200, mid_tau=0.055,
                                     tail_tau=0.4, tail_lp=800, tail_gain=0.5, dur=1.1, drive=2.6, seed=7))
    # tank cannon: big blast
    can = gunshot(body_hz=45, body_tau=0.2, crack=1.8, crack_tau=0.008, mid_lp=1200, mid_tau=0.15,
                  tail_tau=1.2, tail_lp=500, tail_gain=0.8, echoes=((0.25, 0.4), (0.6, 0.25)), dur=3.0, drive=3.0, seed=8)
    write_wav("cannon_shot.wav", can)
    # rocket launch: pop + whoosh
    n = int(1.6 * SR)
    t = np.arange(n) / SR
    pop = gunshot(body_hz=70, body_tau=0.05, crack=0.6, mid_lp=1500, mid_tau=0.05, tail_tau=0.2, tail_gain=0.2,
                  echoes=(), dur=0.6, drive=1.8, seed=9)
    wh = noise(1.6)
    fc = 600 + 2200 * np.exp(-t / 0.5)
    blk = 512
    whoosh = np.zeros(n)
    # time-varying band: process in chunks with sweeping centre
    zi = None
    for i in range(0, n, blk):
        c = fc[i]
        b, a = signal.butter(2, [max(80, c * 0.5) / (SR / 2), min(c * 1.6, SR / 2 - 100) / (SR / 2)], "band")
        if zi is None:
            zi = signal.lfilter_zi(b, a) * 0
        seg, zi = signal.lfilter(b, a, wh[i:i + blk], zi=zi)
        whoosh[i:i + len(seg)] = seg
    whoosh *= env_exp(n, 0.6, attack=0.03) * 2.0
    write_wav("rocket_launch.wav", mix(pop, whoosh))
    # rocket flight loop
    fl = bp(noise(2.5), 300, 2500) * 0.7 + lp(noise(2.5), 300) * 0.6
    fl = fl * (0.85 + 0.15 * np.sin(2 * np.pi * 13 * t_axis(2.5)))
    write_wav("rocket_loop.wav", loopify(fl, 0.4))

    # reload: mag out, mag in, bolt
    buf = np.zeros(int(1.4 * SR))
    place(buf, metal_click((1800, 2900, 4100), 0.025, 0.5), 0.05, gain=0.7)
    place(buf, lp(noise(0.12), 1500) * env_exp(int(0.12 * SR), 0.04) * 0.4, 0.09)
    place(buf, metal_click((1400, 2600, 3500), 0.03, 0.9), 0.62, gain=1.0)
    place(buf, metal_click((2200, 3300, 5200), 0.02, 0.7), 1.02, gain=0.9)
    place(buf, metal_click((2600, 4000, 6100), 0.018, 0.7), 1.14, gain=0.9)
    write_wav("reload.wav", buf)
    write_wav("shotgun_pump.wav", mix(metal_click((900, 1700, 2600), 0.04, 0.8),
                                      np.concatenate([np.zeros(int(0.16 * SR)), metal_click((1200, 2100, 3300), 0.035, 0.9)])))
    write_wav("dry_fire.wav", metal_click((3100, 4700), 0.012, 0.9, dur=0.08))
    sw = lp(noise(0.25), 1200) * env_exp(int(0.25 * SR), 0.06, attack=0.02) * 0.6
    write_wav("weapon_switch.wav", mix(sw, np.concatenate([np.zeros(int(0.12 * SR)), metal_click((2000, 3100), 0.02, 0.7)])))
    write_wav("pin_pull.wav", mix(metal_click((3500, 5200), 0.03, 0.6, dur=0.2), np.concatenate([np.zeros(int(0.08 * SR)), metal_click((2900, 4400), 0.05, 0.3, dur=0.2)])))
    b = metal_click((820, 1340, 2210), 0.05, 0.6, dur=0.25)
    write_wav("grenade_bounce.wav", b)


# ------------------------------------------------------------------ explosions
def explosion(dur=3.5, low=60, rumble_tau=0.9, rumble_lp=300, crackle=1.0, debris=1.0, seed=0, drive=2.5):
    global rng
    rng = np.random.default_rng(seed)
    n = int(dur * SR)
    t = np.arange(n) / SR
    blast = lp(noise(dur), 4000) * env_exp(n, 0.03, attack=0.001) * 1.6
    f = low * (1 + 2.0 * np.exp(-t / 0.05))
    thump = np.sin(2 * np.pi * np.cumsum(f) / SR) * env_exp(n, 0.25, attack=0.002) * 1.8
    rumble = lp(brown(dur), rumble_lp, 2) * env_exp(n, rumble_tau, attack=0.02) * 2.2
    roar = lp(noise(dur), 900) * env_exp(n, rumble_tau * 0.5, attack=0.01) * 0.6
    cr = np.zeros(n)
    k = int(140 * crackle)
    for _ in range(k):
        at = rng.exponential(0.35)
        if at > dur - 0.1:
            continue
        g = rng.uniform(0.1, 0.6) * math.exp(-at / 0.8)
        L = int(rng.uniform(0.002, 0.008) * SR)
        place(cr, hp(noisen(L), 900) * env_exp(L, 0.002), at, gain=g)
    db = np.zeros(n)
    for _ in range(int(40 * debris)):
        at = rng.uniform(0.25, min(dur - 0.2, 2.2))
        L = int(0.06 * SR)
        snd = bp(noisen(L), rng.uniform(800, 2500), 6000) * env_exp(L, 0.01)
        place(db, snd, at, gain=rng.uniform(0.05, 0.2) * math.exp(-(at - 0.25) / 1.2))
    out = blast + thump + rumble + roar + cr * 0.8 + db
    return soft(out, drive)


def make_explosions():
    write_wav("explosion.wav", explosion(seed=11))
    write_wav("explosion2.wav", explosion(seed=12, low=55, rumble_tau=1.0))
    write_wav("explosion_big.wav", explosion(dur=5.0, low=40, rumble_tau=1.5, rumble_lp=220, crackle=1.6, debris=1.6, seed=13, drive=3.0))
    d = explosion(dur=4.5, low=45, rumble_tau=1.2, rumble_lp=180, crackle=0.3, debris=0.2, seed=14)
    d = lp(d, 380, 2)
    d = reverb(d, wet=0.6, dur=2.5, tone=600)
    write_wav("distant_boom.wav", d)
    d2 = explosion(dur=4.0, low=50, rumble_tau=1.0, rumble_lp=200, crackle=0.2, debris=0.1, seed=15)
    write_wav("distant_boom2.wav", reverb(lp(d2, 300, 2), wet=0.7, dur=3.0, tone=500))


# ------------------------------------------------------------------ impacts, foley
def make_foley():
    global rng
    rng = np.random.default_rng(77)
    for i in range(3):
        n = int(0.25 * SR)
        thud = lp(noise(0.25), 700) * env_exp(n, 0.025, attack=0.0005) * 1.2
        grit = hp(noise(0.25), 2500) * env_exp(n, 0.012) * 0.35
        t = np.arange(n) / SR
        thump = np.sin(2 * np.pi * (140 + i * 20) * t) * env_exp(n, 0.02) * 0.5
        write_wav(f"impact_dirt{i + 1}.wav", thud + grit + thump)
    for i in range(2):
        m = metal_click((1900 + i * 400, 3100 + i * 300, 4700 - i * 200), 0.09, 0.8, dur=0.5)
        write_wav(f"impact_metal{i + 1}.wav", m)
    n = int(0.3 * SR)
    hard = hp(noise(0.3), 1200) * env_exp(n, 0.01) + bp(noise(0.3), 400, 2500) * env_exp(n, 0.04) * 0.6
    write_wav("impact_hard.wav", hard)
    # flesh hit
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    fl = lp(noise(0.25), 500) * env_exp(n, 0.04) + np.sin(2 * np.pi * 90 * t) * env_exp(n, 0.05) * 0.8
    write_wav("hit_flesh.wav", fl)
    # bullet whiz / crack passing by
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    w = noise(0.35)
    out = np.zeros(n)
    zi = None
    blk = 256
    for i in range(0, n, blk):
        c = 3800 - 2600 * (i / n)
        b, a = signal.butter(2, [c * 0.7 / (SR / 2), c * 1.3 / (SR / 2)], "band")
        if zi is None:
            zi = np.zeros(max(len(a), len(b)) - 1)
        seg, zi = signal.lfilter(b, a, w[i:i + blk], zi=zi)
        out[i:i + len(seg)] = seg
    shape = np.exp(-((t - 0.08) / 0.05) ** 2)
    crack = hp(noise(0.35), 3000) * env_exp(n, 0.002) * 0.8
    write_wav("whiz.wav", out * shape * 3 + crack)
    # footsteps (dirt / grass crunch)
    for i in range(4):
        n = int(0.22 * SR)
        t = np.arange(n) / SR
        x = lp(noise(0.22), 1400 + i * 200) * env_exp(n, 0.035, attack=0.004) * 0.9
        for _ in range(14):
            at = rng.uniform(0.0, 0.08)
            L = int(0.004 * SR)
            place(x, hp(noisen(L), 2500) * env_exp(L, 0.0015), at, gain=rng.uniform(0.1, 0.35))
        x += np.sin(2 * np.pi * 70 * t) * env_exp(n, 0.03) * 0.4
        write_wav(f"step{i + 1}.wav", x)
    # body fall
    n = int(0.6 * SR)
    t = np.arange(n) / SR
    fall = lp(noise(0.6), 400) * env_exp(n, 0.08) * 1.2 + np.sin(2 * np.pi * 60 * t) * env_exp(n, 0.08)
    place(fall, metal_click((1200, 2000), 0.04, 0.4, dur=0.15), 0.12, gain=0.5)
    write_wav("body_fall.wav", fall)
    # heartbeat (lub-dub), 1 second
    hb = np.zeros(SR)
    for at, g in ((0.0, 1.0), (0.28, 0.7)):
        L = int(0.18 * SR)
        tt = np.arange(L) / SR
        beat = np.sin(2 * np.pi * (48 + 20 * np.exp(-tt / 0.02)) * tt) * env_exp(L, 0.05, attack=0.006)
        place(hb, beat, at + 0.05, gain=g)
    write_wav("heartbeat.wav", hb)
    # player hurt: muffled thump + ring
    n = int(0.5 * SR)
    t = np.arange(n) / SR
    hurt = lp(noise(0.5), 300) * env_exp(n, 0.05) * 1.2 + np.sin(2 * np.pi * 75 * t) * env_exp(n, 0.1)
    hurt += np.sin(2 * np.pi * 3100 * t) * env_exp(n, 0.25, attack=0.02) * 0.05
    write_wav("hurt.wav", hurt)
    # medkit: zip + tape rip
    n = int(0.7 * SR)
    zp = np.zeros(n)
    for k in range(18):
        L = int(0.01 * SR)
        place(zp, bp(noisen(L), 1500, 5000) * env_exp(L, 0.004), 0.02 + k * 0.018, gain=0.5)
    rip = bp(noise(0.3), 800, 4000) * env_exp(int(0.3 * SR), 0.12, attack=0.03)
    place(zp, rip, 0.4)
    write_wav("medkit.wav", zp)
    # plant charge beeps
    n = int(0.25 * SR)
    t = np.arange(n) / SR
    write_wav("beep.wav", np.sin(2 * np.pi * 2200 * t) * (t < 0.08) * env_exp(n, 0.2))


# ------------------------------------------------------------------ ui
def tone(f, dur, tau=0.3, harmonics=((1, 1.0),), attack=0.005):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = sum(a * np.sin(2 * np.pi * f * h * t) for h, a in harmonics)
    return x * env_exp(n, tau, attack=attack)


def bell(f, dur=1.2):
    return tone(f, dur, 0.35, ((1, 1.0), (2.76, 0.4), (5.4, 0.2), (8.9, 0.08)))


def make_ui():
    write_wav("ui_click.wav", tone(1800, 0.06, 0.012, ((1, 1.0), (2, 0.3))) + hp(noise(0.06), 3000) * env_exp(int(0.06 * SR), 0.003) * 0.3)
    write_wav("ui_hover.wav", tone(1200, 0.05, 0.01) * 0.6)
    c = np.zeros(int(0.35 * SR))
    place(c, tone(880, 0.2, 0.08, ((1, 1), (2, 0.3))), 0)
    place(c, tone(1320, 0.25, 0.1, ((1, 1), (2, 0.3))), 0.09)
    write_wav("ui_confirm.wav", c)
    write_wav("ui_error.wav", tone(160, 0.3, 0.12, ((1, 1), (2, 0.6), (3, 0.4), (5, 0.2))))
    # pickup blip
    p = np.zeros(int(0.3 * SR))
    place(p, tone(1046, 0.15, 0.06), 0)
    place(p, tone(1568, 0.2, 0.08), 0.06)
    write_wav("pickup.wav", p)
    # coins
    co = np.zeros(int(0.7 * SR))
    for k, f in enumerate((2637, 3136, 2793, 3520)):
        place(co, bell(f, 0.5) * 0.6, 0.02 + k * 0.07)
    write_wav("money.wav", co)
    # level up: rising arpeggio of bells + shimmer
    lv = np.zeros(int(2.2 * SR))
    for k, f in enumerate((523.25, 659.25, 783.99, 1046.5, 1318.5)):
        place(lv, bell(f, 1.4), k * 0.09)
    place(lv, reverb(tone(1046.5, 1.5, 0.8, ((1, 1), (2, 0.5), (3, 0.2)), attack=0.3), 0.5) * 0.4, 0.45)
    write_wav("levelup.wav", reverb(lv, 0.35))
    # objective complete
    ob = np.zeros(int(1.4 * SR))
    place(ob, bell(659.25, 1.0), 0)
    place(ob, bell(987.77, 1.2), 0.12)
    write_wav("objective.wav", reverb(ob, 0.3))
    # radio squelch for dialog
    n = int(0.35 * SR)
    sq = bp(noise(0.35), 1200, 3800) * 0.4 * (np.arange(n) / SR < 0.12)
    place(sq, tone(1450, 0.08, 0.05), 0.13, gain=0.5)
    write_wav("radio.wav", sq)


# ------------------------------------------------------------------ ambience
def make_ambience():
    global rng
    rng = np.random.default_rng(99)
    dur = 24.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    base = brown(dur)
    gust = 0.55 + 0.45 * np.sin(2 * np.pi * t / 7.3) * np.sin(2 * np.pi * t / 3.1 + 1.0)
    w1 = lp(base, 500, 2) * gust
    whistle = bp(noise(dur), 500, 1100) * (0.5 + 0.5 * np.sin(2 * np.pi * t / 5.7)) * 0.15
    wind = w1 + whistle
    write_ogg("amb_wind.ogg", loopify(wind, 2.0), peak=0.6)

    # distant battle: far gunfire bursts and booms
    dur = 40.0
    n = int(dur * SR)
    buf = np.zeros(n)
    shot = lp(gunshot(body_hz=100, tail_tau=0.3, seed=21), 900, 2)
    for _ in range(26):
        at = rng.uniform(0, dur - 3)
        cnt = rng.integers(3, 12)
        rate = rng.uniform(0.07, 0.14)
        g = rng.uniform(0.05, 0.2)
        for k in range(cnt):
            place(buf, shot, at + k * rate * rng.uniform(0.9, 1.15), gain=g * rng.uniform(0.7, 1.0))
    boom = lp(explosion(dur=4.0, crackle=0.2, debris=0.1, seed=22), 250, 2)
    for _ in range(6):
        place(buf, boom, rng.uniform(0, dur - 4.5), gain=rng.uniform(0.3, 0.6))
    buf = reverb(buf, wet=0.7, dur=3.0, tone=700)[:n + int(3 * SR)]
    buf = fold_tail(buf, n)
    buf += lp(brown(dur), 120) * 0.15
    write_ogg("amb_battle.ogg", loopify(buf, 1.5), peak=0.7)

    # fire crackle loop
    dur = 6.0
    n = int(dur * SR)
    f = lp(brown(dur), 350) * 0.5
    for _ in range(420):
        at = rng.uniform(0, dur - 0.02)
        L = int(rng.uniform(0.001, 0.006) * SR)
        place(f, hp(noisen(L), 1500) * env_exp(L, 0.002), at, gain=rng.uniform(0.05, 0.5))
    write_ogg("fire_loop.ogg", loopify(f, 0.5), peak=0.7)

    # tank engine loop
    dur = 3.0
    n = int(dur * SR)
    t = np.arange(n) / SR
    f0 = 38.0
    eng = sum(np.sin(2 * np.pi * f0 * k * t + k) / k ** 0.9 for k in range(1, 14))
    eng *= 0.8 + 0.2 * np.sin(2 * np.pi * 9.5 * t)
    eng = lp(eng, 600) + lp(noise(dur), 250) * 0.6
    clank = np.zeros(n)
    for k in range(int(dur * 6)):
        place(clank, metal_click((700, 1100, 1900), 0.03, 0.4, dur=0.1), k / 6.0, gain=0.12)
    write_ogg("tank_engine.ogg", loopify(eng + clank, 0.3), peak=0.8)


# ------------------------------------------------------------------ music
def midi(nn):
    return 440.0 * 2 ** ((nn - 69) / 12.0)


NOTE = {"C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3, "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
        "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11}


def nn(name):
    p, o = name[:-1], int(name[-1])
    return 12 * (o + 1) + NOTE[p]


def additive_saw(f, t, maxh=24, bright=1.0):
    out = np.zeros_like(t)
    for k in range(1, maxh + 1):
        if f * k > SR / 2 - 1000:
            break
        out += np.sin(2 * np.pi * f * k * t + k * 0.7) / (k ** (1.0 + 0.6 / bright))
    return out


def adsr(n, a, d, s, r, sr=SR):
    e = np.ones(n) * s
    A = min(int(a * sr), n)
    D = min(int(d * sr), n - A)
    R = min(int(r * sr), n)
    e[:A] = np.linspace(0, 1, A) if A else e[:A]
    e[A:A + D] = np.linspace(1, s, D) if D else e[A:A + D]
    if R:
        e[-R:] *= np.linspace(1, 0, R)
    return e


def strings(f, dur, vol=1.0, attack=0.9, release=1.2):
    n = int((dur + release) * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    vib = 1 + 0.003 * np.sin(2 * np.pi * 5.2 * t) * np.clip(t / 1.0, 0, 1)
    for det in (-0.006, -0.002, 0.002, 0.006):
        ph = 2 * np.pi * np.cumsum(f * (1 + det) * vib) / SR
        x = np.zeros(n)
        for k in range(1, 16):
            if f * k > 9000:
                break
            x += np.sin(ph * k + det * 1000 * k) / k
        out += x
    out = lp(out, 2600, 2)
    return out * adsr(n, attack, 0.3, 0.85, release) * vol * 0.12


def horn(f, dur, vol=1.0):
    n = int((dur + 0.5) * SR)
    t = np.arange(n) / SR
    e = adsr(n, 0.12, 0.2, 0.8, 0.45)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.0 * t) * np.clip((t - 0.3) / 0.6, 0, 1)
    ph = 2 * np.pi * np.cumsum(f * vib) / SR
    x = np.zeros(n)
    for k in range(1, 12):
        if f * k > 8000:
            break
        bright = e ** (0.5 + k * 0.35)  # brassy: upper partials bloom with loudness
        x += np.sin(ph * k) / (k ** 1.1) * bright
    x = lp(x, 3000, 2)
    return x * e * vol * 0.25


def timpani(f, vol=1.0, dur=2.2):
    n = int(dur * SR)
    t = np.arange(n) / SR
    fr = f * (1 + 0.04 * np.exp(-t / 0.05))
    ph = 2 * np.pi * np.cumsum(fr) / SR
    x = np.sin(ph) + 0.5 * np.sin(ph * 1.5) * np.exp(-t / 0.3) + 0.25 * np.sin(ph * 1.98) * np.exp(-t / 0.2)
    x = x * env_exp(n, 0.55, attack=0.003)
    x += lp(noise(dur), 700) * env_exp(n, 0.03) * 0.6
    return x * vol * 0.6


def snare(vol=1.0, dur=0.35):
    n = int(dur * SR)
    t = np.arange(n) / SR
    x = bp(noise(dur), 1500, 7000) * env_exp(n, 0.07) * 0.8
    x += np.sin(2 * np.pi * 185 * t) * env_exp(n, 0.04) * 0.6
    return x * vol * 0.35


def taiko(vol=1.0, f=62, dur=1.0):
    n = int(dur * SR)
    t = np.arange(n) / SR
    fr = f * (1 + 0.6 * np.exp(-t / 0.03))
    x = np.sin(2 * np.pi * np.cumsum(fr) / SR) * env_exp(n, 0.28, attack=0.002)
    x += lp(noise(dur), 1200) * env_exp(n, 0.02) * 0.5
    return x * vol * 0.8


def pluck_str(f, dur, vol=1.0):
    n = int((dur + 0.15) * SR)
    t = np.arange(n) / SR
    x = additive_saw(f, t, 14) + additive_saw(f * 1.004, t, 14)
    x = lp(x, 1800, 2)
    return x * adsr(n, 0.01, 0.08, 0.5, 0.12) * vol * 0.15


def stereoize(x, pan=0.0, delay_ms=0.0):
    L = x * math.sqrt(0.5 * (1 - pan))
    R = x * math.sqrt(0.5 * (1 + pan))
    if delay_ms:
        d = int(delay_ms / 1000 * SR)
        R = np.concatenate([np.zeros(d), R])[: len(R)]
    return np.stack([L, R], -1)


def stereo_reverb(st, wet=0.35, dur=2.8, tone=4000):
    irs = reverb_ir(dur, tone, stereo=True, seed=31)
    outL = signal.fftconvolve(st[:, 0], irs[0])
    outR = signal.fftconvolve(st[:, 1], irs[1])
    n = len(outL)
    dry = np.zeros((n, 2))
    dry[: len(st)] = st
    return dry * (1 - wet * 0.4) + np.stack([outL, outR], -1) * wet


def make_menu_theme():
    bpm = 72.0
    beat = 60.0 / bpm
    bar = beat * 4
    bars = 16
    L = int(bars * bar * SR)
    pad = np.zeros(L + 6 * SR)
    low = np.zeros_like(pad)
    perc = np.zeros_like(pad)
    mel = np.zeros_like(pad)
    osti = np.zeros_like(pad)
    chords = [
        ["D3", "A3", "D4", "F4"], ["Bb2", "F3", "Bb3", "D4"], ["G2", "D3", "G3", "Bb3"], ["A2", "E3", "A3", "C#4"],
        ["D3", "A3", "D4", "F4"], ["F2", "C3", "F3", "A3"], ["G2", "D3", "G3", "Bb3"], ["A2", "E3", "A3", "C#4"],
    ]
    roots = ["D2", "Bb1", "G1", "A1", "D2", "F1", "G1", "A1"]
    for ci, ch in enumerate(chords):
        at = ci * 2 * bar
        for nm in ch:
            place(pad, strings(midi(nn(nm)), 2 * bar - 0.2, 1.0), at)
        place(low, strings(midi(nn(roots[ci])), 2 * bar - 0.2, 1.4, attack=0.4), at)
        place(perc, timpani(midi(nn(roots[ci]) + 12), 1.0), at)
        place(perc, timpani(midi(nn(roots[ci]) + 12), 0.5), at + bar)
    # timpani rolls leading into bars 9 and 1
    for end_bar in (8, 16):
        for k in range(16):
            place(perc, timpani(midi(nn("A2")), 0.12 + 0.5 * k / 16, dur=0.6), (end_bar - 0.5) * bar + k * beat / 8)
    # military snare cadence from bar 5
    for b in range(4, bars):
        base = b * bar
        pat = [(0, 1.0), (0.75, 0.35), (1, 0.6), (1.5, 0.3), (2, 0.8), (2.75, 0.35), (3, 0.6), (3.5, 0.45), (3.75, 0.5)]
        for pos, v in pat:
            place(perc, snare(v), base + pos * beat)
        if b % 2 == 1:
            for k in range(6):
                place(perc, snare(0.25 + k * 0.06), base + 3 * beat + k * beat / 6)
    # low string ostinato (8ths) from bar 5
    for b in range(4, bars):
        ci = b // 2
        r = nn(roots[ci]) + 12
        seq = [r, r, r + 7, r, r, r + 7, r + 12, r + 7]
        for k, note in enumerate(seq):
            place(osti, pluck_str(midi(note), beat / 2 * 0.8, 0.9 if k % 4 == 0 else 0.6), b * bar + k * beat / 2)
    # horn melody bars 9-16
    melody = [
        (8, 0, "A4", 2), (8, 2, "D5", 1), (8, 3, "E5", 1),
        (9, 0, "F5", 3), (9, 3, "E5", 1),
        (10, 0, "D5", 2), (10, 2, "C5", 1), (10, 3, "A4", 1),
        (11, 0, "C5", 4),
        (12, 0, "Bb4", 2), (12, 2, "D5", 1), (12, 3, "G5", 1),
        (13, 0, "F5", 2), (13, 2, "E5", 1), (13, 3, "D5", 1),
        (14, 0, "E5", 2), (14, 2, "C#5", 1), (14, 3, "A4", 1),
        (15, 0, "D5", 3),
    ]
    for b, pos, nm, ln in melody:
        place(mel, horn(midi(nn(nm) - 12), ln * beat * 0.95, 1.0), b * bar + pos * beat)
        place(mel, horn(midi(nn(nm)), ln * beat * 0.95, 0.35), b * bar + pos * beat)
    st = (stereoize(pad, -0.3, 9) + stereoize(pad, 0.3, 0) * 0.8 + stereoize(low, 0.0) * 1.1
          + stereoize(perc, 0.1) * 0.9 + stereoize(mel, -0.1, 4) * 1.1 + stereoize(osti, 0.35, 3) * 0.8)
    st = stereo_reverb(st, 0.38, 3.0, 3800)
    out = np.stack([fold_tail(st[:, 0], L), fold_tail(st[:, 1], L)], -1)
    out = np.tanh(out / np.abs(out).max() * 1.3)
    write_ogg("music_menu.ogg", out, peak=0.85)


def make_combat_theme():
    bpm = 104.0
    beat = 60.0 / bpm
    bar = beat * 4
    bars = 16
    L = int(bars * bar * SR)
    drums = np.zeros(L + 5 * SR)
    osti = np.zeros_like(drums)
    pad = np.zeros_like(drums)
    brass = np.zeros_like(drums)
    roots = ["D2", "D2", "Bb1", "Bb1", "G1", "G1", "A1", "A1"] * 2
    for b in range(bars):
        base = b * bar
        for pos, v, f in ((0, 1.0, 58), (0.75, 0.5, 70), (1.5, 0.7, 64), (2, 0.9, 58), (2.5, 0.45, 75), (3, 0.8, 62), (3.5, 0.6, 70), (3.75, 0.5, 80)):
            place(drums, taiko(v, f), base + pos * beat)
        for k in range(8):
            place(drums, snare(0.25 if k % 2 else 0.4), base + k * beat / 2 + beat / 4)
        r = nn(roots[b]) + 12
        seq = [r, r, r, r + 1, r, r, r + 3, r] if b % 4 == 3 else [r, r, r + 12, r, r, r + 7, r, r + 3]
        for k in range(16):
            note = seq[k % 8]
            place(osti, pluck_str(midi(note), beat / 4 * 0.7, 1.0 if k % 4 == 0 else 0.65), base + k * beat / 4)
    chords = [["D3", "A3", "F4"], ["Bb2", "F3", "D4"], ["G2", "D3", "Bb3"], ["A2", "E3", "C#4"]] * 2
    for ci, ch in enumerate(chords):
        for nm in ch:
            place(pad, strings(midi(nn(nm)), 2 * bar - 0.2, 0.8, attack=1.2), ci * 2 * bar)
    for b in (0, 4, 8, 12):
        for nm in ("D4", "F4", "A4"):
            place(brass, horn(midi(nn(nm) - 12), beat * 1.5, 0.9), b * bar)
        for nm in ("C4", "Eb4", "G4"):
            place(brass, horn(midi(nn(nm) - 12), beat * 1.0, 0.7), b * bar + 3 * beat)
    st = (stereoize(drums, 0.0) * 1.1 + stereoize(osti, -0.3, 5) * 0.9 + stereoize(osti, 0.3, 0) * 0.5
          + stereoize(pad, 0.2, 8) * 0.8 + stereoize(brass, -0.15, 3))
    st = stereo_reverb(st, 0.25, 2.2, 4500)
    out = np.stack([fold_tail(st[:, 0], L), fold_tail(st[:, 1], L)], -1)
    out = np.tanh(out / np.abs(out).max() * 1.4)
    write_ogg("music_combat.ogg", out, peak=0.85)


def make_stings():
    # victory: D major swell with horns and timpani
    L = int(7 * SR)
    v = np.zeros(L + 4 * SR)
    for nm in ("D3", "A3", "D4", "F#4", "A4"):
        place(v, strings(midi(nn(nm)), 5.0, 1.0, attack=0.4), 0)
    for k, nm in enumerate(("A4", "D5", "F#5", "A5")):
        place(v, horn(midi(nn(nm) - 12), 4.5 - k * 0.4, 1.0), k * 0.35)
    for k in range(3):
        place(v, timpani(midi(nn("D3")), 1.0 - k * 0.2), k * 0.35)
    st = stereo_reverb(stereoize(v, 0.0, 6), 0.4, 3.0)
    write_ogg("sting_victory.ogg", st[: L + 3 * SR], peak=0.85)
    # defeat / KIA: low minor, slow
    d = np.zeros(L + 4 * SR)
    for nm in ("D2", "A2", "D3", "F3"):
        place(d, strings(midi(nn(nm)), 5.0, 1.0, attack=1.2), 0)
    place(d, horn(midi(nn("F4") - 12), 2.0, 0.8), 0.8)
    place(d, horn(midi(nn("E4") - 12), 2.5, 0.8), 2.6)
    place(d, timpani(midi(nn("D2")), 1.0), 0)
    st = stereo_reverb(stereoize(d, 0.0, 6), 0.45, 3.5)
    write_ogg("sting_defeat.ogg", st[: L + 3 * SR], peak=0.8)


if __name__ == "__main__":
    make_weapons()
    make_explosions()
    make_foley()
    make_ui()
    make_ambience()
    make_menu_theme()
    make_combat_theme()
    make_stings()
    print("done")

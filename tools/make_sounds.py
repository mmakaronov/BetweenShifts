# Звуки Between Shifts, синтезированные с нуля (свои, без лицензий).
# Запуск: py -I tools/make_sounds.py  -> assets/sounds/*.wav
# Фоны и музыка зациклены без шва: хвост конца подмешан в начало.
import os
import sys
import wave

import numpy as np
from scipy.signal import butter, sosfilt

SR = 32000
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sounds")
rng = np.random.default_rng(7)


def t(n):
    return np.arange(n) / SR


def secs(s):
    return int(s * SR)


LOOP = False  # для фонов: фильтры по кругу, чтобы петля не щёлкала на стыке


def _filt(sos, x):
    if LOOP and len(x) > SR:
        return sosfilt(sos, np.concatenate([x, x]))[len(x):]
    return sosfilt(sos, x)


def lp(x, f, order=2):
    return _filt(butter(order, f, "low", fs=SR, output="sos"), x)


def hp(x, f, order=2):
    return _filt(butter(order, f, "high", fs=SR, output="sos"), x)


def bp(x, lo, hi, order=2):
    return _filt(butter(order, [lo, hi], "band", fs=SR, output="sos"), x)


def noise(n):
    return rng.standard_normal(n)


def brown(n):
    x = lp(noise(n), 40, 1)
    return x / (np.abs(x).max() + 1e-9)


def env(n, a, d):
    """атака a сек, экспоненциальный спад с постоянной d сек"""
    tt = t(n)
    e = np.exp(-tt / d)
    na = max(1, secs(a))
    e[:na] *= np.linspace(0, 1, na)
    return e


def midi(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def add(buf, x, at):
    """добавить x в buf с позиции at, хвост за концом заворачивается в начало (петля)"""
    n = len(buf)
    at %= n
    end = at + len(x)
    if end <= n:
        buf[at:end] += x
    else:
        k = n - at
        buf[at:] += x[:k]
        rest = x[k:]
        while len(rest) > 0:
            m = min(n, len(rest))
            buf[:m] += rest[:m]
            rest = rest[m:]


def norm(x, peak):
    return x / (np.abs(x).max() + 1e-9) * peak


def fade(x, a=0.01, b=0.05):
    x = x.copy()
    na, nb = secs(a), secs(b)
    if na:
        x[:na] *= np.linspace(0, 1, na)
    if nb:
        x[-nb:] *= np.linspace(1, 0, nb)
    return x


def save(name, x):
    x = np.clip(x, -1, 1)
    data = (x * 32767).astype("<i2").tobytes()
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    print(name, round(len(x) / SR, 1), "c")


# ------------------------------------------------------------------ инструменты

def epiano(f, dur, vel=1.0):
    """электропиано: синус + мягкие обертоны, звон в атаке, долгий спад"""
    n = secs(dur)
    tt = t(n)
    x = np.sin(2 * np.pi * f * tt) * env(n, 0.004, 1.6)
    x += 0.35 * np.sin(2 * np.pi * 2 * f * tt) * env(n, 0.002, 0.6)
    x += 0.12 * np.sin(2 * np.pi * 7.1 * f * tt) * env(n, 0.001, 0.05)
    x *= 1 + 0.12 * np.sin(2 * np.pi * 4.5 * tt)
    return fade(x * vel, 0.002, 0.3)


def pad(f, dur):
    """пэд: три слегка расстроенных голоса, медленная атака, без спада"""
    n = secs(dur)
    tt = t(n)
    x = np.zeros(n)
    for d in (-0.35, 0.0, 0.4):
        ff = f * 2 ** (d / 1200 * 10)
        x += np.sin(2 * np.pi * ff * tt) + 0.25 * np.sin(2 * np.pi * 2 * ff * tt)
    a = np.minimum(1, tt / 1.4)
    r = np.minimum(1, (dur - tt) / 1.2)
    return x * a * np.clip(r, 0, 1) / 3


def bass(f, dur):
    n = secs(dur)
    tt = t(n)
    x = np.sin(2 * np.pi * f * tt) + 0.2 * np.sin(2 * np.pi * 2 * f * tt)
    return fade(x * env(n, 0.006, 0.7), 0.004, 0.08)


def kick():
    n = secs(0.35)
    tt = t(n)
    fr = 45 + 75 * np.exp(-tt / 0.04)
    ph = 2 * np.pi * np.cumsum(fr) / SR
    return np.sin(ph) * env(n, 0.002, 0.12)


def snare():
    n = secs(0.22)
    x = bp(noise(n), 1200, 5000) * env(n, 0.001, 0.05) * 0.6
    x += np.sin(2 * np.pi * 190 * t(n)) * env(n, 0.001, 0.04) * 0.5
    return lp(x, 4500)


def hat(open_=False):
    n = secs(0.25 if open_ else 0.06)
    return hp(noise(n), 7000) * env(n, 0.001, 0.07 if open_ else 0.015)


def crackle(n, rate=6.0, amp=0.25):
    x = lp(hp(noise(n), 1500), 7000) * 0.012
    k = int(n / SR * rate)
    for p in rng.integers(0, n - 200, k):
        x[p:p + 40] += noise(40) * amp * rng.uniform(0.2, 1) * np.exp(-np.arange(40) / 6)
    return x


# ------------------------------------------------------------------ музыка

def music_bar():
    """бар: лоу-фай, 76 bpm, 8 тактов, Dm9 – G13 – Cmaj9 – Am9 дважды"""
    bpm = 76
    beat = 60 / bpm
    n = secs(beat * 32)
    keys = np.zeros(n)
    low = np.zeros(n)
    drums = np.zeros(n)
    chords = [[50, 53, 57, 60, 64], [43, 53, 59, 64, 69], [48, 52, 55, 59, 62], [45, 52, 55, 60, 64]]
    roots = [38, 31, 36, 33]
    for bar in range(8):
        ch = chords[bar % 4]
        b0 = bar * 4 * beat
        for hit, vel, ln in ((0.0, 1.0, 2.4), (1.5, 0.55, 1.2), (2.5, 0.7, 2.0)):
            for j, m in enumerate(ch):
                add(keys, epiano(midi(m), ln, vel * (0.9 if j else 1.0)), secs(b0 + hit * beat + j * 0.012 + rng.uniform(0, 0.006)))
        add(low, bass(midi(roots[bar % 4]), beat * 1.6), secs(b0))
        add(low, bass(midi(roots[bar % 4] + (7 if bar % 2 else 12)), beat * 0.9) * 0.7, secs(b0 + 2.5 * beat))
        swing = 0.08 * beat
        for k in range(4):
            if k in (0, 2):
                add(drums, kick() * (1.0 if k == 0 else 0.8), secs(b0 + k * beat))
            if k in (1, 3):
                add(drums, snare() * 0.55, secs(b0 + k * beat + 0.01))
            add(drums, hat() * 0.22, secs(b0 + k * beat))
            add(drums, hat() * 0.13, secs(b0 + (k + 0.5) * beat + swing))
        if bar % 2 == 1:
            add(drums, hat(True) * 0.1, secs(b0 + 3.5 * beat + swing))
    # тихая мелодия во второй половине: пара фраз из пентатоники
    mel = [(16, 69, 1.0), (17, 72, 0.5), (17.5, 74, 1.5), (20, 76, 1.0), (21, 74, 1.0), (22, 72, 2.0),
           (24, 69, 1.0), (25, 67, 1.0), (26, 69, 2.5), (28, 72, 1.0), (29, 69, 3.0)]
    lead = np.zeros(n)
    for b, m, ln in mel:
        add(lead, epiano(midi(m), ln * beat + 0.8, 0.5), secs(b * beat))
    mix = lp(keys, 3200) * 0.30 + lp(low, 400) * 0.55 + lp(drums, 9000) * 0.5 + lp(lead, 4000) * 0.22
    mix += crackle(n) * 0.6
    # «качание» громкости клавиш от бочки (лоу-фай сайдчейн)
    return norm(mix, 0.8)


def music_calm():
    """меню, квартира вечером, ночь: пэд и редкие ноты, 66 bpm"""
    bpm = 66
    beat = 60 / bpm
    n = secs(beat * 32)
    x = np.zeros(n)
    chords = [[53, 57, 60, 64], [52, 55, 59, 62], [50, 53, 57, 60], [48, 52, 55, 59]]
    for i, ch in enumerate(chords):
        for m in ch:
            add(x, pad(midi(m), beat * 8 + 1.6) * 0.5, secs(i * 8 * beat - 0.6))
        add(x, pad(midi(ch[0] - 12), beat * 8 + 1.6) * 0.45, secs(i * 8 * beat - 0.6))
    notes = [(1, 72), (2.5, 76), (4, 79), (9, 74), (11, 76), (12.5, 71), (17, 72), (18.5, 69), (20, 74),
             (25, 71), (26.5, 72), (28, 67)]
    mel = np.zeros(n)
    for b, m in notes:
        add(mel, epiano(midi(m), 3.0, 0.6), secs(b * beat))
    mix = lp(x, 1800) * 0.5 + lp(mel, 5000) * 0.3 + crackle(n, 3, 0.15) * 0.5
    return norm(mix, 0.7)


# ------------------------------------------------------------------ фоны мест

def amb_office():
    n = secs(30)
    air = lp(noise(n), 380, 4) * 0.5 + np.sin(2 * np.pi * 120 * t(n)) * 0.01
    keys = np.zeros(n)
    tpos = 0.8
    while tpos < 29:
        for _ in range(rng.integers(6, 22)):
            m = secs(0.012)
            c = bp(noise(m), 1800, 5200) * np.exp(-np.arange(m) / (SR * 0.003)) * rng.uniform(0.3, 1)
            add(keys, c, secs(tpos))
            tpos += rng.uniform(0.08, 0.22)
        tpos += rng.uniform(1.5, 5)
    # где-то мышка и отдалённый принтер
    for p in rng.uniform(1, 29, 7):
        m = secs(0.01)
        add(keys, bp(noise(m), 2500, 6000) * np.exp(-np.arange(m) / (SR * 0.002)) * 0.5, secs(p))
    pr = secs(3.0)
    pt = t(pr)
    printer = bp(noise(pr), 300, 1400) * (0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 3.1 * pt))) * np.minimum(1, np.minimum(pt, 3 - pt) / 0.4)
    add(keys, printer * 0.25, secs(17))
    return norm(air * 0.6 + lp(keys, 6000) * 0.35, 0.5)


def amb_street():
    n = secs(32)
    tt = t(n)
    rumble = lp(brown(n), 220, 4) * (0.7 + 0.3 * np.sin(2 * np.pi * tt / 32 * 3))
    x = rumble * 0.6
    for p in (1.5, 7.0, 12.5, 19.0, 25.5):
        m = secs(rng.uniform(4, 6.5))
        mt = np.linspace(-1, 1, m)
        car = bp(noise(m), 120, rng.uniform(900, 1600)) * np.exp(-(mt * 2.2) ** 2)
        add(x, car * rng.uniform(0.25, 0.5), secs(p))
    return norm(lp(x, 2500), 0.45)


def amb_morning():
    n = secs(30)
    room = lp(noise(n), 300, 4) * 0.25 + lp(brown(n), 150) * 0.2
    birds = np.zeros(n)
    tp = 1.0
    while tp < 28:
        base = rng.uniform(2800, 4200)
        for _ in range(rng.integers(2, 6)):
            m = secs(rng.uniform(0.05, 0.12))
            mt = t(m)
            fr = base * (1 + 0.35 * np.exp(-mt / 0.03)) + 300 * np.sin(2 * np.pi * 28 * mt)
            ph = 2 * np.pi * np.cumsum(fr) / SR
            ch = np.sin(ph) * np.sin(np.pi * np.arange(m) / m) ** 2
            add(birds, ch * rng.uniform(0.3, 0.8), secs(tp))
            tp += rng.uniform(0.09, 0.2)
        tp += rng.uniform(1.2, 4.0)
    return norm(room + lp(birds, 7000) * 0.18, 0.4)


def amb_room():
    """квартира вечером: холодильник и тишина (под спокойную музыку)"""
    n = secs(30)
    hum = np.sin(2 * np.pi * 50 * t(n)) * 0.02 + np.sin(2 * np.pi * 100 * t(n)) * 0.01
    return norm(lp(noise(n), 250, 4) * 0.3 + hum, 0.3)


# ------------------------------------------------------------------ эффекты

def sfx_vibration():
    out = []
    for _ in range(2):
        n = secs(0.42)
        tt = t(n)
        buzz = np.tanh(3 * np.sin(2 * np.pi * 172 * tt)) * 0.6
        rattle = bp(noise(n), 900, 3200) * (0.5 + 0.5 * np.sin(2 * np.pi * 172 * tt)) * 0.5
        e = np.minimum(1, np.minimum(tt, 0.42 - tt) / 0.02)
        out += [lp((buzz + rattle) * e, 3500), np.zeros(secs(0.22))]
    return norm(np.concatenate(out), 0.7)


def clink(f0, amp, dur=0.25):
    n = secs(dur)
    tt = t(n)
    x = np.zeros(n)
    for k, a in ((1, 1), (2.32, 0.6), (4.07, 0.35), (6.4, 0.2)):
        x += a * np.sin(2 * np.pi * f0 * k * tt) * np.exp(-tt / (0.08 / k ** 0.3))
    return x * amp


def sfx_ice():
    x = np.zeros(secs(0.5))
    for i in range(3):
        add(x, clink(rng.uniform(1900, 2600), rng.uniform(0.5, 1)), secs(i * 0.07 + rng.uniform(0, 0.03)))
    m = secs(0.05)
    add(x, bp(noise(m), 2000, 7000) * np.exp(-np.arange(m) / (SR * 0.01)) * 0.4, 0)
    return norm(x, 0.6)


def sfx_pour():
    n = secs(0.7)
    tt = t(n)
    x = bp(noise(n), 500, 2400) * (0.6 + 0.4 * np.sin(2 * np.pi * 11 * tt + 2 * np.sin(2 * np.pi * 3 * tt)))
    e = np.minimum(1, tt / 0.05) * np.minimum(1, (0.7 - tt) / 0.2)
    return norm(x * e, 0.5)


def sfx_drop():
    n = secs(0.12)
    tt = t(n)
    fr = 380 + 700 * np.exp(-tt / 0.02)
    x = np.sin(2 * np.pi * np.cumsum(fr) / SR) * env(n, 0.002, 0.03)
    return norm(x, 0.5)


def sfx_serve():
    x = np.zeros(secs(0.6))
    m = secs(0.15)
    add(x, np.sin(2 * np.pi * 135 * t(m)) * env(m, 0.002, 0.03), 0)
    add(x, bp(noise(m), 200, 1200) * env(m, 0.001, 0.015) * 0.6, 0)
    add(x, clink(2300, 0.35, 0.4), secs(0.01))
    return norm(x, 0.65)


def sfx_coins():
    x = np.zeros(secs(0.9))
    for i, f in enumerate((3100, 3600, 2800)):
        n = secs(0.6)
        tt = t(n)
        c = np.zeros(n)
        for k, a in ((1, 1), (1.47, 0.7), (2.09, 0.5), (2.56, 0.3)):
            c += a * np.sin(2 * np.pi * f * k * tt) * np.exp(-tt / 0.12)
        add(x, c * (1 - i * 0.25), secs(i * 0.09))
    return norm(x, 0.45)


def sfx_bell():
    """дверной колокольчик бара"""
    x = np.zeros(secs(1.8))
    for i, f in enumerate((1568, 1319)):
        n = secs(1.6)
        tt = t(n)
        b = np.zeros(n)
        for k, a in ((1, 1), (2.76, 0.45), (5.4, 0.2), (8.93, 0.08)):
            b += a * np.sin(2 * np.pi * f * k * tt) * np.exp(-tt / (0.6 / k ** 0.5))
        add(x, b * (1 - i * 0.2), secs(i * 0.16))
    return norm(x, 0.45)


def sfx_paper():
    n = secs(0.35)
    tt = t(n)
    am = np.abs(lp(noise(n), 40)) * 3
    x = bp(noise(n), 1200, 7000) * am * np.sin(np.pi * tt / 0.35)
    return norm(x, 0.45)


def sfx_stamp():
    x = np.zeros(secs(0.35))
    m = secs(0.2)
    add(x, np.sin(2 * np.pi * np.cumsum(90 + 120 * np.exp(-t(m) / 0.015)) / SR) * env(m, 0.001, 0.04), 0)
    add(x, bp(noise(m), 300, 3000) * env(m, 0.001, 0.012) * 0.7, 0)
    return norm(x, 0.7)


def sfx_whoosh():
    n = secs(1.4)
    tt = t(n)
    x = noise(n)
    out = np.zeros(n)
    # полоса едет вверх и обратно; считаем кусками
    step = secs(0.05)
    for i in range(0, n, step):
        c = 300 + 1800 * np.sin(np.pi * min(1, i / n))
        seg = bp(x[max(0, i - step):i + step], c * 0.6, c * 1.4)
        out[i:i + step] = seg[-min(step, n - i):] if i else seg[:min(step, n - i)]
    return norm(lp(out * np.sin(np.pi * tt / 1.4) ** 2, 4000), 0.35)


def sfx_hint():
    x = np.zeros(secs(0.6))
    for i, m in enumerate((76, 83)):
        add(x, epiano(midi(m), 0.5, 1 - i * 0.2), secs(i * 0.09))
    return norm(x, 0.35)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    only = sys.argv[1:]
    jobs = {
        "music_bar": music_bar, "music_calm": music_calm,
        "amb_office": amb_office, "amb_street": amb_street, "amb_morning": amb_morning, "amb_room": amb_room,
        "buzz": sfx_vibration, "ice": sfx_ice, "pour": sfx_pour, "drop": sfx_drop, "serve": sfx_serve,
        "coins": sfx_coins, "bell": sfx_bell, "paper": sfx_paper, "stamp": sfx_stamp, "whoosh": sfx_whoosh,
        "hint": sfx_hint,
    }
    for k, f in jobs.items():
        if not only or k in only:
            LOOP = k.startswith(("music_", "amb_"))
            save(k, f())

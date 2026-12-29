#!/usr/bin/env python3
"""生成采集音效（程序化，无外部素材）：assets/audio/chop_hit.wav / mine_hit.wav / tree_fall.wav / rock_break.wav / pickup.wav
砍树 = 低沉木质闷响（厚、闷、尾巴稍长）；挖矿 = 清脆金属敲石声（高频泛音 + 短促噪声尖头）；
树倒 / 矿崩 = 完成时的重响；pickup = 掉落进背包的轻“叮”。
"""
import os
import wave
import numpy as np

SR = 22050
rng = np.random.default_rng(20261230)


def lowpass(x, a):
    """一阶低通（a 越小越闷）"""
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a * (x[i] - acc)
        y[i] = acc
    return y


def highpass(x, a):
    return x - lowpass(x, a)


def finish(y, fade_s=0.02, peak=0.9):
    y = np.asarray(y, dtype=np.float64)
    y = y - np.mean(y)
    fade = int(SR * fade_s)
    y[-fade:] *= np.linspace(1.0, 0.0, fade)
    m = np.max(np.abs(y)) + 1e-9
    return y / m * peak


def write_wav(path, y):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = np.int16(np.clip(y, -1.0, 1.0) * 32767)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def chop_hit():
    """柴刀砍进树干：低频“咚”（音高下滑）+ 闷木屑噪声 + 一点点木纤维撕裂"""
    n = int(SR * 0.30)
    t = np.arange(n) / SR
    f = 70.0 + 75.0 * np.exp(-t / 0.028)
    ph = 2 * np.pi * np.cumsum(f) / SR
    thump = np.sin(ph) * np.exp(-t / 0.070)
    nz = lowpass(rng.standard_normal(n), 0.09)
    nz = highpass(nz, 0.02)
    crack = nz * np.exp(-t / 0.022) * (1.0 - np.exp(-t / 0.0010))
    nz2 = lowpass(rng.standard_normal(n), 0.22)
    nz2 = highpass(nz2, 0.04)
    fiber = nz2 * np.exp(-t / 0.045) * (1.0 - np.exp(-t / 0.003))
    y = thump * 1.0 + crack * 0.85 + fiber * 0.30
    return finish(y)


def mine_hit():
    """柴刀砸在石头上：金属/石质脆响（几个非谐泛音快速衰减）+ 高频撞击尖头"""
    n = int(SR * 0.32)
    t = np.arange(n) / SR
    y = np.zeros(n)
    partials = [(1180.0, 0.050, 0.60), (1870.0, 0.040, 0.45), (2630.0, 0.030, 0.36),
                (3410.0, 0.022, 0.28), (4260.0, 0.016, 0.20), (5560.0, 0.010, 0.12)]
    for f, dec, amp in partials:
        fr = f * (1.0 + 0.02 * rng.standard_normal())
        y += np.sin(2 * np.pi * fr * t + rng.uniform(0, 6.28)) * np.exp(-t / dec) * amp
    click = highpass(rng.standard_normal(n), 0.35) * np.exp(-t / 0.0045) * (1.0 - np.exp(-t / 0.0004))
    crack = highpass(lowpass(rng.standard_normal(n), 0.30), 0.08) * np.exp(-t / 0.018)
    y = y + click * 0.95 + crack * 0.55
    return finish(y)


def tree_fall():
    """树砸到地上：一声很闷的重响 + 枝叶“哗啦”"""
    n = int(SR * 0.70)
    t = np.arange(n) / SR
    f = 42.0 + 48.0 * np.exp(-t / 0.05)
    ph = 2 * np.pi * np.cumsum(f) / SR
    thump = np.sin(ph) * np.exp(-t / 0.16)
    nz = lowpass(rng.standard_normal(n), 0.06)
    rumble = highpass(nz, 0.008) * np.exp(-t / 0.20) * (1.0 - np.exp(-t / 0.004))
    leaves = highpass(lowpass(rng.standard_normal(n), 0.42), 0.10) * np.exp(-t / 0.22) * (1.0 - np.exp(-t / 0.020))
    y = thump * 1.0 + rumble * 0.85 + leaves * 0.30
    return finish(y, 0.08)


def rock_break():
    """矿石崩裂：一串脆裂 + 石块滚散 + 低频震感"""
    n = int(SR * 0.62)
    t = np.arange(n) / SR
    y = np.zeros(n)
    # 头一下大裂
    for t0, amp, dec in [(0.0, 1.0, 0.020), (0.045, 0.55, 0.016), (0.10, 0.42, 0.014), (0.17, 0.30, 0.012), (0.24, 0.22, 0.010)]:
        i0 = int(t0 * SR)
        seg = highpass(lowpass(rng.standard_normal(n - i0), 0.32), 0.10) * amp * 1.6
        seg = seg * np.exp(-np.arange(n - i0) / SR / dec) * (1.0 - np.exp(-np.arange(n - i0) / SR / 0.001))
        y[i0:] += seg
    low = np.sin(2 * np.pi * (58.0 * t) + 0.0) * np.exp(-t / 0.12) * 0.55
    rumble = lowpass(rng.standard_normal(n), 0.05) * np.exp(-t / 0.16) * 0.7
    y = y + low + rumble
    return finish(y, 0.06)


def pickup():
    """掉落到手：“叮”两下（上滑的两个柔和音）"""
    n = int(SR * 0.22)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for t0, f, dec in [(0.0, 880.0, 0.030), (0.045, 1320.0, 0.045)]:
        i0 = int(t0 * SR)
        tt = np.arange(n - i0) / SR
        y[i0:] += np.sin(2 * np.pi * f * tt) * np.exp(-tt / dec) * (1.0 - np.exp(-tt / 0.002)) * 0.7
        y[i0:] += np.sin(2 * np.pi * f * 2.0 * tt) * np.exp(-tt / (dec * 0.6)) * 0.2
    return finish(y, 0.03)


if __name__ == "__main__":
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    out = os.path.join(root, "assets/audio")
    write_wav(os.path.join(out, "chop_hit.wav"), chop_hit())
    write_wav(os.path.join(out, "mine_hit.wav"), mine_hit())
    write_wav(os.path.join(out, "tree_fall.wav"), tree_fall())
    write_wav(os.path.join(out, "rock_break.wav"), rock_break())
    write_wav(os.path.join(out, "pickup.wav"), pickup())
    print("ok")

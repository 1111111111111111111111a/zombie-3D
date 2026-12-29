#!/usr/bin/env python3
"""生成主角脚步声（程序化，无外部素材）：assets/audio/step_l.wav / step_r.wav
左右脚音色区分：左脚更沉（鞋跟厚、低频多、尾巴稍长），右脚稍亮（脚步轻快一点）。
"""
import os
import wave
import numpy as np

SR = 22050
DUR = 0.17
N = int(SR * DUR)
t = np.arange(N) / SR
rng = np.random.default_rng(20261229)


def lowpass(x, a):
    """一阶低通，a 越小越闷"""
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc += a * (x[i] - acc)
        y[i] = acc
    return y


def step(f0, f1, thump_decay, noise_amp, noise_a, grit_amp, grit_decay, grit_a):
    # 1) 脚跟落地：低频“咚”（音高往下滑 + 指数衰减）
    freq = f1 + (f0 - f1) * np.exp(-t / 0.03)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    thump = np.sin(phase) * np.exp(-t / thump_decay)
    # 2) 鞋底拍地：很短的带一点高频的噪声爆发（起音 4ms）
    n1 = rng.standard_normal(N)
    n1 = lowpass(n1, noise_a)
    n1 = n1 - lowpass(n1, 0.05)  # 去掉直流/极低频
    env1 = np.exp(-t / 0.016) * (1.0 - np.exp(-t / 0.0012))
    click = n1 * env1 * noise_amp
    # 3) 鞋底蹭地的小尾音（沙沙）
    n2 = lowpass(rng.standard_normal(N), grit_a)
    n2 = n2 - lowpass(n2, 0.03)
    env2 = np.exp(-t / grit_decay) * (1.0 - np.exp(-t / 0.004))
    grit = n2 * env2 * grit_amp
    y = thump * 0.9 + click + grit
    # 起音软一点，别咔哒
    y *= 1.0 - np.exp(-t / 0.0008)
    # 结尾 15ms 淡出
    fade = int(SR * 0.015)
    y[-fade:] *= np.linspace(1.0, 0.0, fade)
    m = np.max(np.abs(y))
    return y / m * 0.85


def write_wav(path, y):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = np.int16(np.clip(y, -1.0, 1.0) * 32767)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


if __name__ == "__main__":
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
    # 左脚：更沉、更低、尾巴长一点
    left = step(f0=88.0, f1=52.0, thump_decay=0.046, noise_amp=0.55, noise_a=0.20, grit_amp=0.35, grit_decay=0.060, grit_a=0.10)
    # 右脚：稍高、更脆、短一点
    right = step(f0=104.0, f1=63.0, thump_decay=0.036, noise_amp=0.72, noise_a=0.34, grit_amp=0.42, grit_decay=0.046, grit_a=0.16)
    write_wav(os.path.join(root, "assets/audio/step_l.wav"), left)
    write_wav(os.path.join(root, "assets/audio/step_r.wav"), right)
    print("ok")
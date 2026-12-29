"""发片贴图（alpha clip）：一束由 7 根粗细不一、梢端参差的发丝组成，发根聚拢在发旋、发梢散开，
发根暗→发梢亮，高光沿发丝走向（纵向条带，非球形高光）。整段发丝之间始终留缝，不出现连片实心板。"""
import random
import numpy as np
from PIL import Image

W, H = 64, 128
rng = random.Random(20261230)

root_col = np.array([0.095, 0.070, 0.054], dtype=np.float32)
tip_col = np.array([0.405, 0.312, 0.228], dtype=np.float32)

N = 6
strands = []
for i in range(N):
    u = i / float(N - 1)                      # 0..1 横向位置
    x_root = W * 0.5 + (u - 0.5) * W * 0.72 + rng.uniform(-1.2, 1.2)   # 根部略聚拢但不并成实心块
    x_tip = 4.5 + u * (W - 9.0) + rng.uniform(-2.2, 2.2)               # 梢部散开
    hw = rng.uniform(3.2, 4.3) * (0.78 if i in (0, N - 1) else 1.0)
    bright = rng.uniform(0.86, 1.10)
    if i in (2, 3):
        bright = rng.uniform(1.30, 1.48)      # 两根高光发丝
    tip_end = H * (rng.uniform(0.84, 0.99) if 0 < i < N - 1 else rng.uniform(0.64, 0.80))
    wob_a = rng.uniform(1.2, 2.4)
    wob_p = rng.uniform(0.0, 6.28)
    y0 = rng.uniform(0.0, 0.16) * H             # 发根起点错开
    strands.append((x_root, x_tip, hw, bright, tip_end, wob_a, wob_p, y0))

yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
t = yy / (H - 1)
base = root_col[None, None, :] * (1 - t[..., None]) + tip_col[None, None, :] * (t[..., None] ** 1.15)

alpha = np.zeros((H, W), dtype=np.float32)
rgb = np.zeros((H, W, 3), dtype=np.float32)
wbest = np.zeros((H, W), dtype=np.float32)

for (xr, xt, hw, bright, tip_end, wa, wp, y0) in strands:
    te = t ** 1.35
    xc = xr + (xt - xr) * te + wa * np.sin(t * 5.2 + wp) * (0.3 + 0.7 * t)
    # 发丝粗细：根细 → 中段略粗 → 梢部收尖
    w_t = hw * (0.80 + 0.35 * np.sin(np.pi * np.clip(t * 1.05, 0, 1))) * (1.0 - 0.55 * np.clip((t - 0.80) / 0.20, 0, 1))
    w_t = w_t * np.clip((yy - y0) / 12.0, 0.0, 1.0)   # 发根收成尖
    d = np.abs(xx - xc)
    cov = np.clip((w_t - d) / 1.35 + 0.5, 0.0, 1.0)
    tipfade = np.clip((tip_end - yy) / 4.0, 0.0, 1.0)
    rootfade = np.clip((yy - y0) / 2.0, 0.0, 1.0)
    cov = cov * tipfade * rootfade
    # 每根发丝内部：中脊亮、两侧暗（圆柱形体积感）+ 沿纵向的细亮线
    prof = np.clip(1.0 - (d / np.maximum(w_t, 0.5)) ** 2, 0.0, 1.0)
    shade = (0.66 + 0.34 * prof) * (bright * (0.95 + 0.09 * np.sin(yy * 0.55 + wp)))
    col = base * shade[..., None]
    col = np.where((prof > 0.72)[..., None], col + 0.055 * bright, col)   # 中脊高光
    m = cov > alpha
    rgb = np.where(m[..., None], col, rgb)
    alpha = np.maximum(alpha, cov)

img = np.zeros((H, W, 4), dtype=np.float32)
img[..., :3] = np.clip(rgb, 0.0, 1.0)
img[..., 3] = np.clip(alpha, 0.0, 1.0)
out = (img * 255.0 + 0.5).astype(np.uint8)
Image.fromarray(out, "RGBA").save("assets/tex/hair_card.png")
# 预览：放大 + 灰底合成
im = Image.fromarray(out, "RGBA")
prev = Image.new("RGBA", (W * 4, H * 4), (150, 140, 120, 255))
prev.alpha_composite(im.resize((W * 4, H * 4), Image.NEAREST))
prev.convert("RGB").save("/tmp/rcmp/hair_card_view.png")
print("wrote", out.shape, "alpha>0.5:", float((out[..., 3] > 127).mean()), "tips:", [round(s[4]) for s in strands])

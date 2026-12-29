"""生成 3D 原型的地面贴图 assets/tex/ground.png（1024x1024，覆盖 96m×96m 场景）。
草地基色 + 多频噪声斑块 + 一条穿过营地中心的土路 + 边缘压暗。
运行：python3 tools/gen_ground.py
"""
import random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

S = 1024
WORLD = 96.0  # 贴图覆盖的世界尺寸（米）
rng = random.Random(20261229)
np_rng = np.random.default_rng(20261229)


def smooth_noise(cells: int, seed: int) -> np.ndarray:
    r = random.Random(seed)
    small = np.zeros((cells, cells), dtype=np.float32)
    for y in range(cells):
        for x in range(cells):
            small[y, x] = r.random()
    img = Image.fromarray((small * 255).astype(np.uint8))
    img = img.resize((S, S), Image.BICUBIC)
    return np.asarray(img, dtype=np.float32) / 255.0


n1 = smooth_noise(6, 11)     # 大块草地明暗
n2 = smooth_noise(18, 12)    # 中块斑驳
n3 = smooth_noise(64, 13)    # 细碎草纹
n4 = smooth_noise(128, 14)   # 颗粒

# 草地基色：暗绿 → 亮绿
dark = np.array([36, 56, 28], dtype=np.float32)
light = np.array([70, 94, 46], dtype=np.float32)
v = np.clip(0.5 * n1 + 0.3 * n2 + 0.2 * n3, 0, 1)[..., None]
col = dark * (1 - v) + light * v

# 枯黄草斑：n2 高的地方偏干草色
dry = np.array([96, 96, 54], dtype=np.float32)
k = np.clip((n2 - 0.62) * 3.2, 0, 1)[..., None] * 0.55
col = col * (1 - k) + dry * k

# 深色泥土斑：n3 低的地方
mud = np.array([62, 50, 36], dtype=np.float32)
k2 = np.clip((0.34 - n3) * 2.6, 0, 1)[..., None] * 0.45
col = col * (1 - k2) + mud * k2

# ——土路：世界坐标折线，画到叠加层再模糊——
def w2t(wx, wz):
    return ((wx + WORLD / 2) / WORLD * S, (wz + WORLD / 2) / WORLD * S)

road_pts = [
    (-48, 9), (-34, 6), (-22, 3.5), (-11, 2.2), (-3, 1.0), (4, -0.8),
    (9, -5), (13, -11), (20, -19), (30, -27), (48, -36),
]

road_layer = Image.new("L", (S, S), 0)
d = ImageDraw.Draw(road_layer)
pts = [w2t(x, z) for x, z in road_pts]
w_main = int(4.6 / WORLD * S)
d.line(pts, fill=255, width=w_main, joint="curve")
# 路两端的圆头
for p in pts:
    r = w_main // 2
    d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=255)
# 踩出来的岔路：往营地里头拐一下
branch = [w2t(-1, 1.2), w2t(1.5, -3.0), w2t(2.2, -6.5)]
d.line(branch, fill=200, width=int(2.0 / WORLD * S), joint="curve")
for p in branch:
    r = int(1.0 / WORLD * S)
    d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=200)

road_soft = np.asarray(road_layer.filter(ImageFilter.GaussianBlur(radius=7)), dtype=np.float32) / 255.0
road_core = np.asarray(road_layer.filter(ImageFilter.GaussianBlur(radius=2)), dtype=np.float32) / 255.0
road_mask = np.clip(road_soft * 1.15, 0, 1) * (0.65 + 0.35 * road_core)

dirt_a = np.array([92, 80, 58], dtype=np.float32)
dirt_b = np.array([118, 102, 78], dtype=np.float32)
dv = np.clip(0.45 * n2 + 0.55 * n3, 0, 1)[..., None]
road_col = dirt_a * (1 - dv) + dirt_b * dv
col = col * (1 - road_mask[..., None]) + road_col * road_mask[..., None]

# 路面碎石颗粒
pebble = (np_rng.random((S, S)) > 0.985).astype(np.float32) * 0.35 * road_mask
col = col + pebble[..., None] * np.array([60, 55, 45], dtype=np.float32)

# 整体颗粒
col = col + (n4[..., None] - 0.5) * 26.0

# 边缘压暗（外围一圈不发亮，镜头看不到边）
yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
u = (xx / S - 0.5) * 2
w = (yy / S - 0.5) * 2
rad = np.sqrt(u * u + w * w)
edge = np.clip((rad - 0.72) / 0.42, 0, 1)[..., None]
col = col * (1 - edge * 0.55)

img = Image.fromarray(np.clip(col, 0, 255).astype(np.uint8), "RGB")
img.save("assets/tex/ground.png")
print("ground.png", img.size)

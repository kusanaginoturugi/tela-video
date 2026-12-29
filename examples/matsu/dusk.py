#!/usr/bin/env python3
"""同じ構図の「昼」と「夜」の 2 枚から、日没と灯籠の点灯を合成する。

動画モデルに任せると猫が動き、灯りの順番も選べない。そこで生成した動画の最初と最後の
コマだけを使い、猫は昼の 1 枚で固定して、灯籠を手前から 1 基ずつ点ける。
点灯時刻と位置は JSON に書き出し、mix.py が同じ瞬間に風鈴を鳴らす。

usage: dusk.py TAKE.mp4 OUT.mp4 LIGHTS.json [--cat x0,y0,x1,y1] [--town y0,y1] [--seconds 14]
"""
import argparse, json, subprocess
import numpy as np
from scipy import ndimage as nd

ap = argparse.ArgumentParser()
ap.add_argument('take'); ap.add_argument('out'); ap.add_argument('lights')
ap.add_argument('--cat', default='195,355,300,455', help='猫を囲む矩形')
ap.add_argument('--cat-orange', action='store_true', help='矩形の中の茶色い毛の所だけを猫とみなす。石畳に四角い跡が残るときに使う')
ap.add_argument('--town', default='195,275', help='遠くの町が写っている高さの範囲')
ap.add_argument('--seconds', type=float, default=14)
a = ap.parse_args()
FPS = 24
W, H = map(int, subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v', '-show_entries', 'stream=width,height',
                                '-of', 'csv=p=0', a.take], capture_output=True, text=True, check=True).stdout.strip().strip(',').split(','))
rng = np.random.default_rng(5)

raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', a.take, '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'],
                     capture_output=True, check=True).stdout
fr = np.frombuffer(raw, np.uint8).reshape(-1, H, W, 3)
D, N = [(f.astype(np.float32) / 255) ** 2.2 for f in (fr[0], fr[-1])]   # 光の足し算は線形で行う
yy, xx = np.mgrid[:H, :W]
lum = lambda im: im @ np.array([.3, .6, .1], np.float32)
blur = lambda m, s: nd.gaussian_filter(m.astype(np.float32), s)
x0, y0, x1, y1 = map(int, a.cat.split(',')); t0, t1 = map(int, a.town.split(','))
catbox = (xx > x0) & (xx < x1) & (yy > y0) & (yy < y1)

# 灯籠の窓: 夜の絵で明るく、赤みがあり、昼より明るくなった所
lit = (N[..., 0] > .30) & (N[..., 0] > 1.8 * N[..., 2]) & ~catbox & (yy > 90) & (yy < 400)
lit &= blur(N[..., 0], 3) > .55 * blur(D[..., 0], 3)       # 夕焼けは昼より暗くなるので外れる
lab, n = nd.label(nd.binary_dilation(lit, iterations=2))
blobs = []
for i in range(1, n + 1):
    m = (lab == i) & lit
    cy, cx = nd.center_of_mass(m) if m.any() else (0, 0)
    if m.sum() >= 5 and not (cy < t1 and m.sum() < 100):       # 地平線より上の小さな点は灯籠ではない
        blobs.append([m, int(m.sum()), cy, cx])
blobs.sort(key=lambda b: -b[1])
lanterns = []
for b in blobs:                                  # 1 基の灯籠の窓どうしはまとめて点ける
    for k in lanterns:
        if abs(b[3] - k[3]) < (45 if k[1] > 300 else 9) and abs(b[2] - k[2]) < 28:
            k[0] = k[0] | b[0]; break
    else:
        lanterns.append(b)
for b in lanterns:                               # 炎の芯は白飛びして赤みがないので埋める
    b[0] = nd.binary_fill_holes(nd.binary_closing(b[0], iterations=2)) & (lum(N) > .06)

# 手前（大きい順）から。最初は間を置き、奥は畳みかける
gaps = [1.5, 1.3, 1.2, .8, .6, .45, .35, .28, .22]
T, t = [], 4.0
for k in range(len(lanterns)):
    T.append(min(t, a.seconds - 1.8)); t += gaps[min(k, len(gaps) - 1)] * rng.uniform(.85, 1.15)

# 灯りの消えた夜: 窓の周りは昼の絵を暗くして埋め、猫も昼の絵を暗くして使う
dark = D * np.array([.022, .032, .060])
win = np.zeros((H, W), np.float32)
for m, sz, cy, cx in lanterns:
    r = np.sqrt(sz)
    win = np.maximum(win, np.exp(-(((xx - cx) ** 2 + (yy - cy) ** 2) / (2 * (1.5 * r + 4) ** 2)) ** 2))
    win = np.maximum(win, blur(nd.binary_dilation(m, iterations=3), 1.5))
town = (yy >= t0) & (yy < t1) & (lum(N) - blur(lum(N), 4) > .012) & (win < .3)
U = N * (1 - win[..., None]) + dark * win[..., None]
U = np.where(nd.binary_dilation(town, iterations=2)[..., None], np.minimum(U, nd.median_filter(U, size=(9, 9, 1))), U)
U = U + D * np.array([.006, .009, .018])
U = U * (1 - .45 * np.clip((t0 + 10 - yy) / 40, 0, 1) * (1 - win))[..., None]   # 空をもう一段落とす
edge = lambda v, lo, hi: np.clip((v - lo) / 14, 0, 1) * np.clip((hi - v) / 14, 0, 1)
cat = (edge(xx, x0, x1) * np.clip((yy - y0) / 14, 0, 1))[..., None]
if a.cat_orange:
    fur = nd.binary_opening(catbox & (D[..., 0] > 2.2 * D[..., 2]) & (D[..., 0] > .02), iterations=1)
    lab, n = nd.label(nd.binary_closing(fur, iterations=4))
    if n: fur = nd.binary_fill_holes(lab == 1 + np.argmax(nd.sum(fur, lab, range(1, n + 1))))
    cat = blur(nd.binary_dilation(fur, iterations=2), 2.5)[..., None]
U = U * (1 - cat) + D * np.array([.050, .050, .070]) * cat

tl, tn = nd.label(nd.binary_dilation(town, iterations=1))
on = np.append(1e9, rng.uniform(6, a.seconds - 1, tn))[tl]
towni = np.maximum(N - U, 0) * (tl > 0)[..., None] * 1.4

layers = []
for m, sz, cy, cx in lanterns:
    r = np.sqrt(sz); d2 = (xx - cx) ** 2 + (yy - cy) ** 2
    core = N * blur(nd.binary_dilation(m, iterations=1), .7)[..., None] * 1.25
    near = np.exp(-(d2 / (2 * (1.5 * r + 4) ** 2)) ** 2)[..., None]
    glow = np.maximum(N - U, 0) * near * (1 - blur(nd.binary_dilation(m, iterations=1), .7)[..., None])
    halo = (.010 * np.exp(-d2 / (2 * (1.1 * r + 3) ** 2)) + .0012 * np.exp(-d2 / (2 * (2.6 * r + 6) ** 2)))[..., None]
    layer = core + glow + halo * np.array([1., .45, .12])
    if sz > 300:                                 # 一番手前の灯りは石畳と猫の背中にも届く
        reach = np.exp(-((xx - cx) ** 2 + ((yy - cy) * .7) ** 2) / (2 * 170 ** 2)) * (yy > 260)
        layer = layer + np.minimum(D, .4) * blur(reach, 8)[..., None] * np.array([.055, .023, .007])
    layers.append(layer)

json.dump([dict(t=round(float(s), 3), x=round(float(b[3] / W), 3), size=b[1]) for b, s in zip(lanterns, T)], open(a.lights, 'w'))
print('灯籠', [(round(b[3]), round(b[2]), b[1], round(s, 1)) for b, s in zip(lanterns, T)], '町の灯', tn)

p = subprocess.Popen(['ffmpeg', '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-s', f'{W}x{H}', '-r', str(FPS),
                      '-i', '-', '-c:v', 'libx264', '-crf', '12', '-pix_fmt', 'yuv420p', a.out], stdin=subprocess.PIPE)
lD, lU = np.log(D + 1e-3), np.log(U + 1e-3)
ph = rng.uniform(0, 6.28, (len(layers), 3)); fq = rng.uniform([1, 2.5, 5], [2, 4.5, 9], (len(layers), 3))
for f in range(round(a.seconds * FPS)):
    t = f / FPS
    s = np.clip((t - 1) / (a.seconds - 4.5), 0, 1); s = s * s * (3 - 2 * s)
    img = np.exp((1 - s) * lD + s * lU) - 1e-3   # 対数で混ぜると、重ね撮りではなく日が落ちる感じになる
    for k, layer in enumerate(layers):
        u = t - T[k]
        if u > 0:
            img = img + layer * min(1, u / .9) ** 1.5 * (1 + .10 * np.sin(fq[k] * t * 2 + ph[k]).mean() + .35 * np.exp(-u * 3) * np.sin(u * 25))
    img = img + towni * np.clip((t - on) / .4, 0, 1)[..., None]
    o = np.clip(img, 0, 1) ** (1 / 2.2) + blur(rng.normal(0, 1, (H, W)), .6)[..., None] * .004   # 縞が出ない程度の粒。強いと hd.sh の拡大で雲のようなムラになる
    p.stdin.write((np.clip(o, 0, 1) * 255 + .5).astype(np.uint8).tobytes())
p.stdin.close()
raise SystemExit(p.wait())

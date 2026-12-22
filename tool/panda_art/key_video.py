#!/usr/bin/env python3
"""Blue-screen video -> transparent panda frames for the app.

  python3 tool/panda_art/key_video.py clip.mp4 --pose excited [--fps 24]
      [--start 0.0] [--end 2.5] [--size 512] [--out assets/panda] [--preview out_dir]

Writes <out>/<pose>_<n>.png (square, panda standing on the bottom edge, as
panda_stage.dart expects) and, with --preview, an animated WebP plus a
contact check on light and dark backgrounds.
"""
import argparse, glob, os, subprocess, tempfile
import cv2
import numpy as np
from PIL import Image


def key(bgr, bg):
    """Straight-alpha RGBA from a frame shot on blue. bg: the frame's own key colour (BGR)."""
    f = bgr.astype(np.float32)
    b, g, r = f[..., 0], f[..., 1], f[..., 2]
    k = b - np.maximum(r, g)                       # 'blueness': ~255 on the screen, <= 0 on the panda
    kbg = max(float(bg[0] - max(bg[1], bg[2])), 60.0)
    a = 1.0 - np.clip((k - 0.10 * kbg) / (0.72 * kbg), 0, 1)
    a = a * a * (3 - 2 * a)                        # smoothstep
    # Unmix the screen colour out of the edge pixels, then cap what blue is left.
    aa = np.maximum(a, 0.05)[..., None]
    fg = (f - (1 - a[..., None]) * np.asarray(bg, np.float32)) / aa
    fg = np.clip(fg, 0, 255)
    cap = np.maximum(fg[..., 1], fg[..., 2])
    fg[..., 0] = np.minimum(fg[..., 0], cap)
    a8 = (a * 255 + 0.5).astype(np.uint8)
    # Drop specks: keep blobs that are a real part of the figure.
    n, lab, stats, _ = cv2.connectedComponentsWithStats((a8 > 40).astype(np.uint8), 8)
    if n > 2:
        big = stats[1:, cv2.CC_STAT_AREA].max()
        keep = np.zeros(n, bool)
        keep[1:] = stats[1:, cv2.CC_STAT_AREA] >= 0.002 * big
        soft = cv2.dilate(keep[lab].astype(np.uint8), np.ones((5, 5), np.uint8))
        a8 = a8 * soft
    rgba = np.dstack([fg[..., 2], fg[..., 1], fg[..., 0], a8]).astype(np.uint8)
    return rgba


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('video')
    ap.add_argument('--pose', default='excited')
    ap.add_argument('--fps', type=float, default=24)
    ap.add_argument('--start', type=float, default=0)
    ap.add_argument('--end', type=float)
    ap.add_argument('--size', type=int, default=512)
    ap.add_argument('--out', default='assets/panda')
    ap.add_argument('--preview')
    o = ap.parse_args()

    tmp = tempfile.mkdtemp()
    cmd = ['ffmpeg', '-v', 'error', '-ss', str(o.start)]
    if o.end:
        cmd += ['-t', str(o.end - o.start)]
    cmd += ['-i', o.video, '-vf', f'fps={o.fps}', os.path.join(tmp, '%04d.png')]
    subprocess.run(cmd, check=True)
    files = sorted(glob.glob(os.path.join(tmp, '*.png')))
    assert files, 'no frames'

    frames, box = [], None
    for p in files:
        im = cv2.imread(p)
        h, w = im.shape[:2]
        m = max(4, h // 40)
        border = np.concatenate([im[:m].reshape(-1, 3), im[:, :m].reshape(-1, 3), im[:, -m:].reshape(-1, 3)])
        rgba = key(im, np.median(border, axis=0))
        ys, xs = np.where(rgba[..., 3] > 16)
        if len(xs) == 0:
            continue
        b = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
        box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
        frames.append(rgba)

    # One square for every frame: bottom edge = the lowest the panda ever gets (the ground).
    x0, y0, x1, y1 = box
    side = int(max(x1 - x0, y1 - y0) * 1.04)
    cx = (x0 + x1) // 2
    os.makedirs(o.out, exist_ok=True)
    for old in glob.glob(os.path.join(o.out, f'{o.pose}_*.png')) + glob.glob(os.path.join(o.out, f'{o.pose}.png')):
        os.remove(old)
    outs = []
    for i, rgba in enumerate(frames):
        sq = np.zeros((side, side, 4), np.uint8)
        sx0, sy0 = cx - side // 2, y1 - side
        ax0, ay0 = max(sx0, 0), max(sy0, 0)
        ax1, ay1 = min(sx0 + side, rgba.shape[1]), y1
        sq[ay0 - sy0:ay1 - sy0, ax0 - sx0:ax1 - sx0] = rgba[ay0:ay1, ax0:ax1]
        pm = sq.astype(np.float32); pm[..., :3] *= pm[..., 3:] / 255   # resize premultiplied: no dark halo
        pm = cv2.resize(pm, (o.size, o.size), interpolation=cv2.INTER_AREA)
        a = pm[..., 3:]
        pm[..., :3] = np.where(a > 0, pm[..., :3] * 255 / np.maximum(a, 1e-3), 0)
        img = Image.fromarray(np.clip(pm, 0, 255).astype(np.uint8), 'RGBA')
        img.save(os.path.join(o.out, f'{o.pose}_{i}.png'))
        outs.append(img)
    print(f'{len(outs)} frames -> {o.out}/{o.pose}_N.png ({o.size}px, {o.fps:g} fps)')

    if o.preview:
        os.makedirs(o.preview, exist_ok=True)
        outs[0].save(os.path.join(o.preview, f'{o.pose}.webp'), save_all=True, append_images=outs[1:],
                     duration=round(1000 / o.fps), loop=0, quality=85, method=4)
        pick = [outs[i] for i in np.linspace(0, len(outs) - 1, 4).astype(int)]
        sheet = Image.new('RGB', (o.size * 4, o.size * 2))
        for r, colr in enumerate([(250, 246, 240), (24, 22, 30)]):
            for c, fr in enumerate(pick):
                tile = Image.new('RGBA', fr.size, colr + (255,)); tile.alpha_composite(fr)
                sheet.paste(tile.convert('RGB'), (c * o.size, r * o.size))
        sheet.save(os.path.join(o.preview, f'{o.pose}_check.jpg'), quality=90)
        print('preview ->', o.preview)


if __name__ == '__main__':
    main()

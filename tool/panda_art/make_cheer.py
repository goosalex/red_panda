"""Turns the mascot videos (image-to-video clips on a plain blue backdrop, both
starting from the same still) into the in-app celebration clips: backdrop
keyed out, cropped to a square with the panda near the bottom edge, animated
WebP with alpha at the video's frame rate.

  marketing/mascot/red_panda_wake.mp4  -> assets/panda/wake.webp
      its first 2 s played backwards: asleep, wakes, ends on the video's first frame
  marketing/mascot/red_panda_cheer.mp4 -> assets/panda/cheer.webp
      starts on that same frame: jump, stars, ends standing still

PandaStage plays wake (when the panda was asleep) and cheer back to back, so
both use the same crop.

Usage: python tool/panda_art/make_cheer.py   (needs numpy, pillow, opencv-python)
       python tool/panda_art/make_cheer.py --sheets build   (also contact sheets to check the key)
"""
import argparse
from pathlib import Path

import cv2
import numpy as np
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
# name -> (video, frames in play order)
CLIPS = {
    "wake": (ROOT / "marketing/mascot/red_panda_wake.mp4", range(47, -1, -1)),
    "cheer": (ROOT / "marketing/mascot/red_panda_cheer.mp4", range(0, 81)),  # stands still after frame 80
}

BACKDROP_BGR = np.float32([250, 4, 0])  # measured in the corners of the video
# Square crop in video pixels: the stars of both clips inside, feet (y=635) just above the bottom edge.
CROP_X, CROP_Y, CROP = 280, 0, 660
QUALITY, ALPHA_QUALITY = 78, 60  # about 1.8 MB; the alpha plane is half of it


def key(frame_bgr: np.ndarray) -> np.ndarray:
    """BGR frame on the blue backdrop -> RGBA with the backdrop removed."""
    f = frame_bgr.astype(np.float32)
    b, g, r = f[..., 0], f[..., 1], f[..., 2]
    # How much bluer than anything else: ~246 on the backdrop, ~0 on the panda.
    k = b - np.maximum(g, r)
    a = 1.0 - np.clip((k - 6.0) / 224.0, 0, 1)
    a[a < 0.04] = 0
    a[a > 0.97] = 1
    # Pull the outline in by a fraction of a pixel: the video's chroma
    # subsampling smears backdrop blue over the outermost edge pixels.
    a = np.minimum(a, cv2.GaussianBlur(cv2.erode(a, np.ones((3, 3), np.uint8)), (0, 0), 0.6) * 0.5 + a * 0.5)
    # Undo the blend with the backdrop, then take out what blue is left near edges.
    c = (f - (1 - a[..., None]) * BACKDROP_BGR) / np.maximum(a, 1e-3)[..., None]
    c = np.clip(c, 0, 255)
    near_edge = cv2.erode(a, np.ones((7, 7), np.uint8)) < 1
    c[..., 0] = np.where(near_edge, np.minimum(c[..., 0], np.maximum(c[..., 1], c[..., 2])), c[..., 0])
    rgba = np.dstack([c[..., ::-1], a * 255]).round().astype(np.uint8)
    rgba[a == 0] = 0
    return rgba


def build(name: str, sheet_dir: Path | None) -> None:
    src, order = CLIPS[name]
    out = ROOT / f"assets/panda/{name}.webp"
    cap = cv2.VideoCapture(str(src))
    fps = cap.get(cv2.CAP_PROP_FPS)
    video = []
    while len(video) <= max(order):
        ok, f = cap.read()
        if not ok:
            break
        video.append(f)
    frames = [key(video[i][CROP_Y:CROP_Y + CROP, CROP_X:CROP_X + CROP]) for i in order]
    # Durations are whole milliseconds; spread the rounding so the clip keeps the video's pace.
    ends = [round((i + 1) * 1000 / fps) for i in range(len(frames))]
    durations = [e - s for s, e in zip([0] + ends, ends)]

    out.parent.mkdir(parents=True, exist_ok=True)
    images = [Image.fromarray(f, "RGBA") for f in frames]
    images[0].save(
        out, save_all=True, append_images=images[1:], duration=durations, loop=1,
        quality=QUALITY, alpha_quality=ALPHA_QUALITY, method=5,
    )
    print(f"{out.relative_to(ROOT)}: {len(frames)} frames, {CROP}x{CROP}, {sum(durations)} ms, {out.stat().st_size // 1024} KB")

    if sheet_dir:
        tiles = []
        for n, i in enumerate(np.linspace(0, len(frames) - 1, 12).round().astype(int)):
            f = frames[i].astype(np.float32)
            bg = np.float32([255, 244, 236] if n % 2 == 0 else [28, 26, 30])
            t = f[..., :3] * f[..., 3:] / 255 + bg * (1 - f[..., 3:] / 255)
            tiles.append(cv2.resize(t.astype(np.uint8), (310, 310), interpolation=cv2.INTER_AREA))
        rows = [np.hstack(tiles[r:r + 4]) for r in range(0, 12, 4)]
        sheet_dir.mkdir(parents=True, exist_ok=True)
        Image.fromarray(np.vstack(rows)).save(sheet_dir / f"{name}_sheet.png")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("clips", nargs="*", choices=[*CLIPS, []], help="which clips to build (default: all)")
    ap.add_argument("--sheets", type=Path, help="also write contact sheets (PNG) on light and dark backgrounds here")
    args = ap.parse_args()
    for name in args.clips or CLIPS:
        build(name, args.sheets)


if __name__ == "__main__":
    main()

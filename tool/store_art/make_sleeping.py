"""Turns the happy mascot (marketing/mascot/red_panda_happy.png) into the
sleeping mascot: eyes closed, mouth closed, rosy cheeks, head resting on a
pillow under a blanket, with floating Z's.

Usage: python tool/store_art/make_sleeping.py   (needs numpy, pillow)
Writes marketing/mascot/red_panda_sleeping.png (transparent).
"""
import math
from pathlib import Path


import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "marketing/mascot/red_panda_happy.png"
OUT = ROOT / "marketing/mascot/red_panda_sleeping.png"

S = 4  # supersampling for the hand-drawn strokes

LASH = (58, 30, 26, 255)
LIP = (92, 40, 34, 255)


def inpaint(rgba: Image.Image, mask: Image.Image, iterations=1500) -> Image.Image:
    """Fills the white part of mask with the surrounding fur (heat diffusion
    from the edge inwards), then adds a little fur grain so the patch is not flat."""
    img = np.asarray(rgba.convert("RGB"), dtype=np.float32).copy()
    m = np.asarray(mask.convert("L")) > 127
    ys, xs = np.nonzero(m)
    y0, y1, x0, x1 = ys.min() - 2, ys.max() + 3, xs.min() - 2, xs.max() + 3
    sub, sm = img[y0:y1, x0:x1], m[y0:y1, x0:x1]
    sub[sm] = sub[~sm].mean(axis=0)
    for _ in range(iterations):
        avg = (np.roll(sub, 1, 0) + np.roll(sub, -1, 0) + np.roll(sub, 1, 1) + np.roll(sub, -1, 1)) / 4
        sub[sm] = avg[sm]
    rng = np.random.default_rng(7)
    grain = rng.normal(0, 5, sub.shape[:2]).astype(np.float32)
    # stretch the noise vertically so it reads as fur strands
    grain = np.asarray(Image.fromarray(grain).resize((sub.shape[1], sub.shape[0] // 4 + 1))
                       .resize((sub.shape[1], sub.shape[0]), Image.BICUBIC), dtype=np.float32)
    sub[sm] = np.clip(sub[sm] + grain[sm][:, None], 0, 255)
    img[y0:y1, x0:x1] = sub
    filled = Image.fromarray(img.astype(np.uint8)).convert("RGBA")
    filled.putalpha(rgba.getchannel("A"))
    soft = mask.convert("L").filter(ImageFilter.GaussianBlur(2.5))
    return Image.composite(filled, rgba, soft)


def ellipse_mask(size, box, grow=0):
    m = Image.new("L", size, 0)
    x0, y0, x1, y1 = box
    ImageDraw.Draw(m).ellipse((x0 - grow, y0 - grow, x1 + grow, y1 + grow), fill=255)
    return m


def strokes(size, draw_fn):
    """Draws with draw_fn on a supersampled layer, returns it downsampled."""
    big = Image.new("RGBA", (size[0] * S, size[1] * S), (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(big))
    return big.resize(size, Image.LANCZOS)


def arc_points(cx, cy, w, h, a0, a1, n=40):
    return [(cx + w * math.cos(t), cy + h * math.sin(t))
            for t in np.linspace(math.radians(a0), math.radians(a1), n)]


def tapered(d, pts, w0, w1, fill):
    """A stroke that thins towards both ends, like an inked line."""
    n = len(pts)
    for i in range(n - 1):
        t = i / (n - 1)
        w = w0 + (w1 - w0) * math.sin(math.pi * t)
        (x0, y0), (x1, y1) = pts[i], pts[i + 1]
        d.line([(x0 * S, y0 * S), (x1 * S, y1 * S)], fill=fill, width=max(1, int(w * S)))
        r = w * S / 2
        d.ellipse((x1 * S - r, y1 * S - r, x1 * S + r, y1 * S + r), fill=fill)


def closed_eye(d, cx, cy, w, mirror):
    # a soft downward curve (content, sleeping "u") with three lashes outwards
    pts = arc_points(cx, cy - w * 0.30, w, w * 0.55, 20, 160)
    tapered(d, pts, 1.5, 6.5, LASH)
    sgn = -1 if mirror else 1
    # lashes on the outer corner
    ox, oy = pts[0] if not mirror else pts[-1]
    for k, (dx, dy) in enumerate([(9, 2), (10, -4), (7, -10)]):
        lash = [(ox, oy), (ox + sgn * dx * 0.55, oy + dy * 0.45), (ox + sgn * dx, oy + dy)]
        tapered(d, lash, 3.2 - k * 0.5, 2.0, LASH)


def sleeping_face(src: Image.Image) -> Image.Image:
    im = src.copy()
    size = im.size
    # 1. close the eyes: remove them, refill with fur, draw lids
    left_eye = (346, 222, 432, 330)
    right_eye = (506, 204, 594, 304)
    m = Image.new("L", size, 0)
    m.paste(255, mask=ellipse_mask(size, left_eye, 4))
    m.paste(255, mask=ellipse_mask(size, right_eye, 4))
    im = inpaint(im, m)

    # 2. close the mouth: refill the open mouth with muzzle fur
    mouth = Image.new("L", size, 0)
    ImageDraw.Draw(mouth).polygon(
        [(428, 356), (452, 352), (482, 360), (512, 352), (538, 352), (534, 376),
         (516, 398), (482, 406), (452, 400), (436, 382)], fill=255)
    mouth = mouth.filter(ImageFilter.MaxFilter(5))
    im = inpaint(im, mouth)

    # 3. blush on the cheeks
    blush = Image.new("RGBA", size, (0, 0, 0, 0))
    bd = ImageDraw.Draw(blush)
    for box in [(360, 318, 420, 350), (530, 300, 596, 334)]:
        bd.ellipse(box, fill=(255, 120, 130, 120))
    im.alpha_composite(blush.filter(ImageFilter.GaussianBlur(7)))

    # 4. inked lids and a small closed smile
    def ink(d):
        closed_eye(d, 387, 286, 30, mirror=True)
        closed_eye(d, 550, 264, 32, mirror=False)
        # little "w" mouth under the nose
        tapered(d, arc_points(467, 357, 15, 9, 15, 165), 1.5, 4.5, LIP)
        tapered(d, arc_points(497, 357, 15, 9, 15, 165), 1.5, 4.5, LIP)
    im.alpha_composite(strokes(size, ink))
    return im


def zzz_layer(size, x, y, scale=1.0):
    """Three soft Z's rising to the upper right."""
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    font_path = "/System/Library/Fonts/Supplemental/Arial Rounded Bold.ttf"
    for i, (dx, dy, s) in enumerate([(0, 0, 54), (52, -62, 72), (118, -142, 96)]):
        fs = int(s * scale)
        font = ImageFont.truetype(font_path, fs)
        glyph = Image.new("RGBA", (fs * 2, fs * 2), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glyph)
        gd.text((fs * 0.4, fs * 0.3), "Z", font=font, fill=(255, 255, 255, 255),
                stroke_width=max(3, fs // 9), stroke_fill=(120, 72, 60, 255))
        glyph = glyph.rotate(-12 + i * 6, resample=Image.BICUBIC, expand=False)
        shadow = Image.new("RGBA", glyph.size, (60, 30, 20, 0))
        shadow.putalpha(glyph.getchannel("A").point(lambda a: a * 0.25))
        layer.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(4)),
                              (int(x + dx * scale) + 3, int(y + dy * scale) + 5))
        layer.alpha_composite(glyph, (int(x + dx * scale), int(y + dy * scale)))
    return layer


def pillow_and_blanket(w, h, x0=0):
    """Bed: a plump cream pillow behind, a striped bamboo-green blanket in front.
    The pillow sits in a 1024 px wide bed starting at x0; the blanket spans all of w."""
    bw = 1024
    back = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    front = Image.new("RGBA", (w, h), (0, 0, 0, 0))

    # pillow
    pil = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    pd = ImageDraw.Draw(pil)
    pb = (int(x0 + bw * 0.08) * S, int(h * 0.50) * S, int(x0 + bw * 0.92) * S, int(h * 0.80) * S)
    pd.rounded_rectangle(pb, radius=int(h * 0.12) * S, fill=(255, 246, 232, 255),
                         outline=(176, 138, 116, 255), width=5 * S)
    pil = pil.resize((w, h), Image.LANCZOS)
    shade = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ImageDraw.Draw(shade).ellipse((int(x0 + bw * 0.25), int(h * 0.62), int(x0 + bw * 0.80), int(h * 0.82)),
                                  fill=(200, 160, 140, 110))
    shade = shade.filter(ImageFilter.GaussianBlur(22))
    shade.putalpha(ImageChops.multiply(shade.getchannel("A"), pil.getchannel("A")))
    pil.alpha_composite(shade)
    back.alpha_composite(pil)

    # blanket with a wavy top edge
    bl = Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))
    bd = ImageDraw.Draw(bl)
    top = h * 0.74
    pts = [(0, h * S)]
    n = w // 10
    for i in range(0, n + 1):
        x = w * i / n
        u = (x - x0) / bw  # 0..1 across the bed
        y = top + 10 * math.sin((x / bw) * math.pi * 3) - 30 * math.sin(math.pi * min(1, max(0, u)))
        pts.append((x * S, y * S))
    pts.append((w * S, h * S))
    bd.polygon(pts, fill=(126, 182, 120, 255))
    stripe = Image.new("RGBA", bl.size, (0, 0, 0, 0))
    sd = ImageDraw.Draw(stripe)
    for k in range(-6, w // 90 + 4):
        x0 = k * 90 * S
        sd.polygon([(x0, h * S), (x0 + 36 * S, h * S), (x0 + 36 * S + 260 * S, 0), (x0 + 260 * S, 0)],
                   fill=(158, 206, 148, 255))
    stripe.putalpha(ImageChops.multiply(stripe.getchannel("A"), bl.getchannel("A")))
    bl.alpha_composite(stripe)
    # hem
    hem = [(p[0], p[1] + 16 * S) for p in pts[1:-1]]
    bd = ImageDraw.Draw(bl)
    bd.line(hem, fill=(240, 236, 214, 255), width=12 * S, joint="curve")
    bd.line(pts[1:-1], fill=(70, 120, 72, 255), width=6 * S, joint="curve")
    bl = bl.resize((w, h), Image.LANCZOS)
    front.alpha_composite(bl)
    return back, front


def render(W=1024, x0=0, out=OUT):
    src = Image.open(SRC).convert("RGBA")
    face = sleeping_face(src)

    # head and shoulders, softly cut below the chin, without the raised paws
    head_box = (232, 18, 722, 470)
    head = face.crop(head_box)
    cut = Image.new("L", head.size, 0)
    cd = ImageDraw.Draw(cut)
    cd.ellipse((-40, -200, head.width + 40, head.height - 10), fill=255)
    cd.polygon([(392, 330), (head.width, 300), (head.width, head.height), (392, head.height)], fill=0)
    cd.polygon([(0, 380), (142, 380), (142, head.height), (0, head.height)], fill=0)
    cut = cut.filter(ImageFilter.GaussianBlur(6))
    head.putalpha(ImageChops.multiply(head.getchannel("A"), cut))
    head = head.resize((int(head.width * 1.22), int(head.height * 1.22)), Image.LANCZOS)
    head = head.rotate(14, resample=Image.BICUBIC, expand=True)  # nodded off, tilted

    H = 1024
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    back, front = pillow_and_blanket(W, H, x0)

    # the fluffy tail curls up beside the head, its base under the blanket
    tail = src.crop((40, 600, 316, 1170))
    elbow = Image.new("L", tail.size, 255)  # the raised arm's elbow pokes into the crop
    ImageDraw.Draw(elbow).polygon([(226, 0), (tail.width, 0), (tail.width, 52), (268, 52)], fill=0)
    tail.putalpha(ImageChops.multiply(tail.getchannel("A"), elbow.filter(ImageFilter.GaussianBlur(2))))
    tail = tail.rotate(-28, resample=Image.BICUBIC, expand=True)
    tail = tail.resize((int(tail.width * 0.9), int(tail.height * 0.9)), Image.LANCZOS)

    canvas.alpha_composite(back)
    canvas.alpha_composite(tail, (x0 + 1024 - tail.width - 30, int(H * 0.74) - tail.height + 150))
    hx = x0 + (1024 - head.width) // 2 - 70
    hy = int(H * 0.74) - head.height + 120
    canvas.alpha_composite(head, (hx, hy))
    canvas.alpha_composite(front)
    canvas.alpha_composite(zzz_layer((W, H), x0 + 640, 150, 1.0))

    if W == 1024:
        canvas = canvas.crop(canvas.getbbox()[:3] + (int(H * 0.74) + 170,))
    else:  # wide: keep the full width so the blanket runs edge to edge
        canvas = canvas.crop((0, canvas.getbbox()[1], W, int(H * 0.74) + 170))
    canvas.save(out)
    print(out, canvas.size)


def main():
    render()
    # wide scene for banners: bed right of centre, blanket across the width
    render(W=1900, x0=760, out=OUT.with_name("red_panda_sleeping_wide.png"))
    # centred wide scene for the product page header (cropped differently per device)
    render(W=2600, x0=788, out=OUT.with_name("red_panda_sleeping_wide_center.png"))


if __name__ == "__main__":
    main()

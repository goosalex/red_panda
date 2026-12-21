"""App Store art for Red Panda: app icon candidates and screenshots in every
app language, at the sizes App Store Connect accepts.

Usage:
  python tool/store_art/make_sleeping.py      # once, after changing the mascot
  python tool/store_art/make_store_art.py     # needs numpy, pillow; macOS swift for text

Inputs:  marketing/mascot/red_panda_{happy,sleeping}.png, assets/quick_capture/*.png
Outputs: marketing/app_store/icon/*.png                       1024x1024, RGB (no alpha)
         marketing/app_store/banner/*.png                     16:9 event card, 9:16 details, product page header
         marketing/app_store/<lang>/<device>/NN_<screen>.png  RGB
"""
import json
import math
import random
import subprocess
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
MASCOT = ROOT / "marketing/mascot"
QC = ROOT / "assets/quick_capture"
OUT = ROOT / "marketing/app_store"

# App Store Connect screenshot sizes (portrait). Since late 2026 the required
# iPhone set is "iPhone with Dynamic Island (medium display)", 6.1"/6.3";
# 6.9" and 6.5" are optional. 13" covers all iPads.
DEVICES = {
    "iphone_6.3": (1206, 2622),
    "iphone_6.9": (1320, 2868),
    "iphone_6.5": (1284, 2778),
    "ipad_13": (2064, 2752),
}

import os
LANGS = os.environ.get("STORE_LANGS", "en,fr,de,es,it,ja,ar").split(",")

# (headline, subtitle) per screen. "lock" has an iPad subtitle without the
# Action Button, which iPads don't have.
TEXT = {
    "hero": {
        "en": ("Catch every thought", "Quick notes with a cheerful red panda"),
        "fr": ("Notez chaque idée au vol", "Des notes express avec un panda roux tout joyeux"),
        "de": ("Jeden Gedanken festhalten", "Schnelle Notizen mit einem niedlichen Roten Panda"),
        "es": ("Anota cada idea al vuelo", "Notas rápidas con un panda rojo muy alegre"),
        "it": ("Cattura ogni pensiero", "Note veloci con un allegro panda rosso"),
        "ja": ("思いついたら、\nすぐメモ", "ごきげんなレッサーパンダと一緒に"),
        "ar": ("التقط كل فكرة", "ملاحظات سريعة مع باندا حمرا مبسوطة"),
    },
    "lock": {
        "en": ("One tap from your Lock Screen", "Buttons for the Lock Screen, Control Centre and Action Button"),
        "fr": ("Un geste depuis l’écran verrouillé", "Des boutons pour l’écran verrouillé, le centre de contrôle et le bouton Action"),
        "de": ("Ein Tipp vom Sperrbildschirm", "Tasten für Sperrbildschirm, Kontrollzentrum und Aktionstaste"),
        "es": ("A un toque desde la pantalla bloqueada", "Botones para la pantalla bloqueada, el Centro de control y el botón Acción"),
        "it": ("A un tocco dalla schermata di blocco", "Pulsanti per schermata di blocco, Centro di Controllo e tasto Azione"),
        "ja": ("ロック画面からワンタップ", "ロック画面、コントロールセンター、アクションボタンに対応"),
        "ar": ("بكبسة وحدة من شاشة القفل", "أزرار لشاشة القفل ومركز التحكم وزر الإجراء"),
    },
    "lock_ipad": {
        "en": ("One tap from your Lock Screen", "Buttons for the Lock Screen and Control Centre"),
        "fr": ("Un geste depuis l’écran verrouillé", "Des boutons pour l’écran verrouillé et le centre de contrôle"),
        "de": ("Ein Tipp vom Sperrbildschirm", "Tasten für Sperrbildschirm und Kontrollzentrum"),
        "es": ("A un toque desde la pantalla bloqueada", "Botones para la pantalla bloqueada y el Centro de control"),
        "it": ("A un tocco dalla schermata di blocco", "Pulsanti per schermata di blocco e Centro di Controllo"),
        "ja": ("ロック画面からワンタップ", "ロック画面とコントロールセンターに対応"),
        "ar": ("بكبسة وحدة من شاشة القفل", "أزرار لشاشة القفل ومركز التحكم"),
    },
    "widgets": {
        "en": ("Tick it off, Panda cheers", "Widgets that cheer you on and earn you bamboo"),
        "fr": ("Cochez, le panda jubile", "Des widgets qui vous encouragent et rapportent du bambou"),
        "de": ("Abhaken, Panda jubelt", "Widgets, die dich anfeuern und dir Bambus bringen"),
        "es": ("Táchalo y el panda celebra", "Widgets que te animan y te dan bambú"),
        "it": ("Spunta e il panda esulta", "Widget che ti incoraggiano e ti fanno guadagnare bambù"),
        "ja": ("チェックすると、パンダが大喜び", "応援してくれるウィジェットで、竹をゲット"),
        "ar": ("شطّبها والباندا بتفرح", "ويدجتات بتشجّعك وبتربّحك خيزران"),
    },
    "night": {
        "en": ("All done? Panda naps.", "Or just say “Note with Red Panda” to Siri"),
        "fr": ("Tout est fait ? Le panda fait la sieste.", "Ou dites simplement « Note avec Red Panda » à Siri"),
        "de": ("Alles erledigt? Panda schläft.", "Oder sag einfach „Notiz mit Red Panda“ zu Siri"),
        "es": ("¿Todo listo? El panda duerme la siesta.", "O dile a Siri: «Nota con Red Panda»"),
        "it": ("Tutto fatto? Il panda fa un pisolino.", "Oppure di’ a Siri: «Nota con Red Panda»"),
        "ja": ("ぜんぶ完了？パンダはおやすみ", "Siriに「Red Pandaでメモ」と話しかけても"),
        "ar": ("خلصت كل شي؟ الباندا نامت.", "أو بس قول لـ Siri: «ملاحظة مع Red Panda»"),
    },
}

SCREENS = ["hero", "lock", "widgets", "night"]

DAY_TOP, DAY_BOTTOM = (255, 244, 230), (255, 205, 168)
NIGHT_TOP, NIGHT_BOTTOM = (28, 30, 66), (78, 62, 120)
INK = (86, 38, 26, 255)
INK_SOFT = (150, 82, 58, 255)
MOON_INK = (255, 255, 255, 255)
MOON_SOFT = (204, 206, 244, 255)

happy = Image.open(MASCOT / "red_panda_happy.png").convert("RGBA")
happy = happy.crop(happy.getbbox())
sleeping = Image.open(MASCOT / "red_panda_sleeping.png").convert("RGBA")
sleeping_wide = Image.open(MASCOT / "red_panda_sleeping_wide.png").convert("RGBA")
sleeping_center = Image.open(MASCOT / "red_panda_sleeping_wide_center.png").convert("RGBA")


# ---------------------------------------------------------------- helpers

def gradient(size, top, bottom):
    w, h = size
    t = np.linspace(0, 1, h)[:, None]
    t = t * t * (3 - 2 * t)  # smoothstep
    rows = (np.array(top)[None, :] * (1 - t) + np.array(bottom)[None, :] * t).astype(np.uint8)
    return Image.fromarray(np.repeat(rows[:, None, :], w, axis=1)).convert("RGBA")


def glow(size, center, radius, color, alpha):
    layer = Image.new("RGBA", size, color + (0,))
    m = Image.new("L", size, 0)
    cx, cy = center
    ImageDraw.Draw(m).ellipse((cx - radius, cy - radius, cx + radius, cy + radius), fill=alpha)
    layer.putalpha(m.filter(ImageFilter.GaussianBlur(radius * 0.45)))
    return layer


def scale_to(img, *, width=None, height=None):
    if width:
        return img.resize((int(width), int(img.height * width / img.width)), Image.LANCZOS)
    return img.resize((int(img.width * height / img.height), int(height)), Image.LANCZOS)


def drop_shadow(img, offset=(0, 18), blur=30, alpha=0.30, color=(80, 30, 10)):
    pad = blur * 3
    sh = Image.new("RGBA", (img.width + pad * 2, img.height + pad * 2), color + (0,))
    a = Image.new("L", sh.size, 0)
    a.paste(img.getchannel("A").point(lambda v: int(v * alpha)), (pad, pad))
    sh.putalpha(a.filter(ImageFilter.GaussianBlur(blur)))
    return sh, (offset[0] - pad, offset[1] - pad)


def paste_with_shadow(canvas, img, xy, **kw):
    sh, (dx, dy) = drop_shadow(img, **kw)
    canvas.alpha_composite(sh, (int(xy[0] + dx), int(xy[1] + dy)))
    canvas.alpha_composite(img, (int(xy[0]), int(xy[1])))


def card(name, width, radius_frac=0.06):
    """A real widget/control preview from assets/quick_capture as a rounded card."""
    src = Image.open(QC / f"{name}.png").convert("RGBA")
    img = scale_to(src, width=width)
    m = Image.new("L", (img.width * 4, img.height * 4), 0)
    r = int(img.width * radius_frac * 4)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, m.width - 1, m.height - 1), radius=r, fill=255)
    img.putalpha(m.resize(img.size, Image.LANCZOS))
    # thin light rim, as on a glass card
    rim = Image.new("RGBA", (img.width * 4, img.height * 4), (0, 0, 0, 0))
    ImageDraw.Draw(rim).rounded_rectangle((2, 2, rim.width - 3, rim.height - 3), radius=r,
                                          outline=(255, 255, 255, 120), width=6)
    img.alpha_composite(rim.resize(img.size, Image.LANCZOS))
    return img


def bamboo_leaves(canvas, rng, count, area, alpha=70):
    """A few soft bamboo leaves drifting in the background."""
    w, h = canvas.size
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for _ in range(count):
        x = rng.uniform(area[0], area[2])
        y = rng.uniform(area[1], area[3])
        L = rng.uniform(0.05, 0.09) * w
        ang = rng.uniform(0, math.pi)
        leaf = Image.new("RGBA", (int(L * 4), int(L * 4)), (0, 0, 0, 0))
        d = ImageDraw.Draw(leaf)
        c = (leaf.width / 2, leaf.height / 2)
        pts = []
        for i in range(41):
            t = i / 40
            px = (t - 0.5) * L * 2
            py = math.sin(math.pi * t) ** 0.8 * L * 0.22
            pts.append((c[0] + px, c[1] - py))
        for i in range(40, -1, -1):
            t = i / 40
            px = (t - 0.5) * L * 2
            py = math.sin(math.pi * t) ** 0.8 * L * 0.22
            pts.append((c[0] + px, c[1] + py))
        d.polygon(pts, fill=(126, 182, 120, alpha))
        d.line([(c[0] - L, c[1]), (c[0] + L, c[1])], fill=(90, 150, 90, alpha), width=max(2, int(L * 0.03)))
        leaf = leaf.rotate(math.degrees(ang), resample=Image.BICUBIC)
        layer.alpha_composite(leaf, (int(x - leaf.width / 2), int(y - leaf.height / 2)))
    canvas.alpha_composite(layer.filter(ImageFilter.GaussianBlur(1.5)))


def stars(canvas, rng, count, area):
    w, h = canvas.size
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    for _ in range(count):
        x, y = rng.uniform(area[0], area[2]), rng.uniform(area[1], area[3])
        r = rng.uniform(0.0015, 0.004) * w
        a = int(rng.uniform(120, 255))
        d.ellipse((x - r, y - r, x + r, y + r), fill=(255, 250, 225, a))
        if r > 0.003 * w:  # a few twinkles
            L = r * 4
            d.line([(x - L, y), (x + L, y)], fill=(255, 250, 225, a // 2), width=max(1, int(r / 2)))
            d.line([(x, y - L), (x, y + L)], fill=(255, 250, 225, a // 2), width=max(1, int(r / 2)))
    canvas.alpha_composite(layer.filter(ImageFilter.GaussianBlur(0.6)))
    canvas.alpha_composite(glow(canvas.size, (0, 0), 1, (255, 255, 255), 0))


def moon(canvas, center, r):
    w, h = canvas.size
    canvas.alpha_composite(glow(canvas.size, center, int(r * 2.4), (255, 240, 200), 90))
    m = Image.new("L", (w, h), 0)
    d = ImageDraw.Draw(m)
    cx, cy = center
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    d.ellipse((cx - r * 0.45, cy - r * 1.15, cx + r * 1.35, cy + r * 0.7), fill=0)
    body = Image.new("RGBA", (w, h), (255, 238, 190, 255))
    body.putalpha(m.filter(ImageFilter.GaussianBlur(1.2)))
    canvas.alpha_composite(body)


# ------------------------------------------------------------- text (Swift)

def render_texts(jobs):
    with tempfile.TemporaryDirectory() as tmp:
        spec = Path(tmp) / "jobs.json"
        spec.write_text(json.dumps(jobs, ensure_ascii=False))
        subprocess.run(["swift", str(ROOT / "tool/store_art/render_text.swift"), str(spec)], check=True)


# ---------------------------------------------------------------- screens

def layout(size):
    w, h = size
    ipad = w / h > 0.6
    return {
        "ipad": ipad,
        "margin": w * (0.12 if ipad else 0.07),
        "head_size": w * (0.064 if ipad else 0.092),
        "sub_size": w * (0.032 if ipad else 0.044),
        "text_top": h * 0.065,
    }


def place_text(canvas, head_png, sub_png, L):
    w, _ = canvas.size
    head = Image.open(head_png)
    sub = Image.open(sub_png)
    y = L["text_top"]
    canvas.alpha_composite(head, (int((w - head.width) / 2), int(y)))
    y += head.height + L["sub_size"] * 0.45
    canvas.alpha_composite(sub, (int((w - sub.width) / 2), int(y)))
    return y + sub.height


def screen_hero(size, L, rng):
    w, h = size
    c = gradient(size, DAY_TOP, DAY_BOTTOM)
    bamboo_leaves(c, rng, 9, (0, h * 0.25, w, h))
    c.alpha_composite(glow(size, (w // 2, int(h * 0.68)), int(w * (0.42 if L["ipad"] else 0.55)), (255, 255, 255), 200))
    return c, lambda c, text_bottom: _hero_panda(c, text_bottom, L)


def _hero_panda(c, text_bottom, L):
    w, h = c.size
    ph = (h - text_bottom) * 0.92
    p = scale_to(happy, height=ph)
    if p.width > w * 0.9:
        p = scale_to(happy, width=w * 0.9)
    paste_with_shadow(c, p, ((w - p.width) / 2, h - p.height - h * 0.025), blur=40, alpha=0.22)


def peeking_panda(width):
    """Head and raised paws of the happy panda, as if peeking over an edge."""
    top = happy.crop((0, 0, happy.width, int(happy.height * 0.44)))
    fade = Image.new("L", top.size, 255)
    d = ImageDraw.Draw(fade)
    for i in range(60):
        y = top.height - 60 + i
        d.line([(0, y), (top.width, y)], fill=int(255 * (1 - i / 60)))
    top.putalpha(ImageChops.multiply(top.getchannel("A"), fade))
    return scale_to(top, width=width)


def screen_lock(size, L, rng):
    w, h = size
    c = gradient(size, DAY_TOP, DAY_BOTTOM)
    bamboo_leaves(c, rng, 7, (0, h * 0.2, w, h))

    def body(c, text_bottom):
        names = ["lock_screen", "control_centre"] + ([] if L["ipad"] else ["action_button"])
        cw = w * (0.70 if L["ipad"] else 0.86)
        gap = h * 0.022
        panda = peeking_panda(w * (0.55 if L["ipad"] else 0.66))
        avail_top, avail_bottom = text_bottom + h * 0.035, h - panda.height * 0.80
        cards = [card(n, cw) for n in names]
        total = sum(k.height for k in cards) + gap * (len(cards) - 1)
        if total > avail_bottom - avail_top:  # shrink the cards to clear the panda
            cw *= (avail_bottom - avail_top - gap * (len(cards) - 1)) / (total - gap * (len(cards) - 1)) * 0.97
            cards = [card(n, cw) for n in names]
            total = sum(k.height for k in cards) + gap * (len(cards) - 1)
        y = avail_top + max(0, (avail_bottom - avail_top - total) / 2)
        for i, k in enumerate(cards):
            tilt = (-1.5, 1.2, -0.8)[i]
            k = k.rotate(tilt, resample=Image.BICUBIC, expand=True)
            paste_with_shadow(c, k, ((w - k.width) / 2, y))
            y += k.height - abs(math.sin(math.radians(tilt))) * cw + gap
        c.alpha_composite(panda, (int((w - panda.width) / 2), int(h - panda.height * 0.86)))
    return c, body


def screen_widgets(size, L, rng):
    w, h = size
    c = gradient(size, (240, 250, 236), (196, 232, 190))
    bamboo_leaves(c, rng, 10, (0, h * 0.2, w, h), alpha=90)

    def body(c, text_bottom):
        cw = w * (0.72 if L["ipad"] else 0.88)
        k = card("widgets", cw)
        y = text_bottom + h * 0.05
        paste_with_shadow(c, k, ((w - k.width) / 2, y), color=(30, 70, 30))
        top = y + k.height + h * 0.03
        c.alpha_composite(glow(size, (w // 2, int((top + h) / 2)), int(w * 0.4), (255, 255, 255), 170))
        p = scale_to(happy, height=(h - top) * 0.95)
        paste_with_shadow(c, p, ((w - p.width) / 2, h - p.height - h * 0.02), blur=40, alpha=0.2, color=(30, 70, 30))
        confetti(c, rng, (w * 0.1, top, w * 0.9, top + (h - top) * 0.5))
    return c, body


def confetti(c, rng, area):
    layer = Image.new("RGBA", c.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    colors = [(255, 179, 64), (240, 96, 60), (126, 182, 120), (255, 230, 120), (255, 140, 160)]
    for _ in range(26):
        x, y = rng.uniform(area[0], area[2]), rng.uniform(area[1], area[3])
        s = rng.uniform(0.006, 0.012) * c.width
        col = rng.choice(colors) + (230,)
        if rng.random() < 0.5:
            d.ellipse((x - s / 2, y - s / 2, x + s / 2, y + s / 2), fill=col)
        else:
            a = rng.uniform(0, math.pi)
            pts = [(x + s * math.cos(a + k * math.pi / 2) * (1 if k % 2 else 0.45),
                    y + s * math.sin(a + k * math.pi / 2) * (1 if k % 2 else 0.45)) for k in range(4)]
            d.polygon(pts, fill=col)
    c.alpha_composite(layer)


def screen_night(size, L, rng):
    w, h = size
    c = gradient(size, NIGHT_TOP, NIGHT_BOTTOM)
    stars(c, rng, 90 if L["ipad"] else 70, (0, 0, w, h * 0.75))
    moon(c, (int(w * 0.82), int(h * 0.36)), int(w * (0.05 if L["ipad"] else 0.07)))

    def body(c, text_bottom):
        sw = w * (0.80 if L["ipad"] else 1.04)
        s = scale_to(sleeping, width=sw)
        c.alpha_composite(glow(size, (w // 2, int(h - s.height * 0.55)), int(w * 0.45), (255, 200, 150), 60))
        c.alpha_composite(s, (int((w - s.width) / 2), h - s.height))
    return c, body


BUILDERS = {"hero": screen_hero, "lock": screen_lock, "widgets": screen_widgets, "night": screen_night}


# ------------------------------------------------------------------- icon

def icon_happy():
    size = (1024, 1024)
    c = gradient(size, (255, 246, 228), (255, 196, 150))
    c.alpha_composite(glow(size, (512, 560), 430, (255, 255, 255), 170))
    head = happy.crop((205, 0, 715, 455))  # head with ears, above the paws
    m = Image.new("L", head.size, 0)
    d = ImageDraw.Draw(m)
    d.ellipse((-30, -260, head.width + 30, head.height - 6), fill=255)
    d.polygon([(410, 335), (head.width, 300), (head.width, head.height), (410, head.height)], fill=0)
    d.polygon([(0, 385), (165, 385), (165, head.height), (0, head.height)], fill=0)
    head.putalpha(ImageChops.multiply(head.getchannel("A"), m.filter(ImageFilter.GaussianBlur(5))))
    head = scale_to(head, width=900)
    paste_with_shadow(c, head, ((1024 - head.width) / 2 + 6, 1024 - head.height - 40), blur=26, alpha=0.25)
    return c.convert("RGB")


def icon_sleeping():
    size = (1024, 1024)
    c = gradient(size, NIGHT_TOP, NIGHT_BOTTOM)
    rng = random.Random(3)
    stars(c, rng, 26, (0, 0, 1024, 520))
    s = scale_to(sleeping, width=1180)
    c.alpha_composite(s, (int((1024 - s.width) / 2) + 30, 1024 - s.height + 40))
    return c.convert("RGB")


# ---------------------------------------------------------------- banners

def banner(size):
    """Text-free sleeping-panda banner: App Store in-app event card (16:9) or,
    portrait, its event details page (9:16). Apple sets the event text itself."""
    w, h = size
    rng = random.Random(42)
    c = gradient(size, NIGHT_TOP, NIGHT_BOTTOM)
    if w > h:
        stars(c, rng, int(w / 26), (0, 0, w, h * 0.8))
        moon(c, (int(w * 0.2), int(h * 0.3)), int(h * 0.09))
        s = scale_to(sleeping_wide, width=w)
        c.alpha_composite(glow(size, (int(w * 0.67), int(h * 0.65)), int(h * 0.5), (255, 200, 150), 60))
    else:
        stars(c, rng, int(w / 9), (0, 0, w, h * 0.75))
        moon(c, (int(w * 0.78), int(h * 0.2)), int(w * 0.08))
        s = scale_to(sleeping, width=w * 1.04)
        c.alpha_composite(glow(size, (w // 2, int(h - s.height * 0.55)), int(w * 0.5), (255, 200, 150), 60))
    c.alpha_composite(s, (int((w - s.width) / 2), h - s.height))
    return c.convert("RGB")


def header(size):
    """Product page header (App Store Connect > version > Header): the panda in
    the centre, which stays in view however Apple crops it per device."""
    w, h = size
    rng = random.Random(7)
    c = gradient(size, NIGHT_TOP, NIGHT_BOTTOM)
    stars(c, rng, int(w / 30), (0, 0, w, h * 0.7))
    moon(c, (int(w * 0.16), int(h * 0.24)), int(h * 0.07))
    s = scale_to(sleeping_center, width=w + 20)
    c.alpha_composite(glow(size, (w // 2, int(h - s.height * 0.5)), int(h * 0.45), (255, 200, 150), 60))
    c.alpha_composite(s, (int((w - s.width) / 2), h - s.height))
    return c.convert("RGB")


def banners():
    (OUT / "banner").mkdir(parents=True, exist_ok=True)
    for size in [(1920, 1080), (3840, 2160), (1080, 1920)]:
        banner(size).save(OUT / f"banner/sleeping_{size[0]}x{size[1]}.png", optimize=True)
    for size in [(3840, 1646), (5244, 2950)]:
        header(size).save(OUT / f"banner/header_{size[0]}x{size[1]}.png", optimize=True)
    print("banners")


# ------------------------------------------------------------------- main

def main():
    work = Path(tempfile.mkdtemp())
    jobs, plan = [], []
    devices = {d: s for d, s in DEVICES.items()
               if d in os.environ.get("STORE_DEVICES", ",".join(DEVICES)).split(",")}
    for lang in LANGS:
        rtl = lang == "ar"
        for dev, size in devices.items():
            L = layout(size)
            night = False
            for n, screen in enumerate(SCREENS, 1):
                key = "lock_ipad" if screen == "lock" and L["ipad"] else screen
                head, sub = TEXT[key][lang]
                night = screen == "night"
                tw = size[0] - 2 * L["margin"]
                hp, sp = work / f"{lang}_{dev}_{n}_h.png", work / f"{lang}_{dev}_{n}_s.png"
                jobs.append(dict(text=head, out=str(hp), size=L["head_size"], weight="heavy",
                                 color=list(MOON_INK if night else INK), width=tw, rtl=rtl))
                jobs.append(dict(text=sub, out=str(sp), size=L["sub_size"], weight="semibold",
                                 color=list(MOON_SOFT if night else INK_SOFT), width=tw * 0.92, rtl=rtl))
                plan.append((lang, dev, size, n, screen, hp, sp))
    render_texts(jobs)

    for lang, dev, size, n, screen, hp, sp in plan:
        L = layout(size)
        rng = random.Random(n * 101 + len(dev))  # same backdrop in every language
        canvas, body = BUILDERS[screen](size, L, rng)
        text_bottom = place_text(canvas, hp, sp, L)
        body(canvas, text_bottom)
        out = OUT / lang / dev / f"{n:02d}_{screen}.png"
        out.parent.mkdir(parents=True, exist_ok=True)
        img = canvas.convert("RGB")
        assert img.size == size, (out, img.size)
        img.save(out, optimize=True)
    print(f"{len(plan)} screenshots")

    (OUT / "icon").mkdir(parents=True, exist_ok=True)
    icon_happy().save(OUT / "icon/app_icon_happy_1024.png")
    icon_sleeping().save(OUT / "icon/app_icon_sleeping_1024.png")
    print("icons")

    banners()


if __name__ == "__main__":
    main()

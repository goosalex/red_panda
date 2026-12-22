#!/usr/bin/env python3
"""Start frame for an image-to-video service: the mascot on plain blue.

Blue, not green: the panda's irises are yellow-green and the tail has a
yellow band, so a green key eats them. The artwork has no blue at all.

  python3 tool/panda_art/make_start_frame.py [out.png]
"""
import sys
from PIL import Image

SRC = 'marketing/mascot/red_panda_happy.png'
SIZE = 1536            # square, what the app's frame slot expects
KEY = (0, 0, 255)
HEIGHT = 0.60          # panda height / canvas: headroom for the hop, side room for paws and tail
FEET = 0.90            # feet line / canvas height

out = sys.argv[1] if len(sys.argv) > 1 else 'panda_start_blue.png'
art = Image.open(SRC).convert('RGBA')
art = art.crop(art.getbbox())
h = round(SIZE * HEIGHT)
w = round(art.width * h / art.height)
art = art.resize((w, h), Image.LANCZOS)
canvas = Image.new('RGBA', (SIZE, SIZE), KEY + (255,))
canvas.alpha_composite(art, ((SIZE - w) // 2, round(SIZE * FEET) - h))
canvas.convert('RGB').save(out)
print(out, canvas.size)

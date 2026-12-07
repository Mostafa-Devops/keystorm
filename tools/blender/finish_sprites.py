#!/usr/bin/env python3
"""Turns the Blender renders in art-src/renders/ into game sprites in art/blender/.

Run after build_sprites.py (needs Pillow, which Ubuntu ships as python3-pil):

    python3 tools/blender/finish_sprites.py

Every sprite keeps the same pixel density (PX_PER_UNIT game pixels per Blender
unit), stored at 2x for sharp phone screens; the game draws them at half size.
<name>_glow.png is a soft halo of the glowing parts, drawn behind and over the hull.
"""
import json
import os

from PIL import Image, ImageChops, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RENDERS = os.path.join(ROOT, "art-src", "renders")
OUT = os.path.join(ROOT, "art", "blender")
PX_PER_UNIT = 52  # game pixels per Blender unit (the ship's wingspan is about 100 px)
SCALE = 2  # stored resolution relative to the game's 720 px wide screen


def halo(glow, render_size):
    """Soft bloom of the emissive pass: colour from the glow, alpha from its brightness."""
    rgb = Image.new("RGB", glow.size)
    rgb.paste(glow, mask=glow.split()[3])
    k = render_size / 512
    wide = rgb.filter(ImageFilter.GaussianBlur(14 * k))
    tight = rgb.filter(ImageFilter.GaussianBlur(5 * k))
    soft = ImageChops.add(wide, tight)
    alpha = soft.convert("L").point(lambda v: min(255, int(v * 1.6)))
    out = soft.convert("RGBA")
    out.putalpha(alpha)
    return out


def explosion_sheet():
    """16 frames from build_scenery.py -> one 4x4 sheet, with a soft bloom on each frame."""
    folder = os.path.join(RENDERS, "explosion")
    frames = sorted(f for f in os.listdir(folder) if f.endswith(".png"))
    size = Image.open(os.path.join(folder, frames[0])).width
    cols = 4
    sheet = Image.new("RGB", (size * cols, size * ((len(frames) + cols - 1) // cols)))
    for i, name in enumerate(frames):
        im = Image.open(os.path.join(folder, name)).convert("RGB")
        im = ImageChops.add(im, im.filter(ImageFilter.GaussianBlur(size / 32)))
        sheet.paste(im, ((i % cols) * size, (i // cols) * size))
    sheet.save(os.path.join(OUT, "explosion.png"))
    print(f"  explosion        {len(frames)} frames, {sheet.width}x{sheet.height}")


def main():
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(RENDERS, "frames.json")) as f:
        frames = json.load(f)
    for name, ortho in frames.items():
        hull = Image.open(os.path.join(RENDERS, name + ".png")).convert("RGBA")
        glow = Image.open(os.path.join(RENDERS, name + "_glow.png")).convert("RGBA")
        size = round(ortho * PX_PER_UNIT * SCALE)
        hull.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, name + ".png"))
        halo(glow, hull.width).resize((size, size), Image.LANCZOS).save(os.path.join(OUT, name + "_glow.png"))
        print(f"  {name:16} {size}x{size}")
    # Scenery from build_scenery.py: backdrops and planets are used as rendered.
    for name in sorted(os.listdir(RENDERS)):
        if name.startswith(("bg_", "planet_")) and name.endswith(".png"):
            Image.open(os.path.join(RENDERS, name)).save(os.path.join(OUT, name))
            print(f"  {name[:-4]:16} copied")
    if os.path.isdir(os.path.join(RENDERS, "explosion")):
        explosion_sheet()


if __name__ == "__main__":
    main()

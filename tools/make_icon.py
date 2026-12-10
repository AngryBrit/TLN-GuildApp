"""Draws the guild's anchor icon and writes every copy of it.

    python tools/make_icon.py

Writes:
  TheLordNelson/Media/anchor.tga   64x64, for the minimap button and the AddOns list (the game reads TGA)
  docs/images/anchor-64.png        the same image, which the demo embeds
  docs/images/curseforge-logo.png  400x400 on dark blue, for the CurseForge project's logo

Needs Pillow (pip install pillow). The anchor is drawn large and scaled down, so its edges are smooth.
"""
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
TECH = (0x32, 0xA0, 0xB1, 255)   # tech blue, the guild theme's accent
DARK = (0x1D, 0x25, 0x2C, 255)   # dark blue, the guild theme's background
S = 1024                          # drawing size


def anchor(size=S, colour=TECH):
    """A transparent square with the anchor centred in it."""
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    u = size / 1024                      # 1 unit = 1px at full size
    cx = size / 2
    w = 88 * u                           # stroke width: thick, so it survives at 20px

    # ring at the top
    rr, ry = 88 * u, 160 * u
    d.ellipse([cx - rr, ry - rr, cx + rr, ry + rr], outline=colour, width=int(w * 0.8))
    # shank
    d.rounded_rectangle([cx - w / 2, ry + rr - 6 * u, cx + w / 2, 900 * u], radius=w / 2, fill=colour)
    # stock (crossbar)
    d.rounded_rectangle([cx - 220 * u, 320 * u, cx + 220 * u, 320 * u + w], radius=w / 2, fill=colour)
    # arms: the lower part of a circle
    ar, ay = 340 * u, 540 * u
    d.arc([cx - ar, ay - ar, cx + ar, ay + ar], start=12, end=168, fill=colour, width=int(w))
    # flukes: arrowheads at the ends of the arms, pointing up and out
    import math
    for side in (-1, 1):
        a = math.radians(12 if side == 1 else 168)
        ex, ey = cx + ar * math.cos(a) - side * w * 0.1, ay + ar * math.sin(a)
        tip = (ex + side * 70 * u, ey - 170 * u)
        d.polygon([(ex - 85 * u, ey + 50 * u), (ex + 85 * u, ey + 50 * u), tip], fill=colour)
    # crown: a point under the shank where the arms meet
    d.polygon([(cx - 85 * u, 850 * u), (cx + 85 * u, 850 * u), (cx, 960 * u)], fill=colour)
    return img


def main():
    big = anchor()
    small = big.resize((64, 64), Image.LANCZOS)

    media = ROOT / "TheLordNelson" / "Media"
    media.mkdir(exist_ok=True)
    small.save(media / "anchor.tga")     # uncompressed 32-bit, bottom-left origin: what the game expects

    images = ROOT / "docs" / "images"
    small.save(images / "anchor-64.png", optimize=True)

    logo = Image.new("RGBA", (S, S), DARK)
    inset = anchor(int(S * 0.74))
    logo.alpha_composite(inset, ((S - inset.width) // 2, (S - inset.height) // 2))
    logo.resize((400, 400), Image.LANCZOS).convert("RGB").save(images / "curseforge-logo.png", optimize=True)
    print("Wrote", media / "anchor.tga", images / "anchor-64.png", images / "curseforge-logo.png", sep="\n  ")


if __name__ == "__main__":
    main()

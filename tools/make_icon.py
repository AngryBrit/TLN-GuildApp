"""Copies the guild's icon to everywhere it's used, and draws the dropdown arrow.

    python tools/make_icon.py

The source is docs/images/anchor-64.png: the round anchor icon, 64x64, transparent outside the circle. To change
the icon, replace that file and run this. It writes:

  TheLordNelson/Media/anchor.tga   for the minimap button and the AddOns list (the game reads TGA)
  demo/index.html                  the minimap button's embedded copy
  TheLordNelson/Media/arrow.tga    the dropdowns' arrow: a white triangle the addon tints to the theme

The CurseForge logo (docs/images/curseforge-logo.png) is separate artwork and isn't touched.
Needs Pillow (pip install pillow).
"""
import base64
import io
import re
from pathlib import Path
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "docs" / "images" / "anchor-64.png"
TGA = ROOT / "TheLordNelson" / "Media" / "anchor.tga"
DEMO = ROOT / "demo" / "index.html"
ARROW = ROOT / "TheLordNelson" / "Media" / "arrow.tga"


def arrow():
    """A 16x16 white triangle pointing down, drawn large and scaled down for smooth edges."""
    big = Image.new("RGBA", (256, 256), (255, 255, 255, 0))
    ImageDraw.Draw(big).polygon([(24, 72), (232, 72), (128, 192)], fill=(255, 255, 255, 255))
    return big.resize((16, 16), Image.LANCZOS)


def main():
    icon = Image.open(SOURCE).convert("RGBA")
    if icon.size != (64, 64):
        # the game wants a power-of-two size; 64 is plenty for a 20px button
        icon = icon.resize((64, 64), Image.LANCZOS)

    TGA.parent.mkdir(exist_ok=True)
    icon.save(TGA)  # uncompressed 32-bit, bottom-left origin: what the game expects

    png = io.BytesIO()
    icon.save(png, "PNG", optimize=True)
    uri = "data:image/png;base64," + base64.b64encode(png.getvalue()).decode()
    html = DEMO.read_bytes().decode("utf-8")
    html, n = re.subn(r'(<div id="mmBtn"[^>]*><img src=")data:image/png;base64,[^"]*(")',
                      lambda m: m.group(1) + uri + m.group(2), html)
    if n != 1:
        raise SystemExit("Couldn't find the minimap button's image in demo/index.html.")
    DEMO.write_bytes(html.encode("utf-8"))  # bytes in, bytes out, so line endings are kept
    arrow().save(ARROW)
    print("Wrote", TGA, "and the demo's minimap button, from", SOURCE, sep="\n  ")
    print("Wrote", ARROW)


if __name__ == "__main__":
    main()

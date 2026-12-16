"""
preview_art.py - development helper for NIGHT VAULT (not part of the game).

Reads the pixel-art tables straight out of src/sprites.asm and src/font.asm,
checks that every row has the right width, and writes preview PNGs to
docs/art/ so the art can be reviewed without building the game.

usage:  python tools/preview_art.py
"""
import os
import re
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def strings_after(label, text):
    """Return every "..." literal on BYTE lines after `label`, until a line
    that is not a BYTE line."""
    out = []
    started = False
    for line in text.splitlines():
        s = line.strip()
        if s.startswith(label):
            started = True
            continue
        if not started:
            continue
        if s.startswith(";") or s == "":
            continue
        if not s.startswith("BYTE"):
            break
        code = s.split(";")[0] if s.count('"') % 2 == 0 else s
        out.extend(re.findall(r'"([^"]*)"', code))
    return out


def main():
    ok = True
    spr_src = open(os.path.join(ROOT, "src", "sprites.asm"), encoding="utf-8").read()
    pal = {}
    for ch, col in re.findall(r"<'(.)',,0([0-9A-Fa-f]{8})h>", spr_src):
        pal[ch] = tuple(int(col[i:i + 2], 16) for i in (2, 4, 6, 0))  # r g b a
    rows = strings_after("spriteData LABEL BYTE", spr_src)
    for i, r in enumerate(rows):
        if len(r) != 16:
            print(f"sprite {i // 16} row {i % 16}: length {len(r)} -> '{r}'")
            ok = False
        for c in r:
            if c != "." and c not in pal:
                print(f"sprite {i // 16} row {i % 16}: unknown palette char '{c}'")
                ok = False
    n = len(rows) // 16
    print(f"sprites: {n} ({len(rows)} rows)")
    scale = 6
    img = Image.new("RGBA", (8 * 18 * scale, ((n + 7) // 8) * 18 * scale), (20, 24, 40, 255))
    for s in range(n):
        ox, oy = (s % 8) * 18 * scale, (s // 8) * 18 * scale
        for y in range(16):
            r = rows[s * 16 + y].ljust(16, ".")
            for x in range(16):
                c = r[x]
                if c == ".":
                    continue
                col = pal.get(c, (255, 0, 255, 255))
                for dy in range(scale):
                    for dx in range(scale):
                        img.putpixel((ox + x * scale + dx, oy + y * scale + dy), col)
    os.makedirs(os.path.join(ROOT, "docs", "art"), exist_ok=True)
    img.save(os.path.join(ROOT, "docs", "art", "sprites_preview.png"))

    font_src = open(os.path.join(ROOT, "src", "font.asm"), encoding="utf-8").read()
    frows = strings_after("fontData LABEL BYTE", font_src)
    for i, r in enumerate(frows):
        if len(r) != 5:
            print(f"glyph {i // 7} row {i % 7}: length {len(r)}")
            ok = False
    g = len(frows) // 7
    print(f"glyphs: {g}")
    scale = 4
    fimg = Image.new("RGB", (17 * 7 * scale, ((g + 16) // 17) * 10 * scale), (10, 15, 34))
    for k in range(g):
        ox, oy = (k % 17) * 7 * scale, (k // 17) * 10 * scale
        for y in range(7):
            for x in range(5):
                if frows[k * 7 + y][x] == "#":
                    for dy in range(scale):
                        for dx in range(scale):
                            fimg.putpixel((ox + x * scale + dx, oy + y * scale + dy), (230, 236, 255))
    fimg.save(os.path.join(ROOT, "docs", "art", "font_preview.png"))
    print("OK" if ok else "ERRORS FOUND")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())

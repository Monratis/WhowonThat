"""Draws the snapshots written by tools/demo_frames.lua into an animated gif.

Usage: python tools/render_gif.py demo.jsonl demo.gif [scale] [step]
Approximation of the game: text uses Segoe UI, item art files are flat placeholders, ADD blending is emulated.
"""
import json
import math
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont

FONT = "C:/Windows/Fonts/segoeui.ttf"
FONT_BOLD = "C:/Windows/Fonts/segoeuib.ttf"
BG = (24, 24, 28)
_fonts = {}


def font(size, bold):
    key = (round(size * SCALE), bold)
    if key not in _fonts:
        _fonts[key] = ImageFont.truetype(FONT_BOLD if bold else FONT, max(6, key[0]))
    return _fonts[key]


def col(c, a=1.0, v=None):
    r, g, b = c[0], c[1], c[2]
    if v:
        r, g, b = r * v[0], g * v[1], b * v[2]
        a *= v[3]
    return r, g, b, a * (c[3] if len(c) > 3 else 1)


def clamp8(x):
    return max(0, min(255, int(x * 255)))


def tex_layer(item, w, h):
    """RGBA picture of a texture item, w x h pixels."""
    a = item["a"]
    vc = item.get("vcolor")
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    if item.get("grad"):
        o, c1, c2 = item["grad"]
        for i in range(w if o == "HORIZONTAL" else h):
            k = i / max(1, (w if o == "HORIZONTAL" else h) - 1)
            if o != "HORIZONTAL":
                k = 1 - k  # vertical: the first color is the bottom
            c = [c1[j] + (c2[j] - c1[j]) * k for j in range(4)]
            r, g, b, al = col(c, a, vc)
            rgba = (clamp8(r), clamp8(g), clamp8(b), clamp8(al))
            if o == "HORIZONTAL":
                for y in range(h):
                    px[i, y] = rgba
            else:
                for x in range(w):
                    px[x, i] = rgba
    elif item.get("color"):
        r, g, b, al = col(item["color"], a, vc)
        img.paste((clamp8(r), clamp8(g), clamp8(b), clamp8(al)), (0, 0, w, h))
    elif item.get("file"):
        f = item["file"].lower()
        r, g, b, al = col(vc or (1, 1, 1, 1), a)
        if item.get("blend") == "ADD" or "glow" in f or "spark" in f or "ray" in f or "flare" in f:
            cx, cy = w / 2, h / 2
            for y in range(h):
                for x in range(w):
                    d = min(1, math.hypot((x - cx) / max(1, cx), (y - cy) / max(1, cy)))
                    k = (1 - d) ** 2
                    px[x, y] = (clamp8(r), clamp8(g), clamp8(b), clamp8(al * k))
        else:
            seed = sum(map(ord, f)) % 255
            tint = (60 + seed % 90, 60 + (seed * 7) % 90, 70 + (seed * 13) % 90)
            d = ImageDraw.Draw(img)
            d.rectangle((0, 0, w - 1, h - 1), fill=tint + (clamp8(al),))
            d.rectangle((1, 1, w - 2, h - 2), outline=(20, 20, 20, clamp8(al)))
    return img


def parse_runs(text, default):
    runs, color, i = [], default, 0
    while i < len(text):
        if text.startswith("|c", i) and len(text) >= i + 10:
            h = text[i + 2:i + 10]
            color = (int(h[2:4], 16) / 255, int(h[4:6], 16) / 255, int(h[6:8], 16) / 255, int(h[0:2], 16) / 255)
            i += 10
        elif text.startswith("|r", i):
            color = default
            i += 2
        elif text.startswith("|T", i):
            j = text.find("|t", i)
            runs.append(("  ", color))
            i = (j + 2) if j > 0 else len(text)
        elif text.startswith("|H", i):
            j = text.find("|h", i + 2)
            i = (j + 2) if j > 0 else len(text)
        elif text.startswith("|h", i):
            i += 2
        else:
            j = i + 1
            while j < len(text) and text[j] != "|":
                j += 1
            runs.append((text[i:j], color))
            i = j
    return runs


def draw_text(img, item, ox, oy):
    x, y, w, h = item["x"], item["y"], item["w"], item["h"]
    default = item["color"]
    f = font(item["size"], "OUTLINE" in item["flags"] or item["size"] >= 13)
    runs = parse_runs(item["text"], default)
    total = sum(f.getlength(t) for t, _ in runs)
    px = (x - ox) * SCALE
    if item["justify"] == "RIGHT":
        px += w * SCALE - total
    elif item["justify"] == "CENTER":
        px += (w * SCALE - total) / 2
    py = (y - oy) * SCALE + (h * SCALE - item["size"] * SCALE * 1.2) / 2
    layer = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    outline = "OUTLINE" in item["flags"]
    for t, c in runs:
        r, g, b, a = col(c, item["a"])
        fill = (clamp8(r), clamp8(g), clamp8(b), clamp8(a))
        if outline:
            d.text((px, py), t, font=f, fill=fill, stroke_width=max(1, SCALE // 2), stroke_fill=(0, 0, 0, clamp8(a)))
        else:
            d.text((px + 1, py + 1), t, font=f, fill=(0, 0, 0, clamp8(a * 0.7)))
            d.text((px, py), t, font=f, fill=fill)
        px += f.getlength(t)
    return layer


def composite(base, layer, blend, pos):
    if blend == "ADD":
        crop = base.crop((pos[0], pos[1], pos[0] + layer.width, pos[1] + layer.height)).convert("RGB")
        add = Image.new("RGB", layer.size, (0, 0, 0))
        add.paste(layer.convert("RGB"), mask=layer.split()[3])
        base.paste(ImageChops.add(crop, add), pos)
    else:
        base.alpha_composite(layer, pos)


def render(snap, pad):
    bx, by, bw, bh = snap["box"]
    W, H = int((bw + 2 * pad) * SCALE), int((bh + 2 * pad) * SCALE)
    ox, oy = bx - pad, by - pad
    base = Image.new("RGBA", (max(1, W), max(1, H)), BG + (255,))
    for item in snap["items"]:
        clip = item.get("clip")
        if item["kind"] == "tex":
            w, h = int(item["w"] * SCALE), int(item["h"] * SCALE)
            if w < 1 or h < 1:
                continue
            layer = tex_layer(item, w, h)
            pos = [int((item["x"] - ox) * SCALE), int((item["y"] - oy) * SCALE)]
        else:
            full = draw_text(base, item, ox, oy)
            layer, pos = full, [0, 0]
        if clip:
            cl, ct = int((clip[0] - ox) * SCALE), int((clip[1] - oy) * SCALE)
            cr, cb = int((clip[0] + clip[2] - ox) * SCALE), int((clip[1] + clip[3] - oy) * SCALE)
            mask = Image.new("L", layer.size, 0)
            ImageDraw.Draw(mask).rectangle((cl - pos[0], ct - pos[1], cr - pos[0] - 1, cb - pos[1] - 1), fill=255)
            layer.putalpha(ImageChops.multiply(layer.split()[3], mask))
        if pos[0] >= W or pos[1] >= H or pos[0] + layer.width <= 0 or pos[1] + layer.height <= 0:
            continue
        # keep the paste inside the picture
        if pos[0] < 0 or pos[1] < 0:
            layer = layer.crop((-min(0, pos[0]), -min(0, pos[1]), layer.width, layer.height))
            pos = [max(0, pos[0]), max(0, pos[1])]
        if pos[0] + layer.width > W or pos[1] + layer.height > H:
            layer = layer.crop((0, 0, W - pos[0], H - pos[1]))
        if layer.width > 0 and layer.height > 0:
            composite(base, layer, item.get("blend"), tuple(pos))
    return base.convert("RGB")


def main():
    global SCALE
    src, dst = sys.argv[1], sys.argv[2]
    SCALE = float(sys.argv[3]) if len(sys.argv) > 3 else 1.5
    step = int(sys.argv[4]) if len(sys.argv) > 4 else 1
    snaps = [json.loads(line) for line in open(src, encoding="utf-8")]
    snaps = [s for s in snaps if s["items"]]
    # one fixed canvas: the biggest the window gets
    box = max((s["box"] for s in snaps), key=lambda b: b[2] * b[3])
    for s in snaps:
        s["box"] = [box[0], box[1], box[2], box[3]]
    frames = [render(s, 8) for i, s in enumerate(snaps) if i % step == 0]
    frames[0].save(dst, save_all=True, append_images=frames[1:], duration=int(40 * step), loop=0, optimize=False)
    # a few stills to look at
    for name, idx in (("a", 0.12), ("b", 0.35), ("c", 0.55), ("d", 0.9)):
        frames[min(len(frames) - 1, int(len(frames) * idx))].save(dst.rsplit(".", 1)[0] + "_" + name + ".png")
    print(f"{len(frames)} frames -> {dst}")


if __name__ == "__main__":
    main()

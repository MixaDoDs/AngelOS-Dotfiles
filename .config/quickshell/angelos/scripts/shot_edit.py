#!/usr/bin/env python3
"""One step of the screenshot editor (services/ShotEdit, modules/capture/ShotPreview): a picture
in, the picture with one change out. Every step is a file of its own, so Ctrl+Z is the one before.

  shot_edit.py <in> <out> rotate cw|ccw
  shot_edit.py <in> <out> crop X,Y,W,H        (pixels of <in>)
  shot_edit.py <in> <out> hide X,Y,W,H        big pixels over it: a name, a number, a face
  shot_edit.py <in> <out> flip h|v
  shot_edit.py <in> <out> copy -               the same picture, as a PNG of the editor's own
  shot_edit.py <in> <out> frame JSON          the picture dressed for sharing (Beautify): a
               background, room around it, round corners, a shadow, a social ratio (frame_spec)
  shot_edit.py recent <dir>...                the newest pictures in them (and below), newest first
  shot_edit.py --selftest

Prints {"w": W, "h": H} of <out>, or {"error": "..."} with exit 1.
"""
import json
import math
import os
import sys


def box(arg, im):
    x, y, w, h = (int(round(float(v))) for v in arg.split(","))
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(im.width, x + w), min(im.height, y + h)
    if x1 - x0 < 2 or y1 - y0 < 2:
        raise ValueError("the box is outside the picture")
    return x0, y0, x1, y1


def hexrgb(c, a=255):
    c = str(c or "#000000").lstrip("#")
    if len(c) == 8:     # Qt's #AARRGGBB
        a, c = int(c[:2], 16), c[2:]
    return (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16), a)


# 4x4 Bayer: the pixel style's two-colour background, a gradient made of dots
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]


def frame_spec(arg):
    """The frame's settings, everything optional:
    style  "pixel" (stepped corners, a hard shadow, a dotted gradient, big pixels) | "smooth"
    bg     {"kind": "gradient" | "solid" | "dither" | "wall" | "none", "a", "b": "#rrggbb",
            "angle": degrees, "wall": a picture's path}
    pad    room around the picture, a part of its longer side (0..0.3)
    round  corners, 0..4
    shadow {"on": bool, "dir": degrees the shadow falls to (90 = down), "dist": 0..1}
    edge   "#rrggbb" or "": the pixel style's outline round the picture
    ratio  "auto" | "16:9" | "1:1" | "9:16" | "4:5" | "4:3"
    preview the longest side of a quick preview (0: the real size)"""
    spec = json.loads(arg) if arg and arg != "-" else {}
    spec.setdefault("style", "smooth")
    spec.setdefault("bg", {"kind": "gradient", "a": "#ff7e5f", "b": "#feb47b", "angle": 135})
    spec.setdefault("pad", 0.08)
    spec.setdefault("round", 2)
    spec.setdefault("shadow", {"on": True, "dir": 90, "dist": 0.5})
    spec.setdefault("edge", "")
    spec.setdefault("ratio", "auto")
    spec.setdefault("preview", 0)
    return spec


def background(size, bg, pixel, block):
    from PIL import Image, ImageFilter, ImageOps
    import numpy as np
    W, H = size
    kind = bg.get("kind", "solid")
    if kind == "none":
        return Image.new("RGBA", size, (0, 0, 0, 0))
    if kind == "solid":
        return Image.new("RGBA", size, hexrgb(bg.get("a")))
    if kind == "wall":
        try:
            wall = Image.open(bg.get("wall", "")).convert("RGBA")
        except (OSError, ValueError):
            return Image.new("RGBA", size, hexrgb(bg.get("a", "#202020")))
        if pixel:   # big pixels, a little darker, so the picture stands out
            small = ImageOps.fit(wall, (max(1, W // block), max(1, H // block)), Image.Resampling.BOX)
            out = small.resize(size, Image.Resampling.NEAREST)
        else:
            out = ImageOps.fit(wall, size, Image.Resampling.LANCZOS).filter(ImageFilter.GaussianBlur(max(W, H) / 60))
        dark = Image.new("RGBA", size, (0, 0, 0, 70))
        return Image.alpha_composite(out, dark)
    a, b = np.array(hexrgb(bg.get("a")), float), np.array(hexrgb(bg.get("b", bg.get("a"))), float)
    ang = math.radians(float(bg.get("angle", 135)))
    # a dither works on blocks: the gradient is worked out on the small grid and blown up
    gw, gh = (max(1, W // block), max(1, H // block)) if kind == "dither" else (W, H)
    ys, xs = np.mgrid[0:gh, 0:gw].astype(float)
    t = xs * math.cos(ang) + ys * math.sin(ang)
    t = (t - t.min()) / max(1e-6, t.max() - t.min())
    if kind == "dither":
        thr = (np.array(BAYER, float)[(ys.astype(int) % 4), (xs.astype(int) % 4)] + 0.5) / 16
        pick = (t > thr)[..., None]
        px = np.where(pick, b, a).astype(np.uint8)
        return Image.fromarray(px, "RGBA").resize(size, Image.Resampling.NEAREST)
    px = (a + (b - a) * t[..., None]).astype(np.uint8)
    return Image.fromarray(px, "RGBA")


def corner_mask(size, r, pixel, block):
    """The picture's shape: a rounded box; the pixel style's corners are stairs of whole blocks."""
    from PIL import Image, ImageDraw
    w, h = size
    if r <= 0:
        return Image.new("L", size, 255)
    if pixel:
        sw, sh = max(1, -(-w // block)), max(1, -(-h // block))
        m = Image.new("L", (sw, sh), 0)
        ImageDraw.Draw(m).rounded_rectangle((0, 0, sw - 1, sh - 1), max(1, round(r / block)), fill=255)
        return m.resize((sw * block, sh * block), Image.Resampling.NEAREST).crop((0, 0, w, h))
    k = 3   # drawn larger and brought down: smooth edges
    m = Image.new("L", (w * k, h * k), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w * k - 1, h * k - 1), r * k, fill=255)
    return m.resize(size, Image.Resampling.LANCZOS)


def frame(im, spec):
    from PIL import Image, ImageFilter
    pixel = spec["style"] == "pixel"
    prev = int(spec.get("preview") or 0)
    if prev and max(im.size) > prev:
        k = prev / max(im.size)
        im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.Resampling.LANCZOS)
    im = im.convert("RGBA")
    w, h = im.size
    s = max(w, h)
    block = max(2, round(s / 240))   # the pixel style's pixel
    q = (lambda v: int(round(v / block)) * block) if pixel else (lambda v: int(round(v)))
    pad = q(s * min(0.3, max(0.0, float(spec["pad"]))))
    W, H = w + pad * 2, h + pad * 2
    ratio = str(spec.get("ratio") or "auto")
    if ratio != "auto" and ":" in ratio:
        rw, rh = (float(v) for v in ratio.split(":"))
        if W / H < rw / rh:
            W = int(round(H * rw / rh))
        else:
            H = int(round(W * rh / rw))
    x0, y0 = (W - w) // 2, (H - h) // 2
    canvas = background((W, H), spec["bg"], pixel, block)
    r = q(s * [0, 0.01, 0.02, 0.035, 0.055][max(0, min(4, int(spec["round"])))])
    mask = corner_mask((w, h), r, pixel, block)

    sh = spec.get("shadow") or {}
    if sh.get("on"):
        dist = max(0.0, min(1.0, float(sh.get("dist", 0.5))))
        ang = math.radians(float(sh.get("dir", 90)))
        off = s * (0.004 + 0.03 * dist)
        dx, dy = q(off * math.cos(ang)), q(off * math.sin(ang))
        layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        if pixel:   # a hard shadow, the picture's own shape a few blocks off
            shade = Image.new("RGBA", (w, h), (0, 0, 0, 120))
            layer.paste(shade, (x0 + dx, y0 + dy), mask)
        else:
            blur = s * (0.01 + 0.025 * dist)
            shade = Image.new("RGBA", (w, h), (0, 0, 0, 150))
            layer.paste(shade, (x0 + dx, y0 + dy), mask)
            layer = layer.filter(ImageFilter.GaussianBlur(blur))
        canvas = Image.alpha_composite(canvas, layer)

    if pixel and spec.get("edge"):
        e = block
        rim = Image.new("RGBA", (w + e * 2, h + e * 2), hexrgb(spec["edge"]))
        from PIL import ImageChops
        rmask = corner_mask((w + e * 2, h + e * 2), r + e if r else 0, True, block)
        inner = Image.new("L", rmask.size, 0)
        inner.paste(mask, (e, e))
        canvas.paste(rim, (x0 - e, y0 - e), ImageChops.subtract(rmask, inner))
    canvas.paste(im, (x0, y0), Image.composite(im.getchannel("A"), Image.new("L", im.size, 0), mask))
    return canvas


def step(im, op, arg):
    from PIL import Image
    if op == "rotate":
        return im.transpose(Image.Transpose.ROTATE_270 if arg == "cw" else Image.Transpose.ROTATE_90)
    if op == "copy":   # the shot as the editor's own first picture (the shot itself may be saved over)
        return im
    if op == "frame":
        return frame(im, frame_spec(arg))
    if op == "flip":
        return im.transpose(Image.Transpose.FLIP_LEFT_RIGHT if arg == "h" else Image.Transpose.FLIP_TOP_BOTTOM)
    if op == "crop":
        return im.crop(box(arg, im))
    if op == "hide":
        x0, y0, x1, y1 = box(arg, im)
        part = im.crop((x0, y0, x1, y1))
        # blocks big enough that nothing under them can be read back (a blur can be undone)
        n = max(8, min(part.width, part.height) // 6)
        small = part.resize((max(1, part.width // n), max(1, part.height // n)), Image.Resampling.BOX)
        im = im.copy()
        im.paste(small.resize(part.size, Image.Resampling.NEAREST), (x0, y0))
        return im
    raise ValueError("unknown step: " + op)


def run(src, out, op, arg):
    from PIL import Image
    im = Image.open(src)
    im.load()
    im = step(im.convert("RGBA") if im.mode in ("RGBA", "LA", "P") else im.convert("RGB"), op, arg)
    tmp = out + ".part"
    im.save(tmp, "PNG", compress_level=1)
    os.replace(tmp, out)
    return {"w": im.width, "h": im.height}


def recent(dirs, n=24):
    found = []
    for d in dirs:
        for root, subs, files in os.walk(os.path.expanduser(d)):
            subs[:] = [s for s in subs if not s.startswith(".")]
            for f in files:
                if f.lower().endswith((".png", ".jpg", ".jpeg", ".webp")) and not f.endswith(".part"):
                    p = os.path.join(root, f)
                    try:
                        found.append((os.path.getmtime(p), p))
                    except OSError:
                        pass
    return [p for _, p in sorted(found, reverse=True)[:n]]


def selftest():
    from PIL import Image
    im = Image.new("RGB", (40, 20), "white")
    for x in range(40):
        im.putpixel((x, 0), (x * 6, 0, 0))
    r = step(im, "rotate", "cw")
    assert r.size == (20, 40) and r.getpixel((19, 0)) == (0, 0, 0), r.size
    assert step(im, "rotate", "ccw").getpixel((0, 39)) == (0, 0, 0)
    assert step(im, "crop", "5,0,10,10").size == (10, 10)
    assert step(im, "flip", "h").getpixel((0, 0)) == im.getpixel((39, 0))
    assert step(im, "crop", "-5,-5,100,100").size == (40, 20)
    h = step(im, "hide", "0,0,40,20")
    assert h.getpixel((0, 0)) == h.getpixel((7, 0)) and h.size == im.size
    f = step(im, "frame", json.dumps({"pad": 0.1, "ratio": "1:1"}))
    assert f.width == f.height and f.width >= 48, f.size
    p = step(im, "frame", json.dumps({"style": "pixel", "bg": {"kind": "dither", "a": "#000000", "b": "#ffffff"}, "edge": "#ffffff", "pad": 0.2}))
    assert p.mode == "RGBA" and p.width > 40
    n = step(im, "frame", json.dumps({"bg": {"kind": "none"}, "shadow": {"on": False}, "pad": 0, "round": 0}))
    assert n.size == im.size and n.getpixel((0, 0))[:3] == im.getpixel((0, 0))
    try:
        step(im, "crop", "100,100,5,5")
        raise AssertionError("a box outside should fail")
    except ValueError:
        pass
    print("shot_edit: ok")


def main(argv):
    if argv[:1] == ["--selftest"]:
        selftest()
        return 0
    if argv[:1] == ["recent"]:
        print(json.dumps(recent(argv[1:])))
        return 0
    if len(argv) != 4:
        print(__doc__)
        return 2
    try:
        print(json.dumps(run(*argv)))
        return 0
    except (OSError, ValueError) as e:
        print(json.dumps({"error": str(e)}))
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

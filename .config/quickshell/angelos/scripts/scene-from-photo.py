#!/usr/bin/env python3
"""A layered scene (widgets/SceneWall, scene.json angelos.layered-scene.v1) made from any picture by
neural networks (services/SceneMaker, Settings → Wallpaper → «Depth from the picture»), for
wallpapers that come without a hand-made pack:

  depth     the subject cut out (IS-Net) over the picture: widgets and windows can stand behind it
  parallax  the subject and the background with its hole filled in: the two drift apart
  spatial   the picture in six slices by its depth map (Depth Anything V2), each slice with all
            that is nearer, the nearer the more it drifts: a 3D look that never tears a hole

The networks run once per picture, on the GPU when there is CUDA (NVIDIA), else on the CPU.
They live apart from the system: ~/.local/share/angelos/scene-ml (a venv made with uv or venv,
the models), set up by `setup` on the first use.

  scene-from-photo.py status                          {"installed", "device"}
  scene-from-photo.py setup                           "s <step>" / "p <0..1>" lines, then {"ok"}
  scene-from-photo.py make <picture> <out> <W> <H> <mode>
                                                      the pack in <out> for a W×H screen, then {"dir"}
"""
import hashlib
import json
import os
import shutil
import subprocess
import sys
import urllib.request

HOME = os.path.join(os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share"), "angelos", "scene-ml")
VENV = os.path.join(HOME, "venv")
PY = os.path.join(VENV, "bin", "python")
MODELS = os.path.join(HOME, "models")
MARGIN = 8          # SceneWall's margin: art drawn past the screen's edges for the drift
NET = {
    "isnet": ("https://github.com/danielgatis/rembg/releases/download/v0.0.0/isnet-general-use.onnx", "isnet-general-use.onnx"),
    "depth": ("https://huggingface.co/onnx-community/depth-anything-v2-small/resolve/main/onnx/model.onnx", "depth-anything-v2-small.onnx"),
}


def say(line):
    print(line, flush=True)


def has_nvidia():
    return shutil.which("nvidia-smi") is not None and subprocess.run(["nvidia-smi", "-L"], capture_output=True).returncode == 0


def status():
    ok = os.path.exists(PY) and all(os.path.exists(os.path.join(MODELS, f)) for _, f in NET.values())
    dev = "cpu"
    if ok:
        r = subprocess.run([PY, "-c", "import onnxruntime as o; print('cuda' if 'CUDAExecutionProvider' in o.get_available_providers() else 'cpu')"], capture_output=True, text=True)
        dev = r.stdout.strip() or "cpu"
    return {"installed": ok, "device": dev, "nvidia": has_nvidia()}


def download(url, dest, part_from, part_to):
    tmp = dest + ".part"
    req = urllib.request.Request(url, headers={"User-Agent": "angelOS-scene-maker/1"})
    with urllib.request.urlopen(req, timeout=60) as r, open(tmp, "wb") as f:
        total = int(r.headers.get("Content-Length") or 0)
        done = 0
        while True:
            chunk = r.read(1 << 20)
            if not chunk:
                break
            f.write(chunk)
            done += len(chunk)
            if total:
                say(f"p {part_from + (part_to - part_from) * done / total:.3f}")
    os.replace(tmp, dest)


def setup():
    os.makedirs(MODELS, exist_ok=True)
    gpu = has_nvidia()
    uv = shutil.which("uv")
    if not os.path.exists(PY):
        say("s venv")
        if uv:
            subprocess.run([uv, "venv", "--python", "3.12", VENV], check=True, stdout=subprocess.DEVNULL)
        else:
            subprocess.run([sys.executable, "-m", "venv", VENV], check=True)
    say("s packages")
    say("p 0.05")
    base = ["numpy", "pillow", "opencv-python-headless"]
    rt = ["onnxruntime-gpu[cuda,cudnn]"] if gpu else ["onnxruntime"]

    def pip(pkgs):
        if uv:
            return subprocess.run([uv, "pip", "install", "--python", PY, "-q"] + pkgs).returncode == 0
        return subprocess.run([PY, "-m", "pip", "install", "-q"] + pkgs).returncode == 0
    if not pip(base + rt):
        if not gpu or not pip(base + ["onnxruntime"]):   # CUDA did not come: the CPU one
            raise RuntimeError("pip install failed")
    say("p 0.4")
    for i, (key, (url, name)) in enumerate(NET.items()):
        dest = os.path.join(MODELS, name)
        if not os.path.exists(dest):
            say("s model " + key)
            download(url, dest, 0.4 + 0.3 * i, 0.7 + 0.3 * i)
    say("p 1")
    return {"ok": True, **status()}


# ---------------------------------------------------------------- the networks (in the venv)
def session(name):
    import onnxruntime as ort
    try:   # the CUDA and cuDNN that pip brought: on the loader's path only this way
        ort.preload_dlls()
    except Exception:   # noqa: BLE001 — an older onnxruntime, or no CUDA: the CPU then
        pass
    prov = [p for p in ("CUDAExecutionProvider", "CPUExecutionProvider") if p in ort.get_available_providers()]
    return ort.InferenceSession(os.path.join(MODELS, name), providers=prov)


def cut_mask(img):
    """The subject's alpha (0..255), IS-Net as rembg feeds it."""
    import numpy as np
    from PIL import Image
    s = session(NET["isnet"][1])
    im = np.asarray(img.convert("RGB").resize((1024, 1024), Image.Resampling.LANCZOS), dtype=np.float32)
    im = im / max(float(im.max()), 1e-6)
    x = ((im - 0.5) / 1.0).transpose(2, 0, 1)[None].astype(np.float32)
    out = s.run(None, {s.get_inputs()[0].name: x})[0][:, 0]
    out = (out - out.min()) / max(float(out.max() - out.min()), 1e-6)
    return Image.fromarray((out[0] * 255).astype(np.uint8)).resize(img.size, Image.Resampling.LANCZOS)


def depth_map(img):
    """Nearness 0..1 (1 near), Depth Anything V2 small, at the picture's size."""
    import numpy as np
    from PIL import Image
    s = session(NET["depth"][1])
    im = np.asarray(img.convert("RGB").resize((518, 518), Image.Resampling.BICUBIC), dtype=np.float32) / 255
    x = ((im - [0.485, 0.456, 0.406]) / [0.229, 0.224, 0.225]).transpose(2, 0, 1)[None].astype(np.float32)
    out = s.run(None, {s.get_inputs()[0].name: x})[0].reshape(518, 518)
    out = (out - out.min()) / max(float(out.max() - out.min()), 1e-6)
    return np.asarray(Image.fromarray((out * 255).astype(np.uint8)).resize(img.size, Image.Resampling.BICUBIC), dtype=np.float32) / 255


def clean_alpha(alpha):
    """IS-Net leaves a faint haze over half the picture (alpha 1..30): to the widgets' depth
    (scripts/scene-depth.py counts any alpha) that was the subject covering everything, so a widget
    never went behind it. Below the haze: nothing; the edge kept soft."""
    import numpy as np
    a = alpha.astype(np.float32)
    a = np.clip((a - 40) * 255 / (255 - 40), 0, 255)
    return a.astype(np.uint8)


def fill_hole(rgb, mask):
    """The background behind the subject, made up from around it (OpenCV's Telea), worked out at
    a quarter of the size: only its edges ever show."""
    import cv2
    import numpy as np
    h, w = mask.shape
    k = 4
    small = cv2.resize(rgb, (w // k, h // k), interpolation=cv2.INTER_AREA)
    m = cv2.resize(mask, (w // k, h // k), interpolation=cv2.INTER_NEAREST)
    filled = cv2.inpaint(small, m, 6, cv2.INPAINT_TELEA)
    big = cv2.resize(filled, (w, h), interpolation=cv2.INTER_CUBIC)
    out = rgb.copy()
    out[mask > 0] = big[mask > 0]
    return out


def make(src, out, W, H, mode):
    import cv2
    import numpy as np
    from PIL import Image, ImageOps
    cw, ch = W + 2 * MARGIN, H + 2 * MARGIN
    say("s load")
    img = ImageOps.fit(ImageOps.exif_transpose(Image.open(src)).convert("RGB"), (cw, ch), Image.Resampling.LANCZOS)
    rgb = np.asarray(img)
    for d in ("logical/layers", "reference"):
        os.makedirs(os.path.join(out, d), exist_ok=True)
    img.save(os.path.join(out, "reference", "neutral.png"))
    layers = []

    def layer(lid, arr_rgba, z, par, label):
        Image.fromarray(arr_rgba, "RGBA").save(os.path.join(out, "logical", "layers", lid + ".png"), optimize=False, compress_level=3)
        layers.append({"id": lid, "file": "layers/" + lid + ".png", "z": z, "role": "object" if z else "background",
                       "visible": True, "parallax_max_logical": par, "edge_mode": "clamp" if z == 0 else "transparent",
                       "animation": {"type": "none"}, "label_ru": label})

    def rgba(a=None):
        alpha = np.full(rgb.shape[:2], 255, np.uint8) if a is None else a
        return np.dstack([rgb, alpha])

    if mode in ("depth", "parallax"):
        say("s cut")
        alpha = clean_alpha(np.asarray(cut_mask(img)))
        hard = (alpha > 127).astype(np.uint8) * 255
        if mode == "depth":
            layer("picture", rgba(), 0, [0, 0], "Картинка")
        else:
            say("s fill")
            grow = cv2.dilate(hard, np.ones((15, 15), np.uint8))
            back = fill_hole(rgb, grow)
            Image.fromarray(np.dstack([back, np.full(back.shape[:2], 255, np.uint8)]), "RGBA").save(os.path.join(out, "logical", "layers", "background.png"))
            layers.append({"id": "background", "file": "layers/background.png", "z": 0, "role": "background", "visible": True,
                           "parallax_max_logical": [0, 0], "edge_mode": "clamp", "animation": {"type": "none"}, "label_ru": "Фон"})
        layer("subject", rgba(alpha), 50, [0, 0] if mode == "depth" else [40, 20], "Главное")
    else:
        say("s depth")
        near = depth_map(img)
        near = cv2.GaussianBlur(near, (0, 0), max(1.0, min(cw, ch) / 400))
        cuts = np.quantile(near, [i / 6 for i in range(1, 6)])
        say("s slices")
        layer("slice0", rgba(), 0, [0, 0], "Даль")
        for i, c in enumerate(cuts, start=1):
            m = (near >= c).astype(np.uint8) * 255
            m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
            m = cv2.GaussianBlur(m, (3, 3), 0)
            layer(f"slice{i}", rgba(m), i * 10, [i * 10, i * 5], f"Слой {i + 1}")

    scene = {
        "schema": "angelos.layered-scene.v1",
        "title": os.path.splitext(os.path.basename(src))[0],
        "logical_canvas": {"width": cw, "height": ch},
        "neutral_pose": {"reference": "reference/neutral.png"},
        "rendering": {"image_smoothing": False},
        "layers": layers,
        "generated": {"from": os.path.abspath(src), "mode": mode, "by": "scripts/scene-from-photo.py"},
        # the desktop widgets stand behind the subject by themselves (modules/desktop/WidgetDepth)
        **({"widgets_behind": "subject"} if mode in ("depth", "parallax") else {}),
    }
    with open(os.path.join(out, "scene.json.part"), "w") as f:
        json.dump(scene, f, ensure_ascii=False, indent=1)
    os.replace(os.path.join(out, "scene.json.part"), os.path.join(out, "scene.json"))
    return {"dir": out}


def main(argv):
    try:
        if argv[:1] == ["status"]:
            out = status()
        elif argv[:1] == ["setup"]:
            out = setup()
        elif argv[:1] == ["fix"] and len(argv) == 2:
            # a pack made before the haze was cleaned: its subject cleaned, widgets behind it
            import numpy as np
            from PIL import Image
            f = os.path.join(argv[1], "logical", "layers", "subject.png")
            if os.path.exists(f):
                im = np.asarray(Image.open(f).convert("RGBA")).copy()
                im[..., 3] = clean_alpha(im[..., 3])
                Image.fromarray(im, "RGBA").save(f)
                sj = os.path.join(argv[1], "scene.json")
                scene = json.load(open(sj))
                scene["widgets_behind"] = "subject"
                json.dump(scene, open(sj + ".part", "w"), ensure_ascii=False, indent=1)
                os.replace(sj + ".part", sj)
            out = {"dir": argv[1]}
        elif argv[:1] == ["make"] and len(argv) == 6:
            # the networks live in the venv: run there
            if os.path.abspath(sys.executable) != os.path.abspath(PY):
                if not os.path.exists(PY):
                    raise RuntimeError("not set up: scene-from-photo.py setup")
                os.execv(PY, [PY, "-I", os.path.abspath(__file__)] + argv)
            out = make(argv[1], argv[2], int(argv[3]), int(argv[4]), argv[5])
        else:
            print(__doc__)
            return 2
    except Exception as e:   # noqa: BLE001 — any failure is an answer for the shell
        out = {"error": str(e)}
    print(json.dumps(out, ensure_ascii=False), flush=True)
    return 1 if "error" in out else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

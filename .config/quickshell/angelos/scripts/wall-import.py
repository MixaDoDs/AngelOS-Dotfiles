#!/usr/bin/env python3
"""Import wallpaper files without replacing a user's pictures or edit hints.

A video keeps an adjacent <clip>.angel.jpg. The shell selects the JPEG, so existing
still-only consumers (palette, previews, lock and login) never open a movie.
"""
import filecmp
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

MOVIES = {".mp4", ".webm"}
IMAGES = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".bmp"}


def copy_new(src, dst):
    # Exclusive creation also protects against a collision with another import.
    with src.open("rb") as f, dst.open("xb") as out:
        try:
            shutil.copyfileobj(f, out, length=1024 * 1024)
            out.flush()
        except OSError:
            dst.unlink(missing_ok=True)
            raise


def import_one(src, folder, second):
    ext = src.suffix.lower()
    movie = ext in MOVIES
    if not src.is_file() or ext not in MOVIES | IMAGES:
        raise ValueError("unsupported wallpaper")
    if not movie and src.parent.samefile(folder):
        return src, False
    stem = src.stem
    if movie:
        stem = stem.replace("#", "_").replace("?", "_").replace("%", "_")
        if second:
            stem += f"-{second}s"
    index = 1
    while True:
        target = folder / (stem + (f"-{index}" if index > 1 else "") + src.suffix)
        poster = target.with_name(target.name + ".angel.jpg")
        if not target.exists() and not (movie and poster.exists()):
            break
        if target.is_file() and filecmp.cmp(src, target, shallow=False):
            if not movie or poster.is_file():
                return (poster if movie else target), False
            if not poster.exists():
                break
        index += 1
    if not movie:
        copy_new(src, target)
        hints = src.with_suffix(".scene.json")
        dest = target.with_suffix(".scene.json")
        if hints.is_file() and not dest.exists():
            copy_new(hints, dest)
        return target, True

    with tempfile.TemporaryDirectory(dir=folder) as temp:
        frame = Path(temp) / "frame.jpg"
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-threads", "2",
                        "-protocol_whitelist", "file", "-f", "mov" if ext == ".mp4" else "matroska",
                        "-ss", str(second), "-i", str(src), "-map", "0:V:0", "-an",
                        "-frames:v", "1", "-threads", "2", "-pix_fmt", "yuvj420p", "-q:v", "2", str(frame)], check=True, timeout=45)
        if not frame.is_file() or not frame.stat().st_size:
            raise ValueError("no frame at this time")
        copied = not target.exists()
        if copied:
            copy_new(src, target)
        try:
            copy_new(frame, poster)
        except OSError:
            if copied:
                target.unlink(missing_ok=True)
            raise
    return poster, True


def main():
    folder = Path(sys.argv[1])
    second = max(0, int(sys.argv[2]))
    result = {"added": 0, "skipped": 0, "failed": 0, "first": ""}
    for name in sys.argv[3:]:
        try:
            folder.mkdir(parents=True, exist_ok=True)
            path, added = import_one(Path(name), folder, second)
            result["added" if added else "skipped"] += 1
            if not result["first"]:
                result["first"] = str(path)
        except (OSError, ValueError, subprocess.SubprocessError):
            result["failed"] += 1
    print(json.dumps(result))


if __name__ == "__main__":
    main()

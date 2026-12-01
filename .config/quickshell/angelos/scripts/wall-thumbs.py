#!/usr/bin/env python3
"""Small copies of the wallpapers for the picker's cards (services/Wallpapers.thumbs).

stdin: one picture path per line, in the order the cards show them.
stdout: "path<TAB>thumb" per picture as soon as its copy is there (an empty thumb: none could be
made, the card shows the picture itself). The ones already made and newer than their picture
come first, at once; the rest are made after, one by one, at idle priority.

A copy is 320×180, cropped to the card's 16:9, JPEG, named by the md5 of the path, so the
picker never decodes a 4K PNG again (Qt cannot shrink a PNG while reading it).
"""
import hashlib
import os
import shutil
import subprocess
import sys

OUT = os.path.join(os.path.expanduser("~/.cache/angelos"), "wall-thumbs")
W, H = 320, 180


def thumb_of(path):
    return os.path.join(OUT, hashlib.md5(path.encode()).hexdigest() + ".jpg")


def fresh(src, dst):
    try:
        return os.stat(dst).st_mtime >= os.stat(src).st_mtime
    except OSError:
        return False


def make(src, dst):
    tmp = dst[:-4] + ".part.jpg"
    if shutil.which("vipsthumbnail"):
        cmd = ["vipsthumbnail", src, "--size", f"{W}x{H}", "--smartcrop", "centre", "-o", tmp + "[Q=82,strip]"]
    else:
        cmd = ["magick", src + "[0]", "-thumbnail", f"{W}x{H}^", "-gravity", "center", "-extent", f"{W}x{H}", "-quality", "82", tmp]
    ok = subprocess.run(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0 and os.path.exists(tmp)
    if ok:
        os.replace(tmp, dst)
    else:
        try:
            os.remove(tmp)
        except OSError:
            pass
    return ok


def say(src, dst):
    sys.stdout.write(f"{src}\t{dst}\n")
    sys.stdout.flush()


def main():
    os.makedirs(OUT, exist_ok=True)
    try:
        os.nice(19)
        # idle I/O class: the copies never slow a game or a build
        subprocess.run(["ionice", "-c3", "-p", str(os.getpid())], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        pass
    seen, todo = set(), []
    for line in sys.stdin:
        src = line.rstrip("\n")
        if not src or src in seen:
            continue
        seen.add(src)
        dst = thumb_of(src)
        if fresh(src, dst):
            say(src, dst)
        elif os.path.isfile(src):
            todo.append((src, dst))
        else:
            say(src, "")
    for src, dst in todo:
        say(src, dst if make(src, dst) else "")


if __name__ == "__main__":
    main()

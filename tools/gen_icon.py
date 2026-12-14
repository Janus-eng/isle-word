#!/usr/bin/env python3
"""生成 IsleWord 启动图标（512 与 Android 各密度）。"""
import math
import os
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "icon")
S = 1024
NAVY = (14, 59, 67)
DEEP = (10, 46, 54)
SAND = (247, 243, 234)
CORAL = (255, 122, 89)
TEAL = (27, 110, 117)
SEA = (40, 130, 138)


def draw_icon(size=S):
    im = Image.new("RGBA", (size, size), NAVY)
    d = ImageDraw.Draw(im)
    c = size / 2
    # 深海波纹
    for i, r in enumerate(range(int(size * 0.10), int(size * 0.52), int(size * 0.055))):
        col = (SEA[0], SEA[1] + i * 6, SEA[2] + i * 6)
        d.arc([c - r, c - r, c + r, c + r], 200, 340, fill=col, width=max(3, size // 90))
    # 岛
    isl = [(c - size * 0.30, c + size * 0.20),
           (c - size * 0.16, c + size * 0.04),
           (c + size * 0.04, c - size * 0.02),
           (c + size * 0.24, c + size * 0.16),
           (c + size * 0.30, c + size * 0.22)]
    d.polygon([(int(x), int(y)) for x, y in isl], fill=SAND)
    # 沙滩高光
    d.polygon([(int(c - size * 0.18), int(c + size * 0.19)),
               (int(c - size * 0.02), int(c + size * 0.11)),
               (int(c + size * 0.20), int(c + size * 0.20)),
               (int(c + size * 0.10), int(c + size * 0.23))], fill=(255, 250, 236))
    # 棕榈
    trunk_x, trunk_y = c + size * 0.07, c + size * 0.03
    d.line([(int(trunk_x), int(trunk_y)),
            (int(trunk_x - size * 0.02), int(trunk_y - size * 0.16))],
           fill=(92, 74, 56), width=max(4, size // 70))
    top = (trunk_x - size * 0.02, trunk_y - size * 0.16)
    for a in (-160, -120, -80, -40, 0):
        rad = math.radians(a)
        d.line([(int(top[0]), int(top[1])),
                (int(top[0] + size * 0.12 * math.cos(rad)),
                 int(top[1] + size * 0.07 * math.sin(rad)))],
               fill=(52, 122, 92), width=max(4, size // 80))
    # 太阳
    d.ellipse([int(c + size * 0.17), int(c - size * 0.30),
               int(c + size * 0.31), int(c - size * 0.16)], fill=CORAL)
    # 一条小帆船：岛屿与单词之间的引子
    boat_x, boat_y = c + size * 0.26, c + size * 0.31
    d.polygon([(int(boat_x - size * 0.07), int(boat_y)),
               (int(boat_x + size * 0.07), int(boat_y)),
               (int(boat_x + size * 0.05), int(boat_y + size * 0.035)),
               (int(boat_x - size * 0.05), int(boat_y + size * 0.035))],
              fill=(232, 244, 240))
    d.line([(int(boat_x), int(boat_y)),
            (int(boat_x), int(boat_y - size * 0.10))], fill=(92, 74, 56),
           width=max(3, size // 90))
    d.polygon([(int(boat_x + size * 0.005), int(boat_y - size * 0.10)),
               (int(boat_x + size * 0.075), int(boat_y - size * 0.025)),
               (int(boat_x + size * 0.005), int(boat_y - size * 0.025))],
              fill=CORAL)
    return im


def main():
    os.makedirs(OUT, exist_ok=True)
    im = draw_icon()
    im.save(os.path.join(OUT, "icon-512.png"))
    im.resize((192, 192), Image.LANCZOS).save(os.path.join(OUT, "icon-192.png"))
    im.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, "icon-512-web.png"))
    # Android 各密度
    res = os.path.join(ROOT, "android", "app", "src", "main", "res")
    for folder, px in {
        "mipmap-mdpi": 48, "mipmap-hdpi": 72, "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144, "mipmap-xxxhdpi": 192,
    }.items():
        dst = os.path.join(res, folder)
        os.makedirs(dst, exist_ok=True)
        im.resize((px, px), Image.LANCZOS).save(
            os.path.join(dst, "ic_launcher.png"))
    print("icons written")


if __name__ == "__main__":
    main()

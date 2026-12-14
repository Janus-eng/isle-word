#!/usr/bin/env python3
"""生成 IsleWord 重点词的 320x180 WebP 占位插画（≤400px 宽，低体积）。

用法：python3 tools/gen_images.py
输出：assets/images/<word>.webp
风格：扁平几何 + 低饱和海岛色，4x 超采样后缩小，线条干净。
"""
from PIL import Image, ImageDraw
import math
import os

W, H = 320, 180
S = 3  # supersample
OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "images")

NAVY = (14, 59, 67)
TEAL = (27, 110, 117)
CORAL = (255, 122, 89)
SAND = (247, 243, 234)
INK = (28, 43, 45)
SLATE = (91, 107, 109)
MINT = (207, 234, 228)
CREAM = (252, 246, 234)
WHEAT = (226, 184, 96)


def canvas(bg):
    im = Image.new("RGB", (W * S, H * S), bg)
    return im, ImageDraw.Draw(im)


def save(im, name):
    im = im.resize((W, H), Image.LANCZOS)
    path = os.path.join(OUT, f"{name}.webp")
    im.save(path, "WEBP", quality=82, method=6)
    print(f"{name}.webp {os.path.getsize(path)} bytes")


def sc(v):
    return int(v * S)


def poly(d, pts, fill, outline=None, width=2):
    d.polygon([(sc(x), sc(y)) for x, y in pts], fill=fill,
              outline=outline, width=sc(width) if outline else 0)


def ellipse(d, box, fill, outline=None, width=2):
    d.ellipse([sc(box[0]), sc(box[1]), sc(box[2]), sc(box[3])], fill=fill,
              outline=outline, width=sc(width) if outline else 0)


def line(d, pts, fill, width=2):
    d.line([(sc(x), sc(y)) for x, y in pts], fill=fill, width=sc(width), joint="curve")


def rounded(d, box, r, fill, outline=None, width=2):
    d.rounded_rectangle([sc(box[0]), sc(box[1]), sc(box[2]), sc(box[3])],
                        radius=sc(r), fill=fill, outline=outline,
                        width=sc(width) if outline else 0)


def abandon():
    im, d = canvas((226, 236, 240))
    # 远山
    poly(d, [(0, 132), (70, 88), (128, 132)], (196, 214, 220))
    poly(d, [(150, 132), (232, 74), (320, 132)], (184, 205, 213))
    # 雪地
    poly(d, [(0, 132), (320, 132), (320, 180), (0, 180)], (245, 249, 251))
    # 路边孤零的小车
    rounded(d, (128, 108, 232, 146), 8, CORAL)
    rounded(d, (148, 86, 204, 114), 10, (214, 90, 62))
    rounded(d, (158, 92, 196, 110), 5, (207, 234, 228))
    ellipse(d, (146, 138, 170, 162), INK)
    ellipse(d, (194, 138, 218, 162), INK)
    ellipse(d, (152, 144, 164, 156), SLATE)
    ellipse(d, (200, 144, 212, 156), SLATE)
    # 雪点
    for i in range(26):
        x = 12 + (i * 53) % 300
        y = 12 + (i * 37) % 100
        r = 1.2 + (i % 3) * 0.5
        ellipse(d, (x - r, y - r, x + r, y + r), (255, 255, 255))
    save(im, "abandon")


def abundant():
    im, d = canvas((253, 246, 230))
    # 太阳
    ellipse(d, (222, 18, 296, 92), (255, 205, 120))
    for k in range(8):
        a = k * math.pi / 4
        x1, y1 = 259 + 46 * math.cos(a), 55 + 46 * math.sin(a)
        x2, y2 = 259 + 54 * math.cos(a), 55 + 54 * math.sin(a)
        line(d, [(x1, y1), (x2, y2)], (255, 205, 120), 3)
    # 麦田
    poly(d, [(0, 118), (320, 104), (320, 180), (0, 180)], WHEAT)
    poly(d, [(0, 132), (320, 118), (320, 180), (0, 180)], (214, 165, 74))
    for i in range(16):
        x = 10 + i * 20
        y = 128 + (i * 13) % 20
        line(d, [(x, y), (x + 1, y - 22)], (150, 106, 36), 2)
        ellipse(d, (x - 4, y - 28, x + 6, y - 18), (244, 209, 130))
    # 飞鸟
    for (x, y) in [(60, 46), (84, 36), (112, 50)]:
        line(d, [(x - 6, y), (x, y - 5), (x + 6, y)], INK, 2)
    save(im, "abundant")


def ambiguous():
    im, d = canvas((214, 222, 226))
    # 雾：几团柔和的白雾
    for (cx, cy, rx, ry) in [(60, 52, 90, 22), (190, 40, 110, 26),
                             (280, 70, 70, 20), (120, 96, 120, 24)]:
        d.ellipse([sc(cx - rx), sc(cy - ry), sc(cx + rx), sc(cy + ry)],
                  fill=(236, 241, 244))
    # 岔路
    poly(d, [(120, 180), (196, 180), (216, 104), (196, 92), (168, 132)], (120, 126, 128))
    poly(d, [(108, 180), (128, 180), (146, 140), (96, 112), (74, 124)], (120, 126, 128))
    # 路标：一根杆，两个相反箭头
    line(d, [(160, 96), (160, 150)], (92, 74, 56), 5)
    poly(d, [(160, 74), (208, 74), (222, 84), (208, 94), (160, 94)], TEAL)
    poly(d, [(160, 104), (112, 104), (98, 114), (112, 124), (160, 124)], CORAL)
    # 问号
    d.text((150, 20), "?", fill=INK)
    save(im, "ambiguous")


def anticipate():
    im, d = canvas((24, 38, 58))
    # 星
    for i in range(30):
        x = 14 + (i * 47) % 292
        y = 10 + (i * 31) % 160
        r = 1.0 + (i % 3) * 0.8
        ellipse(d, (x - r, y - r, x + r, y + r), (226, 236, 240))
    # 水晶球
    ellipse(d, (108, 42, 212, 146), (43, 74, 108), outline=(120, 170, 190), width=3)
    ellipse(d, (128, 62, 176, 102), (110, 160, 190))
    ellipse(d, (136, 66, 162, 90), (200, 226, 236))
    # 底座
    poly(d, [(126, 146), (194, 146), (182, 168), (138, 168)], (120, 104, 86))
    # 光
    for a in (-0.5, 0.0, 0.5):
        x1 = 160 + 90 * math.sin(a)
        y1 = 94 - 60 * math.cos(a)
        line(d, [(160, 94), (x1, y1)], (200, 226, 236), 1)
    save(im, "anticipate")


def compensate():
    im, d = canvas((247, 243, 234))
    # 天平支架
    line(d, [(160, 46), (160, 150)], (92, 74, 56), 5)
    poly(d, [(136, 150), (184, 150), (176, 164), (144, 164)], (120, 104, 86))
    # 横梁（略倾斜）
    line(d, [(70, 62), (250, 54)], (92, 74, 56), 4)
    # 托盘
    for cx, cy in [(70, 62), (250, 54)]:
        line(d, [(cx - 26, cy + 8), (cx, cy)], (92, 74, 56), 2)
        line(d, [(cx + 26, cy + 8), (cx, cy)], (92, 74, 56), 2)
        ellipse(d, (cx - 30, cy + 24, cx + 30, cy + 40), (214, 165, 74))
    # 金币与羽毛
    ellipse(d, (58, 34, 82, 58), WHEAT, outline=(150, 106, 36), width=2)
    poly(d, [(236, 26), (262, 32), (250, 44), (238, 40)], (226, 236, 240),
         outline=SLATE, width=1)
    # 平衡点
    ellipse(d, (154, 40, 166, 52), CORAL)
    save(im, "compensate")


def concise():
    im, d = canvas(CREAM)
    # 便签
    d.rectangle([sc(78), sc(34), sc(242), sc(150)], fill=(255, 255, 255),
                outline=(214, 222, 221), width=sc(2))
    for i, y in enumerate([54, 74, 94, 114, 134]):
        w = 120 if i < 4 else 66
        line(d, [(94, y), (94 + w, y)], (150, 165, 166), 4)
    # 剪刀
    line(d, [(196, 108), (250, 150)], SLATE, 4)
    line(d, [(196, 150), (250, 108)], SLATE, 4)
    ellipse(d, (188, 100, 204, 116), TEAL)
    ellipse(d, (188, 142, 204, 158), TEAL)
    # 剪掉的碎纸
    poly(d, [(262, 118), (286, 112), (292, 132), (268, 138)], CORAL)
    save(im, "concise")


def deteriorate():
    im, d = canvas((250, 243, 236))
    # 坐标轴
    line(d, [(48, 30), (48, 148), (290, 148)], SLATE, 3)
    # 下降折线
    pts = [(64, 52), (104, 62), (146, 90), (190, 104), (236, 128), (280, 136)]
    line(d, pts, CORAL, 5)
    for p in pts:
        ellipse(d, (p[0] - 5, p[1] - 5, p[0] + 5, p[1] + 5), CORAL)
    # 右下角明确的向下箭头
    line(d, [(300, 70), (300, 128)], (179, 84, 30), 5)
    poly(d, [(288, 116), (300, 132), (312, 116)], (179, 84, 30))
    save(im, "deteriorate")


def diminish():
    im, d = canvas((224, 238, 240))
    # 渐小的冰块
    sizes = [52, 40, 28, 18, 10]
    x = 44
    for i, s in enumerate(sizes):
        y = 100 - s / 2
        col = (170 + i * 8, 208 + i * 5, 224)
        rounded(d, (x, y, x + s, y + s), 6,
                fill=col, outline=(120, 160, 178), width=2)
        line(d, [(x + s * 0.2, y + s * 0.2), (x + s * 0.45, y + s * 0.45)],
             (255, 255, 255), 3)
        x += s + 14
    # 融水
    d.ellipse([sc(220), sc(120), sc(300), sc(140)], fill=(170, 200, 214))
    # 向下小箭头
    poly(d, [(258, 56), (272, 80), (262, 80), (262, 72)], SLATE)
    save(im, "diminish")


def empirical():
    im, d = canvas((236, 243, 241))
    # 桌面
    d.rectangle([0, sc(140), sc(320), sc(180)], fill=(200, 170, 130))
    # 烧瓶
    poly(d, [(86, 56), (100, 56), (100, 92), (74, 138), (112, 138), (86, 92)],
         (230, 240, 240), outline=SLATE, width=2)
    poly(d, [(80, 108), (106, 108), (112, 138), (74, 138)], (90, 170, 180))
    # 气泡
    for (x, y, r) in [(88, 96, 4), (96, 86, 3), (84, 78, 2)]:
        ellipse(d, (x - r, y - r, x + r, y + r), (207, 234, 228))
    # 量筒
    rounded(d, (158, 66, 186, 140), 6, (230, 240, 240), outline=SLATE, width=2)
    d.rectangle([sc(160), sc(104), sc(184), sc(138)], fill=(255, 196, 120))
    for y in [80, 96, 114]:
        line(d, [(164, y), (172, y)], SLATE, 2)
    # 显微镜
    line(d, [(244, 140), (244, 96)], (80, 92, 100), 6)
    line(d, [(244, 96), (222, 74)], (80, 92, 100), 6)
    rounded(d, (206, 66, 226, 78), 4, TEAL)
    rounded(d, (222, 136, 266, 146), 4, (80, 92, 100))
    save(im, "empirical")


def fragile():
    im, d = canvas((250, 244, 236))
    # 蛋托
    ellipse(d, (78, 142, 242, 174), (214, 205, 188))
    # 蛋壳
    ellipse(d, (104, 44, 216, 158), (255, 250, 240), outline=(206, 196, 176), width=2)
    # 裂纹
    crack = [(160, 46), (150, 74), (168, 92), (152, 116), (162, 136), (154, 152)]
    line(d, crack, (120, 110, 96), 3)
    line(d, [(168, 92), (186, 104), (176, 120)], (120, 110, 96), 2)
    # 警示角标
    poly(d, [(262, 24), (296, 82), (228, 82)], (255, 196, 120))
    d.text((257, 44), "!", fill=INK)
    # 几粒碎片
    for (x, y) in [(84, 150), (226, 156), (240, 138)]:
        poly(d, [(x, y), (x + 12, y - 4), (x + 10, y + 8)], (235, 228, 214))
    save(im, "fragile")


def main():
    os.makedirs(OUT, exist_ok=True)
    for fn in [abandon, abundant, ambiguous, anticipate, compensate, concise,
               deteriorate, diminish, empirical, fragile]:
        fn()
    total = sum(os.path.getsize(os.path.join(OUT, f))
                for f in os.listdir(OUT) if f.endswith(".webp"))
    print(f"total {total/1024:.1f} KB")


if __name__ == "__main__":
    main()

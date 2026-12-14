#!/usr/bin/env python3
"""交付前数据与判分规则自检（纯 Python，不依赖 Flutter）。

检查：
1. 30 个词条字段完整、10 个重点词配图存在且为 WebP、总图体积；
2. 每条 meanings/synonyms/antonyms 已进入向量表；
3. thresholds.json 数值有序；
4. 用同一套规则 + 向量逻辑跑一组“该判对 / 该判反 / 该判错”的样本。
"""
from __future__ import annotations

import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORDS = os.path.join(ROOT, "assets", "data", "words.json")
VECTORS = os.path.join(ROOT, "assets", "data", "vectors.json")
THRESH = os.path.join(ROOT, "assets", "config", "thresholds.json")
IMAGES = os.path.join(ROOT, "assets", "images")

SEP = set(" ,，、;；/|｜\n\r\t")


def norm(s: str) -> str:
    out = []
    for c in s.strip():
        o = ord(c)
        if 0xFF01 <= o <= 0xFF5E:
            c = chr(o - 0xFEE0)
        if c in "。、":
            c = ","
        if c in '.。!！?？"':
            continue
        out.append(c)
    return "".join(out).strip()


def split(text: str):
    buf, res = "", []
    for c in text:
        if c in SEP:
            if buf:
                res.append(norm(buf))
                buf = ""
        else:
            buf += c
    if buf:
        res.append(norm(buf))
    return [x for x in res if x]


def cosine(a, b):
    return sum(x * y for x, y in zip(a, b))


def main():
    words = json.load(open(WORDS, encoding="utf-8"))["words"]
    vec = json.load(open(VECTORS, encoding="utf-8"))
    th = json.load(open(THRESH, encoding="utf-8"))
    scale = vec["scale"]
    table = {}
    for k, v in vec["phrases"].items():
        arr = [x / scale for x in v]
        n = sum(x * x for x in arr) ** 0.5 or 1
        table[k] = [x / n for x in arr]

    errors = []

    # 1. 词条
    if len(words) != 30:
        errors.append(f"词条数不是 30：{len(words)}")
    with_image = [w for w in words if w["hasImage"]]
    if len(with_image) != 10:
        errors.append(f"带图重点词不是 10：{len(with_image)}")
    total_img = 0
    for w in words:
        for field in ("word", "phonetic", "meanings", "synonyms", "antonyms"):
            if not w.get(field):
                errors.append(f"{w['word']} 缺字段 {field}")
        if w["hasImage"]:
            p = os.path.join(ROOT, w["image"])
            if not os.path.exists(p):
                errors.append(f"缺图 {w['image']}")
            else:
                total_img += os.path.getsize(p)
                if not w["image"].endswith(".webp"):
                    errors.append(f"{w['word']} 配图不是 WebP")

    # 2. 向量覆盖
    missing = []
    for w in words:
        for p in w["meanings"] + w["synonyms"] + w["antonyms"]:
            if p not in table:
                missing.append(p)
    if missing:
        errors.append(f"向量表缺 {len(missing)} 条：{missing[:8]}")

    # 3. 阈值
    order = [
        th["sim_wrong_floor"] < th["sim_close"] < th["sim_correct"],
        th["wrong_score_min"] < th["wrong_score_max"] < 0 < th["close_score_min"],
        th["close_score_min"] < th["close_score_max"] < th["correct_score"],
    ]
    if not all(order):
        errors.append("阈值顺序错误")

    # 4. 判分样本
    def score(w, raw):
        phrases = split(raw)
        ant = [norm(a) for a in w["antonyms"]]
        ok = [norm(c) for c in w["meanings"] + w["synonyms"]]
        for p in phrases:
            if p in ant:
                return "opposite", -1.0
        for p in phrases:
            if p in ok:
                return "correct", 1.0
        for p in phrases:
            for c in ok:
                if len(c) >= 2 and len(p) > len(c) and c in p:
                    return "correct", 1.0
        best = 0.0
        for p in phrases:
            if p not in table:
                continue
            for proto in ok:
                if proto not in table:
                    continue
                s = cosine(table[p], table[proto])
                best = max(best, s)
        if best >= th["sim_correct"]:
            return "correct", 1.0
        if best >= th["sim_close"]:
            r = (best - th["sim_close"]) / (th["sim_correct"] - th["sim_close"])
            return "close", th["close_score_min"] + r * (th["close_score_max"] - th["close_score_min"])
        return "wrong", th["wrong_score_min"]

    cases = [
        ("abandon", "放弃", "correct"),
        ("abandon", "坚持", "opposite"),
        ("abandon", "放弃，抛弃", "correct"),
        ("abandon", "他放弃了", "correct"),
        ("ambiguous", "不明确", "correct"),
        ("ambiguous", "清晰", "opposite"),
        ("fragile", "一碰就坏", "close"),
        ("deteriorate", "变糟", "close"),
        ("concise", "简短", "close"),
        ("abandon", "苹果香蕉电脑", "wrong"),
    ]
    rows = []
    for wname, inp, expect in cases:
        w = next(x for x in words if x["word"] == wname)
        verdict, sc = score(w, inp)
        ok = verdict == expect or (expect == "correct" and verdict in ("correct", "close"))
        rows.append((wname, inp, verdict, round(sc, 2), "OK" if ok else "MISMATCH", expect))
        if not ok:
            errors.append(f"样本 {wname}/{inp} 期望 {expect}，实际 {verdict}")

    print(f"词库 {len(words)} 词，重点图 {len(with_image)} 张，图体积 {total_img/1024:.1f} KB")
    print(f"向量表 {len(table)} 条，缺失 {len(missing)}")
    print(f"阈值 correct={th['sim_correct']} close={th['sim_close']}")
    print("\n判分样本：")
    for r in rows:
        print(f"  {r[0]:12s} {r[1]:10s} -> {r[2]:8s} {r[3]:+5.2f}  {r[4]:8s} (期望 {r[5]})")
    if errors:
        print("\n发现问题：")
        for e in errors:
            print(" -", e)
        sys.exit(1)
    print("\n全部检查通过。")


if __name__ == "__main__":
    main()

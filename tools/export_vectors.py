#!/usr/bin/env python3
"""从 bge-small-zh-v1.5 (int8 ONNX) 导出 IsleWord 本地词向量表。

产物：
  assets/data/vectors.json        —— 256 维 int8 量化的中文短语向量，运行时零模型加载
  tools/calibration_report.json  —— 阈值校准样本分布与建议阈值

依赖（仅在开发机导出时需要，App 运行时不依赖）：
  pip install onnxruntime tokenizers numpy

用法：
  python3 tools/export_vectors.py
"""
from __future__ import annotations

import json
import math
import os
import sys

import numpy as np

try:
    import onnxruntime as ort
    from tokenizers import Tokenizer
except ImportError:
    sys.exit("需要先安装 onnxruntime tokenizers numpy")

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL_DIR = os.environ.get("ISLE_MODEL_DIR", "/root/fl/model")
MODEL = os.path.join(MODEL_DIR, "onnx_model_int8.onnx")
TOKENIZER = os.path.join(MODEL_DIR, "tokenizer.json")
WORDS = os.path.join(ROOT, "assets", "data", "words.json")
OUT = os.path.join(ROOT, "assets", "data", "vectors.json")
REPORT = os.path.join(ROOT, "tools", "calibration_report.json")

DIM_OUT = 256

# 口语化/变体表达：用于覆盖用户可能写出的、词库里没有的短语。
EXTRA = {
    "abandon": ["不要了", "丢下不管", "扔在一边"],
    "abundant": ["很多", "多得很", "不愁不够"],
    "ambiguous": ["说不清", "含糊不清", "两种理解"],
    "anticipate": ["料到", "预感", "想到会发生"],
    "compensate": ["赔钱", "补回来", "弥补损失"],
    "concise": ["简短", "不废话", "干净利落"],
    "deteriorate": ["变糟", "越来越差", "垮下去"],
    "diminish": ["变小", "减弱", "一点点变少"],
    "empirical": ["实验得来", "看数据", "试出来的"],
    "fragile": ["一碰就坏", "不结实", "容易碎"],
    "inevitable": ["躲不过", "早晚会", "注定发生"],
    "profound": ["有见地", "打动人心", "深"],
    "reluctant": ["不太想", "不愿意干", "勉强答应"],
    "sustain": ["撑住", "保持下去", "扛住"],
    "vague": ["大概", "说不准", "轮廓不清"],
    "accelerate": ["变快", "提速度", "踩油门"],
    "accumulate": ["攒起来", "越堆越多", "慢慢累积"],
    "acknowledge": ["点头承认", "承认错误", "表示感谢"],
    "adequate": ["够了", "够用就行", "差不多够"],
    "alter": ["改一下", "动一动", "变个样"],
    "betray": ["叛变", "背后捅刀", "泄密"],
    "cautious": ["小心", "留神", "不敢冒险"],
    "comprehensive": ["全都有", "从头讲到尾", "大而全"],
    "deliberate": ["成心", "特意", "想过之后"],
    "eliminate": ["去掉", "干掉", "清干净"],
    "enhance": ["让它更好", "加强", "往上提"],
    "evaluate": ["估一估", "算价值", "掂量一下"],
    "feasible": ["能办到", "行得通", "可以搞"],
    "genuine": ["真的", "不假", "实心实意"],
    "hinder": ["挡路", "拖后腿", "使绊子"],
}


def load_words():
    with open(WORDS, encoding="utf-8") as f:
        return json.load(f)["words"]


def collect_phrases(words):
    phrases = {}
    for w in words:
        for p in w["meanings"] + w["synonyms"] + w["antonyms"] + EXTRA.get(w["word"], []):
            phrases.setdefault(p, w["word"])
    return phrases


def embed(tokenizer, sess, texts, batch=16):
    vecs = []
    for i in range(0, len(texts), batch):
        chunk = texts[i:i + batch]
        encs = [tokenizer.encode(t) for t in chunk]
        maxlen = max(len(e.ids) for e in encs)
        ids = np.zeros((len(chunk), maxlen), dtype=np.int64)
        mask = np.zeros((len(chunk), maxlen), dtype=np.int64)
        types = np.zeros((len(chunk), maxlen), dtype=np.int64)
        for j, e in enumerate(encs):
            ids[j, :len(e.ids)] = e.ids
            mask[j, :len(e.ids)] = 1
            # 中文 BERT 的 token_type_ids 全 0
        feeds = {"input_ids": ids, "attention_mask": mask, "token_type_ids": types}
        names = [x.name for x in sess.get_inputs()]
        feeds = {k: v for k, v in feeds.items() if k in names}
        out = sess.run(None, feeds)[0]
        cls = out[:, 0, :]
        n = np.linalg.norm(cls, axis=1, keepdims=True)
        n[n == 0] = 1
        vecs.append(cls / n)
    return np.vstack(vecs)


def pca_fit(x, dim):
    mean = x.mean(axis=0, keepdims=True)
    xc = x - mean
    u, s, vt = np.linalg.svd(xc, full_matrices=False)
    comps = vt[:dim]
    return mean, comps


def cosine(a, b):
    return float(np.dot(a, b) / (np.linalg.norm(a) * np.linalg.norm(b) + 1e-9))


def main():
    words = load_words()
    phrases = collect_phrases(words)
    keys = sorted(phrases.keys())
    print(f"{len(words)} words, {len(keys)} phrases")

    tokenizer = Tokenizer.from_file(TOKENIZER)
    tokenizer.enable_truncation(max_length=32)
    tokenizer.enable_padding(pad_id=0, pad_token="[PAD]")
    sess = ort.InferenceSession(MODEL, providers=["CPUExecutionProvider"])

    base = embed(tokenizer, sess, keys)
    mean, comps = pca_fit(base, min(DIM_OUT, base.shape[0], base.shape[1]))
    proj = (base - mean) @ comps.T
    proj = proj / (np.linalg.norm(proj, axis=1, keepdims=True) + 1e-9)

    scale = 127.0
    q = np.clip(np.round(proj * scale), -127, 127).astype(int)

    table = {k: [int(v) for v in row] for k, row in zip(keys, q)}
    out = {
        "dim": int(proj.shape[1]),
        "scale": scale,
        "space": "bge-small-zh-v1.5-int8 -> PCA -> int8",
        "model": "Xenova/bge-small-zh-v1.5 onnx model_int8.onnx",
        "note": "运行时只查表；未登录短语退化为字符 bigram 哈希向量",
        "phrases": table,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print("wrote", OUT, os.path.getsize(OUT), "bytes")

    # ---- 阈值校准 ----
    key_index = {k: i for i, k in enumerate(keys)}
    pos, neg = [], []
    detail = {}
    for w in words:
        protos = [p for p in w["meanings"] + w["synonyms"] if p in key_index]
        extras = [p for p in EXTRA.get(w["word"], []) if p in key_index]
        if not protos or not extras:
            continue
        wpos = []
        for e in extras:
            sims = [cosine(proj[key_index[e]], proj[key_index[p]]) for p in protos]
            wpos.append(max(sims))
        pos.extend(wpos)
        detail[w["word"]] = {
            "positive": [round(x, 4) for x in wpos],
            "prototypes": protos,
        }
        # 跨词负样本：取该词第一个释义与其他词释义的最大相似度
        p0 = key_index[protos[0]]
        for other in words:
            if other["id"] == w["id"]:
                continue
            ops = [o for o in other["meanings"] if o in key_index]
            if not ops:
                continue
            neg.append(max(cosine(proj[p0], proj[key_index[o]]) for o in ops))

    pos = np.array(pos)
    neg = np.array(neg)

    def pct(a, q):
        return float(np.percentile(a, q)) if len(a) else 0.0

    report = {
        "positive_mean": round(float(pos.mean()), 4),
        "positive_p10": round(pct(pos, 10), 4),
        "positive_p50": round(pct(pos, 50), 4),
        "positive_p90": round(pct(pos, 90), 4),
        "negative_mean": round(float(neg.mean()), 4),
        "negative_p90": round(pct(neg, 90), 4),
        "negative_p99": round(pct(neg, 99), 4),
        "suggested_sim_correct": round(float(min(pct(pos, 25), 0.92)), 4),
        "suggested_sim_close": round(float(os.environ.get("ISLE_CLOSE", max(pct(neg, 95), 0.55))), 4),
        "detail": {k: v for k, v in list(detail.items())[:30]},
        "phrases": len(keys),
    }
    with open(REPORT, "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
    print(json.dumps({k: v for k, v in report.items() if k != "detail"},
                     ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()

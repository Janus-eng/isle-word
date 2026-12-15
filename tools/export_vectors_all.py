#!/usr/bin/env python3
"""为完整词库（当前 7820 词）导出 int8 二进制向量表。

产物：assets/data/vectors.bin
  文件头: b'IWVB' + dim(u16) + count(u32)
  每条:   keyLen(u16) + key(UTF-8) + dim 个 int8
"""
from __future__ import annotations
import json, os, struct, time
import numpy as np
import onnxruntime as ort
from tokenizers import Tokenizer

ROOT = '/root/workspace/isle_word'
MODEL_DIR = '/root/fl/model'
DIM_OUT = 256
SCALE = 127.0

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


def main():
    t0 = time.time()
    data = json.load(open(os.path.join(ROOT, 'assets/data/words.json'), encoding='utf-8'))
    words = data['words']
    phrases = {}
    for w in words:
        for p in w['meanings'] + w['synonyms'] + w['antonyms'] + EXTRA.get(w['word'], []):
            p = p.strip()
            if p:
                phrases.setdefault(p, w['word'])
    keys = sorted(phrases)
    print(len(words), 'words', len(keys), 'phrases', flush=True)

    tok = Tokenizer.from_file(os.path.join(MODEL_DIR, 'tokenizer.json'))
    tok.enable_truncation(max_length=32)
    tok.enable_padding(pad_id=0, pad_token='[PAD]')
    sess = ort.InferenceSession(os.path.join(MODEL_DIR, 'onnx_model_int8.onnx'),
                                providers=['CPUExecutionProvider'])

    vecs = []
    for i in range(0, len(keys), 64):
        chunk = keys[i:i + 64]
        encs = [tok.encode(t) for t in chunk]
        maxlen = max(len(e.ids) for e in encs)
        ids = np.zeros((len(chunk), maxlen), dtype=np.int64)
        mask = np.zeros_like(ids)
        types = np.zeros_like(ids)
        for j, e in enumerate(encs):
            ids[j, :len(e.ids)] = e.ids
            mask[j, :len(e.ids)] = 1
        out = sess.run(None, {'input_ids': ids, 'attention_mask': mask,
                              'token_type_ids': types})[0]
        cls = out[:, 0, :].astype(np.float32)
        n = np.linalg.norm(cls, axis=1, keepdims=True)
        n[n == 0] = 1
        vecs.append(cls / n)
        if (i // 64) % 20 == 0:
            print('embed', i, '/', len(keys), round(time.time() - t0, 1), 's', flush=True)
    base = np.vstack(vecs)
    print('embedded', base.shape, round(time.time() - t0, 1), 's', flush=True)

    mean = base.mean(axis=0, keepdims=True)
    xc = base - mean
    u, s, vt = np.linalg.svd(xc, full_matrices=False)
    comps = vt[:DIM_OUT].astype(np.float32)
    proj = xc @ comps.T
    proj = proj / (np.linalg.norm(proj, axis=1, keepdims=True) + 1e-9)
    q = np.clip(np.round(proj * SCALE), -127, 127).astype(np.int8)
    print('pca done', q.shape, round(time.time() - t0, 1), 's', flush=True)

    out_path = os.path.join(ROOT, 'assets/data/vectors.bin')
    with open(out_path, 'wb') as f:
        f.write(b'IWVB')
        f.write(struct.pack('<HI', q.shape[1], len(keys)))
        for k, row in zip(keys, q):
            kb = k.encode('utf-8')
            f.write(struct.pack('<H', len(kb)))
            f.write(kb)
            f.write(row.tobytes())
    print('wrote', out_path, os.path.getsize(out_path), 'bytes',
          round(time.time() - t0, 1), 's', flush=True)

    # 简单阈值参考：取每词释义两两相似度分布
    sims = []
    for w in words[:800]:
        idxs = [keys.index(p) for p in w['meanings'] if p in phrases]
        for a in idxs:
            for b in idxs:
                if a < b:
                    sims.append(float(np.dot(q[a], q[b]) / (127.0 * 127.0)))
    if sims:
        arr = np.array(sims)
        print('intra-word sim p10/p50/p90:',
              [round(float(np.percentile(arr, p)), 3) for p in (10, 50, 90)], flush=True)


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""为每个词的中文例句生成「要加粗的目标词」清单。

中写英的例句提示用：中文例句里把与目标词释义最接近的片段加粗。
数据来源：assets/data/words.json（例句、释义、近义）+ 离线 WordNet/COW 的全部近义
（不受界面展示的 4 个近义限制，例如 component 的「零件」）+ jieba 分词。

输出：assets/data/example_bold.json
    {"version":1,"hints":{"1":["丢"],"8":["丰富"],...}}
键是词条 id，值是需要在 exampleCn 里加粗的原文片段；没有把握的词不列。

用法：python3 tools/build_example_bold.py
依赖：pip install jieba；nltk 数据 /root/nltk_data（wordnet 3.0、omw-1.4/cow）
"""
import json
import re
from collections import defaultdict

import jieba
from nltk.corpus import wordnet as wn

ROOT = '/root/workspace/isle_word'
WORDS = ROOT + '/assets/data/words.json'
OUT = ROOT + '/assets/data/example_bold.json'
CMN = '/root/nltk_data/corpora/omw-1.4/cow/wn-data-cmn.tab'

CJK = re.compile(r'[\u4e00-\u9fff]')
CN = re.compile(r'^[\u4e00-\u9fff]{2,6}$')
STOP = set('的了在是我你他她它们这那和与也都就便要会能可把被给为以于而但或及等个时地得着过不没无非未别还又却只才已曾将正刚太很最更所之其此每各些一二三十百千万')
CLASS = set('本个位名份条只张台辆架艘颗棵件次种些这那每各某一二三四五六七八九十')


def load_cmn():
    table = defaultdict(list)
    for line in open(CMN, encoding='utf-8'):
        p = line.rstrip('\n').split('\t')
        if len(p) < 3 or p[0].startswith('# '):
            continue
        term = p[2].strip().split('+')[0]
        if term:
            table[p[0].strip()].append(term)
    return table


def main():
    jieba.setLogLevel(20)
    cmn = load_cmn()
    data = json.load(open(WORDS, encoding='utf-8'))
    words = data['words']
    by_word = {w['word'].lower(): w for w in words}

    def cn_synset(s):
        return cmn.get(f'{s.offset():08d}-{s.pos()}', [])

    def overlap(s, own):
        return max((len(set(c) & set(o)) for c in cn_synset(s) for o in own), default=0)

    def clean(items, own):
        out, seen = [], set()
        for s in items:
            s = (s or '').strip()
            if not s or not CN.match(s) or s in own or s in seen:
                continue
            seen.add(s)
            out.append(s)
        return out

    def all_synonyms(w):
        """与 fill_syn_ant.py 相同的选义项办法，但不截断到 4 个。"""
        low = w['word'].strip().lower()
        own = set(w.get('meanings') or [])
        ss = wn.synsets(low)
        if not ss:
            return []
        best = max(ss, key=lambda s: overlap(s, own))
        syns = list(cn_synset(best))
        if not syns:
            for lem in best.lemmas():
                if lem.name().lower() == low:
                    continue
                cw = by_word.get(lem.name().lower())
                c = cw['meanings'][0] if cw and cw.get('meanings') else None
                if c and overlap(best, {c}):
                    syns.append(c)
        return clean(syns, own)

    def bold_phrases(w):
        text = (w.get('exampleCn') or '').strip()
        if not text:
            return []
        cands = set(w.get('synonyms') or [])
        cands.update(w.get('meanings') or [])
        for s in w.get('senses') or []:
            cands.update(s.get('texts') or [])
        cands.update(all_synonyms(w))
        cands = {c.strip() for c in cands if c.strip() and CJK.search(c)}

        # 1) 释义/近义里两字以上的片段出现在例句里；重叠时取更长的一段。
        ranges = []
        for c in cands:
            for length in range(len(c), 1, -1):
                for i in range(0, len(c) - length + 1):
                    piece = c[i:i + length]
                    if not CJK.search(piece):
                        continue
                    at = text.find(piece)
                    while at >= 0:
                        ranges.append((at, at + length))
                        at = text.find(piece, at + 1)
        ranges.sort(key=lambda r: (-(r[1] - r[0]), r[0]))
        picked = []
        for r in ranges:
            if not any(r[0] < p[1] and p[0] < r[1] for p in picked):
                picked.append(r)

        # 2) 两字以上没命中时，才考虑单个字。只收整词本身、以该字开头的词，
        #    或量词/指示词 + 该字（如「一本书」里的「书」），避免把「件」单独加粗。
        if not picked:
            tokens = set(jieba.cut_for_search(text))
            occ = []
            for t in tokens:
                at = text.find(t)
                while at >= 0:
                    occ.append((at, at + len(t)))
                    at = text.find(t, at + 1)
            chars = set()
            for c in cands:
                for ch in c:
                    if CJK.match(ch) and ch not in STOP:
                        chars.add(ch)
            for i, ch in enumerate(text):
                if ch not in chars:
                    continue
                cover = [(a, b) for a, b in occ if a <= i < b]
                if not cover:
                    continue
                choices = []
                for a, b in cover:
                    if a == i:
                        choices.append((a, b))
                    elif b == i + 1:
                        s = a
                        while s < i and text[s] in CLASS:
                            s += 1
                        if s == i:
                            choices.append((s, b))
                if choices:
                    picked.append(max(choices, key=lambda x: (x[1] - x[0], x[0])))

        picked = sorted(set(picked))
        merged = []
        for a, b in picked:
            if merged and a <= merged[-1][1]:
                merged[-1] = (merged[-1][0], max(merged[-1][1], b))
            else:
                merged.append((a, b))
        return [text[a:b] for a, b in merged]

    hints = {}
    for w in words:
        hs = bold_phrases(w)
        if hs:
            hints[str(w['id'])] = hs
    json.dump({'version': 1, 'hints': hints},
              open(OUT, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('words', len(words), 'hints', len(hints), 'bytes', __import__('os').path.getsize(OUT))


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""给缺 emoji 的词从同义词继承一个 emoji。

规则：WordNet 同义词集里的 lemma 已经有 emoji，且两边的中文释义有
两个字以上的连续片段重合（靠释义重叠挡掉 bear→🐻 这类多义误配）。
没有 emoji 的词保持首字母色块。
"""
from __future__ import annotations
import json
import os

from nltk.corpus import wordnet as wn

ROOT = '/root/workspace/isle_word'
WORDS = os.path.join(ROOT, 'assets/data/words.json')


def texts(w: dict) -> set[str]:
    out = set(w.get('meanings') or [])
    for g in w.get('senses') or []:
        out.update(g.get('texts') or [])
    return out


def overlap(a: set[str], b: set[str]) -> bool:
    for x in a:
        for y in b:
            for i in range(len(x) - 1):
                if x[i:i + 2] in y:
                    return True
    return False


def main() -> None:
    data = json.load(open(WORDS, encoding='utf-8'))
    words = data['words']
    by_word = {w['word'].lower(): w for w in words}
    have = {w['word'].lower(): w['emoji'] for w in words if w.get('emoji')}
    changed = 0
    for w in words:
        if w.get('emoji'):
            continue
        word = w['word'].lower()
        target = texts(w)
        found = None
        for syn in wn.synsets(word)[:4]:
            for lemma in syn.lemma_names():
                base = lemma.split('.')[0].lower().replace('_', ' ')
                if base == word or base not in have:
                    continue
                src = by_word.get(base)
                if src is None:
                    continue
                if overlap(target, texts(src)):
                    found = have[base]
                    break
            if found:
                break
        if found:
            w['emoji'] = found
            changed += 1
    data['version'] = 7
    with open(WORDS, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    total = sum(1 for w in words if w.get('emoji'))
    print(f'继承 {changed}，现在有 emoji {total} / {len(words)}')


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""给词库补词性（pos 字段）。

来源优先级：
1. 手工表（功能词、WordNet 里没有的派生词）；
2. WordNet：按 synset 数量取前两个词性，映射成 n. / v. / adj. / adv.；
3. 后缀兜底：-ly → adv.，-less/-able/-ful/-ous → adj.，-tion/-ment/-ness → n.。
一个词最多保留两个词性，空格分隔，例如 "n. v."。
"""
from __future__ import annotations
import json
import os
from collections import Counter

from nltk.corpus import wordnet as wn

ROOT = '/root/workspace/isle_word'
WORDS = os.path.join(ROOT, 'assets/data/words.json')

POS_MAP = {'n': 'n.', 'v': 'v.', 'a': 'adj.', 's': 'adj.', 'r': 'adv.'}

MANUAL = {
    'groundlessly': 'adv.',
    'repave': 'v.',
    'unaffordable': 'adj.',
    'reframe': 'v.',
    'via': 'prep.',
    'against': 'prep.',
    'although': 'conj.',
    'among': 'prep.',
    'amongst': 'prep.',
    'and': 'conj.',
    'anybody': 'pron.',
    'anyone': 'pron.',
    'anything': 'pron.',
    'because': 'conj.',
    'beside': 'prep.',
    'besides': 'prep.',
    'but': 'conj.',
    'however': 'adv.',
    'if': 'conj.',
    'nor': 'conj.',
    'or': 'conj.',
    'since': 'conj.',
    'so': 'conj.',
    'than': 'conj.',
    'that': 'pron.',
    'then': 'adv.',
    'therefore': 'adv.',
    'though': 'conj.',
    'unless': 'conj.',
    'until': 'conj.',
    'whether': 'conj.',
    'while': 'conj.',
    'who': 'pron.',
    'whom': 'pron.',
    'whose': 'pron.',
    'yet': 'adv.',
    'could': 'modal v.',
    'should': 'modal v.',
    'ought': 'modal v.',
    'during': 'prep.',
    'for': 'prep.',
    'from': 'prep.',
    'into': 'prep.',
    'of': 'prep.',
    'onto': 'prep.',
    'per': 'prep.',
    'to': 'prep.',
    'towards': 'prep.',
    'versus': 'prep.',
    'amid': 'prep.',
    'else': 'adv.',
    'fro': 'adv.',
    'how': 'adv.',
    'whereby': 'adv.',
    'everybody': 'pron.',
    'everyone': 'pron.',
    'everything': 'pron.',
    'her': 'pron.',
    'hers': 'pron.',
    'herself': 'pron.',
    'him': 'pron.',
    'himself': 'pron.',
    'his': 'pron.',
    'itself': 'pron.',
    'my': 'pron.',
    'myself': 'pron.',
    'oneself': 'pron.',
    'our': 'pron.',
    'ours': 'pron.',
    'ourselves': 'pron.',
    'what': 'pron.',
    'whoever': 'pron.',
    'whichever': 'pron.',
    'whilst': 'conj.',
    'whereas': 'conj.',
    'inasmuch': 'conj.',
    'reservior': 'n.',
    'entrepreneurship': 'n.',
    'cropland': 'n.',
    'underfunded': 'adj.',
    'underrepresented': 'adj.',
}


def suffix_pos(word: str) -> str:
    w = word.lower()
    for suf, tag in (
        ('ly', 'adv.'), ('less', 'adj.'), ('able', 'adj.'), ('ful', 'adj.'),
        ('ous', 'adj.'), ('ive', 'adj.'), ('al', 'adj.'), ('ic', 'adj.'),
        ('tion', 'n.'), ('sion', 'n.'), ('ment', 'n.'), ('ness', 'n.'),
        ('ity', 'n.'), ('ance', 'n.'), ('ence', 'n.'),
        ('ize', 'v.'), ('ise', 'v.'), ('ify', 'v.'),
    ):
        if w.endswith(suf) and len(w) > len(suf) + 2:
            return tag
    return ''


def wordnet_pos(word: str) -> str:
    synsets = wn.synsets(word)
    if not synsets:
        return ''
    cnt = Counter(s.pos() for s in synsets)
    tags = []
    for p, _ in cnt.most_common(2):
        tag = POS_MAP.get(p)
        if tag and tag not in tags:
            tags.append(tag)
    return ' '.join(tags)


def main() -> None:
    data = json.load(open(WORDS, encoding='utf-8'))
    words = data['words']
    empty = []
    for w in words:
        raw = w['word']
        pos = MANUAL.get(raw.lower()) or wordnet_pos(raw) or suffix_pos(raw)
        w['pos'] = pos
        if not pos:
            empty.append(raw)
    data['version'] = 5
    with open(WORDS, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    filled = sum(1 for w in words if w['pos'])
    print(f'总词数 {len(words)}，有词性 {filled}，缺 {len(empty)}')
    if empty:
        print('缺样例', empty[:12])
    from collections import Counter as C
    print('分布', C(w['pos'] for w in words).most_common(8))


if __name__ == '__main__':
    main()

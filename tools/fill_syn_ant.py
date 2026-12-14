#!/usr/bin/env python3
"""用离线 WordNet + 中文 Open Wordnet(COW) 补全词库的近义词 / 反义词。

数据：/root/nltk_data/corpora/wordnet（WordNet 3.0）
      /root/nltk_data/corpora/omw-1.4/cow/wn-data-cmn.tab（中文词，格式 offset-pos \\t cmn:lemma \\t 词）

做法：
- id<=30 的手工词保留原值。
- 每个词先取最相关的 1 个 synset（与自身中文释义共享汉字最多的），
  从该 synset 的中文 lemma 和其它英文 lemma（映射成词库内中文释义）里取近义；
- 反义取所有 synset 的 antonym 关系，同样映射成中文；
- 过滤：中文 2~6 字、纯汉字（允许“的”结尾）、不与自身释义重叠、去重、各最多 4 个。
"""
import json
import re
import sys
from collections import OrderedDict, defaultdict

from nltk.corpus import wordnet as wn

PATH = sys.argv[1] if len(sys.argv) > 1 else '/root/workspace/isle_word/assets/data/words.json'
CMN = '/root/nltk_data/corpora/omw-1.4/cow/wn-data-cmn.tab'
CN = re.compile(r'^[\u4e00-\u9fff]{2,6}$')
STOP = ('的', '了', '地', '着', '很', '是')


def load_cmn():
    m = defaultdict(list)
    for line in open(CMN, encoding='utf-8'):
        p = line.rstrip('\n').split('\t')
        if len(p) < 3 or '# ' == p[0][:2]:
            continue
        key = p[0].strip()          # 00001740-a
        term = p[2].strip()
        if not term:
            continue
        term = term.split('+')[0]   # 可以+的 -> 可以
        if term:
            m[key].append(term)
    return m


def main():
    cmn = load_cmn()
    data = json.load(open(PATH, encoding='utf-8'), object_pairs_hook=OrderedDict)
    words = data['words']
    by_word = {w['word'].lower(): w for w in words}

    def cn_english(name):
        w = by_word.get(name.lower())
        if w and w.get('meanings'):
            return w['meanings'][0]
        return None

    def cn_synset(s):
        key = f'{s.offset():08d}-{s.pos()}'
        return cmn.get(key, [])

    def overlap(s, own):
        score = 0
        for c in cn_synset(s):
            for o in own:
                score = max(score, len(set(c) & set(o)))
        return score

    def clean(items, own):
        out, seen = [], set()
        for s in items:
            s = (s or '').strip()
            if not s or not CN.match(s) or s in own or s in seen:
                continue
            seen.add(s)
            out.append(s)
        return out

    stat = {'syn': 0, 'ant': 0, 'none': 0}
    for w in words:
        if w['id'] <= 30:
            continue
        low = w['word'].strip().lower()
        own = set(w.get('meanings') or [])
        ss = wn.synsets(low)
        if not ss:
            stat['none'] += 1
            continue

        # 最相关的一个 synset 提供近义，避免词性串味
        best = max(ss, key=lambda s: overlap(s, own))
        syns = list(cn_synset(best))
        if not syns:
            # 中文词网没收录这个词义时，退回到同义集里的英文词（要求释义与自身有重叠）
            for l in best.lemmas():
                if l.name().lower() == low:
                    continue
                c = cn_english(l.name())
                if c and overlap(best, {c}):
                    syns.append(c)

        ants = []
        for s in ss:
            for l in s.lemmas():
                for a in l.antonyms():
                    c = cn_english(a.name())
                    if not c:
                        # 反义词不在词库里时，取它最常见义项的中文词网词
                        ass = wn.synsets(a.name().lower())
                        if ass:
                            c = (cn_synset(ass[0]) or [None])[0]
                    if c:
                        ants.append(c)

        syns = clean(syns, own)
        ants = clean(ants, own)
        aset = set(ants)
        syns = [x for x in syns if x not in aset]
        w['synonyms'] = syns[:4]
        w['antonyms'] = ants[:4]
        if syns:
            stat['syn'] += 1
        if ants:
            stat['ant'] += 1

    json.dump(data, open(PATH, 'w', encoding='utf-8'),
              ensure_ascii=False, separators=(',', ':'))
    print('done', len(words), stat)


if __name__ == '__main__':
    main()

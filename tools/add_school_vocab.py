#!/usr/bin/env python3
"""把小学、初中、高中词书并入 words.json。

- 小学：PEP 人教版小学英语三到六年级 8 册（PEPXiaoXue*.zip）
- 初中：中考必备词汇（1521164647926_ChuZhong_2.zip）
- 高中：高中英语词汇（1521164675301_GaoZhong_2.zip）

已存在的词只追加「小学 / 初中 / 高中」标签，不改它原有的释义和例句；
新词合并各学段同一词条的释义、词性、音标和例句，按首次出现的顺序接到词库末尾。
"""
import json
import os
import re
import shutil
import zipfile

ROOT = '/root/workspace/isle_word'
WORDS = os.path.join(ROOT, 'assets/data/words.json')
RAW = os.path.join(ROOT, 'tools/vocab_raw')

BOOKS = [
    ('小学', [
        '1521164661774_PEPXiaoXue3_1.zip',
        '1521164656604_PEPXiaoXue3_2.zip',
        '1521164677447_PEPXiaoXue4_1.zip',
        '1521164663086_PEPXiaoXue4_2.zip',
        '1530101080610_PEPXiaoXue5_1.zip',
        '1530101073491_PEPXiaoXue5_2.zip',
        '1530101075331_PEPXiaoXue6_1.zip',
        '1521164632445_PEPXiaoXue6_2.zip',
    ]),
    ('初中', ['1521164647926_ChuZhong_2.zip']),
    ('高中', ['1521164675301_GaoZhong_2.zip']),
]
TAG_ORDER = ['小学', '初中', '高中']

POS_ALIAS = {
    'n': 'n.', 'v': 'v.', 'vt': 'v.', 'vi': 'v.', 'adj': 'adj.', 'a': 'adj.',
    'adv': 'adv.', 'ad': 'adv.', 'prep': 'prep.', 'conj': 'conj.',
    'pron': 'pron.', 'num': 'num.', 'aux': 'aux.', 'int': 'int.',
    'art': 'art.', 'modal': 'modal v.',
}
POS_ORDER = ['n.', 'v.', 'adj.', 'adv.', 'prep.', 'conj.', 'pron.', 'num',
             'aux.', 'int.', 'art.', 'modal v.']
LEAD_POS = re.compile(r'^[a-z]{1,5}\.\s*')
ANNOT = re.compile(r'（[^）]*）|\([^)]*\)|\[[^\]]*\]')
CJK = re.compile(r'[\u4e00-\u9fff]')

# 个别缩写词在原始词书里给的是技术义项，学校词表里需要的是常用义项。
MANUAL = {
    'dr': {'meanings': ['医生', '博士'],
           'senses': [{'pos': 'n.', 'texts': ['医生', '博士']}], 'pos': 'n.'},
    'un': {'meanings': ['联合国'],
           'senses': [{'pos': 'n.', 'texts': ['联合国']}], 'pos': 'n.'},
    'vcd': {'meanings': ['视频高密光盘'],
            'senses': [{'pos': 'n.', 'texts': ['视频高密光盘']}], 'pos': 'n.'},
}


def read_book(path):
    rows = []
    with zipfile.ZipFile(path) as z:
        for n in z.namelist():
            if not n.endswith('.json'):
                continue
            for line in z.read(n).decode('utf-8', 'replace').splitlines():
                line = line.strip()
                if not line:
                    continue
                try:
                    rows.append(json.loads(line))
                except Exception:
                    pass
    return rows


def clean_texts(raw):
    raw = LEAD_POS.sub('', (raw or '').strip())
    raw = ANNOT.sub('', raw)
    out = []
    for part in re.split(r'[，,、;；/]', raw):
        part = part.strip(' 。.()（）[]…')
        if not part or len(part) > 12 or not CJK.search(part):
            continue
        if part not in out:
            out.append(part)
    return out


def phonetic_of(entries):
    for e in entries:
        c = e.get('content', {}).get('word', {}).get('content', {})
        ph = (c.get('usphone') or c.get('ukphone') or '').strip()
        if ph:
            return ph if ph.startswith('/') else '/' + ph + '/'
    return ''


def example_of(entries, word):
    pairs = []
    for e in entries:
        c = e.get('content', {}).get('word', {}).get('content', {})
        for s in (c.get('sentence') or {}).get('sentences') or []:
            en = (s.get('sContent') or '').strip()
            cn = (s.get('sCn') or '').strip()
            if en:
                pairs.append((en, cn))
    if not pairs:
        return '', ''
    for en, cn in pairs:
        if word.lower() in en.lower() and 8 <= len(en) <= 90:
            return en, cn
    for en, cn in pairs:
        if cn:
            return en, cn
    return pairs[0]


def add_tags(tag, new_tags):
    parts = [p for p in (tag or '').split('·') if p]
    for t in TAG_ORDER:
        if t in new_tags and t not in parts:
            parts.append(t)
    return '·'.join(parts)


def main():
    src = json.load(open(WORDS, encoding='utf-8'))
    words = src['words']
    by_lower = {w['word'].lower(): w for w in words}
    next_id = max(w['id'] for w in words) + 1

    # 按学段顺序收集词条；相同小写词形（例如 May / may）按一个词处理。
    records = {}
    for tag, files in BOOKS:
        for fn in files:
            path = os.path.join(RAW, fn)
            if not os.path.exists(path):
                print('missing', fn)
                continue
            for e in read_book(path):
                head = (e.get('headWord') or '').strip()
                if not head:
                    continue
                key = head.lower()
                if key not in records:
                    records[key] = {'word': head, 'tags': set(), 'entries': []}
                records[key]['tags'].add(tag)
                records[key]['entries'].append(e)

    added = 0
    phrases = 0
    existing_tagged = 0
    no_mean = []
    no_example = []
    no_phonetic = []

    for key, rec in records.items():
        if key in by_lower:
            w = by_lower[key]
            old = w.get('tag', '')
            w['tag'] = add_tags(old, rec['tags'])
            if w['tag'] != old:
                existing_tagged += 1
            continue

        meanings = []
        buckets = {}
        for e in rec['entries']:
            c = e.get('content', {}).get('word', {}).get('content', {})
            for t in c.get('trans') or []:
                texts = clean_texts(t.get('tranCn') or '')
                for x in texts:
                    if x not in meanings:
                        meanings.append(x)
                pos = POS_ALIAS.get((t.get('pos') or '').strip().lower())
                if pos and texts:
                    slot = buckets.setdefault(pos, [])
                    for x in texts:
                        if x not in slot:
                            slot.append(x)

        senses = []
        for pos in POS_ORDER:
            texts = buckets.get(pos)
            if texts:
                senses.append({'pos': pos, 'texts': texts[:4]})
                if len(senses) >= 4:
                    break
        pos_text = ' '.join(s['pos'] for s in senses)
        meanings = meanings[:6]

        manual = MANUAL.get(key)
        if manual:
            meanings = list(manual['meanings'])
            senses = [dict(s) for s in manual.get('senses', [])]
            pos_text = manual.get('pos', pos_text)
        if not meanings:
            no_mean.append(rec['word'])

        word = rec['word']
        ex, excn = example_of(rec['entries'], word)
        if not ex:
            no_example.append(word)
        ph = phonetic_of(rec['entries'])
        if not ph:
            no_phonetic.append(word)
        if ' ' in word:
            phrases += 1

        words.append({
            'id': next_id,
            'word': word,
            'phonetic': ph,
            'meanings': meanings,
            'synonyms': [],
            'antonyms': [],
            'hasImage': False,
            'image': '',
            'tag': '·'.join(t for t in TAG_ORDER if t in rec['tags']),
            'example': ex,
            'exampleCn': excn,
            'emoji': '',
            'pos': pos_text,
            'senses': senses,
        })
        next_id += 1
        added += 1

    src['version'] = 11
    src['source'] = 'kajweb/dict (CET4 / CET6 / KaoYan / 小学 / 初中 / 高中) + CLDR emoji 手工映射'
    shutil.copyfile(WORDS, '/tmp/words-before-school.json')
    with open(WORDS, 'w', encoding='utf-8') as f:
        json.dump(src, f, ensure_ascii=False, separators=(',', ':'))

    print('total', len(words), 'added', added, 'phrases', phrases,
          'existing tagged', existing_tagged)
    print('tag counts',
          {t: sum(t in w.get('tag', '') for w in words) for t in TAG_ORDER})
    print('no meaning', len(no_mean), no_mean[:20])
    print('no example', len(no_example), 'no phonetic', len(no_phonetic))
    print('size MB', round(os.path.getsize(WORDS) / 1e6, 3))


if __name__ == '__main__':
    main()

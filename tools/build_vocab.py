#!/usr/bin/env python3
"""把 kajweb/dict 的四六级、考研词书合并成 IsleWord 的 words.json。

- 保留原有 30 个示例词（含配图）的 id 不变，新词从 31 开始；
- 释义取 trans[].tranCn，按标点拆成短语；
- 例句优先选包含目标词的那条；
- 同义词用「共享释义」的其它词反推中文近义，最多 4 个。
"""
from __future__ import annotations
import json, re, zipfile, glob, os

ROOT = '/root/workspace/isle_word'
RAW = os.path.join(ROOT, 'tools/vocab_raw')
BOOKS = {
    'CET4': ['CET4_1.zip', 'CET4_2.zip', 'CET4_3.zip'],
    'CET6': ['CET6_1.zip', 'CET6_2.zip', '1521164633851_CET6_3.zip'],
    '考研': ['KaoYan_1.zip', 'KaoYan_2.zip'],
}
POS = re.compile(r'^[a-z]{1,5}\.\s*')
CJK = re.compile(r'[\u4e00-\u9fff]')


def read_book(path):
    rows = []
    with zipfile.ZipFile(path) as z:
        for n in z.namelist():
            if not n.endswith('.json'):
                continue
            for line in z.read(n).decode('utf-8').splitlines():
                line = line.strip()
                if not line:
                    continue
                try:
                    rows.append(json.loads(line))
                except Exception:
                    pass
    return rows


def meanings_of(entry):
    content = entry.get('content', {}).get('word', {}).get('content', {})
    out = []
    for t in content.get('trans', []) or []:
        raw = (t.get('tranCn') or '').strip()
        if not raw:
            continue
        raw = POS.sub('', raw)
        for part in re.split(r'[，,、;；/]', raw):
            part = part.strip(' 。.()（）[]')
            if not part or len(part) > 12:
                continue
            if not CJK.search(part):
                continue
            if part not in out:
                out.append(part)
    return out[:6]


def example_of(entry, word):
    content = entry.get('content', {}).get('word', {}).get('content', {})
    sents = (content.get('sentence') or {}).get('sentences') or []
    best = None
    for s in sents:
        en = (s.get('sContent') or '').strip()
        cn = (s.get('sCn') or '').strip()
        if not en:
            continue
        if best is None:
            best = (en, cn)
        if word.lower() in en.lower() and 8 <= len(en) <= 90:
            return en, cn
    return best or ('', '')


def phonetic_of(entry):
    content = entry.get('content', {}).get('word', {}).get('content', {})
    ph = (content.get('usphone') or content.get('ukphone') or '').strip()
    if not ph:
        return ''
    if not ph.startswith('/'):
        ph = '/' + ph + '/'
    return ph


def main():
    old = json.load(open(os.path.join(ROOT, 'assets/data/words.json'), encoding='utf-8'))
    base_words = old['words'] if isinstance(old, dict) else old
    words = []
    seen = set()
    for w in base_words:
        words.append(w)
        seen.add(w['word'].lower())

    # 先收集所有书里的词，按标签合并
    entries = {}
    order = []
    for tag, files in BOOKS.items():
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
                if key not in entries:
                    entries[key] = {'entry': e, 'tags': set()}
                    order.append(key)
                entries[key]['tags'].add(tag)

    shared = {}  # 释义短语 -> 出现的词（小写）
    for key, item in entries.items():
        for m in meanings_of(item['entry']):
            shared.setdefault(m, set()).add(key)

    nid = len(words) + 1
    added = 0
    skipped = 0
    for key in order:
        if key in seen:
            continue
        item = entries[key]
        e = item['entry']
        ms = meanings_of(e)
        if not ms:
            skipped += 1
            continue
        en, cn = example_of(e, key)
        synos = []
        for m in ms:
            for other in shared.get(m, ()):
                if other == key or other in seen:
                    continue
                oms = meanings_of(entries[other]['entry'])
                for om in oms:
                    if om not in ms and om not in synos:
                        synos.append(om)
        words.append({
            'id': nid,
            'word': e['headWord'].strip(),
            'phonetic': phonetic_of(e),
            'meanings': ms,
            'synonyms': synos[:4],
            'antonyms': [],
            'hasImage': False,
            'image': '',
            'tag': '·'.join(sorted(item['tags'])),
            'example': en,
            'exampleCn': cn,
        })
        nid += 1
        added += 1

    out = {
        'version': 2,
        'source': 'kajweb/dict (CET4 / CET6 / KaoYan)',
        'words': words,
    }
    dst = os.path.join(ROOT, 'assets/data/words.json')
    json.dump(out, open(dst, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
    print('total', len(words), 'added', added, 'skipped(no meaning)', skipped)
    print('size', os.path.getsize(dst) / 1e6, 'MB')
    no_ex = sum(1 for w in words if not w.get('example'))
    print('no example', no_ex)


if __name__ == '__main__':
    main()

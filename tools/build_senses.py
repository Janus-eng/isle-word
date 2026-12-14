#!/usr/bin/env python3
"""按词性拆分释义，写入 senses 字段。

源数据是 kajweb/dict 的 CET4 / CET6 / KaoYan 词书 zip（tools/vocab_raw），
每条 trans 自带 pos 和 tranCn。这里把同一个词的释义按词性分组，
生成 [{"pos": "v.", "texts": ["放弃", "抛弃"]}, {"pos": "n.", "texts": ["放任"]}]。

原来的 meanings（扁平列表）保持不动：判分和进度都挂在它上面。
"""
from __future__ import annotations
import json
import os
import re
import zipfile
import glob

ROOT = '/root/workspace/isle_word'
RAW = os.path.join(ROOT, 'tools/vocab_raw')
WORDS = os.path.join(ROOT, 'assets/data/words.json')

POS_ALIAS = {
    'n': 'n.', 'v': 'v.', 'vt': 'v.', 'vi': 'v.', 'adj': 'adj.', 'a': 'adj.',
    'adv': 'adv.', 'ad': 'adv.', 'prep': 'prep.', 'conj': 'conj.',
    'pron': 'pron.', 'num': 'num.', 'aux': 'aux.', 'int': 'int.',
    'art': 'art.', 'modal': 'modal v.',
}
POS_ORDER = ['n.', 'v.', 'adj.', 'adv.', 'prep.', 'conj.', 'pron.', 'num',
             'aux.', 'int.', 'art.', 'modal v.']
LEAD_POS = re.compile(r'^[a-z]{1,5}\.\s*')
CJK = re.compile(r'[\u4e00-\u9fff]')
MAX_TEXT_LEN = 14
MAX_PER_POS = 4
MAX_POS = 4


def clean_texts(raw: str) -> list[str]:
    raw = LEAD_POS.sub('', (raw or '').strip())
    out = []
    for part in re.split(r'[，,、;；/]', raw):
        part = part.strip(' 。.()（）[]')
        if not part or len(part) > MAX_TEXT_LEN:
            continue
        if not CJK.search(part):
            continue
        if part not in out:
            out.append(part)
    return out


def collect() -> dict[str, dict[str, list[str]]]:
    table: dict[str, dict[str, list[str]]] = {}
    for path in sorted(glob.glob(os.path.join(RAW, '*.zip'))):
        name = os.path.basename(path)
        if not any(k in name for k in ('CET4', 'CET6', 'KaoYan')):
            continue
        # CET4luan / CET6luan / KaoYanluan 是乱序版，内容重复，跳过。
        if 'luan' in name:
            continue
        with zipfile.ZipFile(path) as z:
            for entry in z.namelist():
                if not entry.endswith('.json'):
                    continue
                for line in z.read(entry).decode('utf-8').splitlines():
                    line = line.strip()
                    if not line:
                        continue
                    try:
                        row = json.loads(line)
                    except Exception:
                        continue
                    head = (row.get('headWord') or '').strip()
                    if not head or ' ' in head:
                        continue
                    content = row.get('content', {}).get('word', {}).get('content', {})
                    key = head.lower()
                    bucket = table.setdefault(key, {})
                    for t in content.get('trans') or []:
                        pos = POS_ALIAS.get((t.get('pos') or '').strip().lower())
                        if not pos:
                            continue
                        texts = clean_texts(t.get('tranCn') or '')
                        if not texts:
                            continue
                        slot = bucket.setdefault(pos, [])
                        for x in texts:
                            if x not in slot:
                                slot.append(x)
    return table


def main() -> None:
    table = collect()
    data = json.load(open(WORDS, encoding='utf-8'))
    filled = 0
    for w in data['words']:
        bucket = table.get(w['word'].lower())
        if not bucket:
            w['senses'] = []
            continue
        senses = []
        for pos in POS_ORDER:
            texts = bucket.get(pos)
            if not texts:
                continue
            senses.append({'pos': pos, 'texts': texts[:MAX_PER_POS]})
            if len(senses) >= MAX_POS:
                break
        w['senses'] = senses
        if senses:
            filled += 1
    data['version'] = 6
    with open(WORDS, 'w', encoding='utf-8') as f:
        json.dump(data, f, ensure_ascii=False, separators=(',', ':'))
    print(f'有分组的词 {filled} / {len(data["words"])}')
    for w in data['words'][:5]:
        print(w['word'], '->', [(s['pos'], s['texts']) for s in w['senses']])


if __name__ == '__main__':
    main()

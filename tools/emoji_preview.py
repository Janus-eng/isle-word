#!/usr/bin/env python3
"""生成可离线打开的 emoji 预览页。

从 assets/data/words.json 读取词库，输出一个单文件 HTML：
- 按词表筛选、按英文/音标/释义搜索
- 可直接在输入框里改 emoji，修改保存在浏览器本地
- 一键复制 / 下载修改清单（word: emoji），方便批量写回词库

用法：python3 tools/emoji_preview.py [输出路径]
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORDS = ROOT / 'assets/data/words.json'
OUT = Path('/sdcard/Download/DSH-Go/IsleWord-emoji-preview.html')


def pos_meanings(w):
    senses = w.get('senses') or []
    if senses:
        return '　'.join(
            f"{s.get('pos', '')} {'；'.join(s.get('texts') or [])}".strip()
            for s in senses)
    meanings = '；'.join(w.get('meanings') or [])
    return f"{w.get('pos', '')} {meanings}".strip()


def main():
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else OUT
    data = json.loads(WORDS.read_text(encoding='utf-8'))
    words = data['words']
    records = [{
        'w': w['word'],
        'p': w.get('phonetic', ''),
        'm': pos_meanings(w),
        'e': w.get('emoji', ''),
        't': w.get('tag', ''),
    } for w in words]
    payload = json.dumps(records, ensure_ascii=False, separators=(',', ':'))
    payload = payload.replace('</', '<\\/')
    total = len(records)
    have = sum(1 for r in records if r['e'])
    html = TEMPLATE.replace('__DATA__', payload)
    html = html.replace('__TOTAL__', str(total)).replace('__HAVE__', str(have))
    html = html.replace('__EMPTY__', str(total - have))
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(html, encoding='utf-8')
    print(f'{out}  {out.stat().st_size} bytes  total={total} emoji={have}')


TEMPLATE = r'''<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>IsleWord emoji 预览</title>
<style>
:root { --paper: #f5f1e8; --card: #fffdf8; --ink: #21313a; --muted: #7b8a8f;
        --line: #e3dccd; --green: #3f6c5f; --green-soft: #e2ece7; }
* { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
html, body { margin: 0; }
body { background: var(--paper); color: var(--ink); padding-bottom: 86px;
       font-family: -apple-system, "Noto Sans SC", "PingFang SC", "Microsoft YaHei", sans-serif; }
header { padding: 16px 14px 12px; }
h1 { margin: 0 0 4px; font-size: 20px; }
.stats { color: var(--muted); font-size: 12px; line-height: 1.5; }
.warn { margin-top: 6px; background: #fbeccd; color: #8a5a0f; border: 1px solid #eed7a5;
        border-radius: 9px; padding: 7px 9px; font-size: 12px; line-height: 1.5; }
.searchbar { display: flex; gap: 8px; margin: 12px 0 8px; }
.searchbar input { flex: 1; min-width: 0; padding: 10px 12px; font-size: 15px;
                   border: 1px solid var(--line); border-radius: 12px; background: var(--card);
                   color: var(--ink); outline: none; }
.searchbar input:focus { border-color: var(--green); }
.clear { border: 1px solid var(--line); background: var(--card); border-radius: 12px;
         padding: 0 12px; font-size: 14px; color: var(--muted); }
.chips { display: flex; flex-wrap: wrap; gap: 6px; margin: 6px 0; }
.chip { border: 1px solid var(--line); background: var(--card); color: var(--ink);
        border-radius: 999px; padding: 6px 11px; font-size: 13px; }
.chip.on { background: var(--green); border-color: var(--green); color: #fff; }
.chip.small { font-size: 12px; padding: 5px 10px; }
.rowline { display: flex; justify-content: space-between; align-items: center;
           gap: 8px; margin-top: 8px; }
#count { color: var(--muted); font-size: 12px; }
.sortbtn { border: 1px solid var(--line); background: var(--card); color: var(--ink);
           border-radius: 9px; padding: 5px 9px; font-size: 12px; }
main { padding: 0 10px; }
.card { display: flex; gap: 10px; align-items: center; background: var(--card);
        border: 1px solid var(--line); border-radius: 14px; padding: 10px 11px;
        margin-bottom: 8px; }
.card.changed { border-color: #c8953c; box-shadow: 0 0 0 1px #c8953c inset; }
.glyph { width: 66px; min-height: 62px; flex: none; display: flex; align-items: center;
         justify-content: center; background: var(--green-soft); border-radius: 12px;
         line-height: 1.1; text-align: center; overflow: hidden; }
.glyph.empty { background: #f0ece2; color: #a8b0b2; font-size: 26px; }
.meta { flex: 1; min-width: 0; }
.top { display: flex; align-items: baseline; flex-wrap: wrap; gap: 6px; }
.word { font-size: 17px; font-weight: 700; }
.phon { color: var(--muted); font-size: 12px; }
.tag { font-size: 11px; color: var(--green); background: var(--green-soft);
       border-radius: 6px; padding: 1px 6px; }
.mean { font-size: 12.5px; color: #4d5d63; margin-top: 2px; line-height: 1.45;
        display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; overflow: hidden; }
.editrow { display: flex; align-items: center; gap: 6px; margin-top: 6px; }
.editrow label { font-size: 11px; color: var(--muted); }
.editrow input { width: 104px; border: 1px solid var(--line); border-radius: 9px;
                 padding: 4px 7px; font-size: 20px; text-align: center; background: #fff;
                 color: var(--ink); outline: none; }
.editrow input:focus { border-color: var(--green); }
.badge { display: none; font-size: 11px; color: #a56a12; background: #fbeccd;
         border-radius: 6px; padding: 1px 6px; }
.card.changed .badge { display: inline-block; }
.more { display: block; width: 100%; margin: 4px 0 14px; padding: 12px;
        border: 1px dashed #c9c2b4; background: transparent; border-radius: 12px;
        color: var(--green); font-size: 14px; }
.emptyhint { text-align: center; color: var(--muted); padding: 30px 0; font-size: 14px; }
/* 底部修改栏 */
#bar { position: fixed; left: 0; right: 0; bottom: 0; z-index: 20;
       background: rgba(255,253,248,.96); border-top: 1px solid var(--line);
       padding: 10px 14px calc(10px + env(safe-area-inset-bottom));
       display: flex; justify-content: space-between; align-items: center; gap: 10px;
       backdrop-filter: blur(8px); }
#barcount { font-size: 13px; color: var(--muted); }
#openpanel { border: 0; background: var(--green); color: #fff; border-radius: 11px;
             padding: 10px 16px; font-size: 14px; }
#toTop { position: fixed; right: 14px; bottom: 74px; z-index: 19; width: 38px; height: 38px;
         border-radius: 50%; border: 1px solid var(--line); background: var(--card);
         color: var(--muted); font-size: 16px; box-shadow: 0 2px 8px rgba(0,0,0,.08); }
#panel { position: fixed; left: 0; right: 0; bottom: 0; z-index: 30;
         background: var(--card); border-top: 1px solid var(--line);
         border-radius: 18px 18px 0 0; padding: 14px 14px calc(16px + env(safe-area-inset-bottom));
         box-shadow: 0 -10px 32px rgba(0,0,0,.18); max-height: 82vh; overflow: auto; }
#panel.hidden { display: none; }
.panelhead { display: flex; justify-content: space-between; align-items: center; margin-bottom: 8px; }
.panelhead b { font-size: 16px; }
.panelhead button { border: 0; background: none; color: var(--muted); font-size: 14px; padding: 6px; }
#changes { width: 100%; min-height: 130px; border: 1px solid var(--line); border-radius: 11px;
           padding: 10px; font: 13px/1.6 ui-monospace, Menlo, Consolas, monospace;
           color: var(--ink); background: #fbf7ee; resize: vertical; }
.actions { display: flex; flex-wrap: wrap; gap: 8px; margin-top: 8px; }
.actions button { border: 1px solid var(--line); background: #fff; color: var(--ink);
                  border-radius: 10px; padding: 8px 12px; font-size: 13px; }
.actions button.primary { background: var(--green); border-color: var(--green); color: #fff; }
.actions button.danger { color: #a14a3c; }
.hint { color: var(--muted); font-size: 12px; line-height: 1.55; margin-top: 8px; }
#flash { position: fixed; left: 50%; bottom: 96px; transform: translateX(-50%);
         background: #21313a; color: #fff; font-size: 13px; padding: 8px 14px;
         border-radius: 999px; z-index: 40; opacity: 0; transition: opacity .2s;
         pointer-events: none; white-space: nowrap; }
#flash.show { opacity: .94; }
</style>
</head>
<body>
<header>
  <h1>IsleWord emoji 预览</h1>
  <div class="stats">词库 __TOTAL__ 词 · <b>__HAVE__</b> 个带 emoji · __EMPTY__ 个空着</div>
  <div id="storewarn" class="warn" hidden>这个浏览器不允许本地保存。请改完点“查看修改 → 下载 JSON”，下次导入这份文件接着改。</div>
  <div class="searchbar">
    <input id="q" placeholder="搜英文、音标或中文释义" autocomplete="off" autocapitalize="off">
    <button class="clear" id="clear">清空</button>
  </div>
  <div class="chips" id="books"></div>
  <div class="chips" id="emojifilter"></div>
  <div class="rowline">
    <span id="count"></span>
    <button class="sortbtn" id="sortbtn">A → Z</button>
  </div>
</header>
<main id="list"></main>
<button id="toTop" aria-label="回到顶部">↑</button>
<div id="bar">
  <span id="barcount">还没有修改</span>
  <button id="openpanel">查看修改</button>
</div>
<div id="panel" class="hidden">
  <div class="panelhead"><b>修改清单</b><button id="closepanel">收起</button></div>
  <textarea id="changes" readonly placeholder="还没有修改。在词条下面的输入框里填写 emoji，或清空表示去掉。"></textarea>
  <div class="actions">
    <button class="primary" id="copy">复制清单</button>
    <button id="download">下载 JSON</button>
    <button id="importbtn">导入 JSON</button>
    <button class="danger" id="clearEdits">清空修改</button>
  </div>
  <input type="file" id="importfile" accept=".json,application/json" hidden>
  <div class="hint">每改一个词会自动保存在这个浏览器里，关掉页面再打开还在。建议隔一段点「下载 JSON」留备份；换浏览器或清过数据后，点「导入 JSON」接着改。每行格式是 <code>word: emoji</code>，复制清单发给我可以批量写回词库并重新打包；emoji 留空表示去掉。</div>
</div>
<div id="flash"></div>
<script>
const WORDS = __DATA__;
const ORIG = new Map(WORDS.map(r => [r.w, r.e]));
const BOOKS = [['all','全部'],['cet4','四级'],['cet6','六级'],['kaoyan','考研'],['primary','小学'],['junior','初中'],['senior','高中']];
const BOOK_TAGS = {cet4:'CET4', cet6:'CET6', kaoyan:'考研', primary:'小学', junior:'初中', senior:'高中'};
const STORE = 'isleword-emoji-edits-v1';
const STATE_STORE = 'isleword-emoji-state-v1';
const PAGE = 200;
let state = {book:'all', emoji:'has', q:'', sort:'az', limit:PAGE, onlyEdited:false};
try {
  const s = JSON.parse(localStorage.getItem(STATE_STORE) || '{}') || {};
  if (BOOKS.some(([k]) => k === s.book)) state.book = s.book;
  if (['has', 'empty', 'all'].includes(s.emoji)) state.emoji = s.emoji;
  if (['az', 'id'].includes(s.sort)) state.sort = s.sort;
} catch (e) {}
let storageOK = true;
try { localStorage.setItem('__iw_test__', '1'); localStorage.removeItem('__iw_test__'); }
catch (e) { storageOK = false; }
let edits = {};
try { edits = JSON.parse(localStorage.getItem(STORE) || '{}') || {}; } catch (e) { edits = {}; }

const $ = (id) => document.getElementById(id);
const esc = (s) => String(s == null ? '' : s)
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')
  .replace(/"/g, '&quot;').replace(/'/g, '&#39;');

// 与 lib/services/emoji_util.dart 一致的显示字号
function glyphCount(text) {
  const runes = Array.from(text || '').map(c => c.codePointAt(0));
  let count = 0, i = 0;
  const isRI = cp => cp >= 0x1F1E6 && cp <= 0x1F1FF;
  const isPict = cp => (cp >= 0x1F300 && cp <= 0x1FAFF) || (cp >= 0x1F000 && cp <= 0x1F0FF) ||
    (cp >= 0x2600 && cp <= 0x27BF) || (cp >= 0x2B00 && cp <= 0x2BFF) || isRI(cp);
  const isMod = cp => cp === 0xFE0F || cp === 0xFE0E || cp === 0x20E3 || (cp >= 0x1F3FB && cp <= 0x1F3FF);
  while (i < runes.length) {
    const cp = runes[i];
    if (isRI(cp) && i + 1 < runes.length && isRI(runes[i + 1])) { count++; i += 2; continue; }
    if (!isPict(cp)) { i++; continue; }
    count++; i++;
    while (i < runes.length) {
      const next = runes[i];
      if (isMod(next)) { i++; continue; }
      if (next === 0x200D && i + 1 < runes.length) { i += 2; continue; }
      break;
    }
  }
  return count === 0 ? 1 : count;
}
function fontSizeFor(e) {
  const n = glyphCount(e);
  return n === 1 ? 40 : (n === 2 ? 29 : 21);
}
function inBook(r, key) {
  if (key === 'all') return true;
  const tag = r.t || '';
  if (tag.includes('四六级高频') && (key === 'cet4' || key === 'cet6')) return true;
  return tag.includes(BOOK_TAGS[key] || '');
}
function currentEmoji(r) {
  return Object.prototype.hasOwnProperty.call(edits, r.w) ? edits[r.w] : r.e;
}
function filtered() {
  const q = state.q.trim().toLowerCase();
  let arr = WORDS.filter(r => {
    const e = currentEmoji(r);
    if (state.emoji === 'has' && !e) return false;
    if (state.emoji === 'empty' && e) return false;
    if (state.onlyEdited && !Object.prototype.hasOwnProperty.call(edits, r.w)) return false;
    if (!inBook(r, state.book)) return false;
    if (!q) return true;
    return (r.w + ' ' + r.p + ' ' + r.m + ' ' + r.t + ' ' + e).toLowerCase().includes(q);
  });
  if (state.sort === 'az') arr = arr.slice().sort((a, b) => a.w.toLowerCase().localeCompare(b.w.toLowerCase()));
  return arr;
}
function renderChips() {
  const b = $('books');
  b.innerHTML = BOOKS.map(([k, label]) =>
    `<button class="chip ${state.book === k ? 'on' : ''}" data-book="${k}">${label}</button>`).join('');
  b.querySelectorAll('[data-book]').forEach(btn => btn.onclick = () => {
    state.book = btn.dataset.book; state.limit = PAGE; saveState(); renderChips(); render();
  });
  const ef = $('emojifilter');
  const opts = [['has','有 emoji'], ['empty','空着'], ['all','全部']];
  ef.innerHTML = opts.map(([k, label]) =>
    `<button class="chip small ${state.emoji === k ? 'on' : ''}" data-emoji="${k}">${label}</button>`).join('') +
    `<button class="chip small ${state.onlyEdited ? 'on' : ''}" id="onlyedited">只看改过的</button>`;
  ef.querySelectorAll('[data-emoji]').forEach(btn => btn.onclick = () => {
    state.emoji = btn.dataset.emoji; state.limit = PAGE; saveState(); renderChips(); render();
  });
  $('onlyedited').onclick = () => { state.onlyEdited = !state.onlyEdited; state.limit = PAGE; renderChips(); render(); };
  $('sortbtn').textContent = state.sort === 'az' ? 'A → Z' : '词库顺序';
}
function cardHtml(r, e) {
  const changed = Object.prototype.hasOwnProperty.call(edits, r.w) && edits[r.w] !== r.e;
  const glyph = e ? `<div class="glyph" style="font-size:${fontSizeFor(e)}px">${esc(e)}</div>`
                  : `<div class="glyph empty">＋</div>`;
  return `<div class="card ${changed ? 'changed' : ''}" data-word="${esc(r.w)}">
    ${glyph}
    <div class="meta">
      <div class="top"><span class="word">${esc(r.w)}</span>
        <span class="phon">${esc(r.p)}</span>
        <span class="tag">${esc(r.t)}</span>
        <span class="badge">已改</span></div>
      <div class="mean">${esc(r.m)}</div>
      <div class="editrow"><label>emoji</label>
        <input class="emoji-input" data-original="${esc(r.e)}" value="${esc(e)}"
               placeholder="＋" autocomplete="off" spellcheck="false" maxlength="24"></div>
    </div>
  </div>`;
}
function render() {
  const arr = filtered();
  const shown = arr.slice(0, state.limit);
  $('count').textContent = `匹配 ${arr.length} 词` + (arr.length > shown.length ? `，显示前 ${shown.length}` : '');
  if (!arr.length) {
    $('list').innerHTML = '<div class="emptyhint">没有匹配的词</div>';
    return;
  }
  $('list').innerHTML = shown.map(r => cardHtml(r, currentEmoji(r))).join('') +
    (arr.length > shown.length ? `<button class="more" id="more">再显示 ${Math.min(PAGE, arr.length - shown.length)} 个</button>` : '');
  const more = $('more');
  if (more) more.onclick = () => { state.limit += PAGE; render(); };
  $('list').querySelectorAll('.emoji-input').forEach(inp => {
    inp.oninput = () => {
      const card = inp.closest('.card');
      const word = card.dataset.word;
      const val = inp.value.trim();
      if (val === inp.dataset.original) delete edits[word]; else edits[word] = val;
      saveEdits();
      card.classList.toggle('changed', Object.prototype.hasOwnProperty.call(edits, word));
      const glyph = card.querySelector('.glyph');
      glyph.className = 'glyph' + (val ? '' : ' empty');
      glyph.style.fontSize = val ? fontSizeFor(val) + 'px' : '';
      glyph.textContent = val || '＋';
      updateBar();
    };
  });
}
function saveEdits() {
  try { localStorage.setItem(STORE, JSON.stringify(edits)); storageOK = true; }
  catch (e) { storageOK = false; }
  if (!storageOK) $('storewarn').hidden = false;
  updateBar();
}
function saveState() {
  try {
    localStorage.setItem(STATE_STORE, JSON.stringify({book: state.book, emoji: state.emoji, sort: state.sort}));
  } catch (e) {}
}
function updateBar() {
  const n = Object.keys(edits).length;
  const suffix = n ? (storageOK ? ' · 已自动保存' : ' · 未保存，请下载备份') : '';
  $('barcount').textContent = n ? `已改 ${n} 个词${suffix}` : '还没有修改';
  $('openpanel').textContent = n ? `查看修改（${n}）` : '查看修改';
  $('changes').value = Object.keys(edits).sort((a, b) => a.localeCompare(b))
    .map(w => `${w}: ${edits[w]}`).join('\n');
}
function flash(msg) {
  const f = $('flash');
  f.textContent = msg; f.classList.add('show');
  clearTimeout(flash.t);
  flash.t = setTimeout(() => f.classList.remove('show'), 1600);
}
$('q').addEventListener('input', () => { state.q = $('q').value; state.limit = PAGE; render(); });
$('clear').onclick = () => { $('q').value = ''; state.q = ''; state.limit = PAGE; render(); };
$('sortbtn').onclick = () => { state.sort = state.sort === 'az' ? 'id' : 'az'; state.limit = PAGE; saveState(); renderChips(); render(); };
$('openpanel').onclick = () => { $('panel').classList.remove('hidden'); updateBar(); };
$('closepanel').onclick = () => $('panel').classList.add('hidden');
$('toTop').onclick = () => window.scrollTo({top:0, behavior:'smooth'});
$('copy').onclick = async () => {
  const ta = $('changes');
  if (!ta.value) { flash('还没有修改'); return; }
  let ok = false;
  try {
    if (navigator.clipboard && window.isSecureContext) {
      await navigator.clipboard.writeText(ta.value); ok = true;
    }
  } catch (e) {}
  if (!ok) {
    ta.focus(); ta.select(); ta.setSelectionRange(0, ta.value.length);
    try { ok = document.execCommand('copy'); } catch (e) {}
  }
  flash(ok ? '已复制，可以粘贴发给我' : '复制失败，请长按文本手动复制');
};
$('download').onclick = () => {
  if (!Object.keys(edits).length) { flash('还没有修改'); return; }
  const blob = new Blob([JSON.stringify(edits, null, 2) + '\n'], {type: 'application/json'});
  const a = document.createElement('a');
  a.href = URL.createObjectURL(blob);
  a.download = 'isleword-emoji-edits.json';
  document.body.appendChild(a); a.click(); a.remove();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
  flash('已下载');
};
$('importbtn').onclick = () => $('importfile').click();
$('importfile').onchange = async (e) => {
  const f = e.target.files && e.target.files[0];
  e.target.value = '';
  if (!f) return;
  try {
    const text = typeof f.text === 'function' ? await f.text() : await new Promise((resolve, reject) => {
      const fr = new FileReader();
      fr.onload = () => resolve(fr.result);
      fr.onerror = () => reject(new Error('读取失败'));
      fr.readAsText(f, 'utf-8');
    });
    const obj = JSON.parse(text);
    if (!obj || typeof obj !== 'object' || Array.isArray(obj)) throw new Error('格式不对');
    const loaded = {};
    Object.keys(obj).forEach(w => {
      if (typeof obj[w] !== 'string' || !ORIG.has(w)) return;
      const v = obj[w].trim();
      if (v !== ORIG.get(w)) loaded[w] = v;
    });
    if (!Object.keys(loaded).length) throw new Error('没有可用的修改');
    if (Object.keys(edits).length && !confirm('用这份 JSON 替换当前的修改？')) return;
    edits = loaded;
    saveEdits();
    state.limit = PAGE;
    renderChips(); render();
    $('panel').classList.remove('hidden');
    flash(`已导入 ${Object.keys(edits).length} 条修改`);
  } catch (err) {
    flash('导入失败：' + (err && err.message ? err.message : '文件无法读取'));
  }
};
$('clearEdits').onclick = () => {
  if (!Object.keys(edits).length) { flash('还没有修改'); return; }
  if (!confirm('清空全部 emoji 修改？')) return;
  edits = {}; saveEdits();
  $('panel').classList.add('hidden');
  renderChips(); render(); flash('已清空');
};
renderChips();
if (!storageOK) $('storewarn').hidden = false;
updateBar();
render();
</script>
</body>
</html>
'''


if __name__ == '__main__':
    main()

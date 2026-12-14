import 'package:flutter/material.dart';

import '../data/models.dart';
import '../services/app_runtime.dart';
import '../services/emoji_util.dart';
import '../theme.dart';
import 'recall_screen.dart';

/// 词表范围：全部 / 学过（stage >= 1）。
enum WordScope { all, learned }

/// 词库 / 学过 的列表页，点一行直接进入该词的主动回忆测试。
class WordListScreen extends StatefulWidget {
  final String title;
  final WordScope scope;
  const WordListScreen({super.key, required this.title, required this.scope});

  @override
  State<WordListScreen> createState() => _WordListScreenState();
}

class _WordListScreenState extends State<WordListScreen> {
  final _rt = AppRuntime.instance;
  final _searchCtrl = TextEditingController();
  List<Word> _words = const [];
  Map<int, Progress> _progress = const {};
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// 英文、音标、中文释义都能搜，输入不区分大小写。
  List<Word> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return _words;
    return _words.where((w) {
      return w.word.toLowerCase().contains(q) ||
          w.phonetic.toLowerCase().contains(q) ||
          w.posMeanings.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _load() async {
    final progress = await _rt.db.allProgress();
    final all = _rt.wordsOf(_rt.settings.vocabBook);
    final list = widget.scope == WordScope.all
        ? all
        : all.where((w) => (progress[w.id]?.stage ?? 0) >= 1).toList();
    if (!mounted) return;
    setState(() {
      _progress = progress;
      _words = list;
      _loading = false;
    });
  }

  Future<void> _openWord(Word w) async {
    await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => RecallScreen(startWordId: w.id)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      appBar: AppBar(
        title: Text(_rt.settings.vocabBook == ExamBook.all
            ? widget.title
            : '${widget.title} · ${_rt.settings.vocabBook.label}'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(_query.trim().isEmpty ? '${_words.length} 词' : '${visible.length} / ${_words.length}',
                  style: const TextStyle(
                      fontSize: 13, color: Color(0xFF5B6B6D))),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (!_loading && _words.isNotEmpty) _buildSearch(),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _words.isEmpty
                      ? _Empty(scope: widget.scope)
                      : visible.isEmpty
                          ? const Center(
                              child: Text('没找到匹配的词',
                                  style: TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF8A9A9C))))
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                              itemCount: visible.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (_, i) {
                                final w = visible[i];
                                return _WordRow(
                                  word: w,
                                  progress: _progress[w.id],
                                  onTap: () => _openWord(w),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearch() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            const Text('🔎', style: TextStyle(fontSize: 15)),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: _searchCtrl,
                onChanged: (v) => setState(() => _query = v),
                textInputAction: TextInputAction.search,
                style: const TextStyle(fontSize: 14.5, color: IsleColors.ink),
                decoration: const InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  hintText: '搜英文或中文释义',
                  hintStyle:
                      TextStyle(fontSize: 13.5, color: Color(0xFFA8B4B6)),
                ),
              ),
            ),
            if (_query.isNotEmpty)
              GestureDetector(
                onTap: () {
                  _searchCtrl.clear();
                  setState(() => _query = '');
                  FocusScope.of(context).unfocus();
                },
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.close,
                      size: 18, color: Color(0xFF8A9A9C)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _WordRow extends StatelessWidget {
  final Word word;
  final Progress? progress;
  final VoidCallback onTap;

  const _WordRow({
    required this.word,
    required this.progress,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final stage = progress?.stage ?? 0;
    final Color color;
    final String label;
    switch (stage) {
      case 3:
        color = IsleColors.ok;
        label = '掌握';
        break;
      case 2:
        color = const Color(0xFFB7791F);
        label = '模糊';
        break;
      case 1:
        color = IsleColors.sea;
        label = '学过';
        break;
      default:
        color = const Color(0xFF9AA8AA);
        label = '未学';
    }
    final lastResult = progress?.lastResult ?? '';

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
          child: Row(
            children: [
              if (word.emoji.isNotEmpty) ...[
                SizedBox(
                  width: 40,
                  child: Text(
                    word.emoji,
                    maxLines: 1,
                    overflow: TextOverflow.clip,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontSize: emojiFontSize(word.emoji,
                            single: 22, pair: 16, many: 12)),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(word.word,
                            style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: IsleColors.ink)),
                        const SizedBox(width: 8),
                        Text(word.phonetic,
                            style: const TextStyle(
                                fontSize: 11.5, color: Color(0xFF8A9A9C))),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(word.posMeanings,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12.5, height: 1.35, color: Color(0xFF5B6B6D))),
                  ],
                ),
              ),
              if (lastResult == 'opposite' || lastResult == 'wrong')
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: Text('✕',
                      style: TextStyle(
                          fontSize: 12, color: IsleColors.warn)),
                ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(label,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: color)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  final WordScope scope;
  const _Empty({required this.scope});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('📭', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 10),
          Text(scope == WordScope.learned ? '还没有学过的词' : '词库是空的',
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: IsleColors.ink)),
          const SizedBox(height: 4),
          Text(scope == WordScope.learned
              ? '去“新学”里翻几张卡片，这里就会记下来'
              : '',
              style: const TextStyle(fontSize: 12, color: Color(0xFF8A9A9C))),
        ],
      ),
    );
  }
}

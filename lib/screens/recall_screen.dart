import 'package:flutter/material.dart';
import 'package:flutter/painting.dart';

import '../data/models.dart';
import '../theme.dart';
import '../services/app_runtime.dart';
import '../services/emoji_util.dart';
import '../services/scoring_engine.dart';

/// 主动回忆测试模式（核心）：
/// 默认隐藏释义与配图，只展示英文和音标，用户输入中文释义；
/// 每个词都可点“例句提示”（只给英文例句，不给中文翻译），
/// 重点词同时附上配图；用过后答对只记模糊掌握；
/// close / wrong 反馈卡展示标准释义并提供“我算对了”人工兜底。
class RecallScreen extends StatefulWidget {
  final int? startWordId;
  /// true 时反向练习：给中文释义，写英文单词。
  final bool reverse;
  const RecallScreen({super.key, this.startWordId, this.reverse = false});

  @override
  State<RecallScreen> createState() => _RecallScreenState();
}

class _RecallScreenState extends State<RecallScreen> {
  final _rt = AppRuntime.instance;
  final _input = TextEditingController();
  final _focus = FocusNode();

  List<Word> _queue = const [];
  int _index = 0;
  bool _hintUsed = false;
  // 中写英的提示分两级：先给中文例句（目标词加粗），再点才露首字母。
  bool _letterHintUsed = false;
  static final RegExp _cjkRe = RegExp(r'[\u4e00-\u9fff]');
  static const Set<String> _hintStopChars = {
    '的', '了', '在', '是', '我', '你', '他', '她', '它', '们', '这', '那',
    '和', '与', '也', '都', '就', '要', '会', '能', '可', '把', '被', '给',
    '为', '以', '于', '而', '但', '或', '及', '等', '个', '时', '地', '得',
    '着', '过', '不', '没', '无', '非', '未', '别', '还', '又', '却', '只',
    '才', '已', '曾', '将', '正', '刚', '太', '很', '最', '更', '所', '之',
    '其', '此', '每', '各', '些', '一', '二', '三', '十', '百', '千', '万',
  };

  // 答题状态
  bool _answered = false;
  ScoreResult? _result;
  bool _correctedByUser = false;

  // 本轮统计
  int _roundCorrect = 0;
  int _roundTotal = 0;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _buildQueue();
  }

  @override
  void dispose() {
    _rt.tts.stop();
    _input.dispose();
    _focus.dispose();
    final key = _current?.hasImage == true ? _current!.image : null;
    if (key != null) imageCache.evict(AssetImage(key));
    super.dispose();
  }

  Word? get _current =>
      (_queue.isEmpty || _index >= _queue.length) ? null : _queue[_index];

  Future<void> _buildQueue() async {
    final progress = await _rt.db.allProgress();
    final now = DateTime.now();
    final all = _rt.activeWords;
    // 优先：有到期复习的 -> 未学 -> 学过但未掌握；已掌握跳过。
    final due = <Word>[];
    final fresh = <Word>[];
    final learning = <Word>[];
    for (final w in all) {
      final p = progress[w.id];
      if (p == null || p.stage == 0) {
        fresh.add(w);
      } else if (p.stage < 3) {
        if (p.nextReview != null && p.nextReview!.isBefore(now)) {
          due.add(w);
        } else {
          learning.add(w);
        }
      }
    }
    var queue = [...due, ...fresh, ...learning];
    if (queue.isEmpty) queue = [...all]; // 全部掌握后就循环复习

    if (widget.startWordId != null) {
      // 词库页点进来的词可能已经掌握，不在 due/fresh/learning 队列里。
      // 不管在不在队列，都把它放到本轮第一题，避免点 abandon 却从别的词开始。
      final startWord = _rt.db.wordById[widget.startWordId];
      if (startWord != null) {
        queue.removeWhere((w) => w.id == startWord.id);
        queue.insert(0, startWord);
      }
    }
    // 7000 词的词库一轮刷不完，每轮最多 20 题。
    const roundSize = 20;
    if (queue.length > roundSize) queue = queue.take(roundSize).toList();
    if (!mounted) return;
    setState(() => _queue = queue);
    _enterQuestion();
  }

  Future<void> _enterQuestion() async {
    final w = _current;
    if (w == null) {
      setState(() => _finished = true);
      return;
    }
    if (_rt.settings.autoSpeak) {
      _rt.tts.speakWord(w.word, enabled: _rt.settings.ttsEnabled);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_answered) _focus.requestFocus();
    });
  }

  void _showHint() {
    if (!widget.reverse) {
      if (_hintUsed) return;
      setState(() => _hintUsed = true);
      return;
    }
    if (!_hintUsed) {
      setState(() => _hintUsed = true);
    } else if (!_letterHintUsed) {
      setState(() => _letterHintUsed = true);
    }
  }

  Future<void> _submit() async {
    final w = _current;
    if (w == null || _answered) return;
    final text = _input.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(widget.reverse ? '先写出英文单词，再交卷' : '先写一个中文意思，再交卷'),
            duration: const Duration(seconds: 2)),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    final result =
        widget.reverse ? _scoreEnglish(w, text) : _rt.engine.score(w, text);
    _roundTotal++;
    if (result.verdict == Verdict.correct) _roundCorrect++;

    await _record(w, result, userCorrected: false);
    if (!mounted) return;
    setState(() {
      _result = result;
      _answered = true;
    });
  }

  /// 反向练习的判分：只比英文拼写，差一两个字母算接近。
  ScoreResult _scoreEnglish(Word w, String input) {
    String norm(String s) =>
        s.toLowerCase().replaceAll(RegExp(r'[\s\-_]+'), '').trim();
    final target = norm(w.word);
    final got = norm(input);
    if (got == target) {
      return ScoreResult(
        verdict: Verdict.correct,
        score: 1,
        rawSim: 1,
        matchedPhrase: w.word,
        hitRule: 'spelling',
        userInput: input,
      );
    }
    final d = _editDistance(got, target);
    if (target.length >= 5 && d <= 1) {
      return ScoreResult(
        verdict: Verdict.close,
        score: 0.5,
        rawSim: 0.85,
        matchedPhrase: w.word,
        hitRule: 'spelling-close',
        userInput: input,
      );
    }
    if (target.length >= 8 && d <= 2) {
      return ScoreResult(
        verdict: Verdict.close,
        score: 0.3,
        rawSim: 0.7,
        matchedPhrase: w.word,
        hitRule: 'spelling-close',
        userInput: input,
      );
    }
    return ScoreResult(
      verdict: Verdict.wrong,
      score: -1,
      rawSim: 0,
      matchedPhrase: w.word,
      hitRule: 'spelling',
      userInput: input,
    );
  }

  /// 反向提示只露首字母，后面用圆点。
  String _maskedWord(String w) {
    if (w.length <= 1) return w;
    return '${w[0]}${List.filled(w.length - 1, '·').join()}   ${w.length} 个字母';
  }

  /// 中文例句里把和释义 / 近义相关的片段加粗。
  /// 例：abandon 的“他们不得不把车丢在雪地里。”里只有“丢”能和释义对上。
  TextSpan _chineseExampleSpan(Word w) {
    final text = w.exampleCn;
    if (text.isEmpty) return const TextSpan(text: '');
    final candidates = <String>{
      ...w.meanings,
      ...w.synonyms,
      for (final s in w.senses) ...s.texts,
    }
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && _cjkRe.hasMatch(e))
        .toList();

    // 先把释义、近义词里所有两字以上的片段在例句中找出来，
    // 重叠时留下更长的一段（如“不可避免的”能命中“不可避免”）。
    final ranges = <List<int>>[];
    for (final c in candidates) {
      for (var len = c.length; len >= 2; len--) {
        for (var i = 0; i + len <= c.length; i++) {
          final piece = c.substring(i, i + len);
          if (!_cjkRe.hasMatch(piece)) continue;
          var at = text.indexOf(piece);
          while (at >= 0) {
            ranges.add([at, at + len]);
            at = text.indexOf(piece, at + 1);
          }
        }
      }
    }
    ranges.sort((a, b) {
      final la = a[1] - a[0], lb = b[1] - b[0];
      if (la != lb) return lb.compareTo(la);
      return a[0].compareTo(b[0]);
    });
    final picked = <List<int>>[];
    for (final r in ranges) {
      if (!picked.any((p) => r[0] < p[1] && p[0] < r[1])) picked.add(r);
    }

    // 两字以上都没命中时，用释义里的一个单字兜底（跳过虚词），
    // 像 abandon 的“丢”、diminish 的“减”这类译文仍能标出来。
    if (picked.isEmpty) {
      final chars = <String>{};
      for (final c in candidates) {
        for (final ch in c.split('')) {
          if (_cjkRe.hasMatch(ch) && !_hintStopChars.contains(ch)) {
            chars.add(ch);
          }
        }
      }
      for (final ch in chars) {
        final at = text.indexOf(ch);
        if (at >= 0) picked.add([at, at + 1]);
      }
    }
    picked.sort((a, b) => a[0].compareTo(b[0]));

    final spans = <TextSpan>[];
    var pos = 0;
    for (final r in picked) {
      if (r[0] > pos) spans.add(TextSpan(text: text.substring(pos, r[0])));
      spans.add(TextSpan(
          text: text.substring(r[0], r[1]),
          style: const TextStyle(fontWeight: FontWeight.w800)));
      pos = r[1];
    }
    if (pos < text.length) spans.add(TextSpan(text: text.substring(pos)));
    return TextSpan(children: spans);
  }

  int _editDistance(String a, String b) {    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;
    var prev = List<int>.generate(b.length + 1, (i) => i);
    for (var i = 1; i <= a.length; i++) {
      final cur = List<int>.filled(b.length + 1, 0);
      cur[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        final del = prev[j] + 1;
        final ins = cur[j - 1] + 1;
        final sub = prev[j - 1] + cost;
        cur[j] = del < ins ? (del < sub ? del : sub) : (ins < sub ? ins : sub);
      }
      prev = cur;
    }
    return prev[b.length];
  }

  Future<void> _record(Word w, ScoreResult r, {required bool userCorrected}) async {
    final p = (await _rt.db.progressOf(w.id)) ?? Progress(wordId: w.id);
    final now = DateTime.now();
    final isCorrect = r.verdict == Verdict.correct || userCorrected;
    final addMistake = !isCorrect &&
        (r.verdict == Verdict.wrong || r.verdict == Verdict.opposite);

    final fuzzy = (isCorrect && _hintUsed) || userCorrected || r.lenientFuzzy;
    Progress next;
    if (isCorrect) {
      next = p.copyWith(
        stage: fuzzy ? 2 : 3,
        correctCount: p.correctCount + 1,
        lastResult: userCorrected ? 'correct' : r.verdict.name,
        lastSeen: now,
        nextReview: now.add(Duration(days: fuzzy ? 2 : 5)),
        fuzzyMastered: fuzzy || p.fuzzyMastered,
      );
    } else if (r.verdict == Verdict.close) {
      next = p.copyWith(
        stage: p.stage < 2 ? 2 : p.stage,
        closeCount: p.closeCount + 1,
        lastResult: 'close',
        lastSeen: now,
        nextReview: now.add(const Duration(days: 1)),
      );
    } else {
      next = p.copyWith(
        stage: 1,
        wrongCount: p.wrongCount + 1,
        lastResult: r.verdict.name,
        lastSeen: now,
        nextReview: now.add(const Duration(days: 1)),
      );
    }
    await _rt.db.saveProgress(next,
        addMistake: addMistake,
        input: r.userInput,
        rawSim: r.rawSim,
        verdict: r.verdict.name);
    if (userCorrected) {
      await _rt.db.removeMistake(w.id);
    }
  }

  Future<void> _correctIt() async {
    final w = _current;
    final r = _result;
    if (w == null || r == null) return;
    await _record(w, r, userCorrected: true);
    if (!mounted) return;
    setState(() {
      _correctedByUser = true;
      _roundCorrect++;
    });
  }

  void _next() {
    _rt.tts.stop();
    final key = _current?.hasImage == true ? _current!.image : null;
    if (key != null) imageCache.evict(AssetImage(key));
    if (_index >= _queue.length - 1) {
      setState(() {
        _finished = true;
        _answered = true;
      });
      return;
    }
    setState(() {
      _index++;
      _input.clear();
      _answered = false;
      _result = null;
      _hintUsed = false;
      _letterHintUsed = false;
      _correctedByUser = false;
    });
    _enterQuestion();
  }

  @override
  Widget build(BuildContext context) {
    if (_finished) return _buildSummary();
    final w = _current;
    if (w == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.reverse ? '中写英' : '主动回忆'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('${_index + 1} / ${_queue.length}',
                  style: const TextStyle(fontSize: 13, color: Color(0xFF5B6B6D))),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                child: Column(
                  children: [
                    _questionCard(w),
                    if (_answered && _result != null) ...[
                      const SizedBox(height: 12),
                      _feedbackCard(w, _result!),
                    ],
                    if (!_answered) ...[
                      const SizedBox(height: 12),
                      _inputArea(w),
                    ],
                  ],
                ),
              ),
            ),
            _bottomBar(w),
          ],
        ),
      ),
    );
  }

  Widget _questionCard(Word w) {
    final minimal = _rt.settings.minimalMode;
    final showImage = _hintUsed && w.hasImage && !minimal;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(color: Color(0x11000000), blurRadius: 14, offset: Offset(0, 6)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (widget.reverse) ...[
                      Text(w.emoji.isEmpty ? '📘' : w.emoji,
                          style: TextStyle(
                              fontSize: emojiFontSize(w.emoji,
                                  single: 40, pair: 28, many: 20))),
                      const SizedBox(height: 4),
                      Text(w.posMeanings,
                          style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: IsleColors.ink)),
                    ] else
                      Text(w.word,
                          style: const TextStyle(
                              fontSize: 36,
                              fontWeight: FontWeight.w800,
                              color: IsleColors.ink)),
                    if (!widget.reverse && _rt.settings.showPhonetic)
                      Text(w.phonetic,
                          style: const TextStyle(
                              fontSize: 15, color: Color(0xFF6B7B7D))),
                  ],
                ),
              ),
              IconButton(
                tooltip: '慢速朗读',
                onPressed: () => _rt.tts.speakWord(w.word,
                    enabled: _rt.settings.ttsEnabled),
                icon: const Icon(Icons.volume_up_outlined,
                    color: IsleColors.sea, size: 28),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
              widget.reverse ? '先别急着看提示：把英文单词拼出来。' : '先别急着看提示：把中文意思写出来。',
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF5B6B6D))),
          if (_hintUsed) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF2F7F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                    color: IsleColors.sea.withValues(alpha: 0.18), width: 1),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(widget.reverse ? '中文例句' : '例句提示',
                      style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: IsleColors.sea)),
                  const SizedBox(height: 4),
                  if (widget.reverse) ...[
                    if (w.exampleCn.isEmpty)
                      const Text('这个词没有中文例句，凭记忆写。',
                          style: TextStyle(
                              fontSize: 14,
                              height: 1.45,
                              color: Color(0xFF8A9A9C)))
                    else
                      Text.rich(
                        _chineseExampleSpan(w),
                        style: const TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: IsleColors.ink),
                      ),
                    if (_letterHintUsed) ...[
                      const SizedBox(height: 6),
                      Text('首字母：${_maskedWord(w.word)}',
                          style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: IsleColors.sea)),
                    ],
                  ] else
                    Text(
                        w.example.isEmpty ? '这个词没有例句，凭记忆写。' : w.example,
                        style: TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: w.example.isEmpty
                                ? const Color(0xFF8A9A9C)
                                : IsleColors.ink)),
                ],
              ),
            ),
            if (showImage) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.asset(
                  w.image,
                  width: double.infinity,
                  height: 130,
                  fit: BoxFit.cover,
                  cacheWidth: 420,
                  errorBuilder: (_, __, ___) => _emojiBox(w.emoji),
                ),
              ),
            ],
            if (!showImage && w.icon.isNotEmpty && !minimal) ...[
              const SizedBox(height: 10),
              Container(
                height: 96,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFFF2F7F5),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Image.asset(
                  w.icon,
                  width: 64,
                  height: 64,
                  cacheWidth: 128,
                  errorBuilder: (_, __, ___) => _emojiBox(w.emoji),
                ),
              ),
            ],
            const SizedBox(height: 6),
            const Text('已用提示：答对只记「模糊掌握」',
                style: TextStyle(fontSize: 11.5, color: IsleColors.warn)),
          ],
        ],
      ),
    );
  }

  Widget _inputArea(Word w) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _input,
          focusNode: _focus,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          maxLines: 2,
          minLines: 1,
          style: const TextStyle(fontSize: 16, color: IsleColors.ink),
          decoration: InputDecoration(
            hintText: widget.reverse ? '写出对应的英文单词' : '输入中文释义，可用空格或逗号分开多个',
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed:
                    _hintUsed && (!widget.reverse || _letterHintUsed)
                        ? null
                        : _showHint,
                icon: const Icon(Icons.lightbulb_outline, size: 18),
                label: Text(
                  !_hintUsed
                      ? '例句提示'
                      : (widget.reverse && !_letterHintUsed
                          ? '首字母'
                          : '已用提示'),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton(
                onPressed: _submit,
                child: const Text('交卷'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _feedbackCard(Word w, ScoreResult r) {
    final corrected = _correctedByUser;
    final Color color;
    final String title;
    final String note;
    if (widget.reverse) {
      final ok = r.verdict == Verdict.correct && !corrected;
      final close = r.verdict == Verdict.close && !corrected;
      color = corrected || ok
          ? IsleColors.ok
          : (close ? const Color(0xFFB7791F) : IsleColors.warn);
      if (corrected) {
        title = '已按你的判断记为正确';
        note = '按模糊掌握记录。';
      } else if (ok) {
        title = _hintUsed ? '拼写正确（用了提示 · 模糊掌握）' : '拼写正确';
        note = '${w.word}  ${w.phonetic}';
      } else if (close) {
        title = '拼写差一点';
        note = '正确拼写是 ${w.word}，你写的是「${r.userInput}」';
      } else {
        title = '拼写不对，已加入错词本';
        note = '正确拼写是 ${w.word}，你写的是「${r.userInput}」';
      }
    } else if (corrected) {
      color = IsleColors.ok;
      title = '已按你的判断记为正确';
      note = '已从错词本移除，按模糊掌握记录。';
    } else if (r.verdict == Verdict.correct) {
      color = IsleColors.ok;
      if (r.lenientFuzzy) {
        title = '答对了（近义 · 宽容档）';
        note =
            '和「${r.matchedPhrase}」意思接近（相似度 ${(r.rawSim * 100).toStringAsFixed(0)}%），宽容档算对，记「模糊掌握」';
      } else {
        title = _hintUsed ? '答对了（用了提示 · 模糊掌握）' : '答对了';
        note = r.hitRule == 'vector'
            ? '与「${r.matchedPhrase}」语义接近，本地向量判为正确'
            : '命中词库释义「${r.matchedPhrase}」';
      }
    } else if (r.verdict == Verdict.opposite) {
      color = IsleColors.warn;
      title = '意思写反了';
      note = r.userInput == r.matchedPhrase
          ? '「${r.userInput}」正是这个词的反义词，别记反了。'
          : '你写的是「${r.userInput}」，它更接近反义词「${r.matchedPhrase}」';
    } else if (r.verdict == Verdict.close) {
      color = const Color(0xFFB7791F);
      title = '意思接近，但还没说准';
      note = '最接近的释义是「${r.matchedPhrase}」（相似度 ${(r.rawSim * 100).toStringAsFixed(0)}%）';
    } else {
      color = IsleColors.warn;
      title = '偏差有点大，已加入错词本';
      note = r.hitRule == 'vector'
          ? '和标准释义的相似度只有 ${(r.rawSim * 100).toStringAsFixed(0)}%'
          : '这次没有命中词库里的释义';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.45), width: 1.4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                  corrected
                      ? Icons.check_circle
                      : (r.verdict == Verdict.correct
                          ? Icons.check_circle
                          : Icons.error_outline),
                  color: color,
                  size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: color)),
              ),
              Text(corrected ? '+1.00' : _rt.engine.scoreLabel(r),
                  style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: color)),
            ],
          ),
          const SizedBox(height: 8),
          Text(note,
              style: const TextStyle(
                  fontSize: 13, color: Color(0xFF4E5E60), height: 1.45)),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF6F8F7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    widget.reverse
                        ? '标准拼写：${w.word}  ${w.phonetic}'
                        : '标准释义：${w.posMeanings}',
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: IsleColors.ink)),
                const SizedBox(height: 4),
                if (w.example.isNotEmpty) ...[
                  Text('例句：${w.example}',
                      style: const TextStyle(
                          fontSize: 12.5, color: Color(0xFF4E5E60))),
                  if (w.exampleCn.isNotEmpty)
                    Text(w.exampleCn,
                        style: const TextStyle(
                            fontSize: 12, color: Color(0xFF7A8A8C))),
                ],
              ],
            ),
          ),
          if (!corrected && r.needsManualCheck) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _correctIt,
                icon: const Icon(Icons.verified_outlined, size: 18),
                label: const Text('我算对了（手动修正）'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bottomBar(Word w) {
    if (!_answered) {
      // 答题时交卷按钮只在输入框下方出现，不再重复一个。
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 20, 16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => _rt.tts.speakSentence(w.example,
                  enabled: _rt.settings.ttsEnabled),
              child: const Text('听例句'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: _next,
              child: Text(_index >= _queue.length - 1 ? '完成本轮' : '下一个'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emojiBox(String emoji) {
    final fs = emojiFontSize(emoji, single: 46, pair: 32, many: 24);
    return Container(
      height: 150,
      alignment: Alignment.center,
      color: const Color(0xFFF2F7F5),
      child: Text(emoji, style: TextStyle(fontSize: fs)),
    );
  }

  Widget _buildSummary() {
    final rate = _roundTotal == 0 ? 0 : (_roundCorrect / _roundTotal * 100).round();
    return Scaffold(
      appBar: AppBar(title: const Text('本轮完成')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              const Text('🏝️', style: TextStyle(fontSize: 56), textAlign: TextAlign.center),
              const SizedBox(height: 12),
              Text('这轮过了 $_roundTotal 题，答对 $_roundCorrect 题',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      color: IsleColors.ink)),
              const SizedBox(height: 6),
              Text('正确率 $rate%',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 14, color: Color(0xFF5B6B6D))),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(context).pushReplacement(
                      MaterialPageRoute(builder: (_) => const RecallScreen()));
                },
                child: const Text('再来一轮'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('回到首页'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

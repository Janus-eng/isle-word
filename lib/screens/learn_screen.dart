import 'package:flutter/material.dart';
import 'package:flutter/painting.dart';

import '../data/models.dart';
import '../theme.dart';
import '../services/app_runtime.dart';
import '../services/emoji_util.dart';
import 'recall_screen.dart';

/// 新学模式：重点词展示配图 / emoji、音标、例句与释义，建立画面联想。
class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  final _rt = AppRuntime.instance;
  int _index = 0;
  List<Word> _words = const [];
  bool _loading = true;
  bool _showMeaning = true;
  String? _lastImageKey;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// 每个词表分别记一个上次看到的新学位置。
  String get _lastKey => 'learn_last_${_rt.settings.vocabBook.key}';

  Future<void> _load() async {
    final progress = await _rt.db.allProgress();
    final all = _rt.learnQueue;

    // 先回到上次看到的那张卡；那张已经掌握时，改为找第一个没学过的词。
    var start = -1;
    final saved = int.tryParse(await _rt.db.metaGet(_lastKey) ?? '');
    if (saved != null) {
      final i = all.indexWhere((w) => w.id == saved);
      if (i >= 0 && (progress[saved]?.stage ?? 0) < 3) start = i;
    }
    if (start < 0) {
      start = all.indexWhere((w) => (progress[w.id]?.stage ?? 0) == 0);
      if (start < 0) {
        // 新词都学过了，就从第一个还没掌握的词继续。
        start = all.indexWhere((w) => (progress[w.id]?.stage ?? 0) < 3);
      }
    }
    if (start < 0) start = 0;

    if (!mounted) return;
    setState(() {
      _words = all;
      _index = start;
      _loading = false;
    });
    await _onEnter();
  }

  @override
  void dispose() {
    _rt.tts.stop();
    _releaseImages();
    super.dispose();
  }

  /// 旧手机关键点：换卡片时主动清掉上一张图的解码缓存。
  void _releaseImages() {
    final key = _lastImageKey;
    if (key != null) {
      imageCache.evict(AssetImage(key));
      _lastImageKey = null;
    }
    if (imageCache.currentSizeBytes > 8 * 1024 * 1024) {
      imageCache.clear();
    }
  }

  Word? get _current => _words.isEmpty ? null : _words[_index];

  Future<void> _onEnter() async {
    final w = _current;
    if (w == null) return;
    await _rt.db.metaSet(_lastKey, '${w.id}');
    _lastImageKey = w.hasImage ? w.image : null;
    final p = await _rt.db.progressOf(w.id);
    if (p != null && p.stage < 1) {
      await _rt.db.saveProgress(p.copyWith(
          stage: 1, lastSeen: DateTime.now()));
    }
    if (_rt.settings.autoSpeak) {
      _rt.tts.speakWord(w.word, enabled: _rt.settings.ttsEnabled);
    }
  }

  void _go(int delta) {
    final next = _index + delta;
    if (next < 0 || next >= _words.length) return;
    _rt.tts.stop();
    setState(() {
      _releaseImages();
      _index = next;
      _showMeaning = true;
    });
    _onEnter();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final w = _current;
    if (w == null) {
      return const Scaffold(body: Center(child: Text('词库是空的')));
    }
    final minimal = _rt.settings.minimalMode;
    final showImage = w.hasImage && !minimal;

    return Scaffold(
      appBar: AppBar(
        title: const Text('新学'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text('${_index + 1} / ${_words.length}',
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
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: const [
                      BoxShadow(
                          color: Color(0x11000000),
                          blurRadius: 14,
                          offset: Offset(0, 6)),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(w.word,
                                    style: const TextStyle(
                                        fontSize: 34,
                                        fontWeight: FontWeight.w800,
                                        color: IsleColors.ink)),
                                if (_rt.settings.showPhonetic)
                                  Text(w.phonetic,
                                      style: const TextStyle(
                                          fontSize: 15,
                                          color: Color(0xFF6B7B7D))),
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
                      const SizedBox(height: 14),
                      // 配图区：重点词才有；无图词退化为纯文字卡片。
                      if (showImage)
                        GestureDetector(
                          onTap: () => _rt.tts.speakWord(w.word,
                              enabled: _rt.settings.ttsEnabled),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: Image.asset(
                              w.image,
                              width: double.infinity,
                              height: 168,
                              fit: BoxFit.cover,
                              cacheWidth: 480,
                              gaplessPlayback: false,
                              errorBuilder: (_, __, ___) =>
                                  _EmojiBanner(
                                      emoji: w.emoji, word: w.word, icon: w.icon),
                            ),
                          ),
                        )
                      else
                        _EmojiBanner(emoji: w.emoji, word: w.word, icon: w.icon),
                      const SizedBox(height: 16),
                      _SectionLabel('例句 · 常速朗读'),
                      const SizedBox(height: 6),
                      GestureDetector(
                        onTap: () => _rt.tts.speakSentence(w.example,
                            enabled: _rt.settings.ttsEnabled),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                  w.example.isEmpty ? '暂无例句' : w.example,
                                  style: TextStyle(
                                      fontSize: 16,
                                      height: 1.5,
                                      fontWeight: FontWeight.w600,
                                      color: w.example.isEmpty
                                          ? const Color(0xFF8A9A9C)
                                          : IsleColors.ink)),
                            ),
                            const Icon(Icons.play_circle_outline,
                                color: IsleColors.sea, size: 22),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (w.exampleCn.isNotEmpty)
                        Text(w.exampleCn,
                            style: const TextStyle(
                                fontSize: 13.5, color: Color(0xFF5B6B6D))),
                      const SizedBox(height: 16),
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _showMeaning = !_showMeaning),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            children: [
                              const _SectionLabel('中文释义'),
                              const SizedBox(width: 6),
                              Icon(
                                  _showMeaning
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                  size: 16,
                                  color: const Color(0xFF8A9A9C)),
                            ],
                          ),
                        ),
                      ),
                      if (_showMeaning) ...[
                        const SizedBox(height: 6),
                        for (final s in (w.senses.isEmpty
                            ? [Sense(pos: w.pos, texts: w.meanings)]
                            : w.senses))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 40,
                                  child: Padding(
                                    padding: const EdgeInsets.only(top: 7),
                                    child: Text(s.pos,
                                        style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w700,
                                            color: Color(0xFF5B6B6D))),
                                  ),
                                ),
                                Expanded(
                                  child: Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      for (final m in s.texts)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 12, vertical: 7),
                                          decoration: BoxDecoration(
                                            color: IsleColors.mint,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Text(m,
                                              style: const TextStyle(
                                                  fontSize: 15,
                                                  color: IsleColors.ink)),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(height: 2),
                      ],
                      const SizedBox(height: 12),
                        if (w.synonyms.isNotEmpty)
                          Text('近义：${w.synonyms.join('、')}',
                              style: const TextStyle(
                                  fontSize: 12.5, color: Color(0xFF5B6B6D))),
                        if (w.antonyms.isNotEmpty)
                          Text('反义：${w.antonyms.join('、')}',
                              style: const TextStyle(
                                  fontSize: 12.5, color: Color(0xFF5B6B6D))),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(w.tag,
                              style: const TextStyle(
                                  fontSize: 11, color: Color(0xFF8A9A9C))),
                          if (w.hasImage) ...[
                            const Text('· 有配图',
                                style: TextStyle(
                                    fontSize: 11, color: Color(0xFF8A9A9C))),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 18),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _index == 0 ? null : () => _go(-1),
                      child: const Text('上一个'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _index >= _words.length - 1
                          ? null
                          : () => _go(1),
                      child: const Text('下一个'),
                    ),
                  ),
                ],
              ),
            ),
            // 底部引导去主动回忆
            TextButton.icon(
              onPressed: () {
                Navigator.of(context).pushReplacement(MaterialPageRoute(
                    builder: (_) => RecallScreen(startWordId: w.id)));
              },
              icon: const Icon(Icons.visibility_off_outlined, size: 18),
              label: const Text('遮住释义，试试主动回忆'),
            ),
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Text(text,
        style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: Color(0xFF8A9A9C)));
  }
}

class _EmojiBanner extends StatelessWidget {
  final String emoji;
  final String word;
  final String icon;
  const _EmojiBanner({required this.emoji, required this.word, this.icon = ''});

  double _size(String label) {
    if (emoji.isEmpty) return 40;
    return emojiFontSize(label);
  }

  @override
  Widget build(BuildContext context) {
    final label = emoji.isNotEmpty
        ? emoji
        : (word.isEmpty ? '?' : word[0].toUpperCase());
    return Container(
      height: 96,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFF2F7F5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: icon.isNotEmpty
          ? Image.asset(
              icon,
              width: 64,
              height: 64,
              cacheWidth: 128,
              errorBuilder: (_, __, ___) => Text(
                label,
                style: TextStyle(
                  fontSize: _size(label),
                  fontWeight: FontWeight.w800,
                  color: IsleColors.sea,
                ),
              ),
            )
          : Text(
              label,
              style: TextStyle(
                fontSize: _size(label),
                fontWeight: FontWeight.w800,
                color: IsleColors.sea,
              ),
            ),
    );
  }
}

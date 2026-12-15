import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme.dart';
import '../services/app_runtime.dart';
import 'learn_screen.dart';
import 'mistakes_screen.dart';
import 'recall_screen.dart';
import 'settings_screen.dart';
import 'word_list_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, int> _stats = const {};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final rt = AppRuntime.instance;
    final s = await rt.db.stats();
    final progress = await rt.db.allProgress();
    final bookWords = rt.wordsOf(rt.settings.vocabBook);
    var learned = 0;
    var mastered = 0;
    for (final w in bookWords) {
      final p = progress[w.id];
      if (p == null) continue;
      if (p.stage >= 1) learned++;
      if (p.stage >= 3) mastered++;
    }
    if (!mounted) return;
    setState(() {
      _stats = {
        ...s,
        'total': bookWords.length,
        'learned': learned,
        'mastered': mastered,
      };
    });
  }

  Future<void> _open(Widget page) async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => page));
    _refresh();
  }

  Widget _bookChip(ExamBook b) {
    final selected = AppRuntime.instance.settings.vocabBook == b;
    return ChoiceChip(
      label: Text(b.label),
      selected: selected,
      showCheckmark: false,
      onSelected: (_) async {
        await AppRuntime.instance.settings.setVocabBook(b);
        await _refresh();
      },
      labelStyle: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : IsleColors.ink),
      selectedColor: IsleColors.sea,
      backgroundColor: Colors.white,
      side: BorderSide(
          color: selected ? IsleColors.sea : const Color(0xFFE3E8E6)),
      visualDensity: VisualDensity.compact,
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _stats['total'] ?? AppRuntime.instance.words.length;
    final learned = _stats['learned'] ?? 0;
    final mastered = _stats['mastered'] ?? 0;
    final mistakes = _stats['mistakes'] ?? 0;
    final progress = total == 0 ? 0.0 : (mastered / total).clamp(0.0, 1.0);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: const BoxDecoration(
                      color: IsleColors.deep,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: const Text('🏝️', style: TextStyle(fontSize: 22)),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('孤岛单词',
                            style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: IsleColors.ink)),
                        Text('IsleWord · 完全离线',
                            style: TextStyle(
                                fontSize: 12, color: Color(0xFF5B6B6D))),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '设置',
                    onPressed: () => _open(const SettingsScreen()),
                    icon: const Icon(Icons.settings_outlined,
                        color: IsleColors.ink),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: IsleColors.deep,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '断网也能背，遮住也能想。',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '先看画面建立联想，再遮住释义主动回忆。\n不联网、不登录、不传一个字。',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.75),
                          fontSize: 13,
                          height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 8,
                        backgroundColor: Colors.white.withValues(alpha: 0.15),
                        valueColor: const AlwaysStoppedAnimation(IsleColors.coral),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '已掌握 $mastered / $total 词',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.8),
                          fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _Stat(
                    label: '词库',
                    value: '$total',
                    hint: '全部词条',
                    onTap: () => _open(const WordListScreen(
                        title: '词库', scope: WordScope.all)),
                  ),
                  const SizedBox(width: 10),
                  _Stat(
                    label: '学过',
                    value: '$learned',
                    hint: '翻过的词',
                    onTap: () => _open(const WordListScreen(
                        title: '学过的词', scope: WordScope.learned)),
                  ),
                  const SizedBox(width: 10),
                  _Stat(
                    label: '错词',
                    value: '$mistakes',
                    hint: '答错的词',
                    onTap: () => _open(const MistakesScreen()),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('词表',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF5B6B6D))),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final b in ExamBook.values) _bookChip(b),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Text('今天从哪座岛开始？',
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: IsleColors.ink)),
              const SizedBox(height: 12),
              _EntryCard(
                emoji: '🌅',
                title: '新学',
                subtitle: '看图听音读例句，把词和画面绑定',
                color: IsleColors.mint,
                onTap: () => _open(const LearnScreen()),
              ),
              const SizedBox(height: 12),
              _EntryCard(
                emoji: '🕶️',
                title: '主动回忆测试',
                subtitle: '遮住释义和配图，只凭单词写出中文',
                color: const Color(0xFFFFE3D9),
                onTap: () => _open(const RecallScreen()),
              ),
              const SizedBox(height: 12),
              _EntryCard(
                emoji: '✍️',
                title: '中写英',
                subtitle: '给中文释义，把英文单词拼出来',
                color: const Color(0xFFE3F1FF),
                onTap: () => _open(const RecallScreen(reverse: true)),
              ),
              const SizedBox(height: 12),
              _EntryCard(
                emoji: '🪝',
                title: '错词本',
                subtitle: '答错的词自动收进来，随时重新挑战',
                color: const Color(0xFFE7E9F7),
                onTap: () => _open(const MistakesScreen()),
              ),
              const SizedBox(height: 20),
              Center(
                child: Text('所有数据只存在这台手机上',
                    style: TextStyle(
                        fontSize: 11, color: Colors.black.withValues(alpha: 0.35))),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  final String hint;
  final VoidCallback onTap;
  const _Stat({
    required this.label,
    required this.value,
    required this.hint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE6ECEB)),
        ),
        child: Column(
          children: [
            Text(value,
                style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: IsleColors.ink)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(fontSize: 12, color: Color(0xFF5B6B6D))),
          ],
        ),
        ),
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  final String emoji;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _EntryCard({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Text(emoji, style: const TextStyle(fontSize: 26)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: IsleColors.ink)),
                    const SizedBox(height: 3),
                    Text(subtitle,
                        style: const TextStyle(
                            fontSize: 12.5,
                            color: Color(0xFF4E5E60),
                            height: 1.35),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: IsleColors.ink),
            ],
          ),
        ),
      ),
    );
  }
}

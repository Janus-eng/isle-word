import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme.dart';
import '../services/app_runtime.dart';
import 'recall_screen.dart';

class MistakesScreen extends StatefulWidget {
  const MistakesScreen({super.key});

  @override
  State<MistakesScreen> createState() => _MistakesScreenState();
}

class _MistakesScreenState extends State<MistakesScreen> {
  List<Mistake>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final list = await AppRuntime.instance.db.mistakes();
    if (mounted) setState(() => _items = list);
  }

  Future<void> _remove(Mistake m) async {
    await AppRuntime.instance.db.removeMistake(m.wordId);
    _load();
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('清空错词本？'),
        content: const Text('只清空错词记录，学习进度不受影响。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true), child: const Text('清空')),
        ],
      ),
    );
    if (ok != true) return;
    final db = AppRuntime.instance.db;
    for (final m in _items ?? <Mistake>[]) {
      await db.removeMistake(m.wordId);
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(
        title: const Text('错词本'),
        actions: [
          if ((items ?? const []).isNotEmpty)
            TextButton(onPressed: _clearAll, child: const Text('清空')),
        ],
      ),
      body: items == null
          ? const Center(child: CircularProgressIndicator())
          : items.isEmpty
              ? const _Empty()
              : SafeArea(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 24),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => _MistakeCard(
                      item: items[i],
                      onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) =>
                                RecallScreen(startWordId: items[i].wordId)));
                        _load();
                      },
                      onRemove: () => _remove(items[i]),
                    ),
                  ),
                ),
    );
  }
}

class _MistakeCard extends StatelessWidget {
  final Mistake item;
  final VoidCallback onTap;
  final VoidCallback onRemove;
  const _MistakeCard(
      {required this.item, required this.onTap, required this.onRemove});

  @override
  Widget build(BuildContext context) {
    final word = AppRuntime.instance.db.wordById[item.wordId];
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(word?.word ?? item.word,
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: IsleColors.ink)),
                        const SizedBox(width: 8),
                        Text(word?.phonetic ?? '',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF8A9A9C))),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('标准：${word?.posMeanings ?? ''}',
                        style: const TextStyle(
                            fontSize: 13, color: Color(0xFF4E5E60))),
                    if (item.input.isNotEmpty)
                      Text('上次写：${item.input}',
                          style: const TextStyle(
                              fontSize: 12, color: IsleColors.warn)),
                    const SizedBox(height: 2),
                    Text('错 ${item.wrongTimes} 次 · 相似度 ${(item.rawSim * 100).toStringAsFixed(0)}%',
                        style: const TextStyle(
                            fontSize: 11, color: Color(0xFF8A9A9C))),
                  ],
                ),
              ),
              IconButton(
                tooltip: '移出错词本',
                onPressed: onRemove,
                icon: const Icon(Icons.close, size: 20, color: Color(0xFF8A9A9C)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('🪝', style: TextStyle(fontSize: 48)),
          const SizedBox(height: 10),
          const Text('错词本是空的',
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: IsleColors.ink)),
          const SizedBox(height: 4),
          Text('回忆测试里答错或写反的词会自动收进来',
              style: TextStyle(
                  fontSize: 12.5, color: Colors.black.withValues(alpha: 0.4))),
        ],
      ),
    );
  }
}

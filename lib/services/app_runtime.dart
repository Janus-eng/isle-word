import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../data/db.dart';
import '../data/models.dart';
import 'scoring_engine.dart';
import 'settings_service.dart';
import 'tts_service.dart';
import 'vector_store.dart';

/// 启动时一次性装配的本地运行时。
class AppRuntime {
  AppRuntime._();
  static final AppRuntime instance = AppRuntime._();

  late final AppDatabase db;
  late final VectorStore vectors;
  late Thresholds thresholds;
  late ScoringEngine engine;
  late final SettingsService settings;
  late final TtsService tts;

  bool ready = false;
  List<Word> words = const [];
  /// 中文例句里要加粗的目标词，按词条 id 索引（example_bold.json）。
  final Map<int, List<String>> exampleBold = {};
  Map<String, dynamic>? _thresholdJson;

  Future<void> boot() async {
    if (ready) return;
    db = AppDatabase.instance;
    vectors = VectorStore();
    settings = SettingsService.instance;
    tts = TtsService.instance;

    await db.database;
    words = await db.loadWords();
    await _loadExampleBold();

    await settings.load();
    thresholds = await _loadThresholds(settings.gradingMode);
    await vectors.load();
    engine = ScoringEngine(t: thresholds, vectors: vectors);
    settings.addListener(_syncGradingMode);
    // TTS 引擎异步初始化（最长 8 秒），不阻塞启动；点发音时会再重试。
    tts.init();

    ready = true;
  }

  Future<void> _loadExampleBold() async {
    try {
      final raw = await rootBundle.loadString('assets/data/example_bold.json');
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final hints = data['hints'];
      if (hints is! Map) return;
      exampleBold.clear();
      hints.forEach((key, value) {
        final id = int.tryParse('$key');
        if (id == null || value is! List) return;
        exampleBold[id] = value.map((e) => '$e').toList();
      });
    } catch (_) {
      // 资源缺失时不阻塞启动，中文例句退回不加粗。
    }
  }

  Future<Thresholds> _loadThresholds(GradingMode mode) async {
    try {
      _thresholdJson ??=
          jsonDecode(await rootBundle.loadString('assets/config/thresholds.json'))
              as Map<String, dynamic>;
      return Thresholds.fromJson(_thresholdJson!, mode: mode);
    } catch (_) {
      return Thresholds.defaults();
    }
  }

  /// 设置页切换严格度后立即生效，不用重启。
  void _syncGradingMode() {
    if (!ready) return;
    final mode = settings.gradingMode;
    if (mode == thresholds.mode) return;
    thresholds = _thresholdJson == null
        ? Thresholds.defaults(mode: mode)
        : Thresholds.fromJson(_thresholdJson!, mode: mode);
    engine = ScoringEngine(t: thresholds, vectors: vectors);
  }

  Word wordOf(int id) => db.wordById[id]!;

  /// 按词表过滤后的词条（缓存），未知词表回退全部。
  final Map<ExamBook, List<Word>> _bookCache = {};

  List<Word> wordsOf(ExamBook book) {
    if (book == ExamBook.all) return words;
    return _bookCache.putIfAbsent(
        book, () => words.where((w) => w.inBook(book)).toList());
  }

  List<Word> get activeWords => wordsOf(settings.vocabBook);

  /// 新学顺序：当前词表，按 id。
  List<Word> get learnQueue => activeWords;
}

import 'package:flutter/foundation.dart';

import '../data/db.dart';
import '../data/models.dart';

/// 轻量设置存储：全部写进 SQLite 的 meta 表，不额外引入插件、不占额外文件。
class SettingsService extends ChangeNotifier {
  SettingsService._();
  static final SettingsService instance = SettingsService._();

  static const kTtsEnabled = 'tts_enabled';
  static const kAutoSpeak = 'auto_speak';
  static const kMinimalMode = 'minimal_no_image';
  static const kShowPhonetic = 'show_phonetic';
  static const kGradingMode = 'grading_mode';
  static const kVocabBook = 'vocab_book';

  final AppDatabase _db = AppDatabase.instance;

  bool ttsEnabled = true;
  bool autoSpeak = true;
  bool minimalMode = false;
  bool showPhonetic = true;
  GradingMode gradingMode = GradingMode.standard;
  ExamBook vocabBook = ExamBook.all;

  Future<void> load() async {
    ttsEnabled = await _getBool(kTtsEnabled, fallback: true);
    autoSpeak = await _getBool(kAutoSpeak, fallback: true);
    minimalMode = await _getBool(kMinimalMode, fallback: false);
    showPhonetic = await _getBool(kShowPhonetic, fallback: true);
    gradingMode = GradingMode.fromKey(await _db.metaGet(kGradingMode));
    vocabBook = ExamBook.fromKey(await _db.metaGet(kVocabBook));
    notifyListeners();
  }

  Future<bool> _getBool(String key, {required bool fallback}) async {
    final v = await _db.metaGet(key);
    if (v == null) return fallback;
    return v == '1' || v == 'true';
  }

  Future<void> setTtsEnabled(bool v) async {
    ttsEnabled = v;
    notifyListeners();
    await _db.metaSet(kTtsEnabled, v ? '1' : '0');
  }

  Future<void> setAutoSpeak(bool v) async {
    autoSpeak = v;
    notifyListeners();
    await _db.metaSet(kAutoSpeak, v ? '1' : '0');
  }

  Future<void> setMinimalMode(bool v) async {
    minimalMode = v;
    notifyListeners();
    await _db.metaSet(kMinimalMode, v ? '1' : '0');
  }

  Future<void> setVocabBook(ExamBook b) async {
    if (vocabBook == b) return;
    vocabBook = b;
    notifyListeners();
    await _db.metaSet(kVocabBook, b.key);
  }

  Future<void> setGradingMode(GradingMode m) async {
    if (gradingMode == m) return;
    gradingMode = m;
    notifyListeners();
    await _db.metaSet(kGradingMode, m.key);
  }

  Future<void> setShowPhonetic(bool v) async {
    showPhonetic = v;
    notifyListeners();
    await _db.metaSet(kShowPhonetic, v ? '1' : '0');
  }
}

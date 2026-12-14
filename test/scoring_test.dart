import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isle_word/data/models.dart';
import 'package:isle_word/services/scoring_engine.dart';
import 'package:isle_word/services/text_splitter.dart';
import 'package:isle_word/services/vector_store.dart';

void main() {
  late List<Word> words;
  late VectorStore vectors;
  late ScoringEngine engine;

  setUpAll(() {
    final raw = File('assets/data/words.json').readAsStringSync();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    words = [
      for (final j in (data['words'] as List).cast<Map<String, dynamic>>())
        Word.fromJson(j)
    ];
    vectors = VectorStore();
    final vraw = File('assets/data/vectors.json').readAsStringSync();
    vectors.ingest(vraw);
    final traw =
        File('assets/config/thresholds.json').readAsStringSync();
    engine = ScoringEngine(
        t: Thresholds.fromJson(jsonDecode(traw) as Map<String, dynamic>),
        vectors: vectors);
  });

  Word w(String word) => words.firstWhere((e) => e.word == word);

  group('输入拆分', () {
    test('空格、逗号、顿号、分号都能拆', () {
      expect(TextSplitter.split('放弃 抛弃，遗弃、舍弃;丢弃'),
          ['放弃', '抛弃', '遗弃', '舍弃', '丢弃']);
    });
    test('全角与句末标点归一化', () {
      expect(TextSplitter.normalize('放弃。'), '放弃');
      expect(TextSplitter.normalize('  ＡＢＣ  '), 'ABC');
    });
  });

  group('规则优先', () {
    test('命中 meanings 判 correct +1.0', () {
      final r = engine.score(w('abandon'), '放弃');
      expect(r.verdict, Verdict.correct);
      expect(r.score, 1.0);
      expect(r.hitRule, 'meanings/synonyms');
    });

    test('命中 synonyms 判 correct', () {
      final r = engine.score(w('abandon'), '舍弃');
      expect(r.verdict, Verdict.correct);
    });

    test('命中 antonyms 判 opposite -1.0', () {
      final r = engine.score(w('abandon'), '坚持');
      expect(r.verdict, Verdict.opposite);
      expect(r.score, -1.0);
      expect(engine.feedback(r), '意思写反了');
    });

    test('多短语中任意一个正确即算对', () {
      final r = engine.score(w('abandon'), '放弃，抛弃');
      expect(r.verdict, Verdict.correct);
    });

    test('含否定的正确表达不被反义规则误伤', () {
      final r = engine.score(w('ambiguous'), '不明确');
      expect(r.verdict, Verdict.correct);
      expect(r.matchedPhrase, '不明确');
    });

    test('自然表达包含释义也命中', () {
      final r = engine.score(w('abandon'), '他放弃了');
      expect(r.verdict, Verdict.correct);
    });
  });

  group('向量兜底', () {
    test('词库未登录但语义接近的输入不判错', () {
      final r = engine.score(w('abandon'), '丢下不管');
      expect(r.verdict, isNot(Verdict.opposite));
      expect(r.hitRule, anyOf('vector', 'meanings/synonyms'));
      expect(r.score, greaterThanOrEqualTo(0.0));
    });

    test('完全无关的输入判 wrong 且映射分为负', () {
      final r = engine.score(w('abandon'), '苹果香蕉电脑');
      expect(r.verdict, Verdict.wrong);
      expect(r.score, lessThan(0));
      expect(r.score, greaterThanOrEqualTo(-1.0));
    });

    test('close 的映射分落在配置区间', () {
      final t = engine.t;
      final probes = ['不要了', '丢下', '扔了', '放下走人'];
      for (final p in probes) {
        final r = engine.score(w('abandon'), p);
        if (r.verdict == Verdict.close) {
          expect(r.score, greaterThanOrEqualTo(t.closeScoreMin));
          expect(r.score, lessThanOrEqualTo(t.closeScoreMax));
        }
      }
    });

    test('wrong 的映射分落在配置区间', () {
      final t = engine.t;
      for (final p in ['今天天气不错', '桌子', '跑得快']) {
        final r = engine.score(w('fragile'), p);
        if (r.verdict == Verdict.wrong) {
          expect(r.score, greaterThanOrEqualTo(t.wrongScoreMin));
          expect(r.score, lessThanOrEqualTo(t.wrongScoreMax));
        }
      }
    });
  });

  group('阈值配置', () {
    test('阈值顺序正确', () {
      final t = engine.t;
      expect(t.simWrongFloor, lessThan(t.simClose));
      expect(t.simClose, lessThan(t.simCorrect));
      expect(t.closeScoreMin, greaterThan(0));
      expect(t.closeScoreMax, lessThan(t.correctScore));
      expect(t.wrongScoreMax, lessThan(0));
    });
  });
}

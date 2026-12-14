import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:isle_word/data/models.dart';
import 'package:isle_word/services/scoring_engine.dart';
import 'package:isle_word/services/vector_store.dart';

/// 阈值校准脚本。
///
/// 运行：flutter test test/threshold_calibration_test.dart
/// 输出每类样本的 raw_sim 分布，断言当前 thresholds.json 的阈值能把
/// “同义改写”和“无关释义”分开；若断言失败，按打印的建议值调整阈值。
void main() {
  late List<Word> words;
  late VectorStore vectors;
  late ScoringEngine engine;
  late Thresholds t;

  final probes = <String, List<String>>{
    'abandon': ['不要了', '丢下不管', '扔在一边'],
    'abundant': ['很多', '多得很', '不愁不够'],
    'ambiguous': ['说不清', '含糊不清', '两种理解'],
    'anticipate': ['料到', '预感', '想到会发生'],
    'compensate': ['赔钱', '补回来', '弥补损失'],
    'concise': ['简短', '不废话', '干净利落'],
    'deteriorate': ['变糟', '越来越差', '垮下去'],
    'diminish': ['变小', '减弱', '一点点变少'],
    'empirical': ['实验得来', '看数据', '试出来的'],
    'fragile': ['一碰就坏', '不结实', '容易碎'],
    'inevitable': ['躲不过', '早晚会', '注定发生'],
    'profound': ['有见地', '打动人心', '深'],
  };

  setUpAll(() {
    final raw = File('assets/data/words.json').readAsStringSync();
    final data = jsonDecode(raw) as Map<String, dynamic>;
    words = [
      for (final j in (data['words'] as List).cast<Map<String, dynamic>>())
        Word.fromJson(j)
    ];
    vectors = VectorStore();
    vectors.ingest(File('assets/data/vectors.json').readAsStringSync());
    final traw = File('assets/config/thresholds.json').readAsStringSync();
    t = Thresholds.fromJson(jsonDecode(traw) as Map<String, dynamic>);
    engine = ScoringEngine(t: t, vectors: vectors);
  });

  test('同义改写与无关释义的相似度分布可分离', () {
    final positives = <double>[];
    final negatives = <double>[];
    final rows = <String>[];

    for (final entry in probes.entries) {
      final word = words.firstWhere((w) => w.word == entry.key);
      final pScores = <double>[];
      for (final p in entry.value) {
        final r = engine.score(word, p);
        pScores.add(r.rawSim);
        positives.add(r.rawSim);

        // 与其他词的释义比较，作为“无关输入”的负样本。
        var maxOther = 0.0;
        for (final other in words) {
          if (other.id == word.id) continue;
          for (final m in other.meanings) {
            final sim = vectors.bestSimilarity(other, p);
            if (sim.sim > maxOther) maxOther = sim.sim;
          }
        }
        negatives.add(maxOther);
      }
      final avg = pScores.reduce((a, b) => a + b) / pScores.length;
      rows.add('  ${entry.key.padRight(12)} ${pScores.map((e) => e.toStringAsFixed(3)).join('  ')}  avg=${avg.toStringAsFixed(3)}');
    }

    String stat(List<double> xs) {
      final sorted = [...xs]..sort();
      double p(double q) =>
          sorted[((sorted.length - 1) * q).round().clamp(0, sorted.length - 1)];
      return 'min=${sorted.first.toStringAsFixed(3)} p10=${p(0.10).toStringAsFixed(3)} '
          'p50=${p(0.50).toStringAsFixed(3)} p90=${p(0.90).toStringAsFixed(3)} '
          'max=${sorted.last.toStringAsFixed(3)}';
    }

    // ignore: avoid_print
    print('正样本（正确改写） raw_sim: ${stat(positives)}');
    // ignore: avoid_print
    print('负样本（与其他词重合） raw_sim: ${stat(negatives)}');
    // ignore: avoid_print
    print('按词：');
    for (final r in rows) {
      // ignore: avoid_print
      print(r);
    }
    // ignore: avoid_print
    print('当前阈值 correct=${t.simCorrect} close=${t.simClose}');

    final sortedPos = [...positives]..sort();
    final p25 = sortedPos[(sortedPos.length * 0.25).floor()];
    final sortedNeg = [...negatives]..sort();
    final n95 = sortedNeg[((sortedNeg.length - 1) * 0.95).round()];

    // 至少 60% 的正确改写要达到 close 线以上。
    final reach = positives.where((s) => s >= t.simClose).length / positives.length;
    // ignore: avoid_print
    print('正确改写达到 close 线比例: ${(reach * 100).toStringAsFixed(1)}%');

    if (p25 < t.simClose) {
      // ignore: avoid_print
      print('建议：sim_close 下调到 ${(p25 - 0.02).clamp(0.30, 0.95).toStringAsFixed(2)}');
    }
    if (n95 > t.simClose && n95 < t.simCorrect) {
      // ignore: avoid_print
      print('注意：负样本 p95=${n95.toStringAsFixed(3)} 高于 close 线，可能需要更严格的同义规则');
    }

    expect(reach, greaterThanOrEqualTo(0.60),
        reason: '正确改写覆盖率不足，阈值或向量表需要校准');
    expect(p25, greaterThanOrEqualTo(t.simWrongFloor),
        reason: '正样本下四分位低于 wrong 下限，阈值过严');
  });
}

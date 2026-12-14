import '../data/models.dart';
import 'text_splitter.dart';
import 'vector_store.dart';

/// 全本地判分引擎：规则优先，向量兜底，结果映射到 -1.0 ~ +1.0。
///
/// 判定顺序：
/// 1. 按空格/逗号/顿号等拆分多个短语；
/// 2. 精确命中 antonyms  -> opposite（-1.0，意思写反）；
/// 3. 精确命中 meanings / synonyms -> correct（+1.0）；
/// 4. 短语包含上述词条 -> 同样按规则判（含否定前缀的短语不参与反义包含判定）；
/// 5. 均未命中 -> 本地向量最大余弦相似度 raw_sim，按阈值分 correct / close / wrong。
class ScoringEngine {
  final Thresholds t;
  final VectorStore vectors;

  const ScoringEngine({required this.t, required this.vectors});

  /// 校准/测试时可注入阈值。
  ScoringEngine withThresholds(Thresholds next) =>
      ScoringEngine(t: next, vectors: vectors);

  ScoreResult score(Word word, String rawInput) {
    final input = rawInput.trim();
    if (input.isEmpty) {
      return ScoreResult(
        verdict: Verdict.wrong,
        score: t.wrongScoreMax,
        rawSim: 0,
        matchedPhrase: '',
        hitRule: 'empty',
        userInput: input,
      );
    }

    final phrases = TextSplitter.split(input);
    if (phrases.isEmpty) {
      return ScoreResult(
        verdict: Verdict.wrong,
        score: t.wrongScoreMax,
        rawSim: 0,
        matchedPhrase: '',
        hitRule: 'empty',
        userInput: input,
      );
    }

    final antonyms = [for (final a in word.antonyms) TextSplitter.normalize(a)];
    final corrects = [for (final c in word.acceptables) TextSplitter.normalize(c)];

    // 第 1 轮：精确匹配。
    for (final p in phrases) {
      if (antonyms.contains(p)) {
        return _ruleResult(word, Verdict.opposite, -1.0, p, 'antonyms', input);
      }
    }
    for (final p in phrases) {
      if (corrects.contains(p)) {
        return _ruleResult(word, Verdict.correct, t.correctScore, p, 'meanings/synonyms', input);
      }
    }

    // 第 2 轮：包含匹配（输入"他放弃了"这类自然表达，或只写了释义的一部分）。
    // 严格档只认精确同义，这一轮整体跳过。
    if (t.partialMatch) {
      for (final p in phrases) {
        if (p.length < 2) continue;
        final pNeg = _startsWithNegation(p);
        for (final c in corrects) {
          if (c.length < 2) continue;
          // 输入里包含完整释义：p 更长
          if (p.length > c.length && p.contains(c)) {
            // 「不结实」不该算命中「结实」
            if (pNeg && !_startsWithNegation(c)) continue;
            return _ruleResult(word, Verdict.correct, t.correctScore, c,
                'meanings/synonyms', input);
          }
          // 输入是释义的一部分（如「不可避免」对「不可避免的」）：只容许差 1~2 个字
          if (c.length > p.length &&
              c.contains(p) &&
              c.length - p.length <= 2) {
            return _ruleResult(word, Verdict.correct, t.correctScore, c,
                'meanings/synonyms', input);
          }
        }
      }
      for (final p in phrases) {
        if (_startsWithNegation(p)) continue;
        for (final a in antonyms) {
          if (a.length >= 2 && p.length > a.length && p.contains(a)) {
            return _ruleResult(
                word, Verdict.opposite, -1.0, a, 'antonyms', input);
          }
        }
      }
    }

    // 第 3 轮：向量兜底。逐短语取最高相似度。
    SimResult best = const SimResult(sim: 0, phrase: '', space: 'none');
    for (final p in phrases) {
      final sim = vectors.bestSimilarity(word, p);
      if (sim.sim > best.sim) best = sim;
    }
    final raw = best.sim;

    final isHash = best.space == 'hash';
    final hi = isHash ? t.hashCorrect : t.simCorrect; // 哈希空间阈值单独配置
    final lo = isHash ? t.hashClose : t.simClose;

    if (raw >= hi) {
      return ScoreResult(
        verdict: Verdict.correct,
        score: t.correctScore,
        rawSim: raw,
        matchedPhrase: best.phrase,
        hitRule: 'vector',
        userInput: input,
      );
    }
    // 严格档不给「接近」这一档：只要没达到正确阈值就算错。
    if (t.mode != GradingMode.strict && raw >= lo) {
      final span = (hi - lo).clamp(1e-6, 1.0);
      final ratio = ((raw - lo) / span).clamp(0.0, 1.0);
      final mapped = t.closeScoreMin + ratio * (t.closeScoreMax - t.closeScoreMin);
      final score = double.parse(mapped.toStringAsFixed(2));
      if (t.closeAsCorrect) {
        // 宽容档：近义直接算对，但标成模糊掌握。
        return ScoreResult(
          verdict: Verdict.correct,
          score: score,
          rawSim: raw,
          matchedPhrase: best.phrase,
          hitRule: 'vector-close',
          userInput: input,
          lenientFuzzy: true,
        );
      }
      return ScoreResult(
        verdict: Verdict.close,
        score: score,
        rawSim: raw,
        matchedPhrase: best.phrase,
        hitRule: 'vector',
        userInput: input,
      );
    }
    final span = lo.clamp(1e-6, 1.0);
    final ratio = (raw / span).clamp(0.0, 1.0);
    final mapped = t.wrongScoreMin + ratio * (t.wrongScoreMax - t.wrongScoreMin);
    return ScoreResult(
      verdict: Verdict.wrong,
      score: double.parse(mapped.toStringAsFixed(2)),
      rawSim: raw,
      matchedPhrase: best.phrase,
      hitRule: 'vector',
      userInput: input,
    );
  }

  ScoreResult _ruleResult(Word word, Verdict v, double score, String phrase,
      String rule, String input) {
    return ScoreResult(
      verdict: v,
      score: score,
      rawSim: 1.0,
      matchedPhrase: phrase,
      hitRule: rule,
      userInput: input,
    );
  }

  static const _negations = ['不', '没', '无', '非', '未', '别'];
  bool _startsWithNegation(String s) =>
      s.isNotEmpty && _negations.contains(s.substring(0, 1));

  String feedback(ScoreResult r) {
    switch (r.verdict) {
      case Verdict.correct:
        return '答对了';
      case Verdict.opposite:
        return '意思写反了';
      case Verdict.close:
        return '意思接近，再想想';
      case Verdict.wrong:
        return '偏差有点大';
    }
  }

  /// 给 UI 用的映射分展示（保留两位）。
  String scoreLabel(ScoreResult r) {
    final s = r.score >= 0 ? '+${r.score.toStringAsFixed(2)}' : r.score.toStringAsFixed(2);
    return s;
  }
}

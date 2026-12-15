import 'dart:convert';

/// 一组同词性的释义，例如 {pos: "v.", texts: ["放弃", "抛弃"]}。
class Sense {
  final String pos;
  final List<String> texts;
  const Sense({required this.pos, required this.texts});

  factory Sense.fromJson(Map<String, dynamic> j) => Sense(
        pos: j['pos'] as String? ?? '',
        texts: (j['texts'] as List? ?? const []).cast<String>(),
      );

  Map<String, dynamic> toJson() => {'pos': pos, 'texts': texts};
}

/// 一个词条的完整本地数据模型。
class Word {
  final int id;
  final String word;
  final String phonetic;
  /// 词性缩写，如 "n. v."、"adj."；可能为空。
  final String pos;
  /// 按词性分组的释义；为空时退回到 meanings。
  final List<Sense> senses;
  final List<String> meanings;
  final List<String> synonyms;
  final List<String> antonyms;
  final String example;
  final String exampleCn;
  final bool hasImage;
  final String image;
  final String emoji;
  /// 具象名词的线条图标资源路径（没有则为空）。
  final String icon;
  final String tag;

  const Word({
    required this.id,
    required this.word,
    required this.phonetic,
    this.pos = '',
    this.senses = const [],
    required this.meanings,
    required this.synonyms,
    required this.antonyms,
    required this.example,
    required this.exampleCn,
    required this.hasImage,
    required this.image,
    required this.emoji,
    required this.icon,
    required this.tag,
  });

  factory Word.fromJson(Map<String, dynamic> j) => Word(
        id: j['id'] as int,
        word: j['word'] as String,
        phonetic: j['phonetic'] as String? ?? '',
        pos: j['pos'] as String? ?? '',
        senses: (j['senses'] as List? ?? const [])
            .map((e) => Sense.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        meanings: (j['meanings'] as List? ?? const []).cast<String>(),
        synonyms: (j['synonyms'] as List? ?? const []).cast<String>(),
        antonyms: (j['antonyms'] as List? ?? const []).cast<String>(),
        example: j['example'] as String? ?? '',
        exampleCn: j['exampleCn'] as String? ?? '',
        hasImage: j['hasImage'] as bool? ?? false,
        image: j['image'] as String? ?? '',
        emoji: j['emoji'] as String? ?? '',
        icon: j['icon'] as String? ?? '',
        tag: j['tag'] as String? ?? '',
      );

  String get allMeanings => meanings.join('；');

  /// 词性分组后的释义文本，用于列表和卡片展示：
  /// "v. 放弃；抛弃　n. 放任"。没有分组时退回扁平释义。
  String get posMeanings {
    if (senses.isEmpty) {
      return pos.isEmpty ? allMeanings : '$pos $allMeanings';
    }
    return senses.map((s) => '${s.pos} ${s.texts.join('；')}').join('　');
  }

  /// 用于规则命中的全部可接受释义（释义 + 同义词 + 分组里的写法）。
  List<String> get acceptables => [
        ...meanings,
        ...synonyms,
        for (final s in senses) ...s.texts,
      ];

  /// 是否属于某个词表。
  bool inBook(ExamBook book) {
    if (book == ExamBook.all) return true;
    if (tag.contains('四六级高频') &&
        (book == ExamBook.cet4 || book == ExamBook.cet6)) {
      return true;
    }
    return tag.contains(book.tag);
  }
}

/// 词表（考试范围）。
enum ExamBook {
  all('all', '全部', ''),
  cet4('cet4', '四级', 'CET4'),
  cet6('cet6', '六级', 'CET6'),
  kaoyan('kaoyan', '考研', '考研'),
  primary('primary', '小学', '小学'),
  junior('junior', '初中', '初中'),
  senior('senior', '高中', '高中');

  final String key;
  final String label;
  final String tag;
  const ExamBook(this.key, this.label, this.tag);

  static ExamBook fromKey(String? key) => ExamBook.values.firstWhere(
        (b) => b.key == key,
        orElse: () => ExamBook.all,
      );
}

/// 学习进度：一张卡片对应一个词。
class Progress {
  final int wordId;
  final int stage; // 0 未学，1 新学中，2 回忆测试，3 掌握
  final int correctCount;
  final int wrongCount;
  final int closeCount;
  final String lastResult; // correct / close / wrong / opposite / null
  final DateTime? lastSeen;
  final DateTime? nextReview;
  final bool fuzzyMastered; // 借助图片提示或人工修正后记为模糊掌握

  const Progress({
    required this.wordId,
    this.stage = 0,
    this.correctCount = 0,
    this.wrongCount = 0,
    this.closeCount = 0,
    this.lastResult = '',
    this.lastSeen,
    this.nextReview,
    this.fuzzyMastered = false,
  });

  Progress copyWith({
    int? stage,
    int? correctCount,
    int? wrongCount,
    int? closeCount,
    String? lastResult,
    DateTime? lastSeen,
    DateTime? nextReview,
    bool? fuzzyMastered,
  }) =>
      Progress(
        wordId: wordId,
        stage: stage ?? this.stage,
        correctCount: correctCount ?? this.correctCount,
        wrongCount: wrongCount ?? this.wrongCount,
        closeCount: closeCount ?? this.closeCount,
        lastResult: lastResult ?? this.lastResult,
        lastSeen: lastSeen ?? this.lastSeen,
        nextReview: nextReview ?? this.nextReview,
        fuzzyMastered: fuzzyMastered ?? this.fuzzyMastered,
      );

  Map<String, Object?> toMap() => {
        'word_id': wordId,
        'stage': stage,
        'correct_count': correctCount,
        'wrong_count': wrongCount,
        'close_count': closeCount,
        'last_result': lastResult,
        'last_seen': lastSeen?.millisecondsSinceEpoch,
        'next_review': nextReview?.millisecondsSinceEpoch,
        'fuzzy_mastered': fuzzyMastered ? 1 : 0,
      };

  factory Progress.fromMap(Map<String, Object?> m) => Progress(
        wordId: m['word_id'] as int,
        stage: m['stage'] as int? ?? 0,
        correctCount: m['correct_count'] as int? ?? 0,
        wrongCount: m['wrong_count'] as int? ?? 0,
        closeCount: m['close_count'] as int? ?? 0,
        lastResult: m['last_result'] as String? ?? '',
        lastSeen: m['last_seen'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['last_seen'] as int),
        nextReview: m['next_review'] == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(m['next_review'] as int),
        fuzzyMastered: (m['fuzzy_mastered'] as int? ?? 0) == 1,
      );
}

/// 错词本条目（与词表联合查询时使用）。
class Mistake {
  final int wordId;
  final String word;
  final String input;
  final double rawSim;
  final String verdict;
  final int wrongTimes;
  final DateTime updatedAt;

  const Mistake({
    required this.wordId,
    required this.word,
    required this.input,
    required this.rawSim,
    required this.verdict,
    required this.wrongTimes,
    required this.updatedAt,
  });
}

/// 判分结论。
enum Verdict { correct, close, wrong, opposite }

class ScoreResult {
  final Verdict verdict;
  final double score; // -1.0 ~ +1.0
  final double rawSim;
  final String matchedPhrase;
  final String hitRule; // meanings / synonyms / antonyms / vector / vector-close
  final String userInput;
  /// 宽容档把「近义」直接算对时置 true：只记模糊掌握。
  final bool lenientFuzzy;

  const ScoreResult({
    required this.verdict,
    required this.score,
    required this.rawSim,
    required this.matchedPhrase,
    required this.hitRule,
    required this.userInput,
    this.lenientFuzzy = false,
  });

  bool get isCorrect => verdict == Verdict.correct;
  bool get needsManualCheck =>
      verdict == Verdict.close || verdict == Verdict.wrong;
}

/// 判分严格度档位，对应设置页的三个选项。
enum GradingMode {
  strict('strict', '严格',
      '只认完全同义的写法，近义偏差算错。适合考试冲刺。'),
  standard('standard', '中等',
      '接受常见同义表达，明显偏差算错。推荐起步。'),
  lenient('lenient', '宽容',
      '近义、方向对就算对，只记模糊掌握。适合初学鼓励。');

  final String key;
  final String label;
  final String description;
  const GradingMode(this.key, this.label, this.description);

  static GradingMode fromKey(String? key) =>
      GradingMode.values.firstWhere((m) => m.key == key,
          orElse: () => GradingMode.standard);
}

/// thresholds.json 的结构。判分档位在 [modes] 里覆盖阈值。
class Thresholds {
  final int version;
  final GradingMode mode;
  final double simCorrect;
  final double simClose;
  final double simWrongFloor;
  final double correctScore;
  final double closeScoreMin;
  final double closeScoreMax;
  final double wrongScoreMin;
  final double wrongScoreMax;
  final double oppositeScore;
  final double lexiconBonus;
  final double hashCorrect;
  final double hashClose;

  /// 允许「输入是释义的一部分」（如「不可避免」对「不可避免的」）；严格档关闭。
  final bool partialMatch;

  /// 宽容档：相似度落在 close 区间也直接算对，但只记模糊掌握。
  final bool closeAsCorrect;

  const Thresholds({
    required this.version,
    required this.mode,
    required this.simCorrect,
    required this.simClose,
    required this.simWrongFloor,
    required this.correctScore,
    required this.closeScoreMin,
    required this.closeScoreMax,
    required this.wrongScoreMin,
    required this.wrongScoreMax,
    required this.oppositeScore,
    required this.lexiconBonus,
    required this.hashCorrect,
    required this.hashClose,
    required this.partialMatch,
    required this.closeAsCorrect,
  });

  factory Thresholds.fromJson(Map<String, dynamic> j,
      {GradingMode mode = GradingMode.standard}) {
    final merged = Map<String, dynamic>.from(j);
    final modes = j['modes'];
    if (modes is Map) {
      final override = modes[mode.key];
      if (override is Map) {
        merged.addAll(Map<String, dynamic>.from(override));
      }
    }
    final simCorrect = (merged['sim_correct'] as num).toDouble();
    final simClose = (merged['sim_close'] as num).toDouble();
    return Thresholds(
      version: merged['version'] as int? ?? 1,
      mode: mode,
      simCorrect: simCorrect,
      simClose: simClose,
      simWrongFloor: (merged['sim_wrong_floor'] as num?)?.toDouble() ?? simClose,
      correctScore: (merged['correct_score'] as num?)?.toDouble() ?? 1.0,
      closeScoreMin: (merged['close_score_min'] as num?)?.toDouble() ?? 0.15,
      closeScoreMax: (merged['close_score_max'] as num?)?.toDouble() ?? 0.55,
      wrongScoreMin: (merged['wrong_score_min'] as num?)?.toDouble() ?? -0.75,
      wrongScoreMax: (merged['wrong_score_max'] as num?)?.toDouble() ?? -0.15,
      oppositeScore: (merged['opposite_score'] as num?)?.toDouble() ?? -1.0,
      lexiconBonus: (merged['lexicon_bonus'] as num?)?.toDouble() ?? 0.0,
      hashCorrect: (merged['hash_sim_correct'] as num?)?.toDouble() ??
          (simCorrect * 0.85),
      hashClose: (merged['hash_sim_close'] as num?)?.toDouble() ??
          (simClose * 0.80),
      partialMatch: merged['partial_match'] as bool? ??
          (mode != GradingMode.strict),
      closeAsCorrect: merged['close_treated_as_correct'] as bool? ??
          (mode == GradingMode.lenient),
    );
  }

  static Thresholds defaults({GradingMode mode = GradingMode.standard}) =>
      Thresholds.fromJson(jsonDecode('''
  {"version":1,"sim_correct":0.70,"sim_close":0.35,"sim_wrong_floor":0.18,
   "correct_score":1.0,"close_score_min":0.15,"close_score_max":0.55,
   "wrong_score_min":-0.75,"wrong_score_max":-0.15,"opposite_score":-1.0,
   "lexicon_bonus":0.0,"hash_sim_correct":0.66,"hash_sim_close":0.30,
   "modes":{
     "strict":{"sim_correct":0.86,"sim_close":0.62,"partial_match":false,
               "close_treated_as_correct":false,"hash_sim_correct":0.80,"hash_sim_close":0.55},
     "standard":{"sim_correct":0.70,"sim_close":0.35,"partial_match":true,
                 "close_treated_as_correct":false,"hash_sim_correct":0.66,"hash_sim_close":0.30},
     "lenient":{"sim_correct":0.52,"sim_close":0.18,"partial_match":true,
                "close_treated_as_correct":true,"close_score_min":0.85,"close_score_max":0.98,
                "wrong_score_min":-0.60,"wrong_score_max":-0.10,
                "hash_sim_correct":0.50,"hash_sim_close":0.16}
   }}
  ''') as Map<String, dynamic>, mode: mode);
}

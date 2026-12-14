/// 计算一个字符串在屏幕上实际占几个 emoji 字形。
///
/// 直接数 code unit 会把两种情况算错：`🧑‍🔧` 这类 ZWJ 序列看着是一个，
/// 码点却有 5 个；`🍳🥐` 是并排两个，码点只有 2 个。字号按字形数量取档。
int emojiGlyphCount(String text) {
  final runes = text.runes.toList();
  var count = 0;
  var i = 0;
  while (i < runes.length) {
    final cp = runes[i];
    if (_isRegionalIndicator(cp) && i + 1 < runes.length && _isRegionalIndicator(runes[i + 1])) {
      count++;
      i += 2;
      continue;
    }
    if (!_isPictographic(cp)) {
      i++;
      continue;
    }
    count++;
    i++;
    while (i < runes.length) {
      final next = runes[i];
      if (_isModifier(next)) {
        i++;
        continue;
      }
      if (next == 0x200D && i + 1 < runes.length) {
        i += 2;
        continue;
      }
      break;
    }
  }
  return count == 0 ? 1 : count;
}

/// emoji 展示字号：一个字形最大，并排越多越小。
double emojiFontSize(String text, {double single = 44, double pair = 32, double many = 24}) {
  switch (emojiGlyphCount(text)) {
    case 1:
      return single;
    case 2:
      return pair;
    default:
      return many;
  }
}

bool _isPictographic(int cp) =>
    (cp >= 0x1F300 && cp <= 0x1FAFF) ||
    (cp >= 0x1F000 && cp <= 0x1F0FF) ||
    (cp >= 0x2600 && cp <= 0x27BF) ||
    (cp >= 0x2B00 && cp <= 0x2BFF) ||
    (cp >= 0x1F1E6 && cp <= 0x1F1FF);

bool _isRegionalIndicator(int cp) => cp >= 0x1F1E6 && cp <= 0x1F1FF;

bool _isModifier(int cp) =>
    cp == 0xFE0F ||
    cp == 0xFE0E ||
    cp == 0x20E3 ||
    (cp >= 0x1F3FB && cp <= 0x1F3FF);

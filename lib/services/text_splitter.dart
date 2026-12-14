import 'dart:math' as math;

/// 把用户输入拆成多个候选短语。
///
/// 规则：空格、中英文逗号、顿号、分号、斜杠、竖线、换行都算分隔；
/// 不做词形还原（中文场景不需要）。
class TextSplitter {
  static final _sep = RegExp(r'[\s,，、;；/|｜\n\r\t]+');

  static List<String> split(String raw) {
    return raw
        .split(_sep)
        .map(normalize)
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
  }

  /// 归一化：全角转半角、去首尾空白、去句号问号感叹号，中文不动。
  static String normalize(String s) {
    final buf = StringBuffer();
    for (final rune in s.runes) {
      var c = rune;
      if (c >= 0xFF01 && c <= 0xFF5E) {
        c -= 0xFEE0;
      } else if (c == 0x3000) {
        c = 0x20;
      }
      if (c == 0x3002 || c == 0x3001) {
        // 。、
        buf.writeCharCode(0x2C);
        continue;
      }
      buf.writeCharCode(c);
    }
    return buf
        .toString()
        .trim()
        .replaceAll(RegExp(r'[.。!！?？"]'), '')
        .trim();
  }
}

/// 字符级 bigram 哈希向量：词典未登录短语的最后一道字面相似度兜底。
class HashVector {
  static const dim = 128;

  static List<double> build(String text, {int dim = HashVector.dim}) {
    final v = List<double>.filled(dim, 0);
    final chars = text.runes.map(String.fromCharCode).toList();
    if (chars.isEmpty) return v;
    for (var i = 0; i < chars.length; i++) {
      final a = chars[i];
      if (i + 1 < chars.length) {
        final bigram = a + chars[i + 1];
        final h = _hash(bigram) % dim;
        v[h] += 1.0;
      } else {
        final h = _hash(a) % dim;
        v[h] += 0.5;
      }
    }
    return l2normalize(v);
  }

  static int _hash(String s) {
    var h = 2166136261;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 16777619) & 0x7fffffff;
    }
    return h;
  }
}

List<double> l2normalize(List<double> v) {
  var sum = 0.0;
  for (final x in v) {
    sum += x * x;
  }
  if (sum == 0) return v;
  final inv = 1 / math.sqrt(sum);
  return [for (final x in v) x * inv];
}

double cosine(List<double> a, List<double> b) {
  final n = math.min(a.length, b.length);
  var s = 0.0;
  for (var i = 0; i < n; i++) {
    s += a[i] * b[i];
  }
  return s;
}

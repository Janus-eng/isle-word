import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;

import '../data/models.dart';
import 'text_splitter.dart';

/// 本地静态词向量表（int8 二进制）。
///
/// 由 `tools/export_vectors_all.py` 从 bge-small-zh-v1.5 导出：
/// 每条短语 256 维 int8，运行时只做查表与整数点积，不加载任何神经网络。
class VectorStore {
  /// 二进制格式：`IWVB` + dim(u16) + count(u32)，随后每条
  /// `keyLen(u16) + key(UTF-8) + dim 个 int8`。
  static const binAssetPath = 'assets/data/vectors.bin';

  final Map<String, Uint8List> _table = {};
  final Map<String, List<double>> _hashProtoCache = {};
  int dim = 256;
  String space = 'not-loaded';

  bool get isLoaded => _table.isNotEmpty;

  Future<void> load() async {
    final data = await rootBundle.load(binAssetPath);
    ingestBytes(data);
  }

  void ingestBytes(ByteData data) {
    final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    if (bytes.length < 10 ||
        bytes[0] != 0x49 || bytes[1] != 0x57 || bytes[2] != 0x56 || bytes[3] != 0x42) {
      throw const FormatException('vectors.bin header mismatch');
    }
    dim = data.getUint16(4, Endian.little);
    final count = data.getUint32(6, Endian.little);
    var off = 10;
    _table.clear();
    for (var i = 0; i < count; i++) {
      if (off + 2 > bytes.length) break;
      final kl = data.getUint16(off, Endian.little);
      off += 2;
      if (off + kl + dim > bytes.length) break;
      final key = utf8.decode(bytes.sublist(off, off + kl));
      off += kl;
      _table[key] = Uint8List.sublistView(bytes, off, off + dim);
      off += dim;
    }
    space = 'bge-small-zh-v1.5-int8 -> PCA -> int8';
  }

  /// 测试用：从旧的 vectors.json 装载（数值已是 int8）。
  void ingest(String jsonText) {
    final data = jsonDecode(jsonText) as Map<String, dynamic>;
    dim = data['dim'] as int? ?? 256;
    space = data['space'] as String? ?? 'unknown';
    _table.clear();
    final phrases = (data['phrases'] as Map?)?.cast<String, dynamic>() ?? {};
    phrases.forEach((k, v) {
      final raw = (v as List).cast<num>();
      final u = Uint8List(raw.length);
      for (var i = 0; i < raw.length; i++) {
        u[i] = raw[i].toInt() & 0xff;
      }
      _table[k] = u;
    });
  }

  /// 目标词的所有可接受释义短语（释义 + 同义词）。
  List<String> prototypesOf(Word w) =>
      [for (final s in w.acceptables) TextSplitter.normalize(s)];

  bool isKnownPhrase(String phrase) =>
      _table.containsKey(TextSplitter.normalize(phrase));

  List<double> _hashOf(String key) =>
      _hashProtoCache.putIfAbsent(key, () => HashVector.build(key));

  double _cosInt8(Uint8List a, Uint8List b) {
    final n = math.min(a.length, b.length);
    var s = 0;
    for (var i = 0; i < n; i++) {
      s += a[i].toSigned(8) * b[i].toSigned(8);
    }
    return s / (127.0 * 127.0);
  }

  /// 输入短语与目标词原型集合的最大余弦相似度。
  ///
  /// 输入在词表内时走 int8 语义余弦；不在表内时退化为字符 bigram 相似度，
  /// 避免「表外写法一律 0 分」。
  SimResult bestSimilarity(Word word, String phrase) {
    final p = TextSplitter.normalize(phrase);
    final inputVec = _table[p];
    var best = 0.0;
    var bestPhrase = '';
    var bestSpace = 'hash';

    for (final proto in prototypesOf(word)) {
      if (proto.isEmpty) continue;
      final double sim;
      final String spaceOf;
      if (inputVec != null) {
        final protoVec = _table[proto];
        if (protoVec == null) continue;
        sim = _cosInt8(inputVec, protoVec);
        spaceOf = 'semantic';
      } else {
        sim = cosine(_hashOf(p), _hashOf(proto));
        spaceOf = 'hash';
      }
      if (sim > best) {
        best = sim;
        bestPhrase = proto;
        bestSpace = spaceOf;
      }
    }
    return SimResult(sim: best.clamp(-1.0, 1.0), phrase: bestPhrase, space: bestSpace);
  }

  Iterable<String> get knownPhrases => _table.keys;
}

class SimResult {
  final double sim;
  final String phrase;
  final String space;
  const SimResult({required this.sim, required this.phrase, required this.space});
}

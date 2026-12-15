import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'models.dart';

/// 本地 SQLite 的唯一入口。
///
/// 设计目标：旧手机低内存 —— 单库、少表、所有词条一次性载入内存（30 词 MVP 只有几十 KB），
/// 避免反复查询与游标持有；写操作走事务批处理。
class AppDatabase {
  static const dbName = 'isle_word.db';
  static const dbVersion = 11;
  static const seedAsset = 'assets/data/words.json';
  static const seedVersion = 11;

  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  Database? _db;
  final Map<int, Word> _wordCache = {};
  final List<Word> _wordList = [];

  List<Word> get words => List.unmodifiable(_wordList);
  Map<int, Word> get wordById => _wordCache;

  Future<Database> get database async {
    final existing = _db;
    if (existing != null) return existing;
    final db = await _open();
    _db = db;
    return db;
  }

  Future<Database> _open() async {
    final dir = await getDatabasesPath();
    final path = p.join(dir, dbName);
    return openDatabase(
      path,
      version: dbVersion,
      onConfigure: (db) async {
        await db.execute('PRAGMA foreign_keys = ON');
        // 日志文件别无限长：回滚日志撑大用户数据是之前 59MB 的来源之一。
        await db.execute('PRAGMA journal_size_limit = 1048576');
      },
      onOpen: (db) async {
        try {
          // 清理历史版本留下、现在已经不用的表。
          const known = {'words', 'progress', 'mistakes', 'meta'};
          final tables = await db.rawQuery(
              "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'");
          for (final t in tables) {
            final name = t['name'] as String;
            if (!known.contains(name)) {
              await db.execute('DROP TABLE IF EXISTS "$name"');
            }
          }
          // 以前用 flutter run --debug 调试时推到手机上的 JIT 资源和
          // kernel_blob.bin（40MB+）在 release 里用不到，删掉腾空间。
          final appRoot = Directory(File(path).parent.parent.path);
          final legacyAssets = Directory(
              p.join(appRoot.path, 'app_flutter', 'flutter_assets'));
          if (await legacyAssets.exists()) {
            try {
              await legacyAssets.delete(recursive: true);
            } catch (_) {}
          }
          final f = File(path);
          if (await f.exists() && await f.length() > 8 * 1024 * 1024) {
            // 多次升级重灌留下的页碎片用 VACUUM 收回来。
            await db.execute('VACUUM');
          }
        } catch (_) {
          // 压缩失败不影响使用
        }
      },
      onCreate: (db, version) async {
        await _createSchema(db);
        await _seedWords(db, force: true);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        await _createSchema(db);
        // v5：给 words 加 icon 列（旧库没有）。
        try {
          await db.execute(
              "ALTER TABLE words ADD COLUMN icon TEXT NOT NULL DEFAULT ''");
        } catch (_) {
          // 列已存在
        }
        // v8：给 words 加 pos 列（词性）。
        try {
          await db.execute(
              "ALTER TABLE words ADD COLUMN pos TEXT NOT NULL DEFAULT ''");
        } catch (_) {
          // 列已存在
        }
        // v9：给 words 加 senses 列（按词性分组的释义）。
        try {
          await db.execute(
              "ALTER TABLE words ADD COLUMN senses TEXT NOT NULL DEFAULT '[]'");
        } catch (_) {
          // 列已存在
        }
        await _seedWords(db, force: false);
      },
    );
  }

  /// 设置页用：数据库文件大小与各表行数，排查存储占用。
  Future<Map<String, int>> storageInfo() async {
    final db = await database;
    final out = <String, int>{};
    try {
      final f = File(db.path);
      out['db'] = await f.exists() ? await f.length() : 0;
      final tables = await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'");
      for (final t in tables) {
        final name = t['name'] as String;
        final n = Sqflite.firstIntValue(
                await db.rawQuery('SELECT COUNT(*) FROM "$name"')) ??
            0;
        out[name] = n;
      }
      // 应用目录里的其他大文件（旧版本残留的缓存之类）。
      final appDir = Directory(File(db.path).parent.parent.path);
      if (await appDir.exists()) {
        await for (final ent in appDir.list(recursive: true, followLinks: false)) {
          if (ent is! File) continue;
          try {
            final size = await ent.length();
            if (size >= 1024 * 1024) {
              final rel = ent.path.substring(appDir.path.length + 1);
              out['f:$rel'] = size;
            }
          } catch (_) {}
        }
      }
    } catch (_) {}
    return out;
  }

  Future<void> _createSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS words (
        id INTEGER PRIMARY KEY,
        word TEXT NOT NULL UNIQUE,
        phonetic TEXT NOT NULL DEFAULT '',
        pos TEXT NOT NULL DEFAULT '',
        senses TEXT NOT NULL DEFAULT '[]',
        meanings TEXT NOT NULL,
        synonyms TEXT NOT NULL,
        antonyms TEXT NOT NULL,
        example TEXT NOT NULL DEFAULT '',
        example_cn TEXT NOT NULL DEFAULT '',
        has_image INTEGER NOT NULL DEFAULT 0,
        image TEXT NOT NULL DEFAULT '',
        emoji TEXT NOT NULL DEFAULT '',
        icon TEXT NOT NULL DEFAULT '',
        tag TEXT NOT NULL DEFAULT ''
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS progress (
        word_id INTEGER PRIMARY KEY REFERENCES words(id) ON DELETE CASCADE,
        stage INTEGER NOT NULL DEFAULT 0,
        correct_count INTEGER NOT NULL DEFAULT 0,
        wrong_count INTEGER NOT NULL DEFAULT 0,
        close_count INTEGER NOT NULL DEFAULT 0,
        last_result TEXT NOT NULL DEFAULT '',
        last_seen INTEGER,
        next_review INTEGER,
        fuzzy_mastered INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS mistakes (
        word_id INTEGER PRIMARY KEY REFERENCES words(id) ON DELETE CASCADE,
        input TEXT NOT NULL DEFAULT '',
        raw_sim REAL NOT NULL DEFAULT 0,
        verdict TEXT NOT NULL DEFAULT '',
        wrong_times INTEGER NOT NULL DEFAULT 1,
        updated_at INTEGER NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS meta (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
  }

  /// 把内置词库种进数据库；无论是否已有进度都同步词条内容。
  Future<void> _seedWords(Database db, {required bool force}) async {
    final raw = await rootBundle.loadString(seedAsset);
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final list = (data['words'] as List).cast<Map<String, dynamic>>();

    final meta = await db.query('meta',
        where: 'key = ?', whereArgs: ['seed_version'], limit: 1);
    final current = meta.isEmpty ? 0 : int.tryParse(meta.first['value'] as String) ?? 0;
    final count =
        Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM words')) ?? 0;
    if (!force && current >= seedVersion && count == list.length) {
      return;
    }

    final batch = db.batch();
    for (final j in list) {
      final w = Word.fromJson(j);
      // 用 upsert 而不是 INSERT OR REPLACE：replace 会先删行，
      // 触发 progress 的 ON DELETE CASCADE，把学习进度一起清掉。
      batch.rawInsert(
        'INSERT INTO words (id, word, phonetic, pos, senses, meanings, synonyms, antonyms, '
        'example, example_cn, has_image, image, emoji, icon, tag) '
        'VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) '
        'ON CONFLICT(id) DO UPDATE SET '
        'word=excluded.word, phonetic=excluded.phonetic, pos=excluded.pos, '
        'senses=excluded.senses, meanings=excluded.meanings, '
        'synonyms=excluded.synonyms, antonyms=excluded.antonyms, example=excluded.example, '
        'example_cn=excluded.example_cn, has_image=excluded.has_image, '
        'image=excluded.image, emoji=excluded.emoji, icon=excluded.icon, '
        'tag=excluded.tag',
        [
          w.id,
          w.word,
          w.phonetic,
          w.pos,
          jsonEncode(w.senses.map((e) => e.toJson()).toList()),
          jsonEncode(w.meanings),
          jsonEncode(w.synonyms),
          jsonEncode(w.antonyms),
          w.example,
          w.exampleCn,
          w.hasImage ? 1 : 0,
          w.image,
          w.emoji,
          w.icon,
          w.tag,
        ],
      );
      batch.insert(
        'progress',
        {'word_id': w.id},
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }
    batch.insert(
      'meta',
      {'key': 'seed_version', 'value': '$seedVersion'},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
    await batch.commit(noResult: true);
  }

  /// 预载词条到内存，供判分引擎与列表页直接使用。
  Future<List<Word>> loadWords() async {
    final db = await database;
    final rows = await db.query('words', orderBy: 'id ASC');
    _wordCache.clear();
    _wordList.clear();
    for (final r in rows) {
      final w = Word(
        id: r['id'] as int,
        word: r['word'] as String,
        phonetic: r['phonetic'] as String? ?? '',
        pos: r['pos'] as String? ?? '',
        senses: (jsonDecode(r['senses'] as String? ?? '[]') as List)
            .map((e) => Sense.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        meanings: (jsonDecode(r['meanings'] as String) as List).cast<String>(),
        synonyms: (jsonDecode(r['synonyms'] as String) as List).cast<String>(),
        antonyms: (jsonDecode(r['antonyms'] as String) as List).cast<String>(),
        example: r['example'] as String? ?? '',
        exampleCn: r['example_cn'] as String? ?? '',
        hasImage: (r['has_image'] as int? ?? 0) == 1,
        image: r['image'] as String? ?? '',
        emoji: r['emoji'] as String? ?? '📘',
        icon: r['icon'] as String? ?? '',
        tag: r['tag'] as String? ?? '',
      );
      _wordList.add(w);
      _wordCache[w.id] = w;
    }
    return _wordList;
  }

  Future<Progress?> progressOf(int wordId) async {
    final db = await database;
    final rows = await db.query('progress',
        where: 'word_id = ?', whereArgs: [wordId], limit: 1);
    if (rows.isEmpty) return null;
    return Progress.fromMap(rows.first);
  }

  Future<Map<int, Progress>> allProgress() async {
    final db = await database;
    final rows = await db.query('progress');
    return {for (final r in rows) r['word_id'] as int: Progress.fromMap(r)};
  }

  Future<List<Mistake>> mistakes() async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT m.word_id, w.word, m.input, m.raw_sim, m.verdict, m.wrong_times, m.updated_at
      FROM mistakes m JOIN words w ON w.id = m.word_id
      ORDER BY m.updated_at DESC
    ''');
    return rows
        .map((r) => Mistake(
              wordId: r['word_id'] as int,
              word: r['word'] as String,
              input: r['input'] as String? ?? '',
              rawSim: (r['raw_sim'] as num?)?.toDouble() ?? 0,
              verdict: r['verdict'] as String? ?? '',
              wrongTimes: r['wrong_times'] as int? ?? 1,
              updatedAt:
                  DateTime.fromMillisecondsSinceEpoch(r['updated_at'] as int),
            ))
        .toList();
  }

  Future<void> saveProgress(Progress progress, {bool addMistake = false,
      String input = '', double rawSim = 0, String verdict = ''}) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert('progress', progress.toMap(),
          conflictAlgorithm: ConflictAlgorithm.replace);
      if (addMistake) {
        final existing = await txn.query('mistakes',
            where: 'word_id = ?', whereArgs: [progress.wordId], limit: 1);
        final times = existing.isEmpty
            ? 1
            : (existing.first['wrong_times'] as int? ?? 0) + 1;
        await txn.insert(
          'mistakes',
          {
            'word_id': progress.wordId,
            'input': input,
            'raw_sim': rawSim,
            'verdict': verdict,
            'wrong_times': times,
            'updated_at': DateTime.now().millisecondsSinceEpoch,
          },
          conflictAlgorithm: ConflictAlgorithm.replace,
        );
      }
    });
  }

  Future<void> removeMistake(int wordId) async {
    final db = await database;
    await db.delete('mistakes', where: 'word_id = ?', whereArgs: [wordId]);
  }

  Future<void> resetAll() async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('mistakes');
      await txn.delete('progress');
      await txn.rawInsert('INSERT INTO progress (word_id) SELECT id FROM words');
      // 重置进度时也别再记住上次的新学位置，下次从第一个词重新开始。
      await txn.delete('meta', where: "key LIKE 'learn_last_%'");
    });
  }

  Future<String?> metaGet(String key) async {
    final db = await database;
    final rows = await db.query('meta',
        where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<void> metaSet(String key, String value) async {
    final db = await database;
    await db.insert('meta', {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<Map<String, int>> stats() async {
    final db = await database;
    final total = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM words')) ?? 0;
    final learned = Sqflite.firstIntValue(await db.rawQuery(
            'SELECT COUNT(*) FROM progress WHERE stage >= 1')) ??
        0;
    final mastered = Sqflite.firstIntValue(await db.rawQuery(
            'SELECT COUNT(*) FROM progress WHERE stage >= 3')) ??
        0;
    final mistakes = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM mistakes')) ?? 0;
    return {
      'total': total,
      'learned': learned,
      'mastered': mastered,
      'mistakes': mistakes,
    };
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}

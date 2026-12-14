import 'package:flutter/material.dart';

import '../data/models.dart';
import '../theme.dart';
import '../services/app_runtime.dart';
import '../services/settings_service.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _rt = AppRuntime.instance;
  Map<String, int> _stats = const {};
  Map<String, int> _storage = const {};

  @override
  void initState() {
    super.initState();
    _refreshStats();
    // 每次进设置页重新探测一次语音引擎，装好语音包后无需重启 App。
    _rt.tts.init(force: true).then((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _refreshStats() async {
    final s = await _rt.db.stats();
    final st = await _rt.db.storageInfo();
    if (mounted) {
      setState(() {
        _stats = s;
        _storage = st;
      });
    }
  }

  Future<void> _confirmReset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('重置学习进度？'),
        content: const Text('会清空所有学习进度和错词本，词库本身保留。此操作不可撤销。'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('取消')),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('确认重置')),
        ],
      ),
    );
    if (ok != true) return;
    await _rt.db.resetAll();
    await _refreshStats();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('学习进度已清空')));
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _rt.settings,
      builder: (context, _) {
        final s = _rt.settings;
        return Scaffold(
          appBar: AppBar(title: const Text('设置')),
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 4, 18, 28),
              children: [
                const _GroupTitle('声音'),
                _SwitchTile(
                  icon: Icons.volume_up_outlined,
                  title: '自动发音',
                  subtitle: '进入词卡时自动慢速朗读单词',
                  value: s.autoSpeak,
                  onChanged: s.setAutoSpeak,
                ),
                _SwitchTile(
                  icon: Icons.record_voice_over_outlined,
                  title: '启用语音朗读',
                  subtitle: _rt.tts.available
                      ? '调用系统自带 TTS，单词慢速、例句常速'
                      : '无系统英文语音包：单词已切换内置发音，例句朗读不可用。可在系统“文字转语音”里装英文语音包恢复',
                  value: s.ttsEnabled,
                  onChanged: s.setTtsEnabled,
                ),
                const _GroupTitle('判分严格度'),
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('答中文释义时的判定尺度，切换后立刻生效。',
                      style: TextStyle(fontSize: 12, color: Color(0xFF6B7B7D))),
                ),
                for (final m in GradingMode.values) _modeTile(s.gradingMode, m),
                const _GroupTitle('卡片显示'),
                _SwitchTile(
                  icon: Icons.image_not_supported_outlined,
                  title: '无图极简模式',
                  subtitle: '不显示任何配图，最省内存，适合旧手机',
                  value: s.minimalMode,
                  onChanged: s.setMinimalMode,
                ),
                _SwitchTile(
                  icon: Icons.text_fields_outlined,
                  title: '显示音标',
                  subtitle: '卡片上保留 /音标/',
                  value: s.showPhonetic,
                  onChanged: s.setShowPhonetic,
                ),
                const _GroupTitle('本地数据'),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Column(
                    children: [
                      _kv('词库词数', '${_stats['total'] ?? 0}'),
                      _kv('学过', '${_stats['learned'] ?? 0}'),
                      _kv('已掌握', '${_stats['mastered'] ?? 0}'),
                      _kv('错词', '${_stats['mistakes'] ?? 0}'),
                      const Divider(height: 24),
                      _kv('网络权限', '无（零请求）'),
                      _kv('账号', '无'),
                      _kv('数据位置', '本机 SQLite'),
                      _kv('数据库大小',
                          '${((_storage['db'] ?? 0) / 1048576).toStringAsFixed(1)} MB'),
                      _kvWrap('表', [
                        for (final e in _storage.entries)
                          if (e.key != 'db' && !e.key.startsWith('f:'))
                            '${e.key} ${e.value}',
                      ]),
                      _kvWrap('大文件', [
                        for (final e in (_storage.entries
                                .where((e) => e.key.startsWith('f:'))
                                .toList()
                              ..sort((a, b) => b.value.compareTo(a.value)))
                            .take(4))
                          '${e.key.substring(2)} ${(e.value / 1048576).toStringAsFixed(1)}M',
                      ]),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: _confirmReset,
                  icon: const Icon(Icons.restart_alt, size: 18),
                  label: const Text('重置学习进度'),
                  style: OutlinedButton.styleFrom(foregroundColor: IsleColors.warn),
                ),
                const SizedBox(height: 22),
                Center(
                  child: Column(
                    children: [
                      const Text('孤岛单词 IsleWord',
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF5B6B6D))),
                      const SizedBox(height: 4),
                      Text('断网也能背，遮住也能想。',
                          style: TextStyle(
                              fontSize: 11.5,
                              color: Colors.black.withValues(alpha: 0.35))),
                      Text('MVP 0.1.0 · 所有判定都在本机完成',
                          style: TextStyle(
                              fontSize: 11,
                              color: Colors.black.withValues(alpha: 0.30))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _modeTile(GradingMode current, GradingMode m) {
    final selected = current == m;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _rt.settings.setGradingMode(m),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected ? IsleColors.sea.withValues(alpha: 0.08) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? IsleColors.sea.withValues(alpha: 0.55)
                  : const Color(0xFFE3E8E6),
              width: 1.2,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected ? IsleColors.sea : const Color(0xFFA9B4B3),
                size: 20,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(m.label,
                            style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: selected ? IsleColors.sea : IsleColors.ink)),
                        if (m == GradingMode.standard) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: IsleColors.sea.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text('推荐',
                                style: TextStyle(
                                    fontSize: 10, color: IsleColors.sea)),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(m.description,
                        style: const TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: Color(0xFF6B7B7D))),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 84,
              child: Text(k,
                  style: const TextStyle(fontSize: 13.5, color: Color(0xFF4E5E60)))),
          const SizedBox(width: 8),
          Expanded(
              child: Text(v,
                  textAlign: TextAlign.right,
                  softWrap: true,
                  style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: IsleColors.ink))),
        ],
      ),
    );
  }

  /// 一行放不下的统计（各表行数、大文件）用可换行的标签展示。
  Widget _kvWrap(String k, List<String> items) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
              width: 84,
              child: Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(k,
                    style: const TextStyle(
                        fontSize: 13.5, color: Color(0xFF4E5E60))),
              )),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 6,
              runSpacing: 6,
              children: [
                if (items.isEmpty)
                  const Text('无',
                      style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: IsleColors.ink))
                else
                  for (final t in items)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F5F4),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(t,
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: IsleColors.ink)),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupTitle extends StatelessWidget {
  final String text;
  const _GroupTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
      child: Text(text,
          style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
              color: Color(0xFF8A9A9C))),
    );
  }
}

class _SwitchTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SwitchTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon,
              size: 22,
              color: value ? IsleColors.sea : const Color(0xFF9AA8AA)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: IsleColors.ink)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 11.5, color: Color(0xFF7A8A8C), height: 1.35)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: IsleColors.sea,
          ),
        ],
      ),
    );
  }
}

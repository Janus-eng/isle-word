import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 发音服务：
/// 1. 优先调用系统原生 TTS（MethodChannel → Android TextToSpeech / iOS AVSpeechSynthesizer）；
/// 2. 设备没有英文语音包时静默降级为内置 30 词离线发音（assets/audio/word/*.mp3），
///    单词仍可听；例句朗读依赖系统 TTS，此时不可用；
/// 3. 系统语音引擎会异步初始化，失败后点发音会再重试一次，装好语音包不必重启 App。
class TtsService {
  TtsService._();
  static final TtsService instance = TtsService._();

  static const _channel = MethodChannel('isle_word/tts');

  bool _ready = false;
  bool _initing = false;
  bool _speaking = false;
  bool available = true;
  String? lastError;

  bool get speaking => _speaking;

  Future<void> init({bool force = false}) async {
    if (_initing) return;
    if (_ready && !force) return;
    _initing = true;
    try {
      final ok = await _channel.invokeMethod<bool>('init') ?? false;
      available = ok;
    } on PlatformException catch (e) {
      available = false;
      lastError = e.message;
    } on MissingPluginException {
      available = false;
    } catch (e) {
      available = false;
      lastError = e.toString();
    } finally {
      _initing = false;
      _ready = true;
    }
  }

  /// 单词：系统 TTS 慢速朗读；不可用时播放内置发音。
  Future<void> speakWord(String word, {required bool enabled}) async {
    if (!enabled || word.isEmpty) return;
    if (!available) {
      // 引擎可能刚初始化完成 / 用户刚装好语音包，点一次就再试一次。
      await init(force: true);
    }
    if (available) {
      final ok = await _speak(word, rate: 0.55);
      if (ok) return;
    }
    await _playAsset(word.toLowerCase());
  }

  /// 例句：常速（仅系统 TTS）。
  Future<void> speakSentence(String sentence, {required bool enabled}) async {
    if (!enabled || sentence.isEmpty) return;
    if (!available) await init(force: true);
    if (!available) return;
    await _speak(sentence, rate: 0.78);
  }

  Future<bool> _speak(String text, {required double rate}) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
          'speak', {'text': text, 'rate': rate}) ??
          false;
      _speaking = ok;
      return ok;
    } on PlatformException catch (e) {
      _speaking = false;
      lastError = e.message;
      return false;
    } catch (e) {
      _speaking = false;
      lastError = e.toString();
      return false;
    }
  }

  Future<bool> _playAsset(String name) async {
    try {
      final ok = await _channel.invokeMethod<bool>(
          'play_asset', {'name': name}) ??
          false;
      _speaking = ok;
      return ok;
    } catch (e) {
      _speaking = false;
      lastError = e.toString();
      return false;
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod('stop');
    } catch (_) {}
    _speaking = false;
  }

  Future<void> dispose() async {
    await stop();
    try {
      await _channel.invokeMethod('release');
    } catch (_) {}
  }
}

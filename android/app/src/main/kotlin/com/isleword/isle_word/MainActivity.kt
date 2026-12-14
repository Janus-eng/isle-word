package com.isleword.isle_word

import android.media.MediaPlayer
import android.util.Log
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * 系统原生 TTS：不打包语音文件，缺英文语音包时静默降级。
 */
class MainActivity : FlutterActivity() {
    private val channelName = "isle_word/tts"
    private var tts: TextToSpeech? = null
    private var ttsReady = false
    private var englishAvailable = false
    private var mediaPlayer: MediaPlayer? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initTts()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "init" -> waitForTts(result)
                    "speak" -> {
                        val text = call.argument<String>("text") ?: ""
                        val rate = (call.argument<Double>("rate") ?: 0.8).toFloat()
                        result.success(speak(text, rate))
                    }
                    "play_asset" -> {
                        val name = call.argument<String>("name") ?: ""
                        result.success(playAsset(name))
                    }
                    "stop" -> {
                        stopSpeaking()
                        result.success(true)
                    }
                    "release" -> {
                        releaseTts()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /** TTS 引擎初始化是异步的，最多等 8 秒再回报结果，避免误报“没有语音包”。 */
    private fun waitForTts(result: MethodChannel.Result) {
        if (ttsReady) {
            result.success(englishAvailable)
            return
        }
        val deadline = System.currentTimeMillis() + 8000
        val poll = object : Runnable {
            override fun run() {
                if (ttsReady) {
                    result.success(englishAvailable)
                } else if (System.currentTimeMillis() > deadline) {
                    result.success(false)
                } else {
                    mainHandler.postDelayed(this, 100)
                }
            }
        }
        mainHandler.postDelayed(poll, 50)
    }

    private fun initTts() {
        if (tts != null) return
        Log.d("IsleTts", "constructing TextToSpeech")
        tts = TextToSpeech(applicationContext) { status ->
            Log.d("IsleTts", "init status=$status")
            if (status == TextToSpeech.SUCCESS) {
                val engine = tts
                if (engine == null) return@TextToSpeech
                englishAvailable = try {
                    val r = engine.setLanguage(Locale.US)
                    Log.d("IsleTts", "setLanguage(Locale.US) result=$r")
                    r != TextToSpeech.LANG_MISSING_DATA &&
                        r != TextToSpeech.LANG_NOT_SUPPORTED
                } catch (e: Exception) {
                    Log.d("IsleTts", "setLanguage exception: $e")
                    false
                }
                engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {}
                    override fun onDone(utteranceId: String?) {}
                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {}
                })
                ttsReady = true
            } else {
                ttsReady = false
                englishAvailable = false
                Log.d("IsleTts", "init failed status=$status")
            }
        }
    }

    private fun speak(text: String, rate: Float): Boolean {
        val engine = tts ?: return false
        if (!ttsReady || !englishAvailable || text.isBlank()) return false
        return try {
            engine.setSpeechRate(rate.coerceIn(0.2f, 2.0f))
            engine.setPitch(1.0f)
            val id = "isleword-${System.currentTimeMillis()}"
            val status = engine.speak(text, TextToSpeech.QUEUE_FLUSH, null, id)
            status == TextToSpeech.SUCCESS
        } catch (e: Exception) {
            false
        }
    }

    /** 系统语音包缺失时的兜底：播放 assets 里的预生成单词音频。 */
    private fun playAsset(name: String): Boolean {
        if (name.isBlank()) return false
        return try {
            val path = "flutter_assets/assets/audio/word/$name.mp3"
            val afd = assets.openFd(path)
            stopSpeaking()
            val mp = MediaPlayer()
            mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            afd.close()
            mp.setOnCompletionListener { it.release() }
            mp.prepare()
            mp.start()
            mediaPlayer = mp
            true
        } catch (e: Exception) {
            false
        }
    }

    private fun stopSpeaking() {
        try {
            tts?.stop()
        } catch (_: Exception) {
        }
        try {
            mediaPlayer?.stop()
            mediaPlayer?.release()
        } catch (_: Exception) {
        }
        mediaPlayer = null
    }

    private fun releaseTts() {
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (_: Exception) {
        }
        tts = null
        ttsReady = false
        englishAvailable = false
    }

    override fun onDestroy() {
        releaseTts()
        super.onDestroy()
    }
}

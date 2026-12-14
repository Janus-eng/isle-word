import Flutter
import UIKit
import AVFoundation

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private let synthesizer = AVSpeechSynthesizer()
  private var ttsChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "IsleTts") {
      let channel = FlutterMethodChannel(
        name: "isle_word/tts",
        binaryMessenger: registrar.messenger())
      channel.setMethodCallHandler { [weak self] call, result in
        guard let self = self else {
          result(false)
          return
        }
        switch call.method {
        case "init":
          result(self.isEnglishVoiceAvailable())
        case "speak":
          let args = call.arguments as? [String: Any]
          let text = args?["text"] as? String ?? ""
          let rate = (args?["rate"] as? Double) ?? 0.8
          result(self.speak(text: text, rate: rate))
        case "stop":
          self.synthesizer.stopSpeaking(at: .immediate)
          result(true)
        case "release":
          self.synthesizer.stopSpeaking(at: .immediate)
          result(true)
        default:
          result(FlutterMethodNotImplemented)
        }
      }
      self.ttsChannel = channel
    }
  }

  private func isEnglishVoiceAvailable() -> Bool {
    return AVSpeechSynthesisVoice(language: "en-US") != nil
  }

  private func speak(text: String, rate: Double) -> Bool {
    guard !text.isEmpty, isEnglishVoiceAvailable() else { return false }
    if synthesizer.isSpeaking {
      synthesizer.stopSpeaking(at: .immediate)
    }
    let utterance = AVSpeechUtterance(string: text)
    utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
    // AVSpeechUtterance 默认 rate 0.5；映射到 0.35~0.62
    let r = Float(rate)
    utterance.rate = AVSpeechUtteranceDefaultSpeechRate * (0.6 + r * 0.5)
    utterance.pitchMultiplier = 1.0
    synthesizer.speak(utterance)
    return true
  }
}

import 'package:flutter_tts/flutter_tts.dart';

abstract interface class ChatSpeechService {
  Future<void> speak(String text, {required String languageCode});
  Future<void> stop();
  Future<void> dispose();
}

class FlutterTtsChatSpeechService implements ChatSpeechService {
  final FlutterTts _flutterTts = FlutterTts();

  @override
  Future<void> speak(String text, {required String languageCode}) async {
    await _flutterTts.setLanguage(_speechLocale(languageCode));
    await _flutterTts.speak(text);
  }

  @override
  Future<void> stop() async {
    await _flutterTts.stop();
  }

  @override
  Future<void> dispose() => stop();

  String _speechLocale(String languageCode) =>
      switch (languageCode.trim().toLowerCase()) {
        'hi' => 'hi-IN',
        'or' || 'od' => 'or-IN',
        'en' => 'en-US',
        _ => languageCode,
      };
}

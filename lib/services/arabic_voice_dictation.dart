import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

/// Reusable Egyptian-Arabic (`ar_EG`) voice dictation helper backed by
/// [stt.SpeechToText]. Keeps controller lifecycle, permission SnackBars, and
/// text appending in one place across check-in and quick-add sheets.
class ArabicVoiceDictation {
  ArabicVoiceDictation({
    required this.onListeningChanged,
    required this.onTextRecognized,
    required this.onStatusError,
  });

  final ValueChanged<bool> onListeningChanged;
  final ValueChanged<String> onTextRecognized;
  final ValueChanged<String> onStatusError;

  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _available = false;
  bool _listening = false;

  bool get isListening => _listening;

  Future<bool> _ensureAvailable() async {
    if (_available) return true;
    try {
      _available = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            _listening = false;
            onListeningChanged(false);
          }
        },
        onError: (_) {
          _listening = false;
          onListeningChanged(false);
        },
      );
      return _available;
    } catch (_) {
      return false;
    }
  }

  Future<void> toggle() async {
    if (_listening) {
      await stop();
      return;
    }
    final ready = await _ensureAvailable();
    if (!ready) {
      onStatusError('تأكد من منح صلاحية الميكروفون للتسجيل الصوتي');
      return;
    }
    _listening = true;
    onListeningChanged(true);
    await _speech.listen(
      listenOptions: stt.SpeechListenOptions(localeId: 'ar_EG'),
      onResult: (result) {
        if (result.finalResult && result.recognizedWords.trim().isNotEmpty) {
          onTextRecognized(result.recognizedWords.trim());
        }
      },
    );
  }

  Future<void> stop() async {
    if (!_listening) return;
    _listening = false;
    onListeningChanged(false);
    await _speech.stop();
  }

  void dispose() {
    _speech.stop();
  }

  /// Appends [spoken] to [controller] separated by a space when needed and
  /// moves the caret to the end.
  static void appendToController(TextEditingController controller, String spoken) {
    final current = controller.text.trim();
    controller.text = current.isEmpty ? spoken : '$current $spoken';
    controller.selection = TextSelection.fromPosition(
      TextPosition(offset: controller.text.length),
    );
  }
}

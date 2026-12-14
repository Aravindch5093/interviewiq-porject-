import 'dart:typed_data';

class WebRecordedAudio {
  final bool ok;
  final Uint8List? bytes;
  final String ext;
  final double durationSeconds;
  final String transcript;
  final String? error;

  const WebRecordedAudio({
    required this.ok,
    this.bytes,
    this.ext = 'webm',
    this.durationSeconds = 0,
    this.transcript = '',
    this.error,
  });
}

class WebAudioRecorder {
  static Future<String?> start() async =>
      'Web audio recording is only available in a browser.';

  static String getLiveTranscript() => '';

  static Future<WebRecordedAudio> stop() async => const WebRecordedAudio(
        ok: false,
        error: 'Web audio recording is only available in a browser.',
      );

  static void cancel() {}
}

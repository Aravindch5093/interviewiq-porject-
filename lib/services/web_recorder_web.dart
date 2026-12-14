import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';
import 'web_recorder_stub.dart' show WebRecordedAudio;

export 'web_recorder_stub.dart' show WebRecordedAudio;

@JS('interviewIQRecorder.start')
external JSPromise<JSString> _jsStart();

@JS('interviewIQRecorder.stop')
external JSPromise<JSString> _jsStop();

@JS('interviewIQRecorder.getLiveTranscript')
external JSString _jsGetLiveTranscript();

@JS('interviewIQRecorder.cancel')
external void _jsCancel();

class WebAudioRecorder {
  static Future<String?> start() async {
    try {
      final raw = (await _jsStart().toDart).toDart;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['ok'] == true) {
        return null;
      }
      return data['error']?.toString() ?? 'Could not start microphone recording.';
    } catch (e) {
      return e.toString();
    }
  }

  static String getLiveTranscript() {
    try {
      return _jsGetLiveTranscript().toDart;
    } catch (_) {
      return '';
    }
  }

  static Future<WebRecordedAudio> stop() async {
    try {
      final raw = (await _jsStop().toDart).toDart;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      if (data['ok'] != true) {
        return WebRecordedAudio(
          ok: false,
          error: data['error']?.toString() ?? 'Recording failed.',
        );
      }
      final b64 = data['base64']?.toString() ?? '';
      final Uint8List bytes = b64.isNotEmpty ? base64Decode(b64) : Uint8List(0);
      return WebRecordedAudio(
        ok: true,
        bytes: bytes,
        ext: data['ext']?.toString() ?? 'webm',
        durationSeconds: (data['durationSeconds'] as num?)?.toDouble() ?? 0,
        transcript: data['transcript']?.toString() ?? '',
      );
    } catch (e) {
      return WebRecordedAudio(ok: false, error: e.toString());
    }
  }

  static void cancel() {
    try {
      _jsCancel();
    } catch (_) {}
  }
}

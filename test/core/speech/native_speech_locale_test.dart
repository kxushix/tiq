import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/speech/speech_service.dart';

void main() {
  test('tiQ always recognises English (India), never the phone language', () {
    expect(NativeSpeechService.english, 'en-IN');
    expect(NativeSpeechService().localeId, 'en-IN');
  });
}

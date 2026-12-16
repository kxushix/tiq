import 'package:flutter_test/flutter_test.dart';
import 'package:tiq/core/speech/voice_gate.dart';

void main() {
  final t0 = DateTime(2026, 12, 16, 18);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  /// Feeds [levels] at 20 samples a second from [startMs]; returns the
  /// last result.
  bool feed(VoiceGate g, List<double> levels, {int startMs = 0}) {
    var voice = false;
    for (var i = 0; i < levels.length; i++) {
      voice = g.onLevel(levels[i], at(startMs + i * 50));
    }
    return voice;
  }

  test('quiet room: speech counts, silence does not', () {
    final g = VoiceGate();
    feed(g, List.filled(20, 0.05));
    expect(feed(g, [0.85], startMs: 1000), isTrue);
    expect(feed(g, [0.06], startMs: 1050), isFalse);
  });

  test('steady traffic raises the floor and stops counting as voice', () {
    final g = VoiceGate();
    // 5 s of traffic around 0.55.
    final traffic = [for (var i = 0; i < 100; i++) i.isEven ? 0.52 : 0.58];
    feed(g, traffic);
    expect(g.noiseFloor, greaterThan(0.45));
    expect(g.isNoisy, isTrue);
    expect(feed(g, [0.58], startMs: 5000), isFalse);
    // The user, close to the phone, is clearly above it.
    expect(feed(g, [0.9], startMs: 5050), isTrue);
  });

  test('a far voice is much quieter than the user and does not count', () {
    final g = VoiceGate();
    feed(g, List.filled(10, 0.05));
    feed(g, [0.9, 0.3, 0.95, 0.2, 0.9], startMs: 500); // user
    feed(g, List.filled(10, 0.05), startMs: 750);
    expect(feed(g, [0.4], startMs: 1250), isFalse); // someone a few metres away
  });

  test('a loud horn does not block the user for long', () {
    final g = VoiceGate();
    feed(g, [1.0]);
    feed(g, List.filled(240, 0.05), startMs: 50); // 12 s later
    expect(feed(g, [0.7], startMs: 12100), isTrue);
  });

  test('text counts only right after near voice', () {
    final g = VoiceGate();
    expect(g.textIsUsers(at(0)), isTrue, reason: 'no levels yet: cannot judge');
    feed(g, [0.05, 0.9]);
    expect(g.textIsUsers(at(1000)), isTrue);
    expect(g.textIsUsers(at(3000)), isFalse);
  });

  test('segments remember whether the user spoke in them', () {
    final g = VoiceGate();
    feed(g, [0.05, 0.9]);
    expect(g.voiceInSegment, isTrue);
    g.startSegment();
    feed(g, [0.05, 0.3], startMs: 200);
    expect(g.voiceInSegment, isFalse);
  });
}

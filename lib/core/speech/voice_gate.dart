import 'dart:math' as math;

/// Tells the user's own voice apart from background sound, using only the
/// mic level (0–1) the recogniser reports. No model.
///
/// Two rules, both must pass for a level to count as "the user speaking":
///
/// 1. **Above the noise floor.** Steady sound (traffic, a fan, a crowd)
///    sets a floor that follows the quiet moments between words. Only
///    sound clearly above it counts.
/// 2. **Near the phone.** The user talks into the phone, so their voice
///    is much louder than someone a few metres away. Sound must reach a
///    good part of the loudest speech heard so far in this session.
///
/// The recogniser still writes down far voices; the gate only decides
/// whether they keep the session open, and whether a whole segment heard
/// without the user's voice is dropped.
class VoiceGate {
  VoiceGate({
    this.margin = 0.15,
    this.nearRatio = 0.7,
    this.textGrace = const Duration(milliseconds: 1200),
    this.noisyFloor = 0.4,
  });

  /// How far above the noise floor the user's voice must be.
  final double margin;

  /// Share of the loudest speech so far that counts as "near".
  final double nearRatio;

  /// Recognised words lag the sound. New text counts as the user's when
  /// their voice was heard within this time before it.
  final Duration textGrace;

  /// Floor at or above which the place counts as noisy.
  final double noisyFloor;

  double _floor = 0;
  double _peak = 0;
  bool _hasLevels = false;
  DateTime? _lastVoiceAt;
  bool _voiceInSegment = false;

  double get noiseFloor => _floor;
  double get peak => _peak;

  /// True once the recogniser has sent levels. Without levels the gate
  /// cannot judge, so it accepts everything.
  bool get hasLevels => _hasLevels;

  bool get isNoisy => _hasLevels && _floor >= noisyFloor;

  /// Feeds one level sample. Returns true when it sounds like the user.
  bool onLevel(double level, DateTime now) {
    _hasLevels = true;
    // The floor falls fast (quiet gaps between words) and rises slowly
    // (steady noise), so speech itself does not lift it much.
    final rate = level < _floor ? 0.3 : 0.02;
    _floor += (level - _floor) * rate;
    // The peak fades slowly (about half in 11 s at 20 samples a second),
    // so one loud horn does not block the user for long.
    _peak = math.max(_peak * 0.997, level);

    final voice = level >= _floor + margin && level >= _peak * nearRatio;
    if (voice) {
      _lastVoiceAt = now;
      _voiceInSegment = true;
    }
    return voice;
  }

  /// Whether text that arrives [now] is likely the user's own words.
  bool textIsUsers(DateTime now) {
    if (!_hasLevels) return true;
    final last = _lastVoiceAt;
    return last != null && now.difference(last) <= textGrace;
  }

  /// Whether the user's voice was heard since the last [startSegment].
  bool get voiceInSegment => !_hasLevels || _voiceInSegment;

  /// Call when the recogniser closes a segment and starts the next.
  void startSegment() => _voiceInSegment = false;
}

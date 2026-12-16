import 'dart:async';

import 'package:tiq/core/speech/speech_service.dart';

/// Scriptable [SpeechService] for tests: push events with [emit].
class FakeSpeechService implements SpeechService {
  FakeSpeechService({
    this.permission = SpeechPermission.granted,
    this.permissionAfterRequest,
  });

  SpeechPermission permission;
  SpeechPermission? permissionAfterRequest;

  final _events = StreamController<SpeechEvent>.broadcast();
  final calls = <String>[];

  void emit(SpeechEvent e) => _events.add(e);

  @override
  Stream<SpeechEvent> get events => _events.stream;

  @override
  Future<SpeechCapabilities> capabilities() async => SpeechCapabilities(
    available: true,
    onDeviceAvailable: true,
    localeId: 'en-IN',
  );

  @override
  Future<SpeechPermission> checkPermission() async => permission;

  @override
  Future<SpeechPermission> requestPermission() async {
    calls.add('requestPermission');
    permission = permissionAfterRequest ?? permission;
    return permission;
  }

  @override
  Future<void> openAppSettings() async => calls.add('openAppSettings');

  @override
  Future<void> start() async => calls.add('start');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> cancel() async => calls.add('cancel');
}

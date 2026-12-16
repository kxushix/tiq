import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../brand/tiq_brand.dart';
import '../../../core/logging/log.dart';
import '../../../core/nlu/command_parser.dart';
import '../../../core/speech/speech_service.dart';
import 'cubit/voice_capture_cubit.dart';
import 'cubit/voice_capture_state.dart';
import 'widgets/understood_panel.dart';

/// Opens the voice capture sheet and starts listening at once.
/// Returns the saved text, or null when the user closes the sheet.
Future<String?> showVoiceCaptureSheet(BuildContext context) {
  final speech = context.read<SpeechService>();
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: TiqColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => BlocProvider(
      create: (_) => VoiceCaptureCubit(speech)..start(),
      child: const VoiceCaptureView(),
    ),
  );
}

class VoiceCaptureView extends StatefulWidget {
  const VoiceCaptureView({super.key});

  @override
  State<VoiceCaptureView> createState() => _VoiceCaptureViewState();
}

class _VoiceCaptureViewState extends State<VoiceCaptureView> {
  final _editor = TextEditingController();

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  void _onStateChange(BuildContext context, VoiceCaptureState s) {
    switch (s.status) {
      case VoiceCaptureStatus.listening:
        HapticFeedback.mediumImpact();
      case VoiceCaptureStatus.result:
        HapticFeedback.lightImpact();
        _editor.text = s.resultText;
        // Logs what tiQ understood once; the live preview does not log.
        const CommandParser().parse(
          s.resultText,
          now: DateTime.now(),
          log: true,
        );
      case VoiceCaptureStatus.error:
        HapticFeedback.heavyImpact();
      default:
        break;
    }
  }

  void _save() {
    final text = _editor.text.trim();
    if (text.isEmpty) return;
    if (text != context.read<VoiceCaptureCubit>().state.resultText.trim()) {
      Log.i('Voice', 'Saved with edits: "$text"');
    } else {
      Log.s('Voice', 'Saved');
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return BlocConsumer<VoiceCaptureCubit, VoiceCaptureState>(
      listenWhen: (a, b) => a.status != b.status,
      listener: _onStateChange,
      builder: (context, s) {
        final cubit = context.read<VoiceCaptureCubit>();
        return Padding(
          padding: EdgeInsets.fromLTRB(24, 12, 24, 24 + bottomInset),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Handle(),
              const SizedBox(height: 20),
              _Header(state: s),
              const SizedBox(height: 20),
              ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 132),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _Body(
                    key: ValueKey(s.status),
                    state: s,
                    editor: _editor,
                    onEdited: cubit.editResult,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              _Actions(state: s, onSave: _save),
            ],
          ),
        );
      },
    );
  }
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: const Color(0xFF3A3A3E),
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.state});

  final VoiceCaptureState state;

  String get _title => switch (state.status) {
    VoiceCaptureStatus.idle => 'Tap the mic to speak',
    VoiceCaptureStatus.preparing => 'Getting ready…',
    VoiceCaptureStatus.listening => 'Listening…',
    VoiceCaptureStatus.finishing => 'Writing it down…',
    VoiceCaptureStatus.result => 'Here’s what I heard',
    VoiceCaptureStatus.permissionDenied => 'Microphone access needed',
    VoiceCaptureStatus.error => 'That didn’t work',
  };

  @override
  Widget build(BuildContext context) {
    final showOnDevice =
        state.onDevice &&
        (state.status == VoiceCaptureStatus.listening ||
            state.status == VoiceCaptureStatus.finishing ||
            state.status == VoiceCaptureStatus.result);
    return Row(
      children: [
        Expanded(
          child: Text(
            _title,
            style: const TextStyle(
              color: TiqColors.muted,
              fontSize: 14,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ),
        if (showOnDevice)
          const Tooltip(
            message: 'Your voice is processed on this phone.',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 14, color: TiqColors.muted),
                SizedBox(width: 4),
                Text(
                  'On device',
                  style: TextStyle(color: TiqColors.muted, fontSize: 12),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    super.key,
    required this.state,
    required this.editor,
    required this.onEdited,
  });

  final VoiceCaptureState state;
  final TextEditingController editor;
  final ValueChanged<String> onEdited;

  static const _big = TextStyle(
    color: TiqColors.paper,
    fontSize: 24,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
  );
  static const _hint = TextStyle(
    color: Color(0xFF5C5C62),
    fontSize: 24,
    height: 1.3,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
  );

  @override
  Widget build(BuildContext context) {
    switch (state.status) {
      case VoiceCaptureStatus.result:
        // Text and understanding can be long: scroll inside the sheet.
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.5,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: editor,
                  onChanged: onEdited,
                  maxLines: null,
                  style: _big,
                  cursorColor: TiqColors.red,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    isCollapsed: true,
                    helperText: 'Tap the text to edit it.',
                    helperStyle: TextStyle(color: TiqColors.muted),
                  ),
                ),
                const SizedBox(height: 20),
                // Re-parses as the user edits, so corrections show at once.
                ValueListenableBuilder<TextEditingValue>(
                  valueListenable: editor,
                  builder: (_, value, _) => UnderstoodPanel(text: value.text),
                ),
              ],
            ),
          ),
        );
      case VoiceCaptureStatus.permissionDenied:
        return _Message(
          icon: Icons.mic_off_outlined,
          text: state.permission == SpeechPermission.restricted
              ? 'Microphone use is blocked on this device.'
              : 'tiQ needs the microphone and speech recognition to hear you. '
                    'Your voice is not recorded or stored.',
        );
      case VoiceCaptureStatus.error:
        return _Message(
          icon: Icons.error_outline,
          text: errorMessage(state.errorCode),
        );
      case VoiceCaptureStatus.idle:
      case VoiceCaptureStatus.preparing:
      case VoiceCaptureStatus.listening:
      case VoiceCaptureStatus.finishing:
        final live = state.liveText.trim();
        return Semantics(
          liveRegion: true,
          child: Text(
            live.isEmpty ? '“Remind me to call Rahul tomorrow at 10”' : live,
            style: live.isEmpty ? _hint : _big,
          ),
        );
    }
  }
}

/// User-facing text for each recogniser error.
String errorMessage(SpeechErrorCode? code) => switch (code) {
  SpeechErrorCode.noMatch || SpeechErrorCode.speechTimeout =>
    'I didn’t catch that. Tap the mic and try again.',
  SpeechErrorCode.permissionDenied =>
    'tiQ needs microphone access to hear you.',
  SpeechErrorCode.notAvailable =>
    'Speech recognition is not available on this phone. '
        'Check that a voice service (like Google or Siri) is turned on.',
  SpeechErrorCode.languageNotSupported =>
    'Your phone can’t recognise this language yet. '
        'Try downloading it in the phone’s voice settings.',
  SpeechErrorCode.network =>
    'This phone needs an internet connection for speech recognition. '
        'Try again when you’re online.',
  SpeechErrorCode.audio => 'The microphone is busy or unavailable. Close other apps using it and try again.',
  SpeechErrorCode.busy => 'Speech recognition is busy. Try again in a moment.',
  SpeechErrorCode.unknown || null => 'Something went wrong. Try again.',
};

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: TiqColors.red),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              color: TiqColors.paper,
              fontSize: 16,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.state, required this.onSave});

  final VoiceCaptureState state;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<VoiceCaptureCubit>();

    if (state.status == VoiceCaptureStatus.result) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: cubit.start,
              icon: const Icon(Icons.mic_none),
              label: const Text('Speak again'),
              style: OutlinedButton.styleFrom(
                foregroundColor: TiqColors.paper,
                side: const BorderSide(color: Color(0xFF3A3A3E)),
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FilledButton(
              onPressed: onSave,
              style: FilledButton.styleFrom(
                backgroundColor: TiqColors.red,
                foregroundColor: TiqColors.paper,
                minimumSize: const Size.fromHeight(52),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: const Text('Save'),
            ),
          ),
        ],
      );
    }

    if (state.status == VoiceCaptureStatus.permissionDenied &&
        (state.permission == SpeechPermission.permanentlyDenied ||
            state.permission == SpeechPermission.restricted)) {
      return FilledButton.icon(
        onPressed: cubit.openSettings,
        icon: const Icon(Icons.settings_outlined),
        label: const Text('Open Settings'),
        style: FilledButton.styleFrom(
          backgroundColor: TiqColors.paper,
          foregroundColor: TiqColors.ink,
          minimumSize: const Size.fromHeight(52),
          shape: const StadiumBorder(),
        ),
      );
    }

    final recording = state.isRecording;
    final caption = switch (state.status) {
      VoiceCaptureStatus.listening when state.isPausing =>
        'Still listening… tap ■ when done',
      VoiceCaptureStatus.listening when state.noisy =>
        'Noisy here: hold the phone close and speak up',
      VoiceCaptureStatus.listening => 'Tap to stop',
      VoiceCaptureStatus.preparing => '',
      VoiceCaptureStatus.finishing => '',
      _ => 'Tap to try again',
    };
    return Column(
      children: [
        // Fills up during a pause: tiQ is about to finish.
        SizedBox(
          height: 2,
          child: AnimatedOpacity(
            opacity: state.isPausing ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: state.pauseProgress.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 120),
              builder: (_, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 2,
                color: TiqColors.red,
                backgroundColor: const Color(0xFF2A2A2E),
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        MicButton(
          recording: recording,
          busy: state.status == VoiceCaptureStatus.finishing,
          level: state.level,
          onPressed: cubit.toggle,
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 18,
          child: Text(
            caption,
            style: const TextStyle(color: TiqColors.muted, fontSize: 13),
          ),
        ),
      ],
    );
  }
}

/// Round mic button. While recording it turns red and a ring around it
/// breathes and grows with the voice level.
class MicButton extends StatefulWidget {
  const MicButton({
    super.key,
    required this.recording,
    required this.onPressed,
    this.level = 0,
    this.busy = false,
    this.size = 76,
  });

  final bool recording;
  final bool busy;
  final double level;
  final double size;
  final VoidCallback onPressed;

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(MicButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final reduceMotion = WidgetsBinding
        .instance
        .platformDispatcher
        .accessibilityFeatures
        .disableAnimations;
    if (widget.recording && !reduceMotion) {
      if (!_pulse.isAnimating) _pulse.repeat();
    } else {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final box = size * 1.9;
    return Semantics(
      button: true,
      label: widget.recording ? 'Stop listening' : 'Start listening',
      child: SizedBox(
        width: box,
        height: box,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (widget.recording)
              AnimatedBuilder(
                animation: _pulse,
                builder: (_, _) {
                  final t = Curves.easeOut.transform(_pulse.value);
                  return Container(
                    width: size + size * 0.8 * t,
                    height: size + size * 0.8 * t,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: TiqColors.red.withValues(alpha: 0.28 * (1 - t)),
                    ),
                  );
                },
              ),
            if (widget.recording)
              TweenAnimationBuilder<double>(
                tween: Tween(end: widget.level),
                duration: const Duration(milliseconds: 90),
                builder: (_, level, _) => Container(
                  width: size + size * 0.55 * level,
                  height: size + size * 0.55 * level,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: TiqColors.red.withValues(alpha: 0.22),
                  ),
                ),
              ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: widget.recording ? TiqColors.red : TiqColors.paper,
              ),
              child: Material(
                type: MaterialType.transparency,
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: widget.busy ? null : widget.onPressed,
                  child: Center(
                    child: widget.busy
                        ? const SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: TiqColors.ink,
                            ),
                          )
                        : Icon(
                            widget.recording
                                ? Icons.stop_rounded
                                : Icons.mic_rounded,
                            size: size * 0.42,
                            color: widget.recording
                                ? TiqColors.paper
                                : TiqColors.ink,
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

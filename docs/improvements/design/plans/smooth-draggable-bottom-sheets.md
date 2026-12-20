# Fix: The voice sheet opens and closes with a stiff, mechanical motion

> Follow the steps in order. Run every check. If anything in "STOP if"
> happens, stop and report instead of improvising.

- **Link**: https://flutterpro.design/details/md/smooth-draggable-bottom-sheets
- **Needs new dependency**: none

## Why

The voice sheet is the heart of tiQ: every thought is captured in it. It opens with Material's `showModalBottomSheet`, which slides on a fixed curve and ignores how fast the user flicks it. Replace it with a spring-driven sheet: it settles like a spring, follows the finger, and keeps the speed of a fling when it closes.

## Where

The only bottom sheet in the app:

```dart
// lib/features/voice_capture/presentation/voice_capture_sheet.dart:15 — current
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
```

The scrim colour must be a design token (project rule: no `Color(0x…)` outside `lib/brand/tiq_theme.dart`):

```dart
// lib/brand/tiq_theme.dart:27 — current
  static const muted = Color(0xFF8A8A8F); // secondary text
}
```

## The fix

A new file holds the article's spring route, adapted to tiQ: `material_ui` import, the scrim from `TiqColors.scrim`, and a `SheetContainer` with the tiQ surface colour, 28 px top corners and a top `SafeArea` (this replaces `useSafeArea: true`). The voice sheet then calls `showSpringBottomSheet`. The sheet content (`VoiceCaptureView`) already builds a `Column` with `mainAxisSize: MainAxisSize.min` and pads itself above the keyboard, so it needs no change.

Known limit, accepted: after a result, the text and "tiQ understood" area is a `SingleChildScrollView` (`voice_capture_sheet.dart:201`). A drag that starts on that area scrolls it instead of moving the sheet. Drags on the handle, header and buttons still move and close the sheet, and a tap on the dark scrim still closes it. Do not remove that scroll view: long results need it.

## Steps

1. In `lib/brand/tiq_theme.dart`, replace

```dart
  static const muted = Color(0xFF8A8A8F); // secondary text
}
```

with

```dart
  static const muted = Color(0xFF8A8A8F); // secondary text

  // Overlays.
  static const scrim = Color(0x8A000000); // behind modal sheets
}
```

2. Create `lib/core/ui/spring_sheet.dart` with exactly this content:

```dart
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../../brand/tiq_theme.dart';

/// Shows a modal sheet anchored to the bottom edge of the screen.
///
/// A spring-driven replacement for showModalBottomSheet. The sheet enters
/// and exits on smooth springs, and dragging it drives the route animation
/// directly, so the velocity of a released fling is carried into the open
/// or close spring.
///
/// The sheet surface comes from [SheetContainer]; the widget returned by
/// [builder] brings only its content and padding.
///
/// Returns a [Future] that resolves to the value passed to [Navigator.pop]
/// when the sheet is closed.
Future<T?> showSpringBottomSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return Navigator.of(context).push(SpringSheetRoute<T>(builder: builder));
}

/// A route that shows a spring-driven modal sheet at the bottom of the
/// screen.
class SpringSheetRoute<T> extends PopupRoute<T> {
  SpringSheetRoute({required this.builder, super.settings});

  /// Builds the content of the sheet.
  final WidgetBuilder builder;

  // SwiftUI's .smooth spring written out as plain numbers: critically
  // damped, stiffness 4pi^2 / duration^2, at 300ms in and 200ms out.
  static const SpringDescription _enterSpring = SpringDescription(
    mass: 1,
    stiffness: 438.6,
    damping: 41.9,
  );
  static const SpringDescription _exitSpring = SpringDescription(
    mass: 1,
    stiffness: 987.0,
    damping: 62.8,
  );

  // Resistance applied when dragging past fully open.
  static const double _overdragResistance = 100;

  // Thresholds past which a released drag closes the sheet: fling speed in
  // sheet heights per second, or resting position as a fraction of height.
  static const double _closeVelocity = 0.9;
  static const double _closePosition = 0.5;

  // Release velocity in sheet heights per second (positive is downward),
  // carried from the drag into the close simulation.
  double? _releaseVelocity;

  bool _popped = false;

  @override
  Color? get barrierColor => TiqColors.scrim;

  @override
  bool get barrierDismissible => true;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 200);

  // The scrim fades with the clamped animation so that dragging past fully
  // open does not push the barrier curve out of range. The slide reads the
  // raw controller.
  @override
  Animation<double>? get animation {
    final Animation<double>? raw = super.animation;
    if (raw == null) return null;

    return _ClampedAnimation(raw);
  }

  @override
  AnimationController createAnimationController() {
    return AnimationController.unbounded(
      duration: transitionDuration,
      reverseDuration: reverseTransitionDuration,
      vsync: navigator!,
    );
  }

  @override
  Simulation? createSimulation({required bool forward}) {
    final double velocity = _releaseVelocity ?? 0;
    _releaseVelocity = null;

    return SpringSimulation(
      forward ? _enterSpring : _exitSpring,
      controller?.value ?? 0,
      forward ? 1 : 0,
      -velocity,
      snapToEnd: true,
    );
  }

  @override
  bool didPop(T? result) {
    _popped = true;

    return super.didPop(result);
  }

  void _dragBy(double relativeDelta) {
    if (_popped) return;

    final AnimationController controller = this.controller!;

    double delta = relativeDelta;
    if (controller.value > 1) {
      final double overshoot = controller.value - 1;
      delta *= 1 / (1 + overshoot * _overdragResistance);
    }
    controller.value -= delta;
  }

  void _endDrag(double relativeVelocity) {
    if (_popped) return;
    final AnimationController controller = this.controller!;
    final double value = controller.value;

    if (value > 1) {
      // Dragged past fully open. Settle back, damping the velocity by the
      // same resistance that was applied while dragging.
      final double overshoot = value - 1;
      final double damped =
          relativeVelocity / (1 + overshoot * _overdragResistance);
      controller.animateWith(
        SpringSimulation(_enterSpring, value, 1, -damped, snapToEnd: true),
      );

      return;
    }

    final bool close = switch (relativeVelocity) {
      > _closeVelocity => true,
      < -_closeVelocity => false,
      _ => value < _closePosition,
    };

    if (close) {
      _releaseVelocity = relativeVelocity;
      navigator?.pop();
    } else {
      controller.animateWith(
        SpringSimulation(
          _enterSpring,
          value,
          1,
          -relativeVelocity,
          snapToEnd: true,
        ),
      );
    }
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return Align(
      alignment: Alignment.bottomCenter,
      child: AnimatedBuilder(
        animation: controller!,
        builder: (context, child) {
          return FractionalTranslation(
            translation: Offset(0, 1 - controller!.value),
            child: child,
          );
        },
        child: Builder(
          builder: (context) {
            // Drag deltas are normalized by the sheet's own height, so the
            // gesture and the route animation share one coordinate space.
            double height() => context.size?.height ?? 1;

            return GestureDetector(
              excludeFromSemantics: true,
              onVerticalDragUpdate: (details) {
                _dragBy(details.primaryDelta! / height());
              },
              onVerticalDragEnd: (details) {
                _endDrag(details.velocity.pixelsPerSecond.dy / height());
              },
              onVerticalDragCancel: () {
                _endDrag(0);
              },
              child: SizedBox(
                width: double.infinity,
                child: SheetContainer(child: builder(context)),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The surface for sheets shown with [showSpringBottomSheet]: tiQ surface
/// colour with rounded top corners. The top safe area keeps a tall sheet
/// below the status bar.
class SheetContainer extends StatelessWidget {
  const SheetContainer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Material(
        type: MaterialType.transparency,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: ColoredBox(color: TiqColors.surface, child: child),
        ),
      ),
    );
  }
}

/// An animation that forwards [parent] with its value clamped to the range
/// 0.0 to 1.0, for consumers such as the modal barrier that should not see
/// values past fully open.
class _ClampedAnimation extends Animation<double>
    with AnimationWithParentMixin<double> {
  _ClampedAnimation(this.parent);

  @override
  final Animation<double> parent;

  @override
  double get value => parent.value.clamp(0.0, 1.0);
}
```

3. In `lib/features/voice_capture/presentation/voice_capture_sheet.dart`, add this import directly after `import '../../../core/speech/speech_service.dart';`:

```dart
import '../../../core/ui/spring_sheet.dart';
```

4. In the same file, replace the `showVoiceCaptureSheet` body so the function reads:

```dart
Future<String?> showVoiceCaptureSheet(BuildContext context) {
  final speech = context.read<SpeechService>();
  return showSpringBottomSheet<String>(
    context: context,
    builder: (_) => BlocProvider(
      create: (_) => VoiceCaptureCubit(speech)..start(),
      child: const VoiceCaptureView(),
    ),
  );
}
```

5. Run `fvm dart format lib/brand/tiq_theme.dart lib/core/ui/spring_sheet.dart lib/features/voice_capture/presentation/voice_capture_sheet.dart`.

## Check it

- `fvm flutter analyze` → `No issues found!`
- `grep -c "showModalBottomSheet" lib/features/voice_capture/presentation/voice_capture_sheet.dart` → `0`
- `grep -c "showSpringBottomSheet<String>" lib/features/voice_capture/presentation/voice_capture_sheet.dart` → `1`
- `grep -c "static const scrim" lib/brand/tiq_theme.dart` → `1`
- `grep -c "Color(0x" lib/core/ui/spring_sheet.dart` → `0`
- `fvm flutter test` → all tests pass (the voice flow test opens the sheet, saves, and closes it).
- `fvm flutter build apk --debug` and `fvm flutter build ios --simulator --debug` both succeed.

## Don't touch

- `VoiceCaptureView` and everything under it: its padding, handle and scroll view stay as they are.
- `lib/screens/home_screen.dart`: it calls `showVoiceCaptureSheet` and does not change.
- No `Color(0x…)` in the new file; use `TiqColors`.
- No new dependencies. No refactors, renames, or cleanups beyond the fix.

## STOP if

- The code at any location in "Where" doesn't match the quoted excerpt.
- The voice flow test in `test/widget_test.dart` fails because the sheet does not close after Save.
- The sheet appears under the status bar or behind the keyboard on a device.
- A check fails twice.

## When you're done

Tell the developer that the voice sheet now opens and closes on a spring and follows the finger: drag it down slowly and it tracks, flick it and it closes at the speed of the flick. To see it, tap the mic on the home screen, then drag the sheet by its handle.

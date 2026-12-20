import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../brand/tiq_brand.dart';
import '../brand/tiq_theme.dart';
import '../core/db/capture_repository.dart';
import '../core/db/tables.dart';
import '../core/logging/log.dart';
import '../features/queue/cubit/queue_cubit.dart';
import '../features/voice_capture/presentation/voice_capture_sheet.dart';
import '../features/voice_capture/presentation/widgets/understood_panel.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => QueueCubit(context.read<CaptureRepository>()),
      child: const _HomeView(),
    );
  }
}

class _HomeView extends StatelessWidget {
  const _HomeView();

  Future<void> _capture(BuildContext context) async {
    Log.d('Home', 'Mic tapped, opening voice sheet');
    final queue = context.read<QueueCubit>();
    final draft = await showVoiceCaptureSheet(context);
    if (draft == null) {
      Log.d('Home', 'Voice sheet closed without saving');
      return;
    }
    await queue.save(draft);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<QueueCubit, QueueState>(
      listenWhen: (a, b) => b.saveFailed && !a.saveFailed,
      listener: (context, _) => ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save. Nothing was stored.')),
      ),
      builder: (context, state) {
        final empty = state.entries.isEmpty;
        return Scaffold(
          backgroundColor: TiqColors.ink,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(28, 20, 28, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Hero(tag: 'tiq-logo', child: TiqLogo(width: 64)),
                  if (empty)
                    const Spacer(flex: 3)
                  else
                    const SizedBox(height: 28),
                  _Tagline(compact: !empty),
                  if (empty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Catch the thought now. Act on it later.',
                      style: TiqText.body.copyWith(color: TiqColors.muted),
                    ),
                    const Spacer(flex: 2),
                    _EmptyQueue(status: state.status),
                  ] else ...[
                    const SizedBox(height: 24),
                    Expanded(
                      child: _QueueList(
                        entries: state.entries,
                        now: context.read<QueueCubit>().now,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Center(
                    child: MicButton(
                      recording: false,
                      onPressed: () => _capture(context),
                      size: 68,
                    ),
                  ),
                  const Center(
                    child: Text('Tap to speak', style: TiqText.caption),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Tagline extends StatelessWidget {
  const _Tagline({required this.compact});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    const red = TextStyle(color: TiqColors.red);
    return AnimatedDefaultTextStyle(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      style: compact ? TiqText.displayCompact : TiqText.display,
      child: Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'Think It'),
            const TextSpan(text: '.', style: red),
            TextSpan(text: compact ? ' Queue It' : '\nQueue It'),
            const TextSpan(text: '.', style: red),
          ],
        ),
        semanticsLabel: TiqBrand.tagline,
      ),
    );
  }
}

class _QueueList extends StatelessWidget {
  const _QueueList({required this.entries, required this.now});

  final List<QueueEntry> entries;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: entries.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final entry = entries[i];
        return Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          decoration: BoxDecoration(
            color: TiqColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: TiqColors.line),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.capture.finalText, style: TiqText.body),
              for (final u in entry.understood) _UnderstoodLine(u, now: now),
              const SizedBox(height: 8),
              Text(
                localizations.formatTimeOfDay(
                  TimeOfDay.fromDateTime(entry.capture.createdAt),
                ),
                style: TiqText.footnote,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// What tiQ understood and did, in one short line.
class _UnderstoodLine extends StatelessWidget {
  const _UnderstoodLine(this.understood, {required this.now});

  final Understood understood;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final command = understood.command;
    final status = understood.row.status;
    final attention =
        status == InterpretationStatus.needsAnswer ||
        status == InterpretationStatus.noMatch;
    final color = attention ? TiqColors.red : TiqColors.muted;
    final text = switch (status) {
      InterpretationStatus.noMatch => '${understood.describe(now)} · not found',
      _ => understood.describe(now),
    };
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            command == null ? Icons.help_outline : commandIcon(command),
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text, style: TiqText.footnote.copyWith(color: color)),
          ),
        ],
      ),
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue({required this.status});

  final QueueStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, text) = switch (status) {
      QueueStatus.loading => (Icons.hourglass_empty, 'Opening your queue…'),
      QueueStatus.ready => (Icons.inbox_outlined, 'Your queue is empty.'),
      QueueStatus.error => (Icons.error_outline, 'Could not open your queue.'),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: TiqColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: TiqColors.line),
      ),
      child: Row(
        children: [
          Icon(icon, color: TiqColors.muted),
          const SizedBox(width: 14),
          Expanded(child: Text(text, style: TiqText.callout)),
        ],
      ),
    );
  }
}

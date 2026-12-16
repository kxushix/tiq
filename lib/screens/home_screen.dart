import 'package:material_ui/material_ui.dart';

import '../brand/tiq_brand.dart';
import '../features/voice_capture/presentation/voice_capture_sheet.dart';
import '../core/logging/log.dart';

/// A thought captured by voice.
///
/// Kept in memory for now. It moves to the local database (Drift) in the
/// foundation phase, and the command parser will turn it into reminders,
/// tasks and expenses later.
class CapturedThought {
  const CapturedThought(this.text, this.createdAt);
  final String text;
  final DateTime createdAt;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _items = <CapturedThought>[];

  Future<void> _capture() async {
    Log.d('Home', 'Mic tapped, opening voice sheet');
    final text = await showVoiceCaptureSheet(context);
    if (text == null || !mounted) {
      Log.d('Home', 'Voice sheet closed without saving');
      return;
    }
    setState(() => _items.insert(0, CapturedThought(text, DateTime.now())));
    Log.s('Home', 'Added to queue (${_items.length} item(s))');
  }

  @override
  Widget build(BuildContext context) {
    final empty = _items.isEmpty;
    return Scaffold(
      backgroundColor: TiqColors.ink,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 20, 28, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Hero(tag: 'tiq-logo', child: TiqLogo(width: 64)),
              if (empty) const Spacer(flex: 3) else const SizedBox(height: 28),
              _Tagline(compact: !empty),
              if (empty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Catch the thought now. Act on it later.',
                  style: TextStyle(
                    color: TiqColors.muted,
                    fontSize: 16,
                    height: 1.4,
                  ),
                ),
                const Spacer(flex: 2),
                const _EmptyQueue(),
              ] else ...[
                const SizedBox(height: 24),
                Expanded(child: _QueueList(items: _items)),
              ],
              const SizedBox(height: 12),
              Center(
                child: MicButton(
                  recording: false,
                  onPressed: _capture,
                  size: 68,
                ),
              ),
              const Center(
                child: Text(
                  'Tap to speak',
                  style: TextStyle(color: TiqColors.muted, fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ),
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
      style: TextStyle(
        color: TiqColors.paper,
        fontSize: compact ? 30 : 52,
        height: 1.02,
        fontWeight: FontWeight.w800,
        letterSpacing: compact ? -0.8 : -1.8,
      ),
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
  const _QueueList({required this.items});

  final List<CapturedThought> items;

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return ListView.separated(
      padding: EdgeInsets.zero,
      itemCount: items.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final item = items[i];
        return Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
          decoration: BoxDecoration(
            color: TiqColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF242427)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.text,
                style: const TextStyle(
                  color: TiqColors.paper,
                  fontSize: 16,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                localizations.formatTimeOfDay(
                  TimeOfDay.fromDateTime(item.createdAt),
                ),
                style: const TextStyle(color: TiqColors.muted, fontSize: 12),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EmptyQueue extends StatelessWidget {
  const _EmptyQueue();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: TiqColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF242427)),
      ),
      child: const Row(
        children: [
          Icon(Icons.inbox_outlined, color: TiqColors.muted),
          SizedBox(width: 14),
          Expanded(
            child: Text(
              'Your queue is empty.',
              style: TextStyle(color: TiqColors.paper, fontSize: 15),
            ),
          ),
        ],
      ),
    );
  }
}

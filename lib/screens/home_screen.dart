import 'package:material_ui/material_ui.dart';

import '../brand/tiq_brand.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const headline = TextStyle(
      color: TiqColors.paper,
      fontSize: 52,
      height: 1.02,
      fontWeight: FontWeight.w800,
      letterSpacing: -1.8,
    );
    const red = TextStyle(color: TiqColors.red);

    return Scaffold(
      backgroundColor: TiqColors.ink,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 20, 28, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Hero(tag: 'tiq-logo', child: TiqLogo(width: 64)),
              const Spacer(flex: 3),
              Text.rich(
                const TextSpan(
                  children: [
                    TextSpan(text: 'Think It'),
                    TextSpan(text: '.', style: red),
                    TextSpan(text: '\nQueue It'),
                    TextSpan(text: '.', style: red),
                  ],
                ),
                style: headline,
                semanticsLabel: TiqBrand.tagline,
              ),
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
            ],
          ),
        ),
      ),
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

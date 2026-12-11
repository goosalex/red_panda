import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import 'panda/panda_painter.dart';

/// First run after the update: the panda with the broom explains the
/// morning tidy-up and asks whether to clear the old ticked items now.
/// True: tidy up (and keep doing it), false: not now, null: dismissed (ask
/// again next time).
Future<bool?> showTidySheet(BuildContext context) => showModalBottomSheet<bool>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (ctx) => const TidySheet(),
);

class TidySheet extends StatelessWidget {
  const TidySheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final t = Theme.of(context).textTheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 150, child: SweepingPanda()),
            const SizedBox(height: 8),
            Text(l.tidyTitle, style: t.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(l.tidyIntro, style: t.bodyMedium, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(l.tidyAllDevices, style: t.bodySmall, textAlign: TextAlign.center),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.cleaning_services_outlined),
              label: Text(l.tidyYes),
              onPressed: () => Navigator.pop(context, true),
            ),
            const SizedBox(height: 8),
            TextButton(child: Text(l.tidyNo), onPressed: () => Navigator.pop(context, false)),
          ],
        ),
      ),
    );
  }
}

/// The panda sweeping, looping; still when the system asks for less motion.
class SweepingPanda extends StatefulWidget {
  const SweepingPanda({super.key});

  @override
  State<SweepingPanda> createState() => _SweepingPandaState();
}

class _SweepingPandaState extends State<SweepingPanda> with SingleTickerProviderStateMixin {
  late final _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _loop.stop();
    } else if (!_loop.isAnimating) {
      _loop.repeat();
    }
  }

  @override
  void dispose() {
    _loop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: context.l10n.tidyPandaLabel,
    child: AnimatedBuilder(
      animation: _loop,
      builder: (_, _) => CustomPaint(
        size: Size.infinite,
        painter: PandaPainter(pose: PandaPose.sweeping, phase: _loop.value),
      ),
    ),
  );
}

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/motion.dart';
import '../../core/widgets/common.dart';
import '../health/health_profile_provider.dart';
import 'walking_provider.dart';

/// Confetti and a badge over the page, once a day when the step goal is
/// reached. If that happened while the page was closed, it plays on opening.
class GoalCelebration extends StatefulWidget {
  const GoalCelebration({super.key});
  @override
  State<GoalCelebration> createState() => _GoalCelebrationState();
}

class _GoalCelebrationState extends State<GoalCelebration> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3800));
  List<_Piece> _pieces = const [];
  int _goal = 0;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _play() async {
    if (!mounted) return;
    final p = context.read<WalkingProvider>();
    if (!p.goalToCelebrate) return;
    _goal = context.read<HealthProfileProvider>().profile.stepGoal;
    p.goalCelebrated();
    HapticFeedback.heavyImpact();
    if (Motion.off(context)) return showSnack(context, context.t('Goal reached!'));
    final random = math.Random();
    _pieces = [for (var i = 0; i < 130; i++) _Piece(random)];
    await _c.forward(from: 0).orCancel.catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<WalkingProvider>();
    context.watch<HealthProfileProvider>(); // The goal itself may change.
    // Waits while another screen covers this one.
    if (p.goalToCelebrate && (ModalRoute.isCurrentOf(context) ?? true)) WidgetsBinding.instance.addPostFrameCallback((_) => _play());
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          if (!_c.isAnimating) return const SizedBox.shrink();
          final t = _c.value;
          final pop = Curves.elasticOut.transform((t / 0.3).clamp(0, 1));
          final fade = 1 - ((t - 0.85) / 0.15).clamp(0.0, 1.0);
          return CustomPaint(
            painter: _ConfettiPainter(_pieces, t),
            child: Center(
              child: Opacity(
                opacity: fade,
                child: Transform.scale(scale: pop, child: _Badge(goal: _goal)),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.goal});
  final int goal;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      liveRegion: true,
      child: Material(
        color: Colors.white,
        elevation: 12,
        borderRadius: BorderRadius.circular(28),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.emoji_events_rounded, size: 72, color: AppColors.gold),
              const SizedBox(height: 8),
              Text(context.t('Goal reached!'), textAlign: TextAlign.center, style: text.headlineSmall),
              const SizedBox(height: 4),
              Text(context.t('{n} steps today. Well done!', {'n': goal}), textAlign: TextAlign.center, style: text.bodyLarge),
            ],
          ),
        ),
      ),
    );
  }
}

/// One paper, shot up from a lower corner and then falling.
class _Piece {
  _Piece(math.Random r)
    : left = r.nextBool(),
      delay = r.nextDouble() * 0.12,
      across = 0.05 + r.nextDouble() * 0.95,
      up = 0.75 + r.nextDouble() * 0.75,
      size = 6 + r.nextDouble() * 7,
      spin = (r.nextDouble() - 0.5) * 24,
      sway = r.nextDouble() * math.pi * 2,
      round = r.nextInt(4) == 0,
      color = _colors[r.nextInt(_colors.length)];

  static const _colors = [Color(0xFFFFC24B), Color(0xFF2E93F5), Color(0xFF38C98F), Color(0xFFFF6B6B), Color(0xFF8C7BFF), Color(0xFFFF9A4D)];
  final bool left, round;
  final double delay, across, up, size, spin, sway;
  final Color color;
}

class _ConfettiPainter extends CustomPainter {
  const _ConfettiPainter(this.pieces, this.t);
  final List<_Piece> pieces;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in pieces) {
      final a = (t - p.delay) / (1 - p.delay);
      if (a <= 0) continue;
      final out = Curves.easeOutCubic.transform(a) * p.across * size.width;
      final x = (p.left ? out : size.width - out) + math.sin(p.sway + a * 9) * 10;
      // Rises fast, then gravity wins.
      final y = size.height * (0.95 - p.up * 2.6 * a + 3.1 * a * a);
      if (y > size.height + 20) continue;
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(p.sway + p.spin * a)
        // Turning over in the air.
        ..scale(1, math.cos(p.sway + a * 20).abs().clamp(0.2, 1));
      paint.color = p.color.withValues(alpha: 1 - ((a - 0.85) / 0.15).clamp(0.0, 1.0));
      p.round ? canvas.drawCircle(Offset.zero, p.size / 2, paint) : canvas.drawRect(Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 1.5), paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}

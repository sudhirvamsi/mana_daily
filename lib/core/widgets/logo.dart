import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';

/// The mark: a gold sun rising through an M. [t] draws it from 0 to 1.
class LogoPainter extends CustomPainter {
  const LogoPainter({this.t = 1, this.background = true});
  final double t;
  final bool background;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    if (background) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & Size.square(s), Radius.circular(s * 0.26)),
        Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1C7BE0), Color(0xFF12306B)]).createShader(Offset.zero & size),
      );
    }
    final rise = Curves.easeOutBack.transform(((t - 0.35) / 0.65).clamp(0, 1));
    final draw = Curves.easeInOutCubic.transform((t / 0.6).clamp(0, 1));
    const gold = Color(0xFFE9BF62);
    final center = Offset(s * 0.5, s * (0.52 - 0.16 * rise));
    final alpha = ((t - 0.3) / 0.3).clamp(0.0, 1.0);
    if (alpha > 0) {
      canvas.drawCircle(center, s * 0.105, Paint()..color = gold.withValues(alpha: alpha));
      final ray = Paint()
        ..color = gold.withValues(alpha: alpha)
        ..strokeWidth = s * 0.026
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < 5; i++) {
        final a = math.pi + math.pi * (i + 0.5) / 5;
        final dir = Offset(math.cos(a), math.sin(a));
        canvas.drawLine(center + dir * s * 0.15, center + dir * s * (0.15 + 0.045 * rise), ray);
      }
    }
    final m = Path()
      ..moveTo(s * 0.24, s * 0.75)
      ..lineTo(s * 0.24, s * 0.42)
      ..lineTo(s * 0.5, s * 0.67)
      ..lineTo(s * 0.76, s * 0.42)
      ..lineTo(s * 0.76, s * 0.75);
    final metric = m.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * draw),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = s * 0.085
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(LogoPainter old) => old.t != t;
}

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 44});
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: const LogoPainter()),
  );
}

/// The logo turning once like a coin, with a flash of light over it, again every
/// few seconds while it is on screen. It looks the same from behind.
class LiveLogo extends StatefulWidget {
  const LiveLogo({super.key, this.size = 44});
  final double size;
  @override
  State<LiveLogo> createState() => _LiveLogoState();
}

class _LiveLogoState extends State<LiveLogo> with SingleTickerProviderStateMixin {
  late final _turn = AnimationController(vsync: this, value: 1, duration: const Duration(milliseconds: 2000));
  // A timer between the turns, so that the resting logo costs no frames.
  Timer? _next;
  bool _on = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final on = !Motion.off(context) && TickerMode.valuesOf(context).enabled;
    if (on == _on) return;
    _on = on;
    _next?.cancel();
    if (on) {
      _turn.forward(from: 0);
      _next = Timer.periodic(const Duration(seconds: 4), (_) => _turn.forward(from: 0));
    } else {
      _turn.value = 1;
    }
  }

  @override
  void dispose() {
    _next?.cancel();
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: RepaintBoundary(
      child: AnimatedBuilder(
        animation: _turn,
        child: CustomPaint(size: Size.square(widget.size), painter: const LogoPainter()),
        builder: (_, logo) {
          final t = _turn.value;
          final turn = const Interval(0, 0.7, curve: Curves.easeInOutCubic).transform(t);
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.35 / widget.size)
              ..rotateY(2 * math.pi * turn),
            child: CustomPaint(foregroundPainter: _Flash(const Interval(0.55, 1, curve: Curves.easeInOut).transform(t)), child: logo),
          );
        },
      ),
    ),
  );
}

/// A band of light crossing the logo. Nothing at 0 and 1.
class _Flash extends CustomPainter {
  const _Flash(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final s = size.shortestSide, x = s * (-0.6 + 2.2 * t);
    canvas
      ..save()
      ..clipRRect(RRect.fromRectAndRadius(Offset.zero & Size.square(s), Radius.circular(s * 0.26)))
      ..drawPath(
        Path()..addPolygon([Offset(x, 0), Offset(x + s * 0.32, 0), Offset(x, s), Offset(x - s * 0.32, s)], true),
        Paint()..color = Colors.white.withValues(alpha: 0.5),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Flash old) => old.t != t;
}

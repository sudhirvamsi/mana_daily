import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/worlds.dart';

/// Slides and grows a child in once. No fade: glass cannot blur through one. [index] staggers items in a list.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _t;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    // Later items all share the last slot, so long lists never feel slow.
    final delay = math.min(widget.index, 7) * 45;
    _c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 380 + delay),
    );
    _t = CurvedAnimation(
      parent: _c,
      curve: Interval(delay / (380 + delay), 1, curve: Motion.curve),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    Motion.off(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SlideTransition(
    position: Tween(begin: WorldStyle.of(context).enter, end: Offset.zero).animate(_t),
    child: ScaleTransition(scale: Tween(begin: 0.90, end: 1.0).animate(_t), child: widget.child),
  );
}

/// Wraps each child of a column in a staggered [Entrance].
List<Widget> staggered(List<Widget> children) => [for (final (i, c) in children.indexed) Entrance(key: c.key, index: i, child: c)];

class PopIn extends StatelessWidget {
  const PopIn({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: Motion.off(context) ? 1 : 0.6, end: 1),
    duration: Motion.of(context, const Duration(milliseconds: 450)),
    curve: Curves.easeOutBack,
    builder: (_, v, child) => Transform.scale(scale: v, child: child),
    child: child,
  );
}

/// A number that counts to its new value.
class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, required this.format, this.style});
  final double value;
  final String Function(double) format;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Semantics(
    label: format(value),
    excludeSemantics: true,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: Motion.off(context) ? value : 0, end: value),
      duration: Motion.of(context, Motion.slow),
      curve: Motion.curve,
      builder: (_, v, _) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(format(v), style: style, maxLines: 1),
      ),
    ),
  );
}

class ProgressBar extends StatelessWidget {
  const ProgressBar(this.value, {super.key, this.color, this.height = 10, this.background});
  final double value;
  final Color? color, background;
  final double height;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1)),
      duration: Motion.of(context, Motion.slow),
      curve: Motion.curve,
      builder: (_, v, _) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: LinearProgressIndicator(value: v, minHeight: height, color: color ?? scheme.primary, backgroundColor: background ?? scheme.surfaceContainerHigh),
      ),
    );
  }
}

class ProgressRing extends StatelessWidget {
  const ProgressRing({super.key, required this.value, required this.child, this.size = 180, this.stroke = 14, this.color, this.track});
  final double value;
  final Widget child;
  final double size, stroke;
  final Color? color, track;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox.square(
      dimension: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: Motion.of(context, const Duration(milliseconds: 1000)),
        curve: Motion.curve,
        builder: (_, v, child) => CustomPaint(painter: _RingPainter(v, color ?? scheme.primary, track ?? scheme.surfaceContainerHigh, stroke), child: child),
        child: Center(
          child: Padding(padding: EdgeInsets.all(stroke + 8), child: child),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.color, this.track, this.stroke);
  final double value, stroke;
  final Color color, track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, paint..color = track);
    if (value > 0) canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, paint..color = color);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color || old.track != track;
}

/// Round vessel that fills with moving water.
class WaterVessel extends StatefulWidget {
  const WaterVessel({super.key, required this.value, required this.child, this.size = 200, this.color = const Color(0xFF3A8FD0)});
  final double value, size;
  final Color color;
  final Widget child;

  @override
  State<WaterVessel> createState() => _WaterVesselState();
}

class _WaterVesselState extends State<WaterVessel> with SingleTickerProviderStateMixin {
  late final _wave = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Motion.off(context) ? _wave.stop() : _wave.repeat();
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: widget.size,
    child: TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: widget.value.clamp(0, 1)),
      duration: Motion.of(context, const Duration(milliseconds: 1100)),
      curve: Motion.curve,
      builder: (_, level, child) => RepaintBoundary(
        child: CustomPaint(painter: _WavePainter(_wave, level, widget.color), child: child),
      ),
      child: Center(child: widget.child),
    ),
  );
}

class _WavePainter extends CustomPainter {
  _WavePainter(this.phase, this.level, this.color) : super(repaint: phase);
  final Animation<double> phase;
  final double level;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final circle = Offset.zero & size;
    canvas.drawOval(circle, Paint()..color = color.withValues(alpha: 0.10));
    canvas.save();
    canvas.clipPath(Path()..addOval(circle));
    if (level > 0) {
      for (final (i, alpha) in const [(1, 0.25), (0, 0.42)]) {
        final amp = level >= 1 ? 3.0 : 7.0;
        final y = size.height * (1 - level) + (level >= 1 ? 0 : amp);
        final path = Path()..moveTo(0, size.height);
        for (var x = 0.0; x <= size.width; x += 4) {
          path.lineTo(x, y + math.sin((x / size.width * 2 + phase.value * (i == 0 ? 2 : -2) + i * 0.6) * math.pi) * amp);
        }
        path
          ..lineTo(size.width, size.height)
          ..close();
        canvas.drawPath(path, Paint()..color = color.withValues(alpha: alpha));
      }
    }
    canvas.restore();
    canvas.drawOval(
      circle.deflate(2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = color.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(_WavePainter old) => old.level != level || old.color != color;
}

/// Checkbox whose tick draws itself.
class TickBox extends StatelessWidget {
  const TickBox({super.key, required this.value, required this.onChanged, required this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      checked: value,
      label: label,
      button: true,
      child: InkResponse(
        onTap: () => onChanged(!value),
        radius: 26,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: value ? 1 : 0),
              duration: Motion.of(context, Motion.medium),
              curve: Motion.curve,
              builder: (_, v, _) => CustomPaint(size: const Size.square(26), painter: _TickPainter(v, scheme.primary, scheme.onPrimary, scheme.outline)),
            ),
          ),
        ),
      ),
    );
  }
}

class _TickPainter extends CustomPainter {
  _TickPainter(this.t, this.fill, this.tick, this.border);
  final double t;
  final Color fill, tick, border;

  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius((Offset.zero & size).deflate(1), const Radius.circular(9));
    canvas.drawRRect(r, Paint()..color = fill.withValues(alpha: t));
    canvas.drawRRect(
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Color.lerp(border, fill, t)!,
    );
    if (t <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.27, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.68)
      ..lineTo(size.width * 0.74, size.height * 0.35);
    final m = path.computeMetrics().first;
    canvas.drawPath(
      m.extractPath(0, m.length * t),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = tick,
    );
  }

  @override
  bool shouldRepaint(_TickPainter old) => old.t != t || old.fill != fill;
}

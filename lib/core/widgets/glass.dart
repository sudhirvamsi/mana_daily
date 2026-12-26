import 'dart:ui' show ImageFilter;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/worlds.dart';
import 'live_blur.dart';

/// How far the surrounding card is pressed, for icons that react to the touch.
class PressScope extends InheritedWidget {
  const PressScope({super.key, required this.press, required super.child});
  final Animation<double> press;

  static Animation<double>? of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<PressScope>()?.press;

  @override
  bool updateShouldNotify(PressScope old) => old.press != press;
}

/// Glass surface that answers a touch: it gives slightly, springs back, and
/// glows under the finger.
class Glass extends StatefulWidget {
  const Glass({super.key, required this.child, required this.shape, this.onTap, this.onLongPress, this.color, this.gradient, this.blur = true});
  final Widget child;
  final OutlinedBorder shape;
  final VoidCallback? onTap, onLongPress;
  final Color? color;
  final Gradient? gradient;

  /// Off for controls that already sit on a pane of glass.
  final bool blur;

  @override
  State<Glass> createState() => _GlassState();
}

class _GlassState extends State<Glass> with SingleTickerProviderStateMixin {
  /// 0 at rest, 1 fully pressed. Unbounded so that the spring can overshoot.
  late final _press = AnimationController.unbounded(vsync: this);
  Offset _touch = Offset.zero;

  void _to(double target) {
    if (Motion.off(context)) return;
    _press.animateWith(SpringSimulation(SpringDescription(mass: 1, stiffness: target == 1 ? 700 : 320, damping: target == 1 ? 40 : 15), _press.value, target, _press.velocity));
  }

  @override
  void dispose() {
    _press.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tappable = widget.onTap != null || widget.onLongPress != null;
    final surface = Material(
      type: MaterialType.transparency,
      shape: widget.shape,
      // The glow keeps inside the shape by itself; only ripples of tappable rows
      // inside a still card, and the edge stripe of coloured cards, need cutting off.
      // Cutting is slow, so other cards go without.
      clipBehavior: tappable && widget.color == null ? Clip.none : Clip.antiAlias,
      child: Ink(
        decoration: ShapeDecoration(shape: widget.shape, color: widget.color, gradient: widget.color == null ? (widget.gradient ?? WorldStyle.glass) : null),
        child: tappable
            ? InkWell(
                splashColor: Colors.transparent,
                highlightColor: Colors.transparent,
                onTapDown: (d) {
                  _touch = d.localPosition;
                  _to(1);
                },
                onTapUp: (_) => _to(0),
                onTapCancel: () => _to(0),
                onTap: widget.onTap,
                onLongPress: widget.onLongPress,
                child: CustomPaint(
                  painter: _GlowPainter(_press, () => _touch, Theme.of(context).colorScheme.primary, widget.shape),
                  child: PressScope(press: _press, child: widget.child),
                ),
              )
            : widget.child,
      ),
    );
    final glass = widget.blur && widget.color == null && widget.gradient == null
        ? Stack(
            fit: StackFit.passthrough,
            children: [
              Positioned.fill(
                child: ClipPath(
                  clipper: ShapeBorderClipper(shape: widget.shape),
                  child: const FrostedBackdrop(),
                ),
              ),
              surface,
            ],
          )
        : surface;
    return AnimatedBuilder(
      animation: _press,
      child: CustomPaint(foregroundPainter: RimPainter(widget.shape, WorldStyle.rim), child: glass),
      builder: (_, child) => Transform.scale(scale: 1 - 0.035 * _press.value, child: child),
    );
  }
}

class _GlowPainter extends CustomPainter {
  _GlowPainter(this.press, this.touch, this.color, this.shape) : super(repaint: press);
  final Animation<double> press;
  final Offset Function() touch;
  final Color color;
  final OutlinedBorder shape;

  @override
  void paint(Canvas canvas, Size size) {
    final v = press.value.clamp(0.0, 1.0);
    if (v == 0) return;
    final r = size.longestSide * (0.35 + 0.35 * v);
    canvas.drawPath(
      shape.getOuterPath(Offset.zero & size),
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: 0.22 * v),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: touch(), radius: r)),
    );
  }

  @override
  bool shouldRepaint(_GlowPainter old) => old.color != color;
}

/// Glass that floats over the content and blurs that too: the bar and sheets.
class Frost extends StatelessWidget {
  const Frost({super.key, required this.shape, required this.child, this.opacity = 0.42});
  final OutlinedBorder shape;
  final Widget child;
  final double opacity;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: LiveBlur.instance,
    builder: (_, live, pane) => ClipPath(
      clipper: ShapeBorderClipper(shape: shape),
      child: BackdropFilter(
        enabled: live,
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: ColoredBox(
          color: Colors.white.withValues(alpha: live ? opacity : 0.97),
          child: pane,
        ),
      ),
    ),
    child: CustomPaint(
      foregroundPainter: RimPainter(shape, WorldStyle.rim),
      child: Material(type: MaterialType.transparency, child: child),
    ),
  );
}

/// Bottom sheet of frosted glass.
Future<T?> showGlassSheet<T>({required BuildContext context, required WidgetBuilder builder}) => showModalBottomSheet<T>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: false,
  elevation: 0,
  backgroundColor: Colors.transparent,
  barrierColor: const Color(0x4D12306B),
  builder: (context) => Frost(
    opacity: 0.66,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(32))),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 40,
          height: 5,
          margin: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(color: const Color(0x4012306B), borderRadius: BorderRadius.circular(3)),
        ),
        Flexible(child: builder(context)),
      ],
    ),
  ),
);

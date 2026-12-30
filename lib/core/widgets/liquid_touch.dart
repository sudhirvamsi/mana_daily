import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../theme/motion.dart';

class _Spring {
  _Spring(this.value) : target = value;
  double value, target;
  double velocity = 0, _zeta = 1, _omega = 60;

  void to(double target, double duration, double bounce) {
    this.target = target;
    _zeta = 1 / (1 + bounce);
    _omega = _zeta >= 1 ? 2 * math.pi / math.ln2 / duration : math.log(_zeta / (math.sqrt(1 - _zeta * _zeta) * 0.001)) / (_zeta * duration);
  }

  void step(double dt) {
    velocity += (-_omega * _omega * (value - target) - 2 * _zeta * _omega * velocity) * dt;
    value += velocity * dt;
  }

  bool settled(double eps) => (value - target).abs() < eps && velocity.abs() < eps * 20;

  void rest() {
    value = target;
    velocity = 0;
  }
}

/// Squishy press and drag: grows when pressed, stretches towards the finger,
/// wobbles back on release. Taps inside still work normally.
class LiquidTouch extends StatefulWidget {
  const LiquidTouch({super.key, required this.child, this.auto = true});
  final Widget child;

  /// Off when the owner calls [LiquidTouchState.press] itself.
  final bool auto;

  @override
  State<LiquidTouch> createState() => LiquidTouchState();
}

class LiquidTouchState extends State<LiquidTouch> with SingleTickerProviderStateMixin {
  // The feel of OriginOS 7. Distances marked px are in screen pixels.
  static const _maxPress = 1.2, _stretch = 0.22, _dampingPx = 600.0, _maxMovePx = 84.0, _pressGrow = 12.0;

  late final Ticker _ticker = createTicker(_frame);
  final _changed = ValueNotifier(0);
  final _press = _Spring(1), _stretchX = _Spring(1), _stretchY = _Spring(1);
  final _moveX = _Spring(0), _moveY = _Spring(0);
  Duration _last = Duration.zero;
  Offset _origin = Offset.zero;
  bool _held = false;
  int? _pointer;

  void press(Offset global) {
    if (!mounted || Motion.off(context)) return;
    _held = true;
    _origin = global;
    final width = context.size?.width ?? 1;
    _press.to(math.min(_maxPress, 1 + _pressGrow / math.max(width, 1)), 0.15, 0);
    _start();
  }

  void release() {
    if (!mounted || !_held) return;
    _held = false;
    for (final s in [_press, _stretchX, _stretchY]) {
      s.to(1, 0.35, 0.6);
    }
    for (final s in [_moveX, _moveY]) {
      s.to(0, 0.35, 0.6);
    }
    _start();
  }

  void _down(PointerDownEvent e) {
    if (_pointer != null) return;
    _pointer = e.pointer;
    if (widget.auto) press(e.position);
  }

  void _move(PointerMoveEvent e) {
    if (!_held || e.pointer != _pointer) return;
    if (_scrolling) return release();
    final ratio = MediaQuery.devicePixelRatioOf(context);
    final d = (e.position - _origin) * ratio;
    final px = 1 - math.exp(-d.dx.abs() / _dampingPx), py = 1 - math.exp(-d.dy.abs() / _dampingPx);
    // Widening one axis thins the other, which is what makes it look like liquid.
    final sx = 1 + _stretch * px, sy = 1 + _stretch * py;
    _stretchX.to(sx / sy, 0.1, 0);
    _stretchY.to(sy / sx, 0.1, 0);
    _moveX.to(d.dx.sign * px * _maxMovePx / ratio, 0.1, 0);
    _moveY.to(d.dy.sign * py * _maxMovePx / ratio, 0.1, 0);
    _start();
  }

  void _up(PointerEvent e) {
    if (e.pointer != _pointer) return;
    _pointer = null;
    release();
  }

  /// A list that starts to scroll takes the finger over.
  bool get _scrolling {
    var list = context.findAncestorStateOfType<ScrollableState>();
    while (list != null) {
      if (list.position.isScrollingNotifier.value) return true;
      list = list.context.findAncestorStateOfType<ScrollableState>();
    }
    return false;
  }

  void _start() {
    if (_ticker.isActive) return;
    _last = Duration.zero;
    _ticker.start();
  }

  void _frame(Duration now) {
    final dt = _last == Duration.zero ? 1 / 120 : math.min((now - _last).inMicroseconds / 1e6, 1 / 30);
    _last = now;
    final springs = [_press, _stretchX, _stretchY, _moveX, _moveY];
    for (var i = 0; i < 8; i++) {
      for (final s in springs) {
        s.step(dt / 8);
      }
    }
    if (_press.settled(0.001) && _stretchX.settled(0.001) && _stretchY.settled(0.001) && _moveX.settled(0.1) && _moveY.settled(0.1)) {
      for (final s in springs) {
        s.rest();
      }
      _ticker.stop();
    }
    _changed.value++;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _changed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: _up,
    child: ValueListenableBuilder(
      valueListenable: _changed,
      child: widget.child,
      builder: (_, _, child) => Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(_press.value * _stretchX.value, _press.value * _stretchY.value, 1)..setTranslationRaw(_moveX.value, _moveY.value, 0),
        child: child,
      ),
    ),
  );
}

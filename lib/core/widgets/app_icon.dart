import 'dart:math' as math;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import 'glass.dart';

/// Round, full-colour icon from the app's own SVG set (tool/make_icons.py).
/// It pops in with a small twist, [index] places after its neighbours, and
/// swings when the card around it is touched.
class RoundIcon extends StatefulWidget {
  const RoundIcon(this.name, {super.key, this.size = 48, this.index = 0});
  final String name;
  final double size;
  final int index;

  @override
  State<RoundIcon> createState() => _RoundIconState();
}

class _RoundIconState extends State<RoundIcon> with SingleTickerProviderStateMixin {
  static const _pop = 620, _step = 80;
  late final int _delay = 120 + math.min(widget.index, 7) * _step;
  late final _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _pop + _delay),
  );
  late final _t = CurvedAnimation(
    parent: _c,
    curve: Interval(_delay / (_pop + _delay), 1, curve: Curves.elasticOut),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    Motion.off(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _t.dispose();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final press = PressScope.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_t, ?press]),
      child: DecoratedBox(
        // The circle takes the page's colour; "quick_" icons bring their own.
        decoration: BoxDecoration(shape: BoxShape.circle, color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10)),
        child: SvgPicture.asset('assets/icons/${widget.name}.svg', width: widget.size, height: widget.size, excludeFromSemantics: true),
      ),
      builder: (_, child) {
        final p = press?.value ?? 0;
        return Transform.rotate(
          angle: (_t.value - 1) * 0.6 - p * 0.22,
          child: Transform.scale(scale: math.max(0, _t.value) * (1 + p * 0.14), child: child),
        );
      },
    );
  }
}

/// Two-tone single-colour icon for navigation and categories.
class GlyphIcon extends StatelessWidget {
  const GlyphIcon(this.name, {super.key, required this.color, this.size = 26});
  final String name;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset('assets/icons/nav_$name.svg', width: size, height: size, colorFilter: ColorFilter.mode(color, BlendMode.srcIn), excludeFromSemantics: true);
}

/// Navigation icon that hops and tilts when its tab is chosen.
class TabGlyph extends StatelessWidget {
  const TabGlyph(this.name, {super.key, required this.color, required this.selected, this.size = 26});
  final String name;
  final Color color;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: selected ? 1 : 0),
    duration: Motion.of(context, Duration(milliseconds: selected ? 520 : 1)),
    child: GlyphIcon(name, color: color, size: size),
    builder: (_, v, child) => Transform.translate(
      offset: Offset(0, -5 * math.sin(math.pi * v)),
      child: Transform.rotate(
        angle: 0.28 * math.sin(2 * math.pi * v) * (1 - v),
        child: Transform.scale(scale: 1 + 0.22 * math.sin(math.pi * v), child: child),
      ),
    ),
  );
}

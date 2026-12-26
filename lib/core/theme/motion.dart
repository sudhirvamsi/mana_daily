import 'package:material_ui/material_ui.dart';

import 'app_theme.dart';
import 'worlds.dart';

/// All animation timing lives here so the feel stays consistent, and so the
/// system "remove animations" setting switches everything off at once.
abstract final class Motion {
  static const fast = Duration(milliseconds: 200);
  static const medium = Duration(milliseconds: 350);
  static const slow = Duration(milliseconds: 700);
  static const curve = Curves.easeOutCubic;

  static bool off(BuildContext context) => MediaQuery.disableAnimationsOf(context);

  static Duration of(BuildContext context, Duration d) => off(context) ? Duration.zero : d;
}

/// Opens a screen by growing it out of the card that was tapped.
class RevealRoute<T> extends PageRouteBuilder<T> {
  RevealRoute({required WidgetBuilder builder, Rect? origin, World? world, super.settings})
    : super(
        transitionDuration: const Duration(milliseconds: 420),
        reverseTransitionDuration: const Duration(milliseconds: 300),
        pageBuilder: (context, _, _) => world == null
            ? builder(context)
            : WorldTheme(
                world: world,
                child: Builder(builder: builder),
              ),
        transitionsBuilder: (context, animation, _, child) {
          if (Motion.off(context)) return child;
          final t = CurvedAnimation(parent: animation, curve: Curves.easeInOutCubicEmphasized, reverseCurve: Curves.easeInCubic);
          if (origin == null) {
            return FadeTransition(
              opacity: t,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.04), end: Offset.zero).animate(t),
                child: child,
              ),
            );
          }
          return AnimatedBuilder(
            animation: t,
            child: child,
            builder: (context, child) => ClipPath(
              clipper: _RevealClipper(origin, t.value),
              child: Opacity(opacity: (t.value * 3).clamp(0, 1), child: child),
            ),
          );
        },
      );

  /// The on-screen rectangle of the widget owning [context].
  static Rect? originOf(BuildContext context) {
    final box = context.findRenderObject();
    return box is RenderBox && box.hasSize ? box.localToGlobal(Offset.zero) & box.size : null;
  }
}

class _RevealClipper extends CustomClipper<Path> {
  _RevealClipper(this.origin, this.t);
  final Rect origin;
  final double t;

  @override
  Path getClip(Size size) => Path()..addRRect(RRect.fromRectAndRadius(Rect.lerp(origin, Offset.zero & size, t)!, Radius.circular(24 * (1 - t))));

  @override
  bool shouldReclip(_RevealClipper old) => old.t != t || old.origin != origin;
}

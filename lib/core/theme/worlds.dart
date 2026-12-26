import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

/// The parts of the app. Each has one hue of its own, on the same glass.
enum World { home, daily, money, health, calc }

class WorldStyle extends ThemeExtension<WorldStyle> {
  const WorldStyle({required this.world, required this.primary, required this.hero, required this.surface, required this.lights, required this.enter});

  final World world;

  /// Buttons, links and selected items.
  final Color primary;

  /// Headline panel, dark to bright.
  final List<Color> hero;

  /// Page colour, and the soft lights that shine through the glass. Shades of
  /// one hue only, so that a page never looks busy.
  final Color surface;
  final List<Color> lights;

  /// Where cards glide in from.
  final Offset enter;

  static const radius = 26.0;

  /// Clear glass: brighter where the light falls, at the top left.
  static const glass = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xB3FFFFFF), Color(0x66FFFFFF)]);
  static const rim = [Color(0xFFFFFFFF), Color(0x4DFFFFFF), Color(0xE6FFFFFF)];

  static WorldStyle of(BuildContext context) => Theme.of(context).extension<WorldStyle>()!;

  static WorldStyle create(World w) => switch (w) {
    World.home || World.money => WorldStyle(
      world: w,
      primary: const Color(0xFF0B5CC4),
      hero: const [Color(0xFF12306B), Color(0xFF1C7BE0)],
      surface: const Color(0xFFEFF5FC),
      lights: const [Color(0xFF58AEF6), Color(0xFF7FA9F5), Color(0xFF62CBEF), Color(0xFF88A2F2)],
      enter: w == World.home ? const Offset(0, 0.10) : const Offset(0.10, 0),
    ),
    World.daily => WorldStyle(
      world: w,
      primary: const Color(0xFFB14A0E),
      hero: const [Color(0xFF8A3208), Color(0xFFD8651C)],
      surface: const Color(0xFFFDF5EE),
      lights: const [Color(0xFFFFAA63), Color(0xFFFFC777), Color(0xFFFF9F7A), Color(0xFFFFBE6E)],
      enter: const Offset(0, 0.14),
    ),
    World.health => WorldStyle(
      world: w,
      primary: const Color(0xFF0B7350),
      hero: const [Color(0xFF07503D), Color(0xFF148A62)],
      surface: const Color(0xFFEFF9F4),
      lights: const [Color(0xFF5FD0A0), Color(0xFF8ADDAF), Color(0xFF62D0BC), Color(0xFF93DC9C)],
      enter: const Offset(0, 0.06),
    ),
    World.calc => WorldStyle(
      world: w,
      primary: const Color(0xFF5B45C9),
      hero: const [Color(0xFF35288F), Color(0xFF7159E3)],
      surface: const Color(0xFFF5F3FD),
      lights: const [Color(0xFFA18FF6), Color(0xFFBBA6F8), Color(0xFF969CF5), Color(0xFFC7A2F3)],
      enter: Offset.zero,
    ),
  };

  @override
  WorldStyle copyWith() => this;
  @override
  WorldStyle lerp(WorldStyle? other, double t) => other == null || t < 0.5 ? this : other;
}

/// The page behind the cards: soft spheres of light, which the glass lets through.
class WorldBackdrop extends StatefulWidget {
  const WorldBackdrop({super.key, required this.child});
  final Widget child;

  @override
  State<WorldBackdrop> createState() => _WorldBackdropState();
}

class _WorldBackdropState extends State<WorldBackdrop> {
  final _link = LayerLink();

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    child: LayoutBuilder(
      builder: (context, c) => _BackdropScope(
        link: _link,
        size: c.biggest,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CompositedTransformTarget(
              link: _link,
              child: RepaintBoundary(child: CustomPaint(painter: _LightPainter(WorldStyle.of(context)))),
            ),
            widget.child,
          ],
        ),
      ),
    ),
  );
}

class _BackdropScope extends InheritedWidget {
  const _BackdropScope({required this.link, required this.size, required super.child});
  final LayerLink link;
  final Size size;

  @override
  bool updateShouldNotify(_BackdropScope old) => old.link != link || old.size != size;
}

/// The page backdrop as seen through frosted glass. The backdrop never moves, so
/// its soft version is made once as a small picture, and the compositor keeps it
/// in place while the card scrolls. That looks like a live blur, but costs a phone
/// no more than showing a photo.
class FrostedBackdrop extends StatelessWidget {
  const FrostedBackdrop({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_BackdropScope>();
    if (scope == null) return const SizedBox();
    final style = WorldStyle.of(context);
    return IgnorePointer(
      child: OverflowBox(
        alignment: Alignment.topLeft,
        minWidth: scope.size.width,
        maxWidth: scope.size.width,
        minHeight: scope.size.height,
        maxHeight: scope.size.height,
        child: CompositedTransformFollower(
          link: scope.link,
          showWhenUnlinked: false,
          child: ValueListenableBuilder(
            valueListenable: _FrostPictures.of(style, scope.size),
            // Drawn directly for the few frames until the picture is ready.
            builder: (_, image, _) => image == null
                ? RepaintBoundary(
                    child: CustomPaint(size: scope.size, painter: _LightPainter(style, frosted: true)),
                  )
                : RawImage(image: image, width: scope.size.width, height: scope.size.height, fit: BoxFit.fill, filterQuality: FilterQuality.low),
          ),
        ),
      ),
    );
  }
}

/// Small pictures of the frosted backdrops, one for each category and screen size.
abstract final class _FrostPictures {
  static const _shrink = 6, _most = 10;
  static final _all = <(World, Size), ValueNotifier<ui.Image?>>{};

  static ValueNotifier<ui.Image?> of(WorldStyle style, Size size) {
    final key = (style.world, size);
    final known = _all[key];
    if (known != null) return known;
    // Folding and split screen make new sizes; the oldest pictures can go. They
    // are not disposed here, because a card may still be showing one.
    if (_all.length >= _most) _all.remove(_all.keys.first);
    final made = _all[key] = ValueNotifier(null);
    if (!size.isEmpty) _make(style, size, made);
    return made;
  }

  static Future<void> _make(WorldStyle style, Size size, ValueNotifier<ui.Image?> into) async {
    try {
      final width = (size.width / _shrink).ceil(), height = (size.height / _shrink).ceil();
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)..scale(width / size.width, height / size.height);
      _LightPainter(style, frosted: true).paint(canvas, size);
      final picture = recorder.endRecording();
      final drawn = await picture.toImage(width, height);
      picture.dispose();
      // Through plain pixels, so that it survives the phone clearing its graphics
      // memory while the app is in the background.
      final pixels = await drawn.toByteData();
      drawn.dispose();
      if (pixels == null) return;
      ui.decodeImageFromPixels(pixels.buffer.asUint8List(), width, height, ui.PixelFormat.rgba8888, (image) => into.value = image);
    } catch (e) {
      debugPrint('Frosted picture not made: $e');
    }
  }
}

class _LightPainter extends CustomPainter {
  const _LightPainter(this.style, {this.frosted = false});
  final WorldStyle style;

  /// Spheres with a melted edge instead of a clear one.
  final bool frosted;

  static const _blur = 44.0;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.lerp(style.surface, style.lights[1], 0.18)!, style.surface]).createShader(rect),
    );
    // Kept pale: they are there to show that the cards are glass, not to be seen.
    final r = size.shortestSide;
    for (final (i, (x, y, radius)) in const [(0.98, 0.08, 0.30), (0.00, 0.46, 0.24), (0.96, 0.80, 0.30)].indexed) {
      final color = style.lights[i];
      final circle = Rect.fromCircle(center: Offset(size.width * x, size.height * y), radius: r * radius);
      if (frosted) {
        final wide = circle.inflate(_blur);
        final soft = Color.lerp(color, Colors.white, 0.20)!;
        final edge = 2 * _blur / wide.width * 2;
        canvas.drawOval(
          wide,
          Paint()
            ..shader = RadialGradient(
              colors: [
                for (final a in const [1.0, 0.84, 0.5, 0.16, 0.0]) soft.withValues(alpha: a * 0.42),
              ],
              stops: [for (var k = 0; k < 5; k++) 1 - edge * (1 - k / 4)],
            ).createShader(wide),
        );
      } else {
        canvas.drawOval(
          circle,
          Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color.withValues(alpha: 0.12), color.withValues(alpha: 0.42)]).createShader(circle),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LightPainter old) => old.style != style || old.frosted != frosted;
}

/// A bright rim with light running around it, and a faint line outside it that
/// lifts the pane off the page. A blurred shadow would cost far more to draw.
class RimPainter extends CustomPainter {
  const RimPainter(this.shape, this.colors);
  final OutlinedBorder shape;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawPath(
      shape.getOuterPath(rect.inflate(0.5)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = const Color(0x1A1C4F96),
    );
    canvas.drawPath(
      shape.getOuterPath(rect.deflate(0.8)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: colors).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(RimPainter old) => old.colors != colors || old.shape != shape;
}

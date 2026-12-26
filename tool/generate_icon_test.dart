// Redraws the launcher icon from LogoPainter:
//   flutter test tool/generate_icon_test.dart && dart run flutter_launcher_icons
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mana_daily/core/widgets/logo.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _write(String path, void Function(Canvas) draw) async {
  final r = ui.PictureRecorder();
  draw(Canvas(r));
  final image = await r.endRecording().toImage(1024, 1024);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  await File(path).writeAsBytes(bytes!.buffer.asUint8List());
}

void main() {
  testWidgets('icons', (tester) async {
    await tester.runAsync(() async {
      await _write('assets/icon/icon.png', (c) => const LogoPainter().paint(c, const Size.square(1024)));
      // Adaptive icons are masked, so the mark sits inside the safe zone.
      await _write('assets/icon/foreground.png', (c) {
        c.translate(102, 102);
        const LogoPainter(background: false).paint(c, const Size.square(820));
      });
    });
  });
}

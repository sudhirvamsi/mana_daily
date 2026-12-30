// Draws the picture shown beside each reminder's text in its notification:
//   flutter test tool/reminder_pictures_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

const _size = 256;
const _android = 'android/app/src/main/res/drawable-nodpi', _ios = 'assets/reminders';

/// Circle behind each tool's own icon, pale enough for its navy glyph.
const _circles = {'todo': '#FFE3CC', 'birthdays': '#FFDCE4', 'medicine': '#EBDDFB', 'payments': '#D3E8FF', 'budgets': '#D3E8FF'};

const _glass =
    '<circle cx="32" cy="32" r="32" fill="#CFEAFF"/>'
    '<path d="M18.500 12h27l-3.300 37a4 4 0 0 1-4 3.600H25.800a4 4 0 0 1-4-3.600z" fill="#FFFFFF"/>'
    '<path d="M20.300 24c4-2.600 7.800-2.600 11.700 0s7.700 2.600 11.700 0l-2.200 24.300a2.600 2.600 0 0 1-2.600 2.300H25.100a2.600 2.600 0 0 1-2.600-2.300z" fill="#2E93F5"/>'
    '<path d="M20.300 24c4-2.600 7.800-2.600 11.700 0s7.700 2.600 11.700 0l-.4 4.600c-3.800 2.400-7.500 2.300-11.300-.200s-7.500-2.600-11.300-.200z" fill="#7CC4FF"/>'
    '<path d="M25.500 32l1.100 12.500" stroke="#FFFFFF" stroke-opacity=".75" stroke-width="2.600" stroke-linecap="round" fill="none"/>'
    '<circle cx="35.500" cy="37" r="1.900" fill="#FFFFFF" fill-opacity=".6"/><circle cx="33" cy="43.500" r="1.300" fill="#FFFFFF" fill-opacity=".6"/>'
    '<path d="M18.500 12h27l-3.300 37a4 4 0 0 1-4 3.600H25.800a4 4 0 0 1-4-3.600z" fill="none" stroke="#12306B" stroke-width="2.400" stroke-linejoin="round"/>';

void main() {
  testWidgets('reminder pictures', (tester) async {
    await tester.runAsync(() async {
      for (final d in [_android, _ios]) {
        Directory(d).createSync(recursive: true);
      }
      final glyph = RegExp(r'<svg[^>]*>(.*)</svg>', dotAll: true);
      final pictures = {
        'water': _glass,
        for (final e in _circles.entries) e.key: '<circle cx="32" cy="32" r="32" fill="${e.value}"/>${glyph.firstMatch(File('assets/icons/${e.key}.svg').readAsStringSync())!.group(1)}',
      };
      for (final e in pictures.entries) {
        final info = await vg.loadPicture(SvgStringLoader('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">${e.value}</svg>'), null);
        final recorder = ui.PictureRecorder();
        ui.Canvas(recorder)
          ..scale(_size / 64)
          ..drawPicture(info.picture);
        final image = await recorder.endRecording().toImage(_size, _size);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        for (final f in ['$_android/reminder_${e.key}.png', '$_ios/${e.key}.png']) {
          File(f).writeAsBytesSync(png!.buffer.asUint8List());
        }
      }
    });
  });
}

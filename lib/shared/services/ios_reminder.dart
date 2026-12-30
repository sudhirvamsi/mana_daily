import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Files that iOS needs for a reminder: its picture and its long sound.
abstract final class IosReminder {
  static const _sound = 'maviq_reminder.wav';

  /// iOS moves the file away when it takes it, so every notification gets its own.
  static Future<String> picture(String toolId, int id) async {
    final data = await rootBundle.load('assets/reminders/$toolId.png');
    final file = File(p.join((await getTemporaryDirectory()).path, 'reminder_$id.png'));
    await file.writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    return file.path;
  }

  /// Name of a sound that plays for almost the 30 seconds iOS allows. An app
  /// cannot ring without an end there, unlike on Android.
  static Future<String> sound() async {
    final file = File(p.join((await getLibraryDirectory()).path, 'Sounds', _sound));
    if (!await file.exists()) {
      await file.parent.create(recursive: true);
      final part = File('${file.path}.new');
      await part.writeAsBytes(chime(), flush: true);
      await part.rename(file.path);
    }
    return _sound;
  }

  /// Three soft notes every two seconds, as a WAV file.
  static Uint8List chime({int seconds = 28, int rate = 16000}) {
    final count = seconds * rate;
    final d = ByteData(44 + count * 2);
    void tag(int at, String s) {
      for (var i = 0; i < s.length; i++) {
        d.setUint8(at + i, s.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    d.setUint32(4, 36 + count * 2, Endian.little);
    tag(8, 'WAVEfmt ');
    d.setUint32(16, 16, Endian.little);
    d.setUint16(20, 1, Endian.little); // PCM
    d.setUint16(22, 1, Endian.little); // Mono
    d.setUint32(24, rate, Endian.little);
    d.setUint32(28, rate * 2, Endian.little);
    d.setUint16(32, 2, Endian.little);
    d.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    d.setUint32(40, count * 2, Endian.little);
    const notes = [880.0, 1108.7, 1318.5];
    for (var i = 0; i < count; i++) {
      final t = i / rate % 2;
      final n = t ~/ .25;
      if (n >= notes.length) continue;
      final u = t - n * .25;
      final level = math.min(1, u / .01) * math.min(1, (.25 - u) / .03) * math.exp(-u * 5);
      d.setInt16(44 + i * 2, (math.sin(2 * math.pi * notes[n] * u) * level * 24000).round(), Endian.little);
    }
    return d.buffer.asUint8List();
  }
}

import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Hands files to Android's share sheet. Nothing leaves the phone unless the
/// user picks a destination there.
class ShareService {
  Future<void> shareFiles(Map<String, Uint8List> files, String mimeType) async {
    final dir = Directory(p.join((await getTemporaryDirectory()).path, 'share'));
    // Earlier exports hold personal data, so do not let them pile up.
    if (await dir.exists()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final out = <XFile>[];
    for (final e in files.entries) {
      final f = File(p.join(dir.path, e.key));
      await f.writeAsBytes(e.value, flush: true);
      out.add(XFile(f.path, mimeType: mimeType));
    }
    await SharePlus.instance.share(ShareParams(files: out));
  }
}

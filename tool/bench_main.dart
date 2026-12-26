// Measures how long frames take, for speed checks only: prints a line to logcat
// for every 60 frames. Build with: flutter build apk --release -t tool/bench_main.dart
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:mana_daily/main.dart' as app;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final build = <int>[], raster = <int>[];
  SchedulerBinding.instance.addTimingsCallback((timings) {
    for (final t in timings) {
      build.add(t.buildDuration.inMicroseconds);
      raster.add(t.rasterDuration.inMicroseconds);
    }
    if (build.length < 60) return;
    String line(List<int> v) {
      v.sort();
      return 'median ${v[v.length ~/ 2]} p90 ${v[v.length * 9 ~/ 10]} worst ${v.last}';
    }

    debugPrint('BENCH frames ${build.length} build ${line(build)} raster ${line(raster)}');
    build.clear();
    raster.clear();
  });
  await app.main();
}

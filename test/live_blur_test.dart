import 'package:flutter_test/flutter_test.dart';
import 'package:mana_daily/core/widgets/live_blur.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const budget = 16667.0;
  void frames(LiveBlur b, int n, int micros) {
    for (var i = 0; i < n; i++) {
      b.add(micros, budget);
    }
  }

  test('a slow start or full, steady frames keep the blur', () {
    final b = LiveBlur();
    frames(b, 90, 60000);
    frames(b, 900, 17000);
    expect(b.value, isTrue);
  });

  test('a phone that keeps missing frames loses it', () {
    final b = LiveBlur();
    frames(b, 90, 8000);
    frames(b, 90, 34000);
    expect(b.value, isFalse);
  });
}

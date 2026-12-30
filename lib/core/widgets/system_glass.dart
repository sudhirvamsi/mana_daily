import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Whether the phone offers glass of its own: vivo phones with OriginOS 7, while
/// blur is on in the phone's settings. Everywhere else Flutter draws the glass.
class SystemGlass extends ValueNotifier<bool> {
  SystemGlass() : super(false);

  static final instance = SystemGlass();

  static const _channel = MethodChannel('maviq/glass');
  bool _failed = false;

  void start() {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method != 'failed') return;
      _failed = true;
      value = false;
    });
    // The user may have changed the setting while the app was in the background.
    AppLifecycleListener(onResume: check);
    check();
  }

  Future<void> check() async {
    try {
      final available = await _channel.invokeMethod<bool>('available') ?? false;
      value = available && !_failed;
    } on Exception {
      value = false;
    }
  }
}

/// The phone's glass, as a backdrop that lets every touch through.
class SystemGlassView extends StatelessWidget {
  const SystemGlassView({super.key});

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: PlatformViewLink(
      viewType: 'maviq/glass',
      surfaceFactory: (_, controller) => AndroidViewSurface(
        controller: controller as AndroidViewController,
        gestureRecognizers: const <Factory<OneSequenceGestureRecognizer>>{},
        hitTestBehavior: PlatformViewHitTestBehavior.transparent,
      ),
      // This kind puts Flutter's own picture into the same Android window, and
      // that is where the system looks for what to blur. The others do not.
      onCreatePlatformView: (params) => PlatformViewsService.initExpensiveAndroidView(id: params.id, viewType: params.viewType, layoutDirection: TextDirection.ltr)
        ..addOnPlatformViewCreatedListener(params.onPlatformViewCreated)
        ..create(),
    ),
  );
}

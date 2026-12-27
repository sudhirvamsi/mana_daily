import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/common.dart';
import '../../shared/providers/settings_provider.dart';
import '../health/health_profile_provider.dart';
import 'walk_screen.dart';
import 'walking_provider.dart';

/// 4:05 or 1:04:05.
String clock(Duration d) {
  String two(int n) => '$n'.padLeft(2, '0');
  final m = d.inMinutes % 60, s = two(d.inSeconds % 60);
  return d.inHours > 0 ? '${d.inHours}:${two(m)}:$s' : '$m:$s';
}

/// Minutes per kilometre, or a dash until there is enough distance to tell.
String pace(Duration d, double km) => km < 0.05 ? '–' : '${clock(Duration(seconds: (d.inSeconds / km).round()))} /km';

/// Whether to use location. Says what for before Android asks: once when a walk
/// starts, or whenever the user wants it with [again].
Future<bool> offerWalkMap(BuildContext context, {bool again = false}) async {
  final p = context.read<WalkingProvider>();
  final settings = context.read<SettingsProvider>();
  if (await p.locationAllowed()) return true;
  if (!again && settings.walkMapAsked || !context.mounted) return false;
  final yes = await confirm(
    context,
    title: context.t('Show your walks on a map?'),
    message: context.t(
      'MAVIQ can record your location from the start to the end of a walk, also when the screen is off or the app is not in front, to show your route. The route stays on this phone. The map comes from OpenStreetMap and place names from your phone\'s address service. Steps are counted either way.',
    ),
    action: context.t('Allow'),
    destructive: false,
  );
  await settings.setWalkMapAsked();
  return yes;
}

/// Start button, or the walk going on now with its time, steps and distance.
class WalkCard extends StatefulWidget {
  const WalkCard({super.key});
  @override
  State<WalkCard> createState() => _WalkCardState();
}

class _WalkCardState extends State<WalkCard> {
  Timer? _tick;
  bool _busy = false;

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _keepTicking(bool on) {
    if (!on) {
      _tick?.cancel();
      _tick = null;
    } else {
      _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
    }
  }

  /// Runs one button at a time. [action] returns a message to show, if any.
  Future<void> _run(Future<String?> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    String? message;
    try {
      message = await action();
    } catch (e, s) {
      debugPrint('Walk failed: $e\n$s');
      message = 'Something went wrong. Please try again.';
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (message != null) showSnack(context, context.t(message));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<WalkingProvider>();
    final h = context.watch<HealthProfileProvider>().profile;
    final text = Theme.of(context).textTheme;
    final walk = p.walk;
    _keepTicking(walk?.running ?? false);

    if (walk == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: FilledButton.icon(
          onPressed: _busy
              ? null
              : () => _run(
                  () async {
                    final locate = await offerWalkMap(context);
                    return switch (await p.startWalk(locate: locate)) {
                      WalkStart.started => null,
                      WalkStart.denied => 'Allow physical activity access to start a walk.',
                      WalkStart.noSensor => 'This phone has no step sensor.',
                    };
                  },
                ),
          icon: const Icon(Icons.play_arrow_rounded),
          label: Text(context.t('Start walk')),
        ),
      );
    }

    final time = walk.elapsed(DateTime.now());
    final km = h.distanceKm(walk.steps);
    return AppCard(
      child: Column(
        children: [
          Text(context.t(walk.running ? 'Walking' : 'Paused'), style: text.titleSmall),
          FittedBox(child: Text(clock(time), style: text.displaySmall?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]))),
          const SizedBox(height: 8),
          InfoRow(context.t('Steps'), '${walk.steps}'),
          InfoRow(context.t('Distance (estimate)'), '${km.toStringAsFixed(2)} km'),
          InfoRow(context.t('Average pace'), pace(time, km)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                          await (walk.running ? p.pauseWalk() : p.resumeWalk());
                          return null;
                        }),
                  icon: Icon(walk.running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                  label: FittedBox(child: Text(context.t(walk.running ? 'Pause' : 'Resume'))),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _busy ? null : () => _run(() async {
                          final done = await p.endWalk();
                          if (done == null) return 'No steps were counted, so this walk was not saved.';
                          if (context.mounted) openWalk(context, done.id!);
                          return null;
                        }),
                  icon: const Icon(Icons.stop_rounded),
                  label: FittedBox(child: Text(context.t('End'))),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

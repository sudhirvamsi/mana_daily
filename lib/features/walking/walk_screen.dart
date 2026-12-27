import 'dart:ui' show ImageFilter;

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/worlds.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/live_blur.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/services/place_source.dart';
import '../health/health_profile_provider.dart';
import 'walk.dart';
import 'walk_card.dart';
import 'walking_provider.dart';

const _startColor = Color(0xFF0F8059), _endColor = Color(0xFFC62828), _routeColor = Color(0xFF1565E8);

void openWalk(BuildContext context, int id) => Navigator.push(
  context,
  RevealRoute<void>(
    world: World.health,
    origin: RevealRoute.originOf(context),
    builder: (_) => WalkScreen(walkId: id),
  ),
);

/// One finished walk: where it started and ended, and its numbers.
class WalkScreen extends StatefulWidget {
  const WalkScreen({super.key, required this.walkId});
  final int walkId;
  @override
  State<WalkScreen> createState() => _WalkScreenState();
}

class _WalkScreenState extends State<WalkScreen> {
  List<List<Spot>> _route = const [];

  /// Assumed until known, so that the offer does not flash up.
  bool _allowed = true;

  Future<void> _checkAllowed() async {
    final ok = await context.read<WalkingProvider>().locationAllowed();
    if (mounted) setState(() => _allowed = ok);
  }

  Future<void> _allow() async {
    final p = context.read<WalkingProvider>();
    if (await offerWalkMap(context, again: true)) await p.requestLocation();
    if (mounted) await _checkAllowed();
  }

  Future<void> _loadRoute() async {
    final p = context.read<WalkingProvider>();
    final w = p.walks.where((w) => w.id == widget.walkId).firstOrNull;
    if (w == null) return;
    try {
      final route = await p.routeOf(w);
      if (mounted) setState(() => _route = route);
    } catch (e) {
      debugPrint('Route not loaded: $e');
    }
  }

  @override
  void initState() {
    super.initState();
    _loadRoute();
    _checkAllowed();
    // Names could not be looked up if there was no internet at the time.
    context.read<WalkingProvider>().nameSpots(widget.walkId);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<WalkingProvider>();
    final h = context.watch<HealthProfileProvider>().profile;
    final w = p.walks.where((w) => w.id == widget.walkId).firstOrNull;
    if (w == null) return const Scaffold();
    final km = h.distanceKm(w.steps);
    final hasMap = w.start != null || w.end != null || _route.isNotEmpty;
    final finding = p.findingEnd == w.startedAt;
    String place(Spot? s, {bool finding = false}) => finding && s == null ? context.t('Finding location…') : s?.name ?? (s == null ? context.t('Not recorded') : '${s.lat.toStringAsFixed(5)}, ${s.lng.toStringAsFixed(5)}');
    return AppPage(
      title: context.t('Your walk'),
      actions: [
        ItemMenu(
          onDelete: () async {
            final navigator = Navigator.of(context);
            if (await confirmDelete(context, context.l10n.dateTime(w.startedAt), () => p.removeWalk(w.id!))) navigator.pop();
          },
        ),
      ],
      body: ListView(
        padding: pagePadding,
        children: staggered([
          if (hasMap)
            WalkMap(
              start: w.start,
              end: w.end,
              route: joinEnds(_route, w.start, w.end),
              stats: [(context.t('Distance'), '${km.toStringAsFixed(2)} km'), (context.t('Time'), clock(w.active)), (context.t('Pace'), pace(w.active, km))],
            )
          else if (!finding)
            NoticeCard(
              context.t('There is no map because location was off or not allowed during this walk.'),
              icon: Icons.location_off_rounded,
              action: _allowed ? null : context.t('Allow for next time'),
              onAction: _allowed ? null : _allow,
            ),
          AppCard(
            child: Column(
              children: [
                _PlaceRow(color: _startColor, label: context.t('Start'), place: place(w.start), time: context.l10n.time(w.startedAt)),
                const SizedBox(height: 16),
                _PlaceRow(color: _endColor, label: context.t('End'), place: place(w.end, finding: finding), time: context.l10n.time(w.endedAt)),
              ],
            ),
          ),
          AppCard(
            child: Column(
              children: [
                InfoRow(context.t('Date'), context.l10n.date(w.startedAt)),
                InfoRow(context.t('Steps'), '${w.steps}'),
                // Otherwise these are on the map.
                if (!hasMap) ...[
                  InfoRow(context.t('Walking time'), clock(w.active)),
                  InfoRow(context.t('Distance (estimate)'), '${km.toStringAsFixed(2)} km'),
                  InfoRow(context.t('Average pace'), pace(w.active, km)),
                ] else
                  Text(context.t('Distance and pace are estimates from your steps.'), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow({required this.color, required this.label, required this.place, required this.time});
  final Color color;
  final String label, place, time;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(Icons.trip_origin_rounded, size: 18, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('$label · $time', style: text.labelLarge),
              Text(place, style: text.bodyLarge),
            ],
          ),
        ),
      ],
    );
  }
}

/// OpenStreetMap with a pin at each end and the way walked between them.
class WalkMap extends StatelessWidget {
  const WalkMap({super.key, this.start, this.end, this.route = const [], this.stats = const []});
  final Spot? start, end;

  /// One line for each unbroken part.
  final List<List<Spot>> route;

  /// Names and values on the glass bar over the map.
  final List<(String, String)> stats;

  /// Softens the busy colours of the map so that the route stands out.
  static const _soft = ColorFilter.matrix([
    0.45, 0.42, 0.05, 0, 22, //
    0.15, 0.72, 0.05, 0, 23,
    0.15, 0.42, 0.35, 0, 30,
    0, 0, 0, 1, 0,
  ]);

  /// Tests use one that does not reach for the network.
  @visibleForTesting
  static TileProvider Function()? tiles;

  @override
  Widget build(BuildContext context) {
    final pins = [
      if (start case final s?) (LatLng(s.lat, s.lng), _startColor, Icons.directions_walk_rounded, context.t('Start')),
      if (end case final s?) (LatLng(s.lat, s.lng), _endColor, Icons.flag_rounded, context.t('End')),
    ];
    final lines = [
      for (final part in route)
        if (part.length > 1) [for (final s in part) LatLng(s.lat, s.lng)],
    ];
    final all = [for (final (at, _, _, _) in pins) at, for (final l in lines) ...l];
    if (all.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(WorldStyle.radius),
        child: SizedBox(
          height: 400,
          child: Stack(
            children: [
              FlutterMap(
                // The view is chosen once, so start over when the end or route arrives.
                key: ValueKey((pins.length, lines.length)),
                options: MapOptions(
                  initialCameraFit: CameraFit.coordinates(coordinates: all, padding: const EdgeInsets.fromLTRB(44, 56, 44, 120), maxZoom: 17),
                  maxZoom: 19,
                  interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
                ),
                children: [
                  ColorFiltered(
                    colorFilter: _soft,
                    child: TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'com.maviq.app', maxNativeZoom: 19, tileProvider: tiles?.call()),
                  ),
                  PolylineLayer(
                    polylines: [
                      // A soft glow under a slim line that turns from the start colour to blue.
                      for (final l in lines) Polyline(points: l, strokeWidth: 18, color: _routeColor.withValues(alpha: 0.16), strokeCap: StrokeCap.round, strokeJoin: StrokeJoin.round),
                      for (final l in lines)
                        Polyline(
                          points: l,
                          strokeWidth: 5,
                          gradientColors: const [Color(0xFF12B886), _routeColor, Color(0xFF12306B)],
                          borderStrokeWidth: 2,
                          borderColor: Colors.white,
                          strokeCap: StrokeCap.round,
                          strokeJoin: StrokeJoin.round,
                        ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      for (final (at, color, icon, label) in pins)
                        Marker(
                          point: at,
                          width: 34,
                          height: 34,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: color,
                              border: Border.all(color: Colors.white, width: 3),
                              boxShadow: const [BoxShadow(blurRadius: 10, offset: Offset(0, 3), color: Color(0x4D12306B))],
                            ),
                            child: Icon(icon, size: 17, color: Colors.white, semanticLabel: label),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (stats.isNotEmpty)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 12,
                  child: IgnorePointer(child: _StatsBar(stats)),
                ),
              Positioned(
                right: 12,
                top: 12,
                child: DecoratedBox(
                  decoration: const ShapeDecoration(shape: StadiumBorder(), color: Color(0xCCFFFFFF)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    child: Text('© OpenStreetMap contributors', textScaler: TextScaler.noScaling, style: Theme.of(context).textTheme.labelSmall),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The main numbers of the walk on frosted glass.
class _StatsBar extends StatelessWidget {
  const _StatsBar(this.stats);
  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final radius = BorderRadius.circular(20);
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        enabled: LiveBlur.instance.value,
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.78),
            borderRadius: radius,
            border: Border.all(color: Colors.white, width: 1.2),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Row(
              children: [
                for (final (name, value) in stats)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Column(
                        children: [
                          FittedBox(child: Text(value, style: text.titleMedium)),
                          const SizedBox(height: 2),
                          FittedBox(child: Text(name, style: text.labelMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

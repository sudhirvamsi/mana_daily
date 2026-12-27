import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/common.dart';
import '../health/health_profile_provider.dart';
import 'walk.dart';
import 'walk_card.dart';
import 'walk_screen.dart';
import 'walking_provider.dart';

/// A finished walk in a list. Opens its map.
class WalkTile extends StatelessWidget {
  const WalkTile(this.walk, {super.key});
  final Walk walk;

  @override
  Widget build(BuildContext context) {
    final km = context.watch<HealthProfileProvider>().profile.distanceKm(walk.steps);
    return AppCard(
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => openWalk(context, walk.id!),
        title: Text('${context.l10n.relative(walk.startedAt)}, ${context.l10n.time(walk.startedAt)}'),
        subtitle: Text('${clock(walk.active)} · ${context.t('{n} steps', {'n': walk.steps})} · ${km.toStringAsFixed(2)} km'),
        trailing: ItemMenu(onDelete: () => confirmDelete(context, context.l10n.dateTime(walk.startedAt), () => context.read<WalkingProvider>().removeWalk(walk.id!))),
      ),
    );
  }
}

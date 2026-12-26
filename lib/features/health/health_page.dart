import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion_widgets.dart';
import '../home/tool_widgets.dart';
import '../home/tools.dart';
import '../walking/walking_provider.dart';
import '../water/water_provider.dart';
import 'health_profile_provider.dart';

class HealthPage extends StatelessWidget {
  const HealthPage({super.key});
  @override
  Widget build(BuildContext context) => HubPage(
    group: ToolGroup.health,
    subtitle: 'Small steps, every day',
    children: [
      const HealthOverview(),
      FlowGrid(minWidth: 150, children: [for (final t in toolsIn(ToolGroup.health)) PebbleTile(tool: t)]),
      const HealthDisclaimer(),
    ],
  );
}

/// Today's steps and water side by side.
class HealthOverview extends StatelessWidget {
  const HealthOverview({super.key});

  @override
  Widget build(BuildContext context) {
    final h = context.watch<HealthProfileProvider>().profile;
    final steps = context.watch<WalkingProvider>().stepsOn(DateTime.now());
    final water = context.watch<WaterProvider>().totalOn(DateTime.now());
    final text = Theme.of(context).textTheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Builder(
              builder: (context) => AppCard(
                onTap: () => openTool(context, toolById('walking')!),
                child: Column(
                  children: [
                    ProgressRing(
                      value: steps / h.stepGoal,
                      size: 104,
                      stroke: 9,
                      child: FittedBox(child: Text('$steps', style: text.titleLarge)),
                    ),
                    const SizedBox(height: 10),
                    Text(context.t('Steps today'), textAlign: TextAlign.center, style: text.labelLarge),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Builder(
              builder: (context) => AppCard(
                onTap: () => openTool(context, toolById('water')!),
                child: Column(
                  children: [
                    WaterVessel(
                      value: water / h.waterGoalMl,
                      size: 104,
                      color: AppColors.water,
                      child: Text('${(water * 100 / h.waterGoalMl).round()}%', style: text.titleLarge),
                    ),
                    const SizedBox(height: 10),
                    Text('$water / ${h.waterGoalMl} ml', textAlign: TextAlign.center, style: text.labelLarge),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

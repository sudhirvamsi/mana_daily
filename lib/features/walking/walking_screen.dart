import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/worlds.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/adaptive.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import '../health/health_profile_provider.dart';
import 'goal_celebration.dart';
import 'walk_card.dart';
import 'walk_report_screen.dart';
import 'walk_tile.dart';
import 'walking_provider.dart';

class WalkingScreen extends StatelessWidget {
  const WalkingScreen({super.key});

  Future<void> _settings(BuildContext context) {
    final hp = context.read<HealthProfileProvider>();
    final h = hp.profile;
    return showFormSheet(
      context,
      title: context.t('Walking settings'),
      fields: (context, f) => [
        NumberField(f, 'goal', label: context.t('Daily step goal'), initial: h.stepGoal, min: 500, max: 100000, allowMin: true, decimals: false),
        NumberField(f, 'height', label: context.t('Height (used to estimate distance)'), initial: h.heightCm, min: 50, max: 272, allowMin: true, required: false, suffix: 'cm'),
        NumberField(f, 'stride', label: context.t('Step length, if you know it'), initial: h.strideCm, min: 20, max: 200, allowMin: true, required: false, suffix: 'cm'),
      ],
      onSave: (f) async {
        await hp.update({'step_goal': f.number('goal')!.round(), 'height_cm': f.number('height'), 'stride_cm': f.number('stride')});
        return null;
      },
    );
  }

  Future<void> _manual(BuildContext context) {
    final p = context.read<WalkingProvider>();
    return showFormSheet(
      context,
      title: context.t('Add steps'),
      fields: (context, f) => [
        NumberField(f, 'steps', label: context.t('Steps'), max: 100000, decimals: false),
        DateField(f, 'date', label: context.t('Date'), initial: dateOnly(DateTime.now()), last: DateTime.now()),
      ],
      onSave: (f) async {
        await p.addManual(f.value('date'), f.number('steps')!.round());
        return null;
      },
    );
  }

  Future<void> _toggleHealthConnect(BuildContext context, bool on) async {
    final p = context.read<WalkingProvider>();
    var ok = false;
    try {
      ok = await p.setHealthConnect(on);
    } catch (e) {
      debugPrint('Health Connect: $e');
    }
    if (!ok && context.mounted) showSnack(context, context.t('Health Connect is not available, or access was not allowed.'));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<WalkingProvider>();
    final hp = context.watch<HealthProfileProvider>();
    final h = hp.profile;
    final now = DateTime.now();
    final text = Theme.of(context).textTheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        AppPage(
          title: context.t('Walking Counter'),
          actions: [IconButton(tooltip: context.t('Walking settings'), icon: const Icon(Icons.tune_rounded), onPressed: () => _settings(context))],
          body: LoadGate(
            providers: [p, hp],
            builder: (context) {
              final steps = p.stepsOn(now);
              final week = [for (var i = 6; i >= 0; i--) addDays(now, -i)];
              // The lists start afresh each month. Earlier months are in the report.
              final month = DateTime(now.year, now.month);
              final walks = p.walks.where((w) => !w.startedAt.isBefore(month)), logs = p.logs.where((l) => !l.date.isBefore(month));
              final weekTotal = week.fold(0, (a, d) => a + p.stepsOn(d));
              return TabletopList(
                headline: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: ProgressRing(
                      value: steps / h.stepGoal,
                      size: 220,
                      stroke: 16,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.directions_walk_rounded, size: 28, color: AppColors.gold),
                          FittedBox(child: Text('$steps', style: text.displaySmall)),
                          Text(context.t('of {n} steps', {'n': h.stepGoal}), style: text.bodyMedium),
                        ],
                      ),
                    ),
                  ),
                ),
                children: staggered([
                  if (p.status != StepStatus.noSensor || p.walk != null) const WalkCard(),
                  if (p.status == StepStatus.needsPermission)
                    NoticeCard(
                      context.t('Allow physical activity access so the phone can count your steps. The count stays on this phone.'),
                      icon: Icons.directions_walk_rounded,
                      action: context.t('Allow'),
                      onAction: p.requestPermission,
                    ),
                  if (p.status == StepStatus.waiting) NoticeCard(context.t('Waiting for the step sensor. Walk about 10 steps with the phone.'), icon: Icons.hourglass_empty_rounded),
                  if (p.status == StepStatus.noSensor) NoticeCard(context.t('This phone has no step sensor. You can add steps yourself or use Health Connect.'), icon: Icons.sensors_off_rounded),
                  AppCard(
                    child: Column(
                      children: [
                        InfoRow(context.t('Distance (estimate)'), '${h.distanceKm(steps).toStringAsFixed(2)} km'),
                        InfoRow(context.t('Remaining to goal'), steps >= h.stepGoal ? context.t('Goal reached!') : '${h.stepGoal - steps}'),
                      ],
                    ),
                  ),
                  if (p.status == StepStatus.counting)
                    NoticeCard(context.t('Your steps are counted automatically all day, even without starting a walk.'), icon: Icons.check_circle_outline_rounded),
                  SectionTitle(context.t('This week')),
                  AppCard(
                    child: Column(
                      children: [
                        BarsChart(
                          bars: [
                            for (final d in week) ChartBar(context.l10n.weekday(d), [p.stepsOn(d).toDouble()]),
                          ],
                          colors: [Theme.of(context).colorScheme.primary],
                          target: h.stepGoal.toDouble(),
                          format: (v) => '${v.round()}',
                        ),
                        const SizedBox(height: 8),
                        InfoRow(context.t('Total steps'), '$weekTotal'),
                        InfoRow(context.t('Daily average'), '${(weekTotal / 7).round()}'),
                        InfoRow(context.t('Distance (estimate)'), '${h.distanceKm(weekTotal).toStringAsFixed(1)} km'),
                        InfoRow(context.t('Days goal reached'), '${week.where((d) => p.stepsOn(d) >= h.stepGoal).length} / 7'),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => Navigator.push(context, RevealRoute<void>(world: World.health, builder: (_) => const WalkReportScreen())),
                    icon: const Icon(Icons.bar_chart_rounded),
                    label: Text(context.t('Day, week and month report')),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(onPressed: () => _manual(context), icon: const Icon(Icons.add_rounded), label: Text(context.t('Add steps'))),
                  const SizedBox(height: 12),
                  AppCard(
                    padding: EdgeInsets.zero,
                    child: SwitchListTile(
                      title: Text(context.t('Use Health Connect')),
                      subtitle: Text(context.t('Read steps from your watch or other fitness apps instead of the phone sensor.')),
                      value: h.useHealthConnect,
                      onChanged: (v) => _toggleHealthConnect(context, v),
                    ),
                  ),
                  if (walks.isNotEmpty) SectionTitle(context.t('Your walks this month')),
                  for (final w in walks) WalkTile(w, key: ValueKey('walk_${w.id}')),
                  SectionTitle(context.t('Walking history this month')),
                  if (logs.isEmpty) NoticeCard(context.t('No steps recorded this month yet.')),
                  for (final l in logs)
                    AppCard(
                      key: ValueKey(l.date),
                      padding: EdgeInsets.zero,
                      margin: const EdgeInsets.only(bottom: 8),
                      child: ListTile(
                        title: Text(context.l10n.relative(l.date)),
                        subtitle: Text('${h.distanceKm(l.steps).toStringAsFixed(2)} km'),
                        trailing: Text('${l.steps}', style: text.titleMedium),
                      ),
                    ),
                  const HealthDisclaimer(),
                ]),
              );
            },
          ),
        ),
        const GoalCelebration(),
      ],
    );
  }
}

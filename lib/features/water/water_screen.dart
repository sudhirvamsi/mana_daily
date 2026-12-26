import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/adaptive.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/providers/settings_provider.dart';
import '../../shared/services/permission_prompts.dart';
import '../../shared/services/reminder_scheduler.dart';
import '../health/health_profile_provider.dart';
import 'water_provider.dart';

class WaterScreen extends StatelessWidget {
  const WaterScreen({super.key});

  Future<void> _settings(BuildContext context) async {
    final p = context.read<HealthProfileProvider>();
    final settings = context.read<SettingsProvider>();
    final scheduler = context.read<ReminderScheduler>();
    final h = p.profile;
    var remind = false;
    final saved = await showFormSheet(
      context,
      title: context.t('Water settings'),
      fields: (context, f) => [
        NumberField(f, 'goal', label: context.t('Daily goal'), initial: h.waterGoalMl, min: 250, max: 10000, allowMin: true, decimals: false, suffix: 'ml'),
        NumberField(f, 'glass', label: context.t('Glass size'), initial: h.glassMl, min: 50, max: 2000, allowMin: true, decimals: false, suffix: 'ml'),
        SwitchField(f, 'remind', label: context.t('Water reminders'), initial: settings.notify(ReminderKind.water)),
        if (f.values['remind'] == true) ...[
          TimeField(f, 'start', label: context.t('From'), initial: h.waterStart),
          TimeField(f, 'end', label: context.t('Until'), initial: h.waterEnd),
          ChoiceField<int>(
            f,
            'every',
            label: context.t('Remind every'),
            options: {60: context.t('1 hour'), 90: context.t('1½ hours'), 120: context.t('2 hours'), 180: context.t('3 hours')},
            initial: h.waterInterval,
          ),
        ],
      ],
      onSave: (f) async {
        remind = f.value('remind');
        final start = f.values['start'] as int? ?? h.waterStart, end = f.values['end'] as int? ?? h.waterEnd;
        if (remind && end <= start) return context.t('The end time must be after the start time.');
        await p.update({
          'water_goal_ml': f.number('goal')!.round(),
          'glass_ml': f.number('glass')!.round(),
          'water_start': start,
          'water_end': end,
          'water_interval': f.values['every'] as int? ?? h.waterInterval,
        });
        await settings.setNotify(ReminderKind.water, remind);
        await scheduler.refresh();
        return null;
      },
    );
    if (saved && remind && context.mounted) await askForReminderPermissions(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<WaterProvider>();
    final hp = context.watch<HealthProfileProvider>();
    final h = hp.profile;
    final now = DateTime.now();
    final text = Theme.of(context).textTheme;
    Future<void> add(int ml) async {
      final before = p.totalOn(now);
      HapticFeedback.lightImpact();
      await p.add(ml);
      if (context.mounted && before < h.waterGoalMl && before + ml >= h.waterGoalMl) showSnack(context, context.t('Daily water goal reached!'));
    }

    return AppPage(
      title: context.t('Water Intake'),
      actions: [IconButton(tooltip: context.t('Water settings'), icon: const Icon(Icons.tune_rounded), onPressed: () => _settings(context))],
      body: LoadGate(
        providers: [p, hp],
        builder: (context) {
          final total = p.totalOn(now);
          final logs = p.logsOn(now);
          return TabletopList(
            headline: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: WaterVessel(
                  value: total / h.waterGoalMl,
                  size: 220,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('$total ml', style: text.headlineMedium),
                      Text(context.t('of {n} ml', {'n': h.waterGoalMl}), style: text.bodyMedium),
                      Text(context.t('{n} glasses', {'n': trimNum(total / h.glassMl, 1)}), style: text.labelLarge),
                    ],
                  ),
                ),
              ),
            ),
            children: staggered([
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(onPressed: () => add(h.glassMl), icon: const Icon(Icons.local_drink_rounded), label: Text(context.t('1 glass ({n} ml)', {'n': h.glassMl}))),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
                      onPressed: () => showFormSheet(
                        context,
                        title: context.t('Add water'),
                        fields: (context, f) => [NumberField(f, 'ml', label: context.t('Amount'), max: 5000, decimals: false, suffix: 'ml')],
                        onSave: (f) async {
                          await add(f.number('ml')!.round());
                          return null;
                        },
                      ),
                      child: Text(context.t('Other')),
                    ),
                  ),
                ],
              ),
              SectionTitle(context.t('Last 7 days')),
              AppCard(
                child: BarsChart(
                  bars: [
                    for (var i = 6; i >= 0; i--) ChartBar(context.l10n.weekday(addDays(now, -i)), [p.totalOn(addDays(now, -i)).toDouble()]),
                  ],
                  colors: const [AppColors.water],
                  target: h.waterGoalMl.toDouble(),
                  format: (v) => '${v.round()} ml',
                ),
              ),
              SectionTitle(context.t("Today's entries")),
              if (logs.isEmpty) NoticeCard(context.t('Nothing added yet today.'), icon: Icons.water_drop_outlined),
              for (final l in logs)
                AppCard(
                  padding: EdgeInsets.zero,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.water_drop_rounded, color: AppColors.water),
                    title: Text('${l.ml} ml'),
                    subtitle: Text(context.l10n.time(l.at)),
                    trailing: IconButton(tooltip: context.t('Delete'), icon: const Icon(Icons.delete_outline_rounded), onPressed: () => confirmDelete(context, '${l.ml} ml', () => p.remove(l.id!))),
                  ),
                ),
            ]),
          );
        },
      ),
    );
  }
}

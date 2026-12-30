import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/adaptive.dart';
import '../../core/widgets/celebration.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/providers/settings_provider.dart';
import '../../shared/services/permission_prompts.dart';
import '../../shared/services/reminder_scheduler.dart';
import '../health/health_profile.dart';
import '../health/health_profile_provider.dart';
import 'water_provider.dart';
import 'water_reminder.dart';

/// Says how much each reminder will ask for, while the settings are changed.
class _PlanPreview extends StatelessWidget {
  const _PlanPreview(this.form);
  final FormCtrl form;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: form.controller('goal'),
    builder: (context, _) {
      final goal = form.number('goal')?.round() ?? 0;
      final plan = planWater(goalMl: goal, start: form.value('start'), end: form.value('end'), every: form.value('every'));
      if (goal < 250 || plan.length < 2) return const SizedBox.shrink();
      return NoticeCard(context.t('{n} reminders a day, about {ml} ml each', {'n': plan.length, 'ml': plan.first.ml}), icon: Icons.local_drink_rounded);
    },
  );
}

/// Celebrates when the day's total reaches the goal while the page is open.
class _GoalWatch extends StatefulWidget {
  const _GoalWatch({required this.reached, required this.goalMl});
  final bool reached;
  final int goalMl;
  @override
  State<_GoalWatch> createState() => _GoalWatchState();
}

class _GoalWatchState extends State<_GoalWatch> {
  bool _due = false;

  /// The next reminder may be another one after some time away.
  late final _life = AppLifecycleListener(onResume: () => context.read<WaterProvider>().load());

  @override
  void initState() {
    super.initState();
    _life;
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(_GoalWatch old) {
    super.didUpdateWidget(old);
    if (widget.reached != old.reached) _due = widget.reached;
  }

  @override
  Widget build(BuildContext context) => Celebration(due: _due, message: context.t('{n} ml today. Well done!', {'n': widget.goalMl}), onPlay: () => setState(() => _due = false));
}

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
        SwitchField(f, 'remind', label: context.t('Water reminders'), initial: settings.notify(ReminderKind.water)),
        // With reminders, the amount follows from the goal and their number.
        if (!f.init<bool>('remind', settings.notify(ReminderKind.water)))
          NumberField(f, 'glass', label: context.t('Glass size'), initial: h.glassMl, min: 50, max: 2000, allowMin: true, decimals: false, suffix: 'ml'),
        if (f.value<bool>('remind')) ...[
          TimeField(f, 'start', label: context.t('From'), initial: h.waterStart),
          TimeField(f, 'end', label: context.t('Until'), initial: h.waterEnd),
          ChoiceField<int>(
            f,
            'every',
            label: context.t('Remind every'),
            options: {60: context.t('1 hour'), 90: context.t('1½ hours'), 120: context.t('2 hours'), 180: context.t('3 hours')},
            initial: h.waterInterval,
          ),
          _PlanPreview(f),
        ],
      ],
      onSave: (f) async {
        remind = f.value('remind');
        final start = f.values['start'] as int? ?? h.waterStart, end = f.values['end'] as int? ?? h.waterEnd;
        if (remind && end <= start) return context.t('The end time must be after the start time.');
        await p.update({
          'water_goal_ml': f.number('goal')!.round(),
          'glass_ml': f.number('glass')?.round() ?? h.glassMl,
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

  static String _nextText(BuildContext context, WaterReminder w) {
    final args = {'n': w.ml, 'time': context.l10n.time(w.at)};
    if (w.movedFrom != null) {
      return context.t('I did not see your {old} water, so I moved it to {time}. Please drink {n} ml.', {...args, 'old': context.l10n.time(w.movedFrom!)});
    }
    return context.t(w.behind ? 'Some water was missed, so I shared it over the rest of the day. Next: {n} ml at {time}.' : 'Next: {n} ml at {time}.', args);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<WaterProvider>();
    final hp = context.watch<HealthProfileProvider>();
    final h = hp.profile;
    final reminders = context.watch<SettingsProvider>().notify(ReminderKind.water);
    final serving = h.servingMl(reminders: reminders);
    final now = DateTime.now();
    final reached = p.totalOn(now) >= h.waterGoalMl;
    final next = reminders ? waterReminders(h, now, logs: p.logsOn(now), days: 1).firstOrNull : null;
    final glass = next?.ml ?? serving;
    final text = Theme.of(context).textTheme;
    Future<void> add(int ml) async {
      HapticFeedback.lightImpact();
      final done = p.totalOn(now) >= h.waterGoalMl;
      await p.add(ml);
      if (done && context.mounted) {
        showSnack(context, context.t('Your goal for today is already complete: {n} of {goal} ml. Drink more only if you are thirsty.', {'n': p.totalOn(now), 'goal': h.waterGoalMl}));
      }
    }

    return Stack(
      fit: StackFit.expand,
      children: [
        AppPage(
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
                          Text(context.t('{n} glasses', {'n': trimNum(total / serving, 1)}), style: text.labelLarge),
                          if (reached)
                            Padding(
                              padding: const EdgeInsets.only(top: 6),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.check_circle_rounded, size: 20),
                                  const SizedBox(width: 6),
                                  Text(context.t('Goal reached!'), style: text.titleSmall),
                                ],
                              ),
                            ),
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
                        child: FilledButton.icon(onPressed: () => add(glass), icon: const Icon(Icons.local_drink_rounded), label: Text(context.t('1 glass ({n} ml)', {'n': glass}))),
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
                  const SizedBox(height: 12),
                  if (reminders) const RingCheck(),
                  if (reached)
                    NoticeCard(context.t(reminders ? 'Your goal for today is complete. No more water reminders until tomorrow.' : 'Your goal for today is complete.'), icon: Icons.celebration_rounded)
                  else if (next != null)
                    NoticeCard(_nextText(context, next), icon: Icons.notifications_active_outlined),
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
                        trailing: IconButton(
                          tooltip: context.t('Delete'),
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => confirmDelete(context, '${l.ml} ml', () => p.remove(l.id!)),
                        ),
                      ),
                    ),
                ]),
              );
            },
          ),
        ),
        if (p.loaded && hp.loaded) _GoalWatch(reached: reached, goalMl: h.waterGoalMl),
      ],
    );
  }
}

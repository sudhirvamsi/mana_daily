import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/motion_widgets.dart';
import '../health/health_profile_provider.dart';
import 'walk_card.dart';
import 'walk_report.dart';
import 'walk_tile.dart';
import 'walking_provider.dart';

class WalkReportScreen extends StatefulWidget {
  const WalkReportScreen({super.key});
  @override
  State<WalkReportScreen> createState() => _WalkReportScreenState();
}

class _WalkReportScreenState extends State<WalkReportScreen> {
  ReportSpan _span = ReportSpan.week;

  /// Any day inside the period shown.
  DateTime _day = dateOnly(DateTime.now());

  String _title(BuildContext context, DateTime start) => switch (_span) {
    ReportSpan.day => context.l10n.relative(start),
    ReportSpan.week => '${context.l10n.dayMonth(start)} – ${context.l10n.date(addDays(start, 6))}',
    ReportSpan.month => context.l10n.month(start),
  };

  @override
  Widget build(BuildContext context) {
    final p = context.watch<WalkingProvider>();
    final hp = context.watch<HealthProfileProvider>();
    final h = hp.profile;
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final start = WalkReport.startOf(_span, _day);
    final next = WalkReport.move(_span, start, 1);
    WalkReport report(DateTime day) => WalkReport(_span, day, now: now, goal: h.stepGoal, stepsOn: p.stepsOn, firstDay: p.logs.lastOrNull?.date, walks: p.walks);
    final r = report(start);
    final change = r.changeFrom(report(WalkReport.move(_span, start, -1)));
    final (previousTip, nextTip, before) = switch (_span) {
      ReportSpan.day => ('Previous day', 'Next day', 'Compared with the day before'),
      ReportSpan.week => ('Previous week', 'Next week', 'Daily average, compared with the week before'),
      ReportSpan.month => ('Previous month', 'Next month', 'Daily average, compared with the month before'),
    };
    return AppPage(
      title: context.t('Walking report'),
      body: LoadGate(
        providers: [p, hp],
        builder: (context) => ListView(
          padding: pagePadding,
          children: [
            Center(
              child: FilterChips<ReportSpan>(
                options: {ReportSpan.day: context.t('Day'), ReportSpan.week: context.t('Week'), ReportSpan.month: context.t('Month')},
                value: _span,
                // Goes to the current day, week or month.
                onChanged: (s) => setState(() {
                  _span = s;
                  _day = dateOnly(now);
                }),
              ),
            ),
            Row(
              children: [
                IconButton(tooltip: context.t(previousTip), icon: const Icon(Icons.chevron_left_rounded), onPressed: () => setState(() => _day = WalkReport.move(_span, start, -1))),
                Expanded(child: Text(_title(context, start), textAlign: TextAlign.center, style: text.titleMedium)),
                IconButton(tooltip: context.t(nextTip), icon: const Icon(Icons.chevron_right_rounded), onPressed: next.isAfter(now) ? null : () => setState(() => _day = next)),
              ],
            ),
            const SizedBox(height: 8),
            if (r.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: EmptyState(icon: Icons.directions_walk_rounded, title: context.t('No steps here'), message: context.t('Nothing was counted in this period.')),
              )
            else
              KeyedSubtree(
                key: ValueKey((_span, start)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: staggered([
                    if (_span == ReportSpan.day)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: ProgressRing(
                            value: r.total / h.stepGoal,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FittedBox(child: Text('${r.total}', style: text.displaySmall)),
                                FittedBox(child: Text(context.t('of {n} steps', {'n': h.stepGoal}), style: text.bodyMedium)),
                              ],
                            ),
                          ),
                        ),
                      )
                    else
                      AppCard(
                        child: BarsChart(
                          bars: [
                            for (final (i, d) in r.days.indexed)
                              ChartBar(_span == ReportSpan.week ? context.l10n.weekday(d) : (d.day % 7 == 1 ? '${d.day}' : ''), [r.steps[i].toDouble()], name: context.l10n.dayMonth(d)),
                          ],
                          colors: [Theme.of(context).colorScheme.primary],
                          target: h.stepGoal.toDouble(),
                          format: (v) => '${v.round()}',
                        ),
                      ),
                    AppCard(
                      child: Column(
                        children: [
                          InfoRow(context.t('Total steps'), '${r.total}', strong: true),
                          InfoRow(context.t('Distance (estimate)'), '${h.distanceKm(r.total).toStringAsFixed(2)} km'),
                          if (_span == ReportSpan.day)
                            InfoRow(context.t('Goal'), '${(r.total * 100 / h.stepGoal).floor()}%')
                          else ...[
                            InfoRow(context.t('Daily average'), '${r.average}'),
                            InfoRow(context.t('Best day'), '${context.l10n.dayMonth(r.days[r.best])} · ${r.steps[r.best]}'),
                            InfoRow(context.t('Days goal reached'), '${r.goalDays} / ${r.days.length}'),
                          ],
                          if (change != null) InfoRow(context.t(before), '${change > 0 ? '+' : ''}$change%', color: change > 0 ? AppColors.income : null),
                        ],
                      ),
                    ),
                    if (r.walks.isNotEmpty) ...[
                      SectionTitle(context.t('Your walks')),
                      AppCard(
                        child: Column(
                          children: [
                            InfoRow(context.t('Walks'), '${r.walks.length}'),
                            InfoRow(context.t('Walking time'), clock(r.walkingTime)),
                          ],
                        ),
                      ),
                      for (final w in r.walks) WalkTile(w, key: ValueKey('walk_${w.id}')),
                    ],
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

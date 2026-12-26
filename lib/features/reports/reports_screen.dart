import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/charts.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/month_picker.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/providers/settings_provider.dart';
import '../../shared/services/share_service.dart';
import '../expenses/transaction_provider.dart';
import 'report_pdf.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _busy = false;

  Future<void> _share() async {
    setState(() => _busy = true);
    final p = context.read<TransactionProvider>();
    final share = context.read<ShareService>();
    try {
      final bytes = await buildReportPdf(month: _month, summary: p.summary(_month), transactions: p.inMonth(_month), currency: context.read<SettingsProvider>().currency, l10n: context.l10n);
      await share.shareFiles({'mana_daily_report_${monthKey(_month)}.pdf': bytes}, 'application/pdf');
    } catch (e, s) {
      debugPrint('Report failed: $e\n$s');
      if (mounted) showSnack(context, context.t('Something went wrong. Please try again.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TransactionProvider>();
    final cur = context.watch<SettingsProvider>().currency;
    final s = p.summary(_month);
    final text = Theme.of(context).textTheme;
    final months = [for (var i = 5; i >= 0; i--) DateTime(_month.year, _month.month - i)];
    final empty = p.inMonth(_month).isEmpty;
    return AppPage(
      title: context.t('Monthly Reports'),
      actions: [
        if (_busy)
          const Padding(
            padding: EdgeInsets.all(14),
            child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
          )
        else
          IconButton(tooltip: context.t('Share PDF'), icon: const Icon(Icons.picture_as_pdf_rounded), onPressed: empty ? null : _share),
      ],
      body: LoadGate(
        providers: [p],
        builder: (context) => ListView(
          padding: pagePadding,
          children: [
            MonthPicker(month: _month, onChanged: (m) => setState(() => _month = m)),
            const SizedBox(height: 8),
            if (empty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: EmptyState(icon: Icons.insert_chart_outlined_rounded, title: context.t('Nothing to report this month'), message: context.t('Record income and expenses to see your report.')),
              )
            else
              KeyedSubtree(
                key: ValueKey(_month),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: staggered([
                    AppCard(
                      child: Column(
                        children: [
                          InfoRow(context.t('Total income'), cur.minor(s.income)),
                          InfoRow(context.t('Total expenses'), cur.minor(s.expense)),
                          InfoRow(context.t('Savings'), cur.minor(s.balance), strong: true, color: s.balance < 0 ? Theme.of(context).colorScheme.error : null),
                          if (s.income > 0) InfoRow(context.t('Saved from income'), '${(s.balance * 100 / s.income).round()}%'),
                        ],
                      ),
                    ),
                    if (s.byCategory.isNotEmpty) ...[
                      SectionTitle(context.t('Spending by category')),
                      AppCard(
                        child: Column(
                          children: [
                            DonutChart(
                              values: [for (final v in s.byCategory.values) v.toDouble()],
                              colors: AppColors.series,
                              center: FittedBox(child: Text(cur.minor(s.expense, compact: true), style: text.titleLarge)),
                            ),
                            const SizedBox(height: 16),
                            for (final (i, e) in s.byCategory.entries.indexed)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 12,
                                      height: 12,
                                      decoration: BoxDecoration(color: AppColors.series[i % AppColors.series.length], borderRadius: BorderRadius.circular(4)),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(child: Text(context.t(e.key), style: text.bodyMedium)),
                                    Text('${cur.minor(e.value)} · ${(e.value * 100 / s.expense).round()}%', style: text.titleSmall),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                    SectionTitle(context.t('Last 6 months')),
                    AppCard(
                      child: Column(
                        children: [
                          BarsChart(
                            bars: [
                              for (final m in months) ChartBar(DateFormat.MMM('en').format(m), [p.summary(m).income / 100, p.summary(m).expense / 100]),
                            ],
                            colors: const [AppColors.income, AppColors.expense],
                            format: cur.format,
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (final (c, l) in [(AppColors.income, 'Income'), (AppColors.expense, 'Expense')]) ...[
                                Icon(Icons.circle, size: 10, color: c),
                                const SizedBox(width: 6),
                                Text(context.t(l), style: text.labelMedium),
                                const SizedBox(width: 18),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    FilledButton.icon(onPressed: _busy ? null : _share, icon: const Icon(Icons.ios_share_rounded), label: Text(context.t('Share PDF'))),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

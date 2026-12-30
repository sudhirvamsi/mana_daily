import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/month_picker.dart';
import '../detection/detection_provider.dart';
import '../detection/payment_sources.dart';
import '../expenses/transaction_provider.dart';
import 'tracked_payment.dart';
import 'tracker_screen.dart';

enum _Period {
  month('Month'),
  today('Today'),
  week('Last 7 days'),
  range('Choose dates'),
  all('All time');

  const _Period(this.label);
  final String label;
}

/// All tracked payments, or one kind of them, with search and filters.
class PaymentListScreen extends StatefulWidget {
  const PaymentListScreen({super.key, this.kind, required this.month});
  final PaymentKind? kind;
  final DateTime month;
  @override
  State<PaymentListScreen> createState() => _PaymentListScreenState();
}

class _PaymentListScreenState extends State<PaymentListScreen> {
  late PaymentKind? _kind = widget.kind;
  late DateTime _month = widget.month;
  _Period _period = _Period.month;
  DateTimeRange? _range;
  String? _source;
  String _query = '';

  bool _inPeriod(DateTime at) {
    final now = DateTime.now();
    return switch (_period) {
      _Period.month => at.year == _month.year && at.month == _month.month,
      _Period.today => sameDay(at, now),
      _Period.week => daysBetween(at, now) < 7,
      _Period.range => _range != null && !dateOnly(at).isBefore(_range!.start) && !dateOnly(at).isAfter(_range!.end),
      _Period.all => true,
    };
  }

  Future<void> _choosePeriod(_Period p) async {
    if (p == _Period.range) {
      final now = DateTime.now();
      final r = await showDateRangePicker(context: context, firstDate: DateTime(2000), lastDate: DateTime(now.year, now.month, now.day), initialDateRange: _range);
      if (r == null || !mounted) return;
      _range = r;
    }
    setState(() => _period = p);
  }

  @override
  Widget build(BuildContext context) {
    final all = watchPayments(context);
    final sources = {for (final p in all) p.source};
    final source = sources.contains(_source) ? _source : null;
    final list = [
      for (final p in all)
        if ((_kind == null || p.kind == _kind) && (source == null || p.source == source) && _inPeriod(p.at) && p.matches(_query)) p,
    ];
    final days = <DateTime, List<TrackedPayment>>{};
    for (final p in list) {
      days.putIfAbsent(dateOnly(p.at), () => []).add(p);
    }
    final byDay = days.entries.toList();
    return AppPage(
      title: context.t(switch (widget.kind) {
        null => 'All payments',
        PaymentKind.income => 'Income history',
        PaymentKind.expense => 'Expense history',
        PaymentKind.refund => 'Refund history',
        PaymentKind.failed => 'Failed payments',
        PaymentKind.pending => 'Pending review',
      }),
      body: LoadGate(
        providers: [context.watch<DetectionProvider>(), context.watch<TransactionProvider>()],
        builder: (context) => CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              sliver: SliverList.list(
                children: [
                  SearchField(hint: context.t('Search name, amount or reference'), onChanged: (v) => setState(() => _query = v)),
                  FilterChips<_Period>(
                    options: {
                      for (final p in _Period.values) p: p == _Period.range && _range != null ? '${context.l10n.dayMonth(_range!.start)} – ${context.l10n.dayMonth(_range!.end)}' : context.t(p.label),
                    },
                    value: _period,
                    onChanged: _choosePeriod,
                  ),
                  if (_period == _Period.month) MonthPicker(month: _month, onChanged: (m) => setState(() => _month = m)),
                  if (widget.kind == null)
                    FilterChips<PaymentKind?>(options: {null: context.t('All'), for (final k in PaymentKind.values) k: context.t(k.label)}, value: _kind, onChanged: (v) => setState(() => _kind = v)),
                  if (sources.length > 1)
                    FilterChips<String?>(
                      options: {null: context.t('All apps'), for (final s in sources) s: context.t(sourceName(s))},
                      value: source,
                      onChanged: (v) => setState(() => _source = v),
                    ),
                ],
              ),
            ),
            if (list.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: context.t('No payments here'),
                  message: context.t(all.isEmpty ? 'Payments appear here when their notifications arrive.' : 'Try another date, app or search.'),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                sliver: SliverList.builder(
                  itemCount: byDay.length,
                  itemBuilder: (context, i) => Column(
                    key: ValueKey(byDay[i].key),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SectionTitle(context.l10n.relative(byDay[i].key)),
                      AppCard(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(children: [for (final p in byDay[i].value) PaymentTile(p)]),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

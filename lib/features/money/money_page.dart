import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/utils/dates.dart';
import '../../core/widgets/common.dart';
import '../../shared/providers/settings_provider.dart';
import '../accounts/accounts_screen.dart';
import '../accounts/bank_card.dart';
import '../detection/detection_screen.dart';
import '../expenses/expenses_screen.dart';
import '../expenses/money_transaction.dart';
import '../expenses/transaction_provider.dart';
import '../home/tool_widgets.dart';
import '../home/tools.dart';
import '../payments/due_payment.dart';
import '../payments/payment_provider.dart';
import '../payments/payments_screen.dart';

/// The money dashboard, with every money tool below it.
class MoneyPage extends StatelessWidget {
  const MoneyPage({super.key});

  @override
  Widget build(BuildContext context) {
    void open(BuildContext c, String id) => openTool(c, toolById(id)!);
    return HubPage(
      group: ToolGroup.money,
      subtitle: 'Know where your money goes',
      children: [
        const _BankHero(),
        const MessageAccessCard(),
        ReviewBanner(onOpen: (c) => open(c, 'messages')),
        BankCardStrip(onOpen: (c) => open(c, 'accounts')),
        const _UpcomingEmis(),
        const _Recent(),
        const _Spending(),
        SectionTitle(context.t('Money tools')),
        FlowGrid(minWidth: 300, maxColumns: 2, children: [for (final t in toolsIn(ToolGroup.money)) VaultRow(tool: t)]),
      ],
    );
  }
}

class _BankHero extends StatelessWidget {
  const _BankHero();

  @override
  Widget build(BuildContext context) {
    final cur = context.watch<SettingsProvider>().currency;
    // Cash never passes through a bank, so it is not a credit or a debit.
    final month = MonthSummary(context.watch<TransactionProvider>().inMonth(DateTime.now()).where((t) => t.method != 'Cash'));
    return Builder(
      builder: (context) => HeroCard(
        onTap: () => openTool(context, toolById('accounts')!),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const TotalBalance(),
            const SizedBox(height: 16),
            Row(
              children: [
                HeroFigure(Icons.south_west_rounded, context.t('Credits this month'), cur.minor(month.income)),
                const SizedBox(width: 12),
                HeroFigure(Icons.north_east_rounded, context.t('Debits this month'), cur.minor(month.expense)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _UpcomingEmis extends StatelessWidget {
  const _UpcomingEmis();

  @override
  Widget build(BuildContext context) {
    final cur = context.watch<SettingsProvider>().currency;
    final today = dateOnly(DateTime.now());
    final emis = context.watch<PaymentProvider>().pending.where((p) => p.category == 'Loan / EMI').take(3).toList();
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        SectionTitle(
          context.t('Upcoming EMIs'),
          action: context.t('Add EMI'),
          onAction: () => showPaymentForm(
            context,
            draft: DuePayment(title: '', category: 'Loan / EMI', amount: 0, dueDate: today, repeat: PaymentRepeat.monthly, createdAt: DateTime.now()),
          ),
        ),
        if (emis.isEmpty)
          NoticeCard(context.t('No EMIs coming up.'), icon: Icons.event_available_rounded)
        else
          Builder(
            builder: (context) => AppCard(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
              onTap: () => openTool(context, toolById('payments')!),
              child: Column(
                children: [
                  for (final e in emis)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall),
                                Text('${cur.minor(e.amount)} · ${context.l10n.date(e.dueDate)}', style: text.bodySmall),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Align(
                              alignment: Alignment.centerRight,
                              heightFactor: 1,
                              child: StatePill(state: e.state(today), label: dueText(context, e.dueDate, today)),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _Recent extends StatelessWidget {
  const _Recent();

  @override
  Widget build(BuildContext context) {
    final list = context.watch<TransactionProvider>().items.take(5).toList();
    if (list.isEmpty) return const SizedBox();
    return Column(
      children: [
        SectionTitle(context.t('Recent transactions'), action: context.t('See all'), onAction: () => openTool(context, toolById('expenses')!, reveal: false)),
        AppCard(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [for (final t in list) TransactionTile(tx: t, showDate: true)]),
        ),
      ],
    );
  }
}

/// This month's largest spending categories.
class _Spending extends StatelessWidget {
  const _Spending();

  @override
  Widget build(BuildContext context) {
    final cur = context.watch<SettingsProvider>().currency;
    final m = context.watch<TransactionProvider>().summary(DateTime.now());
    if (m.expense == 0) return const SizedBox();
    final text = Theme.of(context).textTheme, scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        SectionTitle(context.t('Spending this month'), action: context.t('Report'), onAction: () => openTool(context, toolById('reports')!, reveal: false)),
        AppCard(
          child: Column(
            children: [
              InfoRow(context.t('Total spent'), cur.minor(m.expense), strong: true),
              for (final e in m.byCategory.entries.take(5)) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: Text(context.t(e.key), style: text.bodyMedium)),
                    Text('${cur.minor(e.value)} · ${(e.value * 100 / m.expense).round()}%', style: text.bodyMedium),
                  ],
                ),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: e.value / m.expense, minHeight: 7, backgroundColor: scheme.primary.withValues(alpha: 0.10)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

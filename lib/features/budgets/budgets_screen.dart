import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/database/crud_repository.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/dates.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/month_picker.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/providers/settings_provider.dart';
import '../../shared/services/permission_prompts.dart';
import '../expenses/money_transaction.dart';
import '../expenses/transaction_provider.dart';
import 'budget.dart';
import 'budget_provider.dart';

class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});
  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  Future<void> _edit([Budget? b]) async {
    final p = context.read<BudgetProvider>();
    final saved = await showFormSheet(
      context,
      title: context.t(b == null ? 'Set budget' : 'Edit budget'),
      fields: (context, f) => [
        if (b == null)
          ChoiceField<String>(
            f,
            'category',
            label: context.t('Budget for'),
            options: {'': context.t('Whole month'), for (final c in MoneyTransaction.expenseCategories.keys) c: context.t(c)},
            initial: p.inMonth(_month).any((b) => b.isTotal) ? 'Food' : '',
          ),
        NumberField(f, 'amount', label: context.t('Budget amount'), initial: b == null ? null : b.amount / 100, prefix: context.read<SettingsProvider>().currency.symbol),
      ],
      onSave: (f) async {
        final duplicate = context.t('A budget for this already exists this month.');
        final amount = toMinor(f.number('amount')!);
        if (amount < 1) return context.t('Enter a valid number');
        try {
          await p.save(Budget(id: b?.id, month: b?.month ?? monthKey(_month), category: b?.category ?? f.value('category'), amount: amount, alertLevel: b?.alertLevel ?? 0));
        } on DuplicateRecordException {
          return duplicate;
        }
        return null;
      },
    );
    if (saved && mounted) await askForReminderPermissions(context);
  }

  Future<void> _copyPrevious() async {
    final p = context.read<BudgetProvider>();
    for (final b in p.inMonth(DateTime(_month.year, _month.month - 1))) {
      await p.save(Budget(month: monthKey(_month), category: b.category, amount: b.amount));
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<BudgetProvider>();
    final tx = context.watch<TransactionProvider>();
    final budgets = p.inMonth(_month)..sort((a, b) => a.isTotal == b.isTotal ? a.category.compareTo(b.category) : (a.isTotal ? -1 : 1));
    final hasPrevious = p.inMonth(DateTime(_month.year, _month.month - 1)).isNotEmpty;
    return AppPage(
      title: context.t('Monthly Budget'),
      onAdd: _edit,
      addLabel: context.t('Set budget'),
      body: LoadGate(
        providers: [p, tx],
        builder: (context) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: MonthPicker(month: _month, onChanged: (m) => setState(() => _month = m)),
            ),
            Expanded(
              child: budgets.isEmpty
                  ? EmptyState(
                      icon: Icons.pie_chart_outline_rounded,
                      title: context.t('No budget for this month'),
                      message: context.t('Set a limit and get an alert at 80% and 100%.'),
                      actionLabel: hasPrevious ? context.t("Copy last month's budgets") : null,
                      onAction: _copyPrevious,
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      children: staggered([for (final b in budgets) _BudgetCard(key: ValueKey(b.id), budget: b, spent: p.spent(b), onEdit: () => _edit(b))]),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetCard extends StatelessWidget {
  const _BudgetCard({super.key, required this.budget, required this.spent, required this.onEdit});
  final Budget budget;
  final int spent;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final cur = context.watch<SettingsProvider>().currency;
    final text = Theme.of(context).textTheme;
    final level = budgetLevel(spent, budget.amount);
    final color = level == 100 ? AppColors.expense : (level == 80 ? AppColors.gold : AppColors.income);
    final left = budget.amount - spent;
    final name = context.t(budget.isTotal ? 'Whole month' : budget.category);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 10, 4, 16),
      onTap: onEdit,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconBadge(budget.isTotal ? Icons.calendar_month_rounded : MoneyTransaction.iconOf(budget.category), color: color, size: 40),
              const SizedBox(width: 12),
              Expanded(child: Text(name, style: text.titleMedium)),
              Text('${(spent * 100 / budget.amount).round()}%', style: text.titleMedium),
              ItemMenu(onEdit: onEdit, onDelete: () => confirmDelete(context, name, () => context.read<BudgetProvider>().remove(budget.id!))),
            ],
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProgressBar(spent / budget.amount, color: color),
                const SizedBox(height: 8),
                Text(context.t('{spent} of {total} spent', {'spent': cur.minor(spent), 'total': cur.minor(budget.amount)}), style: text.bodyMedium),
                Text(left >= 0 ? context.t('{amount} left', {'amount': cur.minor(left)}) : context.t('{amount} over budget', {'amount': cur.minor(-left)}), style: text.labelLarge),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

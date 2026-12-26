import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/motion.dart';
import '../../core/theme/worlds.dart';
import '../../core/utils/money.dart';
import '../../core/widgets/app_icon.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/providers/settings_provider.dart';
import '../expenses/expenses_screen.dart';
import '../expenses/transaction_provider.dart';
import 'bank_account.dart';
import 'bank_account_provider.dart';

Future<bool> showAccountForm(BuildContext context, [BankAccount? a]) {
  final p = context.read<BankAccountProvider>();
  return showFormSheet(
    context,
    title: context.t(a == null ? 'Add bank account' : 'Edit bank account'),
    fields: (context, f) => [
      AppTextField(f, 'bank', label: context.t('Bank name'), initial: a?.bank ?? '', required: true, maxLength: 40),
      AppTextField(f, 'digits', label: context.t('Last 4 digits of the account'), initial: a?.lastDigits ?? '', maxLength: 4),
      NumberField(
        f,
        'balance',
        label: context.t('Balance now (optional)'),
        initial: a?.balance == null ? null : a!.balance! / 100,
        min: -999999999,
        allowMin: true,
        required: false,
        prefix: context.read<SettingsProvider>().currency.symbol,
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
        child: Text(context.t('The last 4 digits connect bank messages to this account. Never enter the full number.'), style: Theme.of(context).textTheme.bodySmall),
      ),
    ],
    onSave: (f) async {
      final digits = f.text('digits');
      if (!RegExp(r'^([0-9]{3,4})?$').hasMatch(digits)) return context.t('Enter only the last 4 digits of the account number.');
      final typed = f.number('balance');
      final balance = typed == null ? null : toMinor(typed);
      // An untouched balance keeps its own time and source.
      final same = a != null && balance == a.balance;
      await p.save(
        BankAccount(
          id: a?.id,
          bank: f.text('bank'),
          lastDigits: digits,
          balance: balance,
          balanceAt: same ? a.balanceAt : (balance == null ? null : DateTime.now()),
          fromBank: same && a.fromBank,
          createdAt: a?.createdAt ?? DateTime.now(),
        ),
      );
      return null;
    },
  );
}

/// "26 Dec, 2:53 PM · from bank message", and what the balance does not include.
String balanceNote(BuildContext context, BankAccount a) {
  final at = a.balanceAt;
  if (a.balance == null || at == null) return context.t('Balance not known yet');
  context.watch<TransactionProvider>(); // For the count of newer entries.
  final since = context.watch<BankAccountProvider>().since(a);
  return [
    '${context.l10n.dayMonth(at)}, ${context.l10n.time(at)}',
    context.t(a.fromBank ? 'from bank message' : 'entered by you'),
    if (since > 0) context.t(since == 1 ? '1 transaction after this' : '{n} transactions after this', {'n': since}),
  ].join(' · ');
}

void openAccount(BuildContext context, BankAccount a) => Navigator.push(
  context,
  RevealRoute<void>(
    world: World.money,
    origin: RevealRoute.originOf(context),
    builder: (_) => AccountScreen(accountId: a.id!),
  ),
);

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<BankAccountProvider>();
    return AppPage(
      title: context.t('Bank Accounts'),
      onAdd: () => showAccountForm(context),
      addLabel: context.t('Add bank'),
      body: LoadGate(
        providers: [p],
        builder: (context) => p.items.isEmpty
            ? EmptyState(icon: Icons.account_balance_outlined, title: context.t('No bank accounts yet'), message: context.t('Add each bank here. Every bank is shown separately.'))
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: staggered([
                  const HeroCard(child: TotalBalance()),
                  for (final a in p.items)
                    Builder(
                      key: ValueKey(a.id),
                      builder: (context) => AppCard(
                        padding: const EdgeInsets.fromLTRB(14, 10, 0, 10),
                        onTap: () => openAccount(context, a),
                        child: Row(
                          children: [
                            const RoundIcon('accounts', size: 46),
                            const SizedBox(width: 14),
                            Expanded(child: AccountLine(a)),
                            ItemMenu(onEdit: () => showAccountForm(context, a), onDelete: () => confirmDelete(context, a.label, () => context.read<BankAccountProvider>().remove(a.id!))),
                          ],
                        ),
                      ),
                    ),
                  NoticeCard(context.t('Each balance is the last one your bank or you stated, with its time. It is never guessed from transactions. To correct one, open the menu and choose Edit.')),
                ]),
              ),
      ),
    );
  }
}

/// All known balances added up, saying how old and how complete that is.
class TotalBalance extends StatelessWidget {
  const TotalBalance({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.watch<BankAccountProvider>();
    final cur = context.watch<SettingsProvider>().currency;
    final total = p.total, since = p.totalSince, known = p.known.length;
    const style = TextStyle(fontSize: 34, fontWeight: FontWeight.w700);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.t('Total bank balance')),
        if (total == null) const Text('—', style: style) else CountUp(total / 100, format: cur.format, style: style),
        Text(
          p.items.isEmpty
              ? context.t('Add your bank accounts to see this')
              : since == null
              ? context.t('No balance known yet')
              : [
                  context.t(known < p.items.length ? '{n} of {all} accounts' : '{all} accounts', {'n': known, 'all': p.items.length}),
                  context.t('oldest update {time}', {'time': '${context.l10n.dayMonth(since)}, ${context.l10n.time(since)}'}),
                ].join(' · '),
          style: const TextStyle(fontSize: 13),
        ),
      ],
    );
  }
}

/// Bank name on the left, its balance on the right, the balance's age below.
class AccountLine extends StatelessWidget {
  const AccountLine(this.account, {super.key});
  final BankAccount account;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme, scheme = Theme.of(context).colorScheme;
    final balance = account.balance;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: Text(account.label, maxLines: 2, overflow: TextOverflow.ellipsis, style: text.titleSmall),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    balance == null ? '—' : context.watch<SettingsProvider>().currency.minor(balance),
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: balance != null && balance < 0 ? scheme.error : null),
                  ),
                ),
              ),
            ],
          ),
          Text(balanceNote(context, account), style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// Every bank with its own balance, for Home and the Money tab.
class BanksCard extends StatelessWidget {
  const BanksCard({super.key, required this.onOpen});
  final void Function(BuildContext) onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<BankAccountProvider>();
    if (!p.loaded) return const SizedBox();
    final text = Theme.of(context).textTheme;
    return Builder(
      builder: (context) => AppCard(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
        onTap: () => p.items.isEmpty ? showAccountForm(context) : onOpen(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(header: true, child: Text(context.t('Bank accounts'), style: text.titleMedium)),
                ),
                Icon(p.items.isEmpty ? Icons.add_rounded : Icons.chevron_right_rounded, color: Theme.of(context).colorScheme.primary),
              ],
            ),
            if (p.items.isEmpty)
              Text(context.t('Add your banks to see each balance here'), style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant))
            else
              for (final a in p.items) Padding(padding: const EdgeInsets.only(top: 12), child: AccountLine(a)),
          ],
        ),
      ),
    );
  }
}

/// One account: its balance and its own credits and debits.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key, required this.accountId});
  final int accountId;
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool? _credit;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<BankAccountProvider>();
    context.watch<TransactionProvider>();
    final cur = context.watch<SettingsProvider>().currency;
    final a = p.byId(widget.accountId);
    if (a == null) return const Scaffold();
    final list = [
      for (final t in p.transactionsOf(a.id!))
        if (_credit == null || t.isIncome == _credit) t,
    ];
    return AppPage(
      title: a.label,
      actions: [
        ItemMenu(
          onEdit: () => showAccountForm(context, a),
          onDelete: () async {
            final navigator = Navigator.of(context);
            if (await confirmDelete(context, a.label, () => p.remove(a.id!))) navigator.pop();
          },
        ),
      ],
      body: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            sliver: SliverList.list(
              children: [
                HeroCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(context.t('Last known balance')),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(a.balance == null ? '—' : cur.minor(a.balance!), style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700)),
                      ),
                      Text(balanceNote(context, a), style: const TextStyle(fontSize: 13)),
                    ],
                  ),
                ),
                FilterChips<bool?>(options: {null: context.t('All'), true: context.t('Credit'), false: context.t('Debit')}, value: _credit, onChanged: (v) => setState(() => _credit = v)),
              ],
            ),
          ),
          if (list.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.receipt_long_outlined,
                title: context.t('No transactions here'),
                message: context.t('Choose this bank when you add one, or turn on bank message detection.'),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              sliver: SliverList.builder(
                itemCount: list.length,
                itemBuilder: (_, i) => AppCard(
                  key: ValueKey(list[i].id),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: EdgeInsets.zero,
                  child: TransactionTile(tx: list[i], showDate: true),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

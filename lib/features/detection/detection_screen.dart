import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/form_kit.dart';
import '../../core/widgets/motion_widgets.dart';
import '../../shared/providers/settings_provider.dart';
import '../accounts/bank_account.dart';
import '../accounts/bank_account_provider.dart';
import '../expenses/expenses_screen.dart';
import '../payments/payments_screen.dart';
import 'detection_provider.dart';
import 'detection_repository.dart';
import 'inbox.dart';
import 'message_parser.dart';

/// Explains what is read, and on agreement opens Android's own permission page.
Future<void> askForMessages(BuildContext context) async {
  final p = context.read<DetectionProvider>();
  final ok = await confirm(
    context,
    title: context.t('Let Mana Daily read bank notifications?'),
    message: context.t(
      'Mana Daily will read notifications from your SMS app to find bank transactions, balances and EMI dates, also while the app is closed. '
      'One-time passwords and other messages are dropped at once and never stored.\n\n'
      'Everything stays on this phone. Nothing is sent or shared.\n\n'
      'Android will now show a list of permissions. Turn on "Mana Daily: bank messages" there. You can turn it off at any time.',
    ),
    action: context.t('I agree'),
    destructive: false,
  );
  if (!ok) return;
  await p.configure(on: true);
  if (!p.status.allowed) await p.openAccessSettings();
}

class DetectionScreen extends StatelessWidget {
  const DetectionScreen({super.key});

  Future<void> _paste(BuildContext context) async {
    final p = context.read<DetectionProvider>();
    await showFormSheet(
      context,
      title: context.t('Paste a bank message'),
      saveLabel: context.t('Read it'),
      fields: (context, f) => [AppTextField(f, 'text', label: context.t('Message'), required: true, lines: 4, maxLength: 2000)],
      onSave: (f) async => switch (await p.paste(f.text('text'))) {
        Outcome.ignored => context.mounted ? context.t('No finished transaction, balance or EMI was found in this text.') : '',
        Outcome.repeated => context.mounted ? context.t('This message was already added.') : '',
        _ => null,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DetectionProvider>();
    final s = p.status;
    final text = Theme.of(context).textTheme;
    Widget toggle(String title, String subtitle, bool value, ValueChanged<bool> onChanged) =>
        SwitchListTile(title: Text(context.t(title)), subtitle: Text(context.t(subtitle)), value: value, onChanged: onChanged);
    return AppPage(
      title: context.t('Bank Messages'),
      body: LoadGate(
        providers: [p],
        builder: (context) => ListView(
          padding: pagePadding,
          children: staggered([
            if (!s.on)
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(context.t('Add bank transactions automatically'), style: text.titleMedium),
                    const SizedBox(height: 6),
                    Text(context.t('The app can read bank notifications as they arrive. It does not ask for SMS permission, and it is off until you allow it.')),
                    const SizedBox(height: 14),
                    FilledButton(onPressed: () => askForMessages(context), child: Text(context.t('Turn on'))),
                  ],
                ),
              )
            else ...[
              if (!s.allowed)
                AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(context.t('One step left'), style: text.titleMedium),
                      const SizedBox(height: 6),
                      Text(context.t('Turn on "Mana Daily: bank messages" in Android settings.')),
                      const SizedBox(height: 14),
                      FilledButton(onPressed: p.openAccessSettings, child: Text(context.t('Open Android settings'))),
                      const SizedBox(height: 14),
                      Text(
                        context.t(
                          'If Android says "Restricted setting": open App info, tap the three dots at the top, choose "Allow restricted settings", then try again. This happens when the app was not installed from the Play Store.',
                        ),
                        style: text.bodySmall,
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(onPressed: openAppSettings, child: Text(context.t('Open App info'))),
                      ),
                    ],
                  ),
                ),
              AppCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    toggle('Read bank messages', s.allowed ? 'On for your SMS app' : 'Waiting for Android settings', true, (_) => p.configure(on: false)),
                    toggle('Payment and bank apps', 'Google Pay, PhonePe, Paytm, BHIM and some bank apps', s.apps, (v) => p.configure(apps: v)),
                    toggle('Email apps', 'Bank emails. These always wait for your review', s.email, (v) => p.configure(email: v)),
                  ],
                ),
              ),
              if (s.allowed) _CheckCard(s, onCheck: p.check),
            ],
            AppCard(
              padding: EdgeInsets.zero,
              onTap: () => _paste(context),
              child: ListTile(
                leading: const IconBadge(Icons.content_paste_rounded, size: 40),
                title: Text(context.t('Paste a bank message')),
                subtitle: Text(context.t('Or use Share in your SMS app and choose Mana Daily')),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
            NoticeCard(
              context.t(
                'On newer Android versions, a chat that shows a one-time password is hidden from other apps, and so are later messages in it. Clear or open that notification after using the code. If a transaction was missed, share or paste its message here.',
              ),
              icon: Icons.visibility_off_outlined,
            ),
            SectionTitle('${context.t('Needs your review')} (${p.review.length})'),
            if (p.review.isEmpty) NoticeCard(context.t('Nothing to review. Clear messages are added by themselves and marked "Detected".'), icon: Icons.check_circle_outline_rounded),
            for (final item in p.review) _ReviewCard(item, key: ValueKey(item.id)),
            NoticeCard(
              context.t(
                'Only messages that show a notification after you turn this on can be read. A muted chat, a shortened notification or a phone that stops apps to save battery can cause a miss, so compare with your bank now and then.',
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Shows how far the last message got, so that a miss can be explained.
class _CheckCard extends StatelessWidget {
  const _CheckCard(this.status, {required this.onCheck});
  final InboxStatus status;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final s = status;
    final text = Theme.of(context).textTheme;
    String when(DateTime? t) => t == null ? context.t('Not yet') : '${context.l10n.dayMonth(t)}, ${context.l10n.time(t)}';
    // An SMS app posts its older chats again with each new SMS, so a hidden chat
    // also gets a new time then. It only counts if nothing was read around it.
    final hiddenLast = s.hidden != null && (s.seen == null || s.hidden!.difference(s.seen!) > const Duration(seconds: 15));
    final advice = !s.connected
        ? 'Android has not started the listener. In Android settings turn "Mana Daily: bank messages" off and on again. Also allow Autostart and unrestricted battery use for Mana Daily if your phone has them.'
        : hiddenLast
        ? 'Android hid the last SMS because its chat shows a one-time password. Clear that notification. Paste the missed message below.'
        : s.seen == null
        ? 'No SMS notification has reached the app yet. Check that your SMS app shows notifications with their text.'
        : s.found == null || s.found!.isBefore(s.seen!)
        ? 'The last SMS was seen, but it did not look like a bank transaction. If it was one, paste it below.'
        : 'Working. The last SMS was read as a bank message.';
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(context.t('Is it working?'), style: text.titleMedium)),
              TextButton(onPressed: onCheck, child: Text(context.t('Check again'))),
            ],
          ),
          InfoRow(context.t('Listener'), context.t(s.connected ? 'Connected' : 'Not connected'), color: s.connected ? null : Theme.of(context).colorScheme.error),
          if (s.smsApp.isNotEmpty) InfoRow(context.t('SMS app'), s.smsApp),
          InfoRow(context.t('Last SMS seen'), when(s.seen)),
          InfoRow(context.t('Last bank message'), when(s.found)),
          if (s.hidden != null) InfoRow(context.t('Last hidden by Android'), when(s.hidden)),
          const SizedBox(height: 8),
          Text(context.t(advice), style: text.bodySmall),
          if (!s.connected)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: context.read<DetectionProvider>().openAccessSettings, child: Text(context.t('Open Android settings'))),
            ),
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard(this.item, {super.key});
  final ReviewItem item;

  /// Finds the account the message is about, asking where the app cannot know.
  Future<BankAccount?> _account(BuildContext context, ParsedMessage m) async {
    final accounts = context.read<BankAccountProvider>();
    final known = matchAccount(accounts.items, m);
    if (known != null || m.digits == null) return known;
    for (final a in unnumbered(accounts.items, m)) {
      if (!context.mounted) return null;
      final same = await confirm(
        context,
        title: context.t('Is this your {bank} account?', {'bank': a.bank}),
        message: context.t('The message is about account ··{digits}. If it is this one, later messages will be connected by themselves.', {'digits': m.digits}),
        action: context.t('Yes, same account'),
        destructive: false,
      );
      if (!same) continue;
      final updated = BankAccount(id: a.id, bank: a.bank, lastDigits: m.digits!, balance: a.balance, balanceAt: a.balanceAt, fromBank: a.fromBank, createdAt: a.createdAt);
      await accounts.save(updated);
      return updated;
    }
    if (m.bank == null || !context.mounted) return null;
    final add = await confirm(
      context,
      title: context.t('Add this bank account?'),
      message: context.t('{bank} ··{digits} is not in your bank accounts yet.', {'bank': m.bank, 'digits': m.digits}),
      action: context.t('Add account'),
      destructive: false,
    );
    if (!add) return null;
    final id = await accounts.save(BankAccount(bank: m.bank!, lastDigits: m.digits!, createdAt: DateTime.now()));
    return accounts.byId(id);
  }

  Future<void> _add(BuildContext context, ParsedMessage m) async {
    final p = context.read<DetectionProvider>();
    if (m.kind == MessageKind.emiDue) {
      if (await showPaymentForm(context, draft: emiFrom(m, item.time))) await p.resolve(item);
      return;
    }
    var account = await _account(context, m);
    if (!context.mounted) return;
    if (m.kind == MessageKind.balance) {
      account ??= await _pickAccount(context);
      if (account == null) return;
      await p.applyBalance(account.id!, m, item.time);
      await p.resolve(item);
      return;
    }
    if (!await showTransactionForm(context, tx: transactionFrom(m, item.time, account?.id))) return;
    if (account != null) await p.applyBalance(account.id!, m, item.time);
    await p.resolve(item);
  }

  Future<BankAccount?> _pickAccount(BuildContext context) async {
    final accounts = context.read<BankAccountProvider>();
    if (accounts.items.isEmpty) {
      showSnack(context, context.t('Add the bank account first.'));
      return null;
    }
    BankAccount? chosen;
    await showFormSheet(
      context,
      title: context.t('Whose balance is this?'),
      fields: (context, f) => [
        ChoiceField<int>(f, 'id', label: context.t('Bank account'), options: {for (final a in accounts.items) a.id!: a.label}, initial: accounts.items.length == 1 ? accounts.items.single.id! : -1),
      ],
      onSave: (f) async {
        chosen = accounts.byId(f.value<int>('id'));
        return chosen == null ? context.t('Choose a bank account') : null;
      },
    );
    return chosen;
  }

  @override
  Widget build(BuildContext context) {
    final cur = context.watch<SettingsProvider>().currency;
    final text = Theme.of(context).textTheme, scheme = Theme.of(context).colorScheme;
    final m = item.parsed;
    final summary = m == null
        ? context.t('Could not be read')
        : switch (m.kind) {
            MessageKind.credit => context.t('Credit {amount}', {'amount': cur.minor(m.amount!)}),
            MessageKind.debit => context.t('Debit {amount}', {'amount': cur.minor(m.amount!)}),
            MessageKind.balance => context.t('Balance {amount}', {'amount': cur.minor(m.balance!)}),
            MessageKind.emiDue => context.t('EMI {amount}', {'amount': cur.minor(m.amount!)}),
          };
    final about = m == null ? '' : [?(m.kind == MessageKind.emiDue ? m.lender : m.bank), if (m.digits != null) '··${m.digits}', context.l10n.date(m.dueDate ?? m.date)].join(' · ');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(summary, style: text.titleMedium),
          if (about.isNotEmpty) Text(about, style: text.bodyMedium),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.info_outline_rounded, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(context.t(item.reason.label), style: text.bodySmall?.copyWith(color: scheme.primary)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(item.text, style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextButton(onPressed: () => context.read<DetectionProvider>().resolve(item), child: Text(context.t('Skip'))),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(48, 46)),
                  onPressed: m == null ? null : () => _add(context, m),
                  child: Text(context.t('Add')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shown on the dashboards only while something waits.
/// Asks for access until it is given, where the user will see it.
class MessageAccessCard extends StatelessWidget {
  const MessageAccessCard({super.key, required this.onOpen});
  final void Function(BuildContext) onOpen;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<DetectionProvider>();
    final s = p.status;
    if (!p.statusKnown || (s.on && s.allowed)) return const SizedBox();
    return Builder(
      builder: (context) => AppCard(
        padding: EdgeInsets.zero,
        onTap: () => s.on ? onOpen(context) : askForMessages(context),
        child: ListTile(
          leading: const IconBadge(Icons.mark_chat_unread_rounded, size: 40),
          title: Text(context.t(s.on ? 'One step left: allow access' : 'Turn on bank messages')),
          subtitle: Text(context.t(s.on ? 'Android has not allowed the app to read notifications yet' : 'Bank SMS are not being read. Tap to allow')),
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
      ),
    );
  }
}

class ReviewBanner extends StatelessWidget {
  const ReviewBanner({super.key, required this.onOpen});
  final void Function(BuildContext) onOpen;

  @override
  Widget build(BuildContext context) {
    final n = context.watch<DetectionProvider>().review.length;
    if (n == 0) return const SizedBox();
    return Builder(
      builder: (context) => AppCard(
        padding: EdgeInsets.zero,
        onTap: () => onOpen(context),
        child: ListTile(
          leading: const IconBadge(Icons.rate_review_rounded, size: 40),
          title: Text(context.t(n == 1 ? '1 bank message to review' : '{n} bank messages to review', {'n': n})),
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
      ),
    );
  }
}

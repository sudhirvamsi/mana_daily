import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/l10n/l10n.dart';
import '../../core/widgets/common.dart';
import '../../shared/services/app_lock.dart';
import 'bank_account.dart';
import 'bank_account_provider.dart';
import 'card_details.dart';

const needsScreenLock = 'Set a screen lock on your phone first, so that only you can see these numbers.';

String cardKindName(BuildContext context, CardKind k) => context.t(switch (k) {
  CardKind.debit => 'Debit',
  CardKind.credit => 'Credit',
  CardKind.prepaid => 'Prepaid',
});

/// Asks for the fingerprint or the phone's screen lock.
Future<bool> confirmOwner(BuildContext context) async {
  final device = context.read<AppLock>().device, l10n = context.l10n;
  if (!await device.hasScreenLock()) {
    if (context.mounted) showSnack(context, context.t(needsScreenLock));
    return false;
  }
  return device.check(l10n, reason: 'Confirm it is you to see the card details', biometricOnly: false);
}

/// The saved numbers of an account, hidden until the owner confirms. They hide
/// again after a while, or when the app is left.
class CardDetailsCard extends StatefulWidget {
  const CardDetailsCard({super.key, required this.account, required this.onAdd});
  final BankAccount account;
  final VoidCallback onAdd;

  static const showFor = Duration(seconds: 30);

  @override
  State<CardDetailsCard> createState() => _CardDetailsCardState();
}

class _CardDetailsCardState extends State<CardDetailsCard> with WidgetsBindingObserver {
  CardDetails? _shown;
  Timer? _timer;
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didUpdateWidget(CardDetailsCard old) {
    super.didUpdateWidget(old);
    // Edited meanwhile.
    if (!identical(old.account, widget.account)) _shown = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.hidden || state == AppLifecycleState.paused) _hide();
  }

  void _hide() {
    _timer?.cancel();
    if (mounted && _shown != null) setState(() => _shown = null);
  }

  Future<void> _show() async {
    if (_asking) return;
    _asking = true;
    try {
      if (!await confirmOwner(context) || !mounted) return;
      final d = await context.read<BankAccountProvider>().details(widget.account);
      if (!mounted) return;
      if (d == null) return showSnack(context, context.t('Something went wrong. Please try again.'));
      setState(() => _shown = d);
      _timer = Timer(CardDetailsCard.showFor, _hide);
    } finally {
      _asking = false;
    }
  }

  Future<void> _copy(String value) async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) showSnack(context, context.t('Copied'));
  }

  Widget _row(String label, String value, {String? copy}) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: text.bodySmall),
                Text(value, semanticsLabel: value.contains('•') ? context.t('Hidden') : null, style: text.titleMedium),
              ],
            ),
          ),
          if (copy != null && copy.isNotEmpty) IconButton(tooltip: context.t('Copy {name}', {'name': label}), icon: const Icon(Icons.copy_rounded, size: 20), onPressed: () => _copy(copy)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final face = context.watch<BankAccountProvider>().faceOf(widget.account), d = _shown;
    if (face == null) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OutlinedButton.icon(onPressed: widget.onAdd, icon: const Icon(Icons.add_card_rounded), label: Text(context.t('Add account number and card'))),
      );
    }
    final digits = widget.account.lastDigits;
    return AppCard(
      padding: const EdgeInsets.fromLTRB(18, 10, 10, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(context.t('Account and card details'), style: Theme.of(context).textTheme.titleSmall)),
              TextButton.icon(
                onPressed: d == null ? _show : _hide,
                icon: Icon(d == null ? Icons.fingerprint_rounded : Icons.visibility_off_rounded),
                label: Text(context.t(d == null ? 'Show' : 'Hide')),
              ),
            ],
          ),
          if (face.hasAccount) _row(context.t('Account number'), d?.accountNumber ?? '•••• $digits', copy: d?.accountNumber),
          if (face.hasCard) _row([face.network?.label ?? context.t('Card'), cardKindName(context, face.kind)].join(' · '), d == null ? '•••• ${face.lastDigits}' : groupCardNumber(d.cardNumber), copy: d?.cardNumber),
          if (face.hasExpiry) _row(context.t('Expiry date'), d?.expiry ?? '••/••'),
          if (face.hasCvc) _row(context.t('CVC'), d?.cvc ?? '•••'),
        ],
      ),
    );
  }
}
